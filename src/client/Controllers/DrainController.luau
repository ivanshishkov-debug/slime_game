--!strict
--[[
	DrainController — PvE «высасывание» глазами игрока (сервер решает всё: CombatService).
	Управление (одинаковая механика везде: зажал — тянет здоровье, отпустил — перестал):
	  ПК: зажать F (ближайший противник перед тобой) или ЛКМ, наведя прицел на противника;
	  геймпад: X (или RT по противнику в прицеле); телефон: круглая кнопка «Drain» (видна, только когда противник рядом).
	Цели — всё с тегом CombatTarget (агрессивные Меллоу, боссы, ядра щита). Выбор: в радиусе DRAIN.range,
	  перед камерой, без стены между (свой луч — сервер проверяет ещё раз).
	Отображение: пылесос работает на цель (WandController:SetDrainTarget → VacuumFx: розовый поток в насадку),
	  полоса здоровья над противником, вспышка-подсветка цели, «капли силы» летят в насадку, звук.
	  Над чужими противниками полоса видна, если у них неполное здоровье. Поток других игроков — CombatFx "drain".
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local InputController = require(script.Parent.InputController)
local AimController = require(script.Parent.AimController)
local WandController = require(script.Parent.WandController)
local HudController = require(script.Parent.HudController)

local C = Theme.COLORS
local TAG = "CombatTarget"
local RANGE = Combat.DRAIN.range
local DRAIN_COLOR = Color3.fromHex("FF5C8A")
local CONE_DOT = 0.35 -- F / X / кнопка: противник в конусе ~70° перед камерой
local CROSSHAIR_DOT = 0.96 -- ЛКМ / RT: противник почти под прицелом
local TOUCH_SHOW_RANGE = 45

local DrainController = {
	Name = "DrainController",
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local gui: ScreenGui
local current: Instance? = nil
local sentId: string? = nil
local bars: { [Instance]: BillboardGui } = {}
local highlight: Highlight? = nil
local loop: Sound? = nil
local nextOrb = 0
local lastStopNotice = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function partOf(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function clearSight(from: Vector3, target: Instance, to: Vector3): boolean
	local ignore: { Instance } = { target }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	for _, name in { "Runtime", "Bosses", "CombatFx" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	local offset = to - from
	local hit = workspace:Raycast(from, offset * 0.92, rayParams)
	return hit == nil or not hit.Instance.CanCollide or hit.Instance.Transparency >= 0.9
end

-- Лучшая цель: в радиусе, перед камерой, видна. minDot — ширина конуса.
local function pickTarget(minDot: number, aim: Vector3?): Instance?
	local root = rootPart()
	if root == nil then
		return nil
	end
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local look = aim or camera.CFrame.LookVector
	local best, bestScore = nil, -math.huge
	for _, instance in CollectionService:GetTagged(TAG) do
		local part = partOf(instance)
		if part then
			local offset = part.Position - origin
			local distance = offset.Magnitude
			local reach = RANGE + part.Size.Magnitude * 0.25
			if distance <= reach and distance > 0.1 then
				local fromCamera = (part.Position - camera.CFrame.Position).Unit
				local dot = fromCamera:Dot(look)
				if dot >= minDot then
					local score = dot * 2 - distance / reach
					if score > bestScore and clearSight(origin, instance, part.Position) then
						best, bestScore = instance, score
					end
				end
			end
		end
	end
	return best
end

-- ===== Полосы здоровья над противниками =====

local function barFor(instance: Instance): BillboardGui
	local existing = bars[instance]
	if existing then
		return existing
	end
	local part = partOf(instance)
	local board = Instance.new("BillboardGui")
	board.Name = "HpBar"
	board.Size = UDim2.fromOffset(92, 16)
	board.StudsOffsetWorldSpace = Vector3.new(0, (if part then part.Size.Y * 0.6 else 2) + 1.6, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.MaxDistance = 90
	board.Adornee = part
	local frame = Instance.new("Frame")
	frame.Name = "Track"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = C.ink
	frame.BorderSizePixel = 0
	Theme.corner(frame, 8)
	frame.Parent = board
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Position = UDim2.fromOffset(2, 2)
	fill.Size = UDim2.new(1, -4, 1, -4)
	fill.BackgroundColor3 = DRAIN_COLOR
	fill.BorderSizePixel = 0
	Theme.corner(fill, 6)
	fill.Parent = frame
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = C.white
	shine.BackgroundTransparency = 0.6
	shine.BorderSizePixel = 0
	shine.Position = UDim2.fromScale(0, 0)
	shine.Size = UDim2.fromScale(1, 0.4)
	Theme.corner(shine, 4)
	shine.Parent = fill
	board.Parent = gui
	bars[instance] = board
	return board
end

local function updateBars()
	local root = rootPart()
	for _, instance in CollectionService:GetTagged(TAG) do
		local hp, maxHp = instance:GetAttribute("Hp"), instance:GetAttribute("MaxHp")
		local part = partOf(instance)
		local show = type(hp) == "number" and type(maxHp) == "number" and part ~= nil and root ~= nil
			and (instance == current or hp < maxHp)
			and (part.Position - root.Position).Magnitude < 90
			and instance:GetAttribute("BossId") == nil -- у боссов — большая полоса сверху (CombatController)
		if show then
			local board = barFor(instance)
			local fill = (board:FindFirstChild("Track") :: Frame):FindFirstChild("Fill") :: Frame
			local fraction = math.clamp((hp :: number) / math.max(maxHp :: number, 1), 0, 1)
			fill.Size = UDim2.new(fraction, -4 * fraction, 1, -4)
			fill.BackgroundColor3 = if instance == current then C.white:Lerp(DRAIN_COLOR, 0.5 + 0.5 * math.sin(os.clock() * 18)) else DRAIN_COLOR
		elseif bars[instance] then
			bars[instance]:Destroy()
			bars[instance] = nil
		end
	end
	for instance, board in bars do
		if instance.Parent == nil or not CollectionService:HasTag(instance, TAG) then
			board:Destroy()
			bars[instance] = nil
		end
	end
end

-- ===== Эффекты своего потока =====

local function nozzle(): Vector3?
	local character = player.Character
	local tool = character and character:FindFirstChildWhichIsA("Tool")
	local model = tool and tool:FindFirstChild("VacuumModel")
	local rig = model and model:FindFirstChild("Rig")
	local mouth = rig and rig:FindFirstChild("Mouth")
	if mouth and mouth:IsA("BasePart") then
		return mouth.Position
	end
	local root = rootPart()
	return root and root.Position + root.CFrame.LookVector * 2 + Vector3.new(0, 1, 0)
end

-- Капля «силы» летит от цели в насадку.
local function orb(from: Vector3)
	local to = nozzle()
	if to == nil or ClientSettings.particleScale() <= 0 then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	p.Color = DRAIN_COLOR
	p.Size = Vector3.one * 0.7
	p.Position = from + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.5
	p.Parent = workspace:FindFirstChild("CombatFx") or workspace
	local tween = TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = to, Size = Vector3.one * 0.2 })
	tween.Completed:Connect(function()
		p:Destroy()
	end)
	tween:Play()
end

local function setCurrent(target: Instance?)
	if target == current then
		return
	end
	current = target
	WandController:SetDrainTarget(target)
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
	if target then
		local h = Instance.new("Highlight")
		h.FillColor = DRAIN_COLOR
		h.FillTransparency = 0.7
		h.OutlineColor = C.white
		h.OutlineTransparency = 0.2
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = target
		h.Parent = gui
		highlight = h
		if loop == nil then
			loop = AudioManager.play("drain_start")
		end
	else
		loop = nil
	end
end

local retryAt = 0
local function send(id: string?)
	if id and os.clock() < retryAt then
		return -- сервер только что оборвал поток: не спамим повторами
	end
	if id ~= sentId then
		sentId = id
		Net.fireServer("Drain", id)
	end
end

local function update(dt: number)
	local hasVacuum = WandController:GetSuction() ~= nil and player.Character ~= nil and player.Character:FindFirstChildWhichIsA("Tool") ~= nil
	local attack = InputController:IsHeld("Attack")
	local capture = InputController:IsHeld("Capture")
	local target: Instance? = nil
	if hasVacuum and (attack or capture) then
		-- Удерживаем прежнюю цель, пока она досягаема (не «прыгаем» между врагами).
		if current and current.Parent and CollectionService:HasTag(current, TAG) then
			local part = partOf(current)
			local root = rootPart()
			if part and root and (part.Position - root.Position).Magnitude <= RANGE + part.Size.Magnitude * 0.25 + 2 then
				target = current
			end
		end
		if target == nil then
			if attack then
				target = pickTarget(CONE_DOT)
			else
				-- ЛКМ: только если прицел на противнике (агрессивный в прицеле или цель почти по центру).
				local aimed = AimController:GetTarget()
				if UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter and UserInputService.MouseEnabled then
					-- Свободный курсор: цель — противник под мышью (луч из камеры), конус чуть шире прицела.
					local mouse = UserInputService:GetMouseLocation()
					local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
					target = pickTarget(0.93, ray.Direction)
				elseif aimed and aimed:GetAttribute("CombatTarget") ~= nil then
					target = aimed
				else
					target = pickTarget(CROSSHAIR_DOT)
				end
			end
		end
	end
	setCurrent(target)
	send(if target then target:GetAttribute("CombatTarget") :: string? else nil)

	if target then
		local part = partOf(target)
		nextOrb -= dt
		if part and nextOrb <= 0 then
			nextOrb = 0.07
			orb(part.Position)
		end
		if highlight then
			highlight.FillTransparency = 0.55 + 0.25 * math.sin(os.clock() * 20)
		end
	end
end

-- Тач-кнопка «Drain» — только когда противник рядом.
local function updateTouchButton()
	local root = rootPart()
	local near = false
	if root then
		for _, instance in CollectionService:GetTagged(TAG) do
			local part = partOf(instance)
			if part and (part.Position - root.Position).Magnitude < TOUCH_SHOW_RANGE then
				near = true
				break
			end
		end
	end
	InputController:SetTouchVisible("Attack", near)
end

local REASONS = { far = "Too far: get closer to drain it", blocked = "Something is in the way", locked = "This zone is locked: buy its gate first" }

function DrainController.Start(_self)
	gui = Instance.new("ScreenGui")
	gui.Name = "Drain"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Parent = player:WaitForChild("PlayerGui")
	if workspace:FindFirstChild("CombatFx") == nil then
		local folder = Instance.new("Folder")
		folder.Name = "CombatFx"
		folder.Parent = workspace
	end

	Net.onClientEvent("CombatEvent", function(kind: string, reason: any)
		if kind == "drainStop" then
			sentId = nil -- сервер оборвал поток: через полсекунды попробуем снова, если всё ещё держим
			retryAt = os.clock() + 0.5
			local text = REASONS[reason]
			if text and os.clock() - lastStopNotice > 2.5 then
				lastStopNotice = os.clock()
				HudController:Toast("info", text)
			end
		end
	end)

	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt)
		update(dt)
		accumulator += dt
		if accumulator >= 0.12 then
			accumulator = 0
			updateBars()
			updateTouchButton()
		end
	end)
end

function DrainController.GetTarget(_self): Instance?
	return current
end

return DrainController
