--!strict
--[[
	WandController — управление пылесосом (клиент).
	  • Capture (ЛКМ) удерживается: пылесос «включается» (VacuumFxController рисует поток и звук);
	    на цели, которую модель может поймать (AimController:IsCatchable), копится hold модели → WandCapture(id).
	    Слишком сильная цель не засасывается: поток бьётся о неё, она дрожит.
	  • Release (ПКМ): WandRelease(активный слот, направление прицела).
	  • Слоты: SelectSlot(n), NextSlot/PrevSlot — активный слот хранится на клиенте.

	API: WandController.ActiveSlotChanged: Signal<number>, :GetActiveSlot(),
	     :GetSuction() -> { active: boolean, target: Instance?, catchable: boolean, progress: number (0..1) }
	     WandController.CaptureSent: Signal<string> — id цели, по которой отправлен захват.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Tags = require(Shared:WaitForChild("Tags"))
local Bubbles = require(Shared:WaitForChild("Logic"):WaitForChild("Bubbles"))
local Capacity = require(Shared:WaitForChild("Logic"):WaitForChild("Capacity"))
local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))

local InputController = require(script.Parent.InputController)
local AimController = require(script.Parent.AimController)
local DataController = require(script.Parent.DataController)

local W = Gameplay.Wand

local WandController = {
	Name = "WandController",
	ActiveSlotChanged = Signal.new() :: Signal.Signal<number>,
	CaptureSent = Signal.new() :: Signal.Signal<string>,
	AutoChanged = Signal.new() :: Signal.Signal<boolean>,
	TankFull = Signal.new() :: Signal.Signal<>,
}

local player = Players.LocalPlayer
local activeSlot = 1
local holdTarget: Instance? = nil
local holdTime = 0
local suction = { active = false, target = nil :: Instance?, catchable = false, progress = 0, auto = false, full = false, drain = false }

local function capacity(): number
	local data = DataController:Get()
	return if data then data.wandCapacity else W.BASE_CAPACITY
end

local BAG = W.BAG_OFFSET

local function bagSize(): number
	local data = DataController:Get()
	return if data and data.slimeBag then #data.slimeBag else 0
end

-- Слоты 1..capacity — пузыри (еда, ресурсы); BAG+i — i-й слайм в сумке.
local function setActiveSlot(slot: number)
	local wrapped
	if slot > BAG then
		local n = bagSize()
		if n == 0 then
			return
		end
		wrapped = BAG + ((slot - BAG - 1) % n) + 1
	else
		local count = capacity()
		wrapped = ((slot - 1) % count) + 1
	end
	if wrapped ~= activeSlot then
		activeSlot = wrapped
		WandController.ActiveSlotChanged:Fire(activeSlot)
	end
end

local function targetId(target: Instance): string?
	local id = target:GetAttribute("CreatureId") or target:GetAttribute("ItemUid")
	return if type(id) == "string" then id else nil
end

local function hasVacuum(): boolean
	local character = player.Character
	return character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
end

-- ===== Проверки цели (общие для ручного и автоматического режима) =====
local AUTO_SCAN_INTERVAL = 0.2
local AUTO_RADIUS_SHARE = 0.55 -- доля дальности пылесоса
local AUTO_RADIUS_MAX = 16
local AUTO_PAUSE_AFTER_RELEASE = 1.5
local PENDING_SECONDS = 1.2 -- повторный захват той же цели не раньше (сервер мог ещё не убрать её)

local pending: { [string]: number } = {}
local autoEnabled = false
local autoTarget: Instance? = nil
local autoScan = 0
local releasedAt = -math.huge
local fullWarnedAt = -math.huge

local function entryFor(target: Instance): any
	local speciesId = target:GetAttribute("SpeciesId")
	if type(speciesId) == "string" then
		local variant = target:GetAttribute("Variant")
		return { kind = "creature", speciesId = speciesId, hunger = 0, variant = if type(variant) == "string" then variant else nil }
	end
	local itemId = target:GetAttribute("ItemId")
	return if type(itemId) == "string" then { kind = "item", itemId = itemId } else nil
end

-- Влезет ли цель в бак (та же логика, что на сервере: Logic/Bubbles).
local function fits(target: Instance): boolean
	local data = DataController:Get()
	local entry = entryFor(target)
	if data == nil or entry == nil then
		return false
	end
	if entry.kind == "creature" then
		return #(data.slimeBag or {}) < Capacity.bag(data, workspace:GetServerTimeNow())
	end
	return Bubbles.withInserted(data.bubbles, data.wandCapacity, entry, Capacity.stackMax(data)) ~= nil
end

local function isPending(id: string): boolean
	local untilAt = pending[id]
	return untilAt ~= nil and os.clock() < untilAt
end

local function sendCapture(target: Instance)
	local id = targetId(target)
	if id == nil or isPending(id) then
		return
	end
	pending[id] = os.clock() + PENDING_SECONDS
	Net.fireServer("WandCapture", id)
	WandController.CaptureSent:Fire(id)
end

local function warnFull()
	if os.clock() - fullWarnedAt > 4 then
		fullWarnedAt = os.clock()
		WandController.TankFull:Fire()
	end
end

-- Цель для автопылесоса: ближайшая ловимая в радиусе, не в загоне, не только что выпущенная, влезает в бак.
local function findAutoTarget(root: BasePart): Instance?
	local vacuum = AimController:GetVacuum()
	local radius = math.min(vacuum.range * AUTO_RADIUS_SHARE, AUTO_RADIUS_MAX)
	local now = workspace:GetServerTimeNow()
	local best, bestDistance = nil, radius
	local anyFull = false
	for _, instance in CollectionService:GetTagged(Tags.WAND_TARGET) do
		if instance:GetAttribute("State") ~= "Penned" and instance:GetAttribute("Aggressive") ~= true then
			local part = if instance:IsA("Model") then instance.PrimaryPart else instance :: BasePart
			if part and part:IsDescendantOf(workspace) then
				local distance = (part.Position - root.Position).Magnitude
				local noAuto = instance:GetAttribute("NoAutoUntil")
				local id = targetId(instance)
				if distance < bestDistance and id and not isPending(id) and not (type(noAuto) == "number" and now < noAuto) and AimController:CanCatch(instance) then
					if fits(instance) then
						best, bestDistance = instance, distance
					else
						anyFull = true
					end
				end
			end
		end
	end
	if best == nil and anyFull then
		warnFull()
	end
	return best
end

local function resetSuction()
	holdTarget = nil
	holdTime = 0
	suction.active = false
	suction.target = nil
	suction.progress = 0
	suction.auto = false
	suction.full = false
end

local function progressOn(target: Instance, dt: number)
	if target ~= holdTarget then
		holdTarget = target
		holdTime = 0
	end
	local hold = AimController:GetVacuum().hold
	holdTime += dt
	suction.progress = math.clamp(holdTime / hold, 0, 1)
	if holdTime >= hold then
		holdTime = 0
		sendCapture(target)
	end
end

-- PvE: пока DrainController высасывает цель, пылесос работает на неё (тот же луч и звук), захват не идёт.
local drainTarget: Instance? = nil

local function updateCapture(dt: number)
	if drainTarget and drainTarget.Parent and hasVacuum() then
		autoTarget = nil
		holdTarget = nil
		holdTime = 0
		suction.active = true
		suction.auto = false
		suction.full = false
		suction.target = drainTarget
		suction.catchable = true
		suction.drain = true
		suction.progress = 0.75
		return
	end
	suction.drain = false
	local held = InputController:IsHeld("Capture") and hasVacuum()
	if held then
		-- Ручной режим главнее автоматического.
		autoTarget = nil
		suction.active = true
		suction.auto = false
		local target = AimController:GetTarget()
		suction.target = target
		suction.catchable = target ~= nil and AimController:IsCatchable()
		suction.full = target ~= nil and suction.catchable and not fits(target)
		if target == nil or not suction.catchable or suction.full then
			if suction.full then
				warnFull()
			end
			holdTarget = nil
			holdTime = 0
			suction.progress = 0
			return
		end
		progressOn(target, dt)
		return
	end

	-- Автопылесос: только если включён, пылесос в руках, меню закрыто и игрок только что ничего не выпускал.
	if not autoEnabled or not hasVacuum() or player:GetAttribute("MenuOpen") == true or os.clock() - releasedAt < AUTO_PAUSE_AFTER_RELEASE then
		resetSuction()
		autoTarget = nil
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		resetSuction()
		return
	end
	autoScan += dt
	if autoScan >= AUTO_SCAN_INTERVAL or (autoTarget and not autoTarget:IsDescendantOf(workspace)) then
		autoScan = 0
		autoTarget = findAutoTarget(root)
	end
	if autoTarget == nil then
		resetSuction()
		return
	end
	suction.active = true
	suction.auto = true
	suction.full = false
	suction.target = autoTarget
	suction.catchable = true
	progressOn(autoTarget, dt)
end

-- Куда бросать: от персонажа к точке под прицелом или курсором (в небо — по лучу).
local function aimDirection(): Vector3
	local ray = AimController:GetAimRay()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil or character == nil then
		return ray.Direction.Unit
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction.Unit * 300, params)
	local offset = if hit then hit.Position - root.Position else ray.Direction
	return if offset.Magnitude > 1 then offset.Unit else ray.Direction.Unit
end

function WandController.Start(_self)
	InputController.ActionBegan:Connect(function(action, slot)
		if action == "Release" then
			releasedAt = os.clock()
			AimController:FaceAim(0.5)
			Net.fireServer("WandRelease", activeSlot, aimDirection())
		elseif action == "SelectSlot" and slot then
			if slot <= capacity() then
				setActiveSlot(slot)
			end
		elseif action == "NextSlot" then
			setActiveSlot(if activeSlot > BAG then 1 else activeSlot + 1)
		elseif action == "PrevSlot" then
			setActiveSlot(if activeSlot > BAG then capacity() else activeSlot - 1)
		elseif action == "BagSlot" and Players.LocalPlayer:GetAttribute("InCombat") ~= true then
			-- В бою с боссом Q — рывок, D-pad вверх — бросок (BossFightController).
			setActiveSlot(if activeSlot > BAG then activeSlot + 1 else BAG + 1)
		end
	end)
	-- Сумка изменилась (выпустили последнего / поймали): активный слайм остаётся в пределах сумки.
	local lastBagSize = math.huge -- первое значение (загрузка профиля) выбор не меняет
	DataController:Observe("slimeBag", function(bag)
		-- Поймали слайма с пустым слотом в руках — сразу выбираем его: следующий шаг почти всегда «отнести в загон».
		local size = if type(bag) == "table" then #bag else 0
		local data = DataController:Get()
		local slot = data and data.bubbles[activeSlot]
		if size > lastBagSize and activeSlot <= BAG and slot and slot.kind == "empty" then
			setActiveSlot(BAG + size)
		end
		lastBagSize = size
		if activeSlot > BAG then
			local n = if type(bag) == "table" then #bag else 0
			if n == 0 then
				setActiveSlot(1)
			elseif activeSlot - BAG > n then
				setActiveSlot(BAG + n)
			else
				WandController.ActiveSlotChanged:Fire(activeSlot)
			end
		end
	end)

	autoEnabled = ClientSettings.get("autoVacuum") == true
	ClientSettings.Changed:Connect(function(key, value)
		if key == "autoVacuum" then
			autoEnabled = value == true
			WandController.AutoChanged:Fire(autoEnabled)
		end
	end)
	-- Старые отметки «уже отправлено» чистим раз в 10 с.
	task.spawn(function()
		while true do
			task.wait(10)
			local now = os.clock()
			for id, untilAt in pending do
				if untilAt < now then
					pending[id] = nil
				end
			end
		end
	end)
	RunService.Heartbeat:Connect(updateCapture)
end

function WandController.GetActiveSlot(_self): number
	return activeSlot
end

function WandController.SetActiveSlot(_self, slot: number)
	setActiveSlot(slot)
end

function WandController.GetSuction(_self): any
	return suction
end

function WandController.SetDrainTarget(_self, target: Instance?)
	drainTarget = target
end

function WandController.IsAuto(_self): boolean
	return autoEnabled
end

return WandController
