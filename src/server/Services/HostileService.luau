--!strict
--[[
	HostileService — агрессивные Меллоу (Config/Hostiles): Gnashling, Thudmaw, Zipling, Gloopert.
	Появление: раз в CHECK_INTERVAL для каждой зоны, если агрессивных меньше cap и выпал chance; вид — по mix зоны.
	  Точка на Terrain (не вода) в ZoneVolume зоны, MIN..MAX от игрока, не ближе MIN ни к одному игроку.
	Здоровье: атрибуты Hp / MaxHp на модели. Высасывание (CombatService-цель hostile_<id>) снимает его;
	  без высасывания REGEN_AFTER секунд — восстанавливается. На нуле — «лопается»: Sparks и материал всем,
	  кто высасывал последние 6 с; в Mellowdex отмечается «встречен».
	Поведение (CreatureAI:SetBehaviorOverride, тик 5 Гц) + атаки на Heartbeat:
	  lunge (Gnashling) — погоня → замах (атрибут Windup) → бросок;
	  slam  (Thudmaw)   — медленная погоня → замах + метка приземления → высокий прыжок → удар по площади;
	  dart  (Zipling)   — мечется зигзагом, кусает вплотную; когда его высасывают — удирает рывками;
	  spit  (Gloopert)  — держит дистанцию → замах → плевок по дуге в метку → урон и замедление.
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
local RewardService = require(script.Parent.RewardService)
local MapService = require(script.Parent.MapService)

type Brain = {
	mode: string,
	untilAt: number,
	nearAt: number,
	target: Player?,
	zone: string,
	def: Hostiles.HostileDef,
	hp: number,
	lastDrainAt: number,
	nextDartAt: number,
	aim: Vector3?, -- точка удара (slam/spit)
	contributors: { [Player]: number },
}

local HostileService = {
	Name = "HostileService",
}

local random = Random.new()
local brains: { [string]: Brain } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local GRAVITY = workspace.Gravity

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

-- Арены боссов: обычные агрессивные здесь не появляются (их принимали за «второго босса»).
-- Призыв самого босса идёт через SpawnAt и эту проверку не проходит.
local Bosses = require(Shared.Config.Bosses)
local WorldAreas = require(Shared.Config.WorldAreas)
local ARENAS: { { center: Vector3, radius: number } } = {}
for _, def in Bosses.list do
	local area = WorldAreas.byId[def.area]
	if area then
		table.insert(ARENAS, { center = Vector3.new(area.center.X, 0, area.center.Z), radius = def.arenaRadius * 1.6 })
	end
end
local function inArena(point: Vector3): boolean
	for _, arena in ARENAS do
		if (Vector3.new(point.X, 0, point.Z) - arena.center).Magnitude < arena.radius then
			return true
		end
	end
	return false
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

local function groundHit(point: Vector3): RaycastResult?
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	return workspace:Raycast(Vector3.new(point.X, point.Y + 80, point.Z), Vector3.new(0, -220, 0), rayParams)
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
		if hit and hit.Material ~= Enum.Material.Water and hit.Normal.Y > 0.7 and zoneAt(hit.Position) == zoneId and farFromEveryone(hit.Position) and not inArena(hit.Position) then
			return hit.Position
		end
	end
	return nil
end

local function wildCount(zoneId: string): number
	local n = 0
	for _, brain in brains do
		if brain.zone == zoneId then
			n += 1
		end
	end
	return n
end

local function pickSpecies(zoneId: string): string
	local mix = (Hostiles.ZONES[zoneId] or Hostiles.ZONES.mossmeadow).mix
	local total = 0
	for _, weight in mix do
		total += weight
	end
	local roll = random:NextNumber() * total
	for id, weight in mix do
		roll -= weight
		if roll <= 0 then
			return id
		end
	end
	return "gnashling"
end

local function tint(model: Model, color: Color3)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "Shell" or d.Name == "Jelly") then
			d.Color = d.Color:Lerp(color, 0.3)
		end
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

local function playersWithin(center: Vector3, radius: number): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude <= radius and math.abs(root.Position.Y - center.Y) < 9 then
			table.insert(list, player)
		end
	end
	return list
end

local function grounded(creature: any): boolean
	return math.abs(creature.root.AssemblyLinearVelocity.Y) < 2
end

local function telegraphNear(at: Vector3, shape: string, a: any, b: any, duration: number, color: Color3)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - at).Magnitude < 120 then
			Net.fireClient("CombatFx", player, "tele", shape, a, b, duration, color)
		end
	end
end

-- ===== Победа =====

local function defeat(creature: any, brain: Brain)
	local position = creature.root.Position
	local def = brain.def
	Net.fireAllClients("CombatFx", "pop", position, creature.species.color, def.id)
	local now = os.clock()
	for player, at in brain.contributors do
		if player.Parent and now - at < 6 then
			local grants = { { kind = "sparks", amount = random:NextInteger(def.sparks[1], def.sparks[2]) } }
			if def.material and random:NextNumber() < def.material.chance then
				table.insert(grants, { kind = "material", id = def.material.id, amount = 1 })
			end
			local given = RewardService:Grant(player, grants :: any)
			Net.fireClient("ExploreEvent", player, "defeat", def.id, given)
			DataService:Update(player, { "mellowdex", def.id }, function(old: any)
				local entry = if old then table.clone(old) else {}
				entry.seen = true
				entry.defeated = (entry.defeated or 0) + 1
				return entry
			end)
			DataService:Update(player, { "stats", "defeated" }, function(old: number?)
				return (old or 0) + 1
			end)
		end
	end
	CreatureService:Despawn(creature.id)
end

local function register(creature: any, zoneId: string): Brain
	local cfg = Hostiles.ZONES[zoneId] or Hostiles.ZONES.mossmeadow
	local def = Hostiles.SPECIES[creature.speciesId] or Hostiles.SPECIES.gnashling
	creature.model:SetAttribute("Aggressive", true)
	creature.model:SetAttribute("Hp", def.hp)
	creature.model:SetAttribute("MaxHp", def.hp)
	tint(creature.model, cfg.tint)
	local brain: Brain = {
		mode = "roam",
		untilAt = 0,
		nearAt = os.clock(),
		target = nil,
		zone = zoneId,
		def = def,
		hp = def.hp,
		lastDrainAt = 0,
		nextDartAt = 0,
		aim = nil,
		contributors = {},
	}
	brains[creature.id] = brain
	local id = creature.id
	local size = creature.root.Size.Magnitude
	CombatService:AddTarget(`hostile_{id}`, {
		model = creature.model,
		radius = math.max(size * 0.35, 2),
		position = function()
			local c = CreatureService:Get(id)
			return if c and c.state == "Wild" then c.root.Position else nil
		end,
		drain = function(player, amount)
			local c = CreatureService:Get(id)
			local b = brains[id]
			if c == nil or b == nil or b.hp <= 0 then
				return
			end
			b.hp = math.max(b.hp - amount, 0)
			b.lastDrainAt = os.clock()
			b.contributors[player] = os.clock()
			c.model:SetAttribute("Hp", math.ceil(b.hp))
			if b.hp <= 0 then
				CombatService:RemoveTarget(`hostile_{id}`)
				defeat(c, b)
			end
		end,
	})
	return brain
end

local function spawnSpecies(speciesId: string, point: Vector3, zoneId: string, wander: number): any
	local creature = CreatureService:Spawn(speciesId, CFrame.new(point + Vector3.new(0, 3, 0)), {
		zoneId = zoneId,
		hunger = random:NextNumber(0, 40),
		wanderRadius = wander,
	})
	if creature then
		register(creature, zoneId)
	end
	return creature
end

-- ===== Поведение (тик ИИ) =====

local function faceTo(creature: any, toward: Vector3)
	local flat = Vector3.new(toward.X, 0, toward.Z)
	if flat.Magnitude > 1e-3 then
		creature.align.CFrame = CFrame.lookAt(Vector3.zero, flat)
	end
end

local function startWindup(creature: any, brain: Brain, now: number, aim: Vector3?)
	brain.mode = "windup"
	brain.untilAt = now + brain.def.windup
	brain.aim = aim
	creature.model:SetAttribute("Windup", true)
	Net.fireAllClients("CombatFx", "windup", creature.root.Position, brain.def.id)
end

local function behave(creature: any, now: number): boolean
	if not creature.species.hostile or creature.state ~= "Wild" then
		return false
	end
	local brain = brains[creature.id]
	if brain == nil then
		brain = register(creature, zoneAt(creature.root.Position) or "mossmeadow")
	end
	local def = brain.def
	local player, distance = nearestPlayer(creature.root.Position)
	if distance < Hostiles.DESPAWN_DISTANCE then
		brain.nearAt = now
	elseif now - brain.nearAt > Hostiles.DESPAWN_AFTER then
		CreatureService:Despawn(creature.id)
		return true
	end
	-- Восстановление без высасывания.
	if brain.hp < def.hp and now - brain.lastDrainAt > Hostiles.REGEN_AFTER then
		brain.hp = math.min(brain.hp + Hostiles.REGEN_PER_SECOND * 0.2, def.hp)
		creature.model:SetAttribute("Hp", math.ceil(brain.hp))
	end

	if brain.mode == "windup" or brain.mode == "attack" then
		return true -- ведёт Heartbeat
	elseif brain.mode == "cooldown" then
		if now < brain.untilAt then
			return true
		end
		brain.mode = "chase"
	end

	local drained = now - brain.lastDrainAt < 0.4
	-- Zipling: когда его высасывают — удирает рывками (зигзагом от игрока).
	if def.style == "dart" and drained and player then
		if now >= brain.nextDartAt and grounded(creature) then
			local root = rootOf(player) :: BasePart
			local away = (creature.root.Position - root.Position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
			local side = Vector3.new(-away.Z, 0, away.X) * (if random:NextNumber() < 0.5 then -1 else 1)
			local dir = (away * 0.75 + side * 0.65).Unit
			creature.root.AssemblyLinearVelocity = dir * (def.fleeSpeed or 30) + Vector3.new(0, 14, 0)
			brain.nextDartAt = now + (def.dartEvery or 0.7)
		end
		return true
	end

	if player == nil or distance > def.chase * (if brain.mode == "chase" then 1.6 else 1) then
		brain.mode = "roam"
		creature.reaction = nil
		-- Zipling и в покое носится.
		if def.style == "dart" and now >= creature.nextHopAt and grounded(creature) then
			local angle = random:NextNumber(0, math.pi * 2)
			CreatureAI:Hop(creature, Vector3.new(math.cos(angle), 0, math.sin(angle)), 1.8)
			creature.nextHopAt = now + creature.species.hop.interval * 0.6
			return true
		end
		return false
	end
	brain.mode = "chase"
	brain.target = player
	creature.reaction = "approach"
	local root = rootOf(player) :: BasePart
	local toPlayer = root.Position - creature.root.Position

	if def.style == "spit" then
		-- Держит дистанцию: близко — отходит, далеко — подходит, в окне — плюётся.
		if distance < (def.keepAway or 12) then
			if now >= creature.nextHopAt and grounded(creature) then
				CreatureAI:Hop(creature, -toPlayer, def.hopFactor * 1.3)
				creature.nextHopAt = now + creature.species.hop.interval * def.hopEvery
			end
			return true
		elseif distance <= def.range and grounded(creature) then
			faceTo(creature, toPlayer)
			startWindup(creature, brain, now, root.Position)
			return true
		end
	elseif distance <= def.range and grounded(creature) then
		faceTo(creature, toPlayer)
		startWindup(creature, brain, now, if def.style == "slam" then root.Position else nil)
		if def.style == "slam" and brain.aim then
			local spot = brain.aim :: Vector3
			local ground = Vector3.new(spot.X, MapService:GroundAt(spot.X, spot.Z), spot.Z)
			brain.aim = ground
			telegraphNear(ground, "circle", ground, def.slamRadius or 10, def.windup + 0.9, Color3.fromHex("FF7A3A"))
		end
		return true
	end
	if now >= creature.nextHopAt and grounded(creature) then
		local dir = toPlayer
		if def.style == "dart" then
			local flat = Vector3.new(toPlayer.X, 0, toPlayer.Z).Unit
			dir = flat + Vector3.new(-flat.Z, 0, flat.X) * random:NextNumber(-0.9, 0.9)
		end
		CreatureAI:Hop(creature, dir, def.hopFactor)
		creature.nextHopAt = now + creature.species.hop.interval * def.hopEvery
	end
	return true
end

-- ===== Атаки (каждый кадр) =====

local function finishAttack(brain: Brain, now: number, factor: number?)
	brain.mode = "cooldown"
	brain.untilAt = now + brain.def.cooldown * (factor or 1)
end

local function spit(creature: any, brain: Brain, now: number)
	local def = brain.def
	local target = brain.aim
	if target == nil then
		finishAttack(brain, now)
		return
	end
	local spot = Vector3.new(target.X, MapService:GroundAt(target.X, target.Z), target.Z)
	local flight = def.spitSpeed or 0.9
	telegraphNear(spot, "circle", spot, def.hitRadius, flight, Color3.fromHex("9BE36A"))
	Net.fireAllClients("CombatFx", "spit", creature.root.Position + Vector3.new(0, 1.5, 0), spot, flight)
	task.delay(flight, function()
		Net.fireAllClients("CombatFx", "puddle", spot, def.hitRadius, def.puddleSlow or 3)
		for _, player in playersWithin(spot, def.hitRadius) do
			CombatService:HitPlayer(player, spot, def.damage, def.knockback, def.id, nil)
			CombatService:SlowPlayer(player, def.puddleSlow or 3)
		end
	end)
	finishAttack(brain, now)
end

local function updateAttacks()
	local now = os.clock()
	for id, brain in brains do
		local creature = CreatureService:Get(id)
		if creature == nil then
			brains[id] = nil
			CombatService:RemoveTarget(`hostile_{id}`)
			continue
		end
		local def = brain.def
		if brain.mode == "windup" and now >= brain.untilAt then
			creature.model:SetAttribute("Windup", false)
			if def.style == "spit" then
				spit(creature, brain, now)
				continue
			end
			local target = brain.target
			local root = target and rootOf(target)
			if def.style == "slam" and brain.aim then
				-- Баллистика: долететь до метки за ~0.9 с.
				local aim = brain.aim :: Vector3
				local flat = (aim - creature.root.Position) * Vector3.new(1, 0, 1)
				local flightTime = 0.9
				creature.root.AssemblyLinearVelocity = flat / flightTime + Vector3.new(0, GRAVITY * flightTime / 2, 0)
				brain.mode = "attack"
				brain.untilAt = now + flightTime
			elseif root then
				local flat = (root.Position - creature.root.Position) * Vector3.new(1, 0, 1)
				flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zero
				local speed = if def.style == "dart" then 38 else 46
				creature.root.AssemblyLinearVelocity = flat * speed + Vector3.new(0, 16, 0)
				brain.mode = "attack"
				brain.untilAt = now + 0.8
			else
				finishAttack(brain, now, 0.5)
			end
		elseif brain.mode == "attack" then
			if def.style == "slam" then
				if now >= brain.untilAt then
					local aim = brain.aim or creature.root.Position
					Net.fireAllClients("CombatFx", "slam", aim, def.slamRadius or 10, Color3.fromHex("FF7A3A"))
					for _, player in playersWithin(aim, def.slamRadius or 10) do
						CombatService:HitPlayer(player, aim, def.damage, def.knockback, def.id, nil)
					end
					brain.aim = nil
					finishAttack(brain, now)
				end
			else
				for _, player in Players:GetPlayers() do
					local root = rootOf(player)
					if root and (root.Position - creature.root.Position).Magnitude <= def.hitRadius then
						CombatService:HitPlayer(player, creature.root.Position, def.damage, def.knockback, def.id, nil)
						finishAttack(brain, now)
						break
					end
				end
				if brain.mode == "attack" and now >= brain.untilAt then
					finishAttack(brain, now, 0.6)
				end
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
					local point = findSpawnPoint(zoneId)
					if point then
						spawnSpecies(pickSpecies(zoneId), point, zoneId, 30)
					end
				end
			end
			task.wait(Hostiles.CHECK_INTERVAL)
		end
	end)
end

-- Призыв босса (BossService) и Boss Lab: агрессивный у точки, на земле.
-- Убрать обычных агрессивных из круга (босс проснулся — на арене только он и его призыв).
function HostileService.ClearArea(_self, center: Vector3, radius: number)
	for id in brains do
		local creature = CreatureService:Get(id)
		local part = creature and creature.model and creature.model.PrimaryPart
		if part and (Vector3.new(part.Position.X - center.X, 0, part.Position.Z - center.Z)).Magnitude < radius then
			CreatureService:Despawn(id)
		end
	end
end

function HostileService.SpawnAt(_self, position: Vector3, zoneId: string, speciesId: string?): boolean
	local hit = groundHit(position)
	if hit == nil then
		return false
	end
	local creature = spawnSpecies(speciesId or pickSpecies(zoneId), hit.Position, zoneId, 20)
	if creature == nil then
		return false
	end
	Net.fireAllClients("FxEvent", "release", hit.Position, Color3.fromHex("FF6A4A"))
	return true
end

-- dev: «hostile [вид]» — в 20 studs перед игроком.
function HostileService.SpawnNear(_self, player: Player, speciesId: string?): boolean
	local root = rootOf(player)
	if root == nil then
		return false
	end
	local zoneId = zoneAt(root.Position) or "mossmeadow"
	local hit = groundHit(root.Position + root.CFrame.LookVector * 20)
	if hit == nil then
		return false
	end
	local id = if speciesId and Hostiles.SPECIES[speciesId] then speciesId else pickSpecies(zoneId)
	return spawnSpecies(id, hit.Position, zoneId, 30) ~= nil
end

return HostileService
