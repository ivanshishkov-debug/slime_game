--!strict
--[[
	CombatService — PvE «высасывание» (PROMPT 04, Config/Combat). Заменяет прежние выстрелы и оглушение.
	  • Цели (AddTarget) регистрируют HostileService (агрессивные Меллоу), BossService (боссы и ядра щита).
	    Модель цели получает атрибуты CombatTarget = id и тег "CombatTarget" — клиент по ним выбирает цель.
	  • Клиент шлёт Drain(targetId) при нажатии и Drain(nil) при отпускании. Сервер каждые DRAIN.tick проверяет:
	    персонаж жив, цель существует, до края цели ≤ range, между ними нет стен/рельефа (луч) — и снимает здоровье
	    (target.drain). Нарушение — поток рвётся, игроку уходит причина ("far" | "blocked" | "gone").
	  • Всем рядом: CombatFx "drain"(userId, targetId|nil) — луч у других игроков.
	  • HitPlayer — урон по здоровью игрока (атрибуты Vigor / VigorMax), отбрасывание, на нуле — нокаут.
	Улучшения: thistle_guard — урон ×0.65 и отбрасывание ×0.5; kiln_nozzle — высасывание ×1.4.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Combat = require(Shared.Config.Combat)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Vacuums = require(Shared.Config.Vacuums)

local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local ZoneGuardService = require(script.Parent.ZoneGuardService)

local TAG = "CombatTarget"
local D = Combat.DRAIN
local P = Combat.PLAYER

export type Target = {
	model: Instance?, -- модель/часть, на которую клиент наводится (атрибут CombatTarget)
	position: () -> Vector3?, -- nil — цель сейчас неуязвима или исчезла
	radius: number,
	drain: (player: Player, amount: number, at: Vector3) -> (),
	shielded: (() -> string?)?, -- текст, если урон сейчас не проходит (щит)
	-- Боссы: урон растёт с силой пылесоса; ниже minPower поток слабый (×weakFactor) и игрок получает подсказку.
	minPower: number?,
}

type Drain = { target: string, lastNotice: number }

local CombatService = {
	Name = "CombatService",
}

local targets: { [string]: Target } = {}
local drains: { [Player]: Drain } = {}
local hp: { [Player]: number } = {}
local lastHitAt: { [Player]: number } = {}
local invulnerableUntil: { [Player]: number } = {}
local dashAt: { [Player]: number } = {} -- рывок-уворот (Remote Dash)
local powerUntil: { [Player]: number } = {} -- после идеального уворота поток сильнее
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function CombatService.AddTarget(_self, id: string, target: Target)
	targets[id] = target
	local model = target.model
	if model then
		model:SetAttribute("CombatTarget", id)
		CollectionService:AddTag(model, TAG)
	end
end

function CombatService.RemoveTarget(_self, id: string)
	local target = targets[id]
	targets[id] = nil
	if target and target.model and target.model.Parent then
		CollectionService:RemoveTag(target.model, TAG)
		target.model:SetAttribute("CombatTarget", nil)
	end
	for player, d in drains do
		if d.target == id then
			drains[player] = nil
			Net.fireAllClients("CombatFx", "drain", player.UserId, nil)
		end
	end
end

-- Кто сейчас высасывает цель (для поведения: Zipling удирает, Thudmaw злится).
function CombatService.DrainersOf(_self, id: string): { Player }
	local list = {}
	for player, d in drains do
		if d.target == id then
			table.insert(list, player)
		end
	end
	return list
end

local function stop(player: Player, reason: string?)
	if drains[player] then
		drains[player] = nil
		Net.fireAllClients("CombatFx", "drain", player.UserId, nil)
	end
	if reason then
		Net.fireClient("CombatEvent", player, "drainStop", reason)
	end
end

-- Цель досягаема? (возвращает точку цели или nil + причину)
local function reach(player: Player, target: Target): (Vector3?, string?)
	local root = rootOf(player)
	if root == nil or not alive(player) then
		return nil, "gone"
	end
	local at = target.position()
	if at == nil then
		return nil, "gone"
	end
	if not ZoneGuardService:CanAct(player, at) then
		return nil, "locked" -- закрытая зона: ни урона, ни награды
	end
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local offset = at - origin
	if offset.Magnitude - target.radius > D.range then
		return nil, "far"
	end
	-- Прямая видимость: только рельеф и неподвижная геометрия мира, без персонажей и существ.
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local runtime = workspace:FindFirstChild("Runtime") -- существа, предметы
	if runtime then
		table.insert(ignore, runtime)
	end
	if target.model then
		table.insert(ignore, target.model)
	end
	local bosses = workspace:FindFirstChild("Bosses")
	if bosses then
		table.insert(ignore, bosses)
	end
	rayParams.FilterDescendantsInstances = ignore
	local length = math.max(offset.Magnitude - target.radius * 0.6, 0.1)
	local hit = workspace:Raycast(origin, offset.Unit * length, rayParams)
	if hit and hit.Instance.CanCollide and hit.Instance.Transparency < 0.9 then
		return nil, "blocked"
	end
	return at, nil
end

local function onDrain(player: Player, targetId: unknown)
	if targetId == nil then
		stop(player, nil)
		return
	end
	local id = targetId :: string
	local target = targets[id]
	if target == nil then
		stop(player, "gone")
		return
	end
	local _, reason = reach(player, target)
	if reason then
		stop(player, reason)
		return
	end
	if drains[player] and drains[player].target == id then
		return
	end
	drains[player] = { target = id, lastNotice = 0 }
	Net.fireAllClients("CombatFx", "drain", player.UserId, id)
end

-- То же, что запрос клиента Drain (проверки дальности и стен внутри) — для dev-проверок Studio.
function CombatService.StartDrain(_self, player: Player, targetId: string?)
	onDrain(player, targetId)
end

local function multiplier(player: Player, target: Target): (number, boolean)
	local data = DataService:Get(player)
	local k = if data and data.upgrades.kiln_nozzle then D.nozzleMultiplier else 1
	if os.clock() < (powerUntil[player] or 0) then
		k *= P.dodgePower
	end
	local weak = false
	if target.minPower and data then
		local power = Vacuums.get(data.vacuums and data.vacuums.equipped).power
		k *= 1 + D.bossPowerBonus * (power - 1)
		if power < target.minPower then
			k *= D.weakFactor
			weak = true
		end
	end
	return k, weak
end

local function step(dt: number)
	for player, d in drains do
		local target = targets[d.target]
		if target == nil then
			stop(player, "gone")
			continue
		end
		local at, reason = reach(player, target)
		if at == nil then
			stop(player, reason)
			continue
		end
		local shieldText = target.shielded and target.shielded()
		if shieldText then
			local now = os.clock()
			if now - d.lastNotice > 3 then
				d.lastNotice = now
				Net.fireClient("CombatEvent", player, "bossLine", d.target, shieldText)
			end
			continue
		end
		local k, weak = multiplier(player, target)
		if weak then
			local now = os.clock()
			if now - d.lastNotice > 5 then
				d.lastNotice = now
				Net.fireClient("CombatEvent", player, "bossLine", d.target, "Your vacuum is too weak! Barely a scratch...")
			end
		end
		target.drain(player, D.dps * dt * k, at)
	end
end

-- ===== Здоровье игрока =====

local function setHp(player: Player, value: number)
	hp[player] = value
	player:SetAttribute("Vigor", math.floor(value + 0.5))
end

function CombatService.GetVigor(_self, player: Player): number
	return hp[player] or P.maxHp
end

function CombatService.Heal(_self, player: Player)
	setHp(player, P.maxHp)
end

-- Удар по игроку. from — откуда (направление отбрасывания); safePoint — куда переносить при нокауте
-- (nil — назад от источника, на 40 studs). Возвращает true, если это был нокаут.
function CombatService.HitPlayer(_self, player: Player, from: Vector3, damage: number, knockback: number, source: string, safePoint: Vector3?): boolean
	local now = os.clock()
	if now < (invulnerableUntil[player] or 0) or not alive(player) then
		return false
	end
	-- Рывок в последний миг: удар проходит мимо — идеальный уворот, поток на время сильнее.
	if now - (dashAt[player] or -math.huge) < P.dashInvulnerable then
		dashAt[player] = -math.huge
		invulnerableUntil[player] = now + 0.6
		powerUntil[player] = now + P.dodgeBuff
		Net.fireClient("CombatEvent", player, "dodge", P.dodgeBuff)
		return false
	end
	local root = rootOf(player)
	local character = player.Character
	if root == nil or character == nil then
		return false
	end
	local data = DataService:Get(player)
	local guarded = data ~= nil and data.upgrades.thistle_guard ~= nil
	local dealt = damage * (if guarded then P.guardDamage else 1)
	local push = knockback * (if guarded then 0.5 else 1)
	local away = (root.Position - from) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 1e-3 then away.Unit else root.CFrame.LookVector * -1
	lastHitAt[player] = now
	local left = math.max((hp[player] or P.maxHp) - dealt, 0)
	if left <= 0 then
		stop(player, nil)
		invulnerableUntil[player] = now + P.koInvulnerable
		local point = safePoint
		if point == nil then
			local back = root.Position + away * 40
			point = Vector3.new(back.X, MapService:GroundAt(back.X, back.Z), back.Z)
		end
		character:PivotTo(CFrame.new((point :: Vector3) + Vector3.new(0, 4, 0)))
		setHp(player, P.maxHp)
		Net.fireClient("CombatEvent", player, "ko", source)
		return true
	end
	setHp(player, left)
	invulnerableUntil[player] = now + P.hitGrace
	Net.fireClient("CombatEvent", player, "hit", away * push + Vector3.new(0, push * 0.45, 0), P.slowSeconds, source, left, P.maxHp)
	return false
end

-- Замедление (лужа Gloopert): только клиенту, сервер не меняет WalkSpeed напрямую.
function CombatService.SlowPlayer(_self, player: Player, seconds: number)
	Net.fireClient("CombatEvent", player, "slow", seconds)
end

function CombatService.Start(_self)
	local function isTarget(value: unknown): boolean
		return value == nil or (Guard.string(value, 64) and string.match(value :: string, "^[%w_]+$") ~= nil)
	end
	Net.onServerEvent("Drain", { isTarget }, { perSecond = 12, burst = 12 }, onDrain)
	Net.onServerEvent("Dash", {}, { perSecond = 2, burst = 2 }, function(player: Player)
		local now = os.clock()
		if now - (dashAt[player] or -math.huge) >= P.dashCooldown and alive(player) then
			dashAt[player] = now
		end
	end)

	local function onPlayer(player: Player)
		player:SetAttribute("VigorMax", P.maxHp)
		setHp(player, P.maxHp)
		player.CharacterAdded:Connect(function()
			setHp(player, P.maxHp)
			stop(player, nil)
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)

	local accumulator, regenAccumulator = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		regenAccumulator += dt
		if accumulator >= D.tick then
			local stepDt = math.min(accumulator, 0.25)
			accumulator = 0
			if next(drains) then
				step(stepDt)
			end
		end
		if regenAccumulator >= 0.5 then
			local now = os.clock()
			for player, value in hp do
				if value < P.maxHp and now - (lastHitAt[player] or 0) > P.regenDelay then
					setHp(player, math.min(value + P.regenPerSecond * regenAccumulator, P.maxHp))
				end
			end
			regenAccumulator = 0
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		drains[player] = nil
		hp[player] = nil
		lastHitAt[player] = nil
		invulnerableUntil[player] = nil
		dashAt[player] = nil
		powerUntil[player] = nil
	end)
end

return CombatService
