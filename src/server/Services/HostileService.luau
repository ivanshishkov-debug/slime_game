--!strict
--[[
	HostileService — агрессивные Меллоу (Config/Hostiles, вид gnashling).
	Появление: раз в CHECK_INTERVAL для каждой зоны, если диких Gnashling меньше cap и выпал chance:
	  точка на Terrain (не вода) в ZoneVolume своей зоны, на расстоянии MIN..MAX от игрока в этой зоне и
	  не ближе MIN ни к одному игроку — не появляются перед носом и внутри объектов (луч только по Terrain).
	Поведение (через CreatureAI:SetBehaviorOverride): бродит → видит игрока ближе chase → гонится частыми прыжками →
	  в LUNGE_RANGE замирает на WINDUP (атрибут Windup: клиент трясёт его и подсвечивает) → бросок →
	  задел игрока — CombatService:HitPlayer → отдых COOLDOWN.
	Оглушение: попадание выстрелом (CombatService-цель) → атрибут Dazed на DAZE секунд: сидит, его можно втянуть.
	Исчезает, если DESPAWN_AFTER секунд рядом нет игроков.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Hostiles = require(Shared.Config.Hostiles)
local Tags = require(Shared.Tags)
local Net = require(Shared.Net)

local CreatureService = require(script.Parent.CreatureService)
local CreatureAI = require(script.Parent.CreatureAI)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)

type Brain = { mode: string, untilAt: number, nearAt: number, target: Player?, zone: string }

local HostileService = {
	Name = "HostileService",
}

local random = Random.new()
local brains: { [string]: Brain } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Зона точки по ZoneVolume (кроме hub/plots).
local function zoneAt(position: Vector3): string?
	for _, volume in CollectionService:GetTagged(Tags.ZONE_VOLUME) do
		if volume:IsA("BasePart") then
			local zoneId = volume:GetAttribute("ZoneId")
			if type(zoneId) == "string" and Hostiles.ZONES[zoneId] then
				local localPos = volume.CFrame:PointToObjectSpace(position)
				local half = volume.Size / 2
				if math.abs(localPos.X) <= half.X and math.abs(localPos.Z) <= half.Z then
					-- Рядом с ранчо и хабом не появляются (ExcludeRadius у луга).
					local exclude = volume:GetAttribute("ExcludeRadius")
					if type(exclude) ~= "number" or Vector3.new(position.X, 0, position.Z).Magnitude > exclude + 40 then
						return zoneId
					end
				end
			end
		end
	end
	return nil
end

local function farFromEveryone(point: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - point).Magnitude < Hostiles.MIN_SPAWN_DISTANCE then
			return false
		end
	end
	return true
end

local function findSpawnPoint(zoneId: string): Vector3?
	local anchors: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and zoneAt(root.Position) == zoneId then
			table.insert(anchors, root.Position)
		end
	end
	if #anchors == 0 then
		return nil
	end
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	for _ = 1, 10 do
		local anchor = anchors[random:NextInteger(1, #anchors)]
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = random:NextNumber(Hostiles.MIN_SPAWN_DISTANCE + 5, Hostiles.MAX_SPAWN_DISTANCE)
		local probe = anchor + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		local hit = workspace:Raycast(Vector3.new(probe.X, 220, probe.Z), Vector3.new(0, -320, 0), rayParams)
		if hit and hit.Material ~= Enum.Material.Water and hit.Normal.Y > 0.7 and zoneAt(hit.Position) == zoneId and farFromEveryone(hit.Position) then
			return hit.Position
		end
	end
	return nil
end

local function wildCount(zoneId: string): number
	local n = 0
	for _, creature in CreatureService:All() do
		if creature.species.hostile and creature.state == "Wild" and creature.zoneId == zoneId then
			n += 1
		end
	end
	return n
end

local function tint(model: Model, color: Color3)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "Shell" or d.Name == "Jelly") then
			d.Color = d.Color:Lerp(color, 0.45)
		end
	end
end

local function setDazed(creature: any, player: Player)
	local data = DataService:Get(player)
	local seconds = Hostiles.DAZE * (if data and data.upgrades.kiln_nozzle then 1.5 else 1)
	local brain = brains[creature.id]
	if brain then
		brain.mode = "dazed"
		brain.untilAt = os.clock() + seconds
	end
	creature.model:SetAttribute("Windup", false)
	creature.model:SetAttribute("Dazed", true)
	creature.root.AssemblyLinearVelocity = Vector3.new(0, 10, 0)
	Net.fireAllClients("CombatFx", "daze", creature.root.Position, seconds)
end

local function register(creature: any, zoneId: string): Brain
	local cfg = Hostiles.ZONES[zoneId] or Hostiles.ZONES.mossmeadow
	creature.model:SetAttribute("Aggressive", true)
	tint(creature.model, cfg.tint)
	local brain: Brain = { mode = "roam", untilAt = 0, nearAt = os.clock(), target = nil, zone = zoneId }
	brains[creature.id] = brain
	local id = creature.id
	CombatService:AddTarget(`hostile_{id}`, {
		radius = 2.8,
		position = function()
			local c = CreatureService:Get(id)
			return if c and c.state == "Wild" then c.root.Position else nil
		end,
		onHit = function(player)
			local c = CreatureService:Get(id)
			if c then
				setDazed(c, player)
			end
		end,
	})
	return brain
end

local function spawnOne(zoneId: string)
	local point = findSpawnPoint(zoneId)
	if point == nil then
		return
	end
	local creature = CreatureService:Spawn(Hostiles.SPECIES, CFrame.new(point + Vector3.new(0, 3, 0)), {
		zoneId = zoneId,
		hunger = random:NextNumber(0, 40),
		wanderRadius = 30,
	})
	if creature then
		register(creature, zoneId)
	end
end

local function nearestPlayer(position: Vector3): (Player?, number)
	local best, bestDistance = nil, math.huge
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and humanoid.Health > 0 and player:GetAttribute("MenuOpen") ~= true then
			local d = (root.Position - position).Magnitude
			if d < bestDistance then
				best, bestDistance = player, d
			end
		end
	end
	return best, bestDistance
end

local function grounded(creature: any): boolean
	return math.abs(creature.root.AssemblyLinearVelocity.Y) < 2
end

-- Поведение агрессивного (true — обычное поведение CreatureAI пропускается).
local function behave(creature: any, now: number): boolean
	if not creature.species.hostile or creature.state ~= "Wild" then
		return false
	end
	local brain = brains[creature.id]
	if brain == nil then
		-- Выпущенный из бака Gnashling снова дикий и злой.
		brain = register(creature, zoneAt(creature.root.Position) or "mossmeadow")
	end
	local cfg = Hostiles.ZONES[brain.zone] or Hostiles.ZONES.mossmeadow
	local player, distance = nearestPlayer(creature.root.Position)
	if distance < Hostiles.DESPAWN_DISTANCE then
		brain.nearAt = now
	elseif now - brain.nearAt > Hostiles.DESPAWN_AFTER then
		CreatureService:Despawn(creature.id)
		return true
	end

	if brain.mode == "dazed" then
		if now >= brain.untilAt then
			creature.model:SetAttribute("Dazed", false)
			brain.mode = "cooldown"
			brain.untilAt = now + 1
		end
		return true
	elseif brain.mode == "windup" or brain.mode == "lunge" then
		return true -- ведёт Heartbeat ниже
	elseif brain.mode == "cooldown" then
		if now < brain.untilAt then
			return true
		end
		brain.mode = "chase"
	end

	if player == nil or distance > cfg.chase * (if brain.mode == "chase" then 1.6 else 1) then
		brain.mode = "roam"
		creature.reaction = nil
		return false
	end
	brain.mode = "chase"
	brain.target = player
	creature.reaction = "approach" -- злое «лицо» в Logic/Mood
	local root = rootOf(player) :: BasePart
	local toPlayer = root.Position - creature.root.Position
	if distance <= Hostiles.LUNGE_RANGE and grounded(creature) then
		brain.mode = "windup"
		brain.untilAt = now + Hostiles.WINDUP
		creature.align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(toPlayer.X, 0, toPlayer.Z))
		creature.model:SetAttribute("Windup", true)
		Net.fireAllClients("CombatFx", "windup", creature.root.Position)
		return true
	end
	if now >= creature.nextHopAt and grounded(creature) then
		CreatureAI:Hop(creature, toPlayer, 1.35)
		creature.nextHopAt = now + creature.species.hop.interval * 0.55
	end
	return true
end

-- Подготовка и бросок — каждый кадр (точнее, чем тик ИИ 5 Гц).
local function updateAttacks()
	local now = os.clock()
	for id, brain in brains do
		local creature = CreatureService:Get(id)
		if creature == nil then
			brains[id] = nil
			CombatService:RemoveTarget(`hostile_{id}`)
			continue
		end
		if brain.mode == "windup" and now >= brain.untilAt then
			creature.model:SetAttribute("Windup", false)
			local target = brain.target
			local root = target and rootOf(target)
			if root then
				local flat = (root.Position - creature.root.Position) * Vector3.new(1, 0, 1)
				flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zero
				creature.root.AssemblyLinearVelocity = flat * Hostiles.LUNGE_SPEED + Vector3.new(0, 16, 0)
			end
			brain.mode = "lunge"
			brain.untilAt = now + 0.8
		elseif brain.mode == "lunge" then
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and (root.Position - creature.root.Position).Magnitude <= Hostiles.HIT_RADIUS then
					CombatService:HitPlayer(player, creature.root.Position, Hostiles.KNOCKBACK, "gnashling", nil)
					brain.mode = "cooldown"
					brain.untilAt = now + Hostiles.COOLDOWN
					break
				end
			end
			if brain.mode == "lunge" and now >= brain.untilAt then
				brain.mode = "cooldown"
				brain.untilAt = now + Hostiles.COOLDOWN * 0.6
			end
		end
	end
end

function HostileService.Start(_self)
	CreatureAI:SetBehaviorOverride(function(creature, now)
		return behave(creature, now)
	end)
	CreatureService.Despawned:Connect(function(creature)
		if brains[creature.id] then
			brains[creature.id] = nil
			CombatService:RemoveTarget(`hostile_{creature.id}`)
		end
	end)
	RunService.Heartbeat:Connect(updateAttacks)
	task.spawn(function()
		task.wait(30) -- мир и игроки успевают загрузиться
		while true do
			for zoneId, cfg in Hostiles.ZONES do
				if wildCount(zoneId) < cfg.cap and random:NextNumber() < cfg.chance then
					spawnOne(zoneId)
				end
			end
			task.wait(Hostiles.CHECK_INTERVAL)
		end
	end)
end

-- Призыв босса (BossService): Gnashling у точки, на земле.
function HostileService.SpawnAt(_self, position: Vector3, zoneId: string): boolean
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(position + Vector3.new(0, 80, 0), Vector3.new(0, -200, 0), rayParams)
	if hit == nil then
		return false
	end
	local creature = CreatureService:Spawn(Hostiles.SPECIES, CFrame.new(hit.Position + Vector3.new(0, 3, 0)), { zoneId = zoneId, wanderRadius = 20 })
	if creature == nil then
		return false
	end
	register(creature, zoneId)
	Net.fireAllClients("FxEvent", "release", hit.Position, Color3.fromHex("FF6A4A"))
	return true
end

-- dev-команда «hostile <zone>»: появиться рядом (без проверок дальности).
function HostileService.SpawnNear(_self, player: Player): boolean
	local root = rootOf(player)
	if root == nil then
		return false
	end
	local zoneId = zoneAt(root.Position) or "mossmeadow"
	local point = root.Position + root.CFrame.LookVector * 20
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(point + Vector3.new(0, 60, 0), Vector3.new(0, -140, 0), rayParams)
	if hit == nil then
		return false
	end
	local creature = CreatureService:Spawn(Hostiles.SPECIES, CFrame.new(hit.Position + Vector3.new(0, 3, 0)), { zoneId = zoneId, wanderRadius = 30 })
	if creature == nil then
		return false
	end
	register(creature, zoneId)
	return true
end

return HostileService
