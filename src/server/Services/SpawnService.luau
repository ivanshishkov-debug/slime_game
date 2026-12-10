--!strict
--[[
	SpawnService — дикие существа и еда в зонах.
	Зона на карте — невидимый Part с тегом ZoneVolume и атрибутом ZoneId (id из Config/Zones).
	Существа: при старте зона заполняется до бюджета; потом досоздаются, когда их < RESPAWN_THRESHOLD бюджета.
	Еда: заполняется до бюджета; съеденная восстанавливается с задержкой FOOD_RESPAWN_MIN..MAX (быстрее при большой нехватке).
	Точка появления: случайная по площади зоны, высота — луч вниз до земли.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Zones = require(Shared.Config.Zones)
local Species = require(Shared.Config.Species)
local Gameplay = require(Shared.Config.Gameplay)
local Tags = require(Shared.Tags)
local Net = require(Shared.Net)

local CreatureService = require(script.Parent.CreatureService)
local WeatherService = require(script.Parent.WeatherService)
local Weather = require(game:GetService("ReplicatedStorage").Shared.Logic.Weather)
local ItemService = require(script.Parent.ItemService)

local S = Gameplay.Spawn

type ZoneRuntime = {
	id: string,
	volume: BasePart,
	species: { string },
	nextFoodAt: number,
	filled: boolean,
}

local SpawnService = {
	Name = "SpawnService",
}

local zones: { [BasePart]: ZoneRuntime } = {}
local Variants = require(Shared.Config.Variants)
local Rarity = require(Shared.Config.Rarity)
local random = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function speciesForZone(zoneId: string): { string }
	local list = {}
	for id, def in Species do
		if def.zoneId == zoneId and not def.hostile then -- агрессивные — через HostileService
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

local function randomGroundPoint(volume: BasePart, habitat: any?): Vector3?
	local size = volume.Size
	-- Атрибут ExcludeRadius: внутри этого радиуса от центра зоны (ранчо, хаб) дикие не появляются.
	local excludeRadius = volume:GetAttribute("ExcludeRadius")
	local local_ = Vector3.zero
	local function allowed(candidate: Vector3): boolean
		if math.abs(candidate.X) > size.X / 2 or math.abs(candidate.Z) > size.Z / 2 then
			return false -- место обитания у края: точка вне зоны
		end
		if type(excludeRadius) == "number" and Vector3.new(candidate.X, 0, candidate.Z).Magnitude < excludeRadius then
			return false
		end
		-- Участки игроков и прочие NoSpawn-объёмы.
		local world_ = volume.CFrame:PointToWorldSpace(candidate)
		for _, block in CollectionService:GetTagged(Tags.NO_SPAWN) do
			if block:IsA("BasePart") then
				local p = block.CFrame:PointToObjectSpace(world_)
				if math.abs(p.X) < block.Size.X / 2 and math.abs(p.Z) < block.Size.Z / 2 then
					return false
				end
			end
		end
		return true
	end
	local found = false
	-- Атрибут NearRadius: половина появлений — в этом радиусе от центра зоны (рядом с базой игроков).
	local nearRadius = volume:GetAttribute("NearRadius")
	for _ = 1, 16 do
		if habitat then
			-- Место обитания вида (Zones.habitats): круг или кольцо вокруг точки на карте.
			local angle = random:NextNumber(0, math.pi * 2)
			local r = random:NextNumber(habitat.minRadius or 0, habitat.radius)
			local world_ = Vector3.new(habitat.center.X + math.cos(angle) * r, 0, habitat.center.Z + math.sin(angle) * r)
			local_ = volume.CFrame:PointToObjectSpace(world_)
			local_ = Vector3.new(local_.X, size.Y / 2, local_.Z)
		elseif type(nearRadius) == "number" and random:NextNumber() < 0.5 then
			local angle = random:NextNumber(0, math.pi * 2)
			local r = random:NextNumber(if type(excludeRadius) == "number" then excludeRadius else 0, nearRadius)
			local_ = Vector3.new(math.cos(angle) * r, size.Y / 2, math.sin(angle) * r)
		else
			local_ = Vector3.new(random:NextNumber(-0.5, 0.5) * size.X, size.Y / 2, random:NextNumber(-0.5, 0.5) * size.Z)
		end
		if allowed(local_) then
			found = true
			break
		end
	end
	if not found then
		return nil
	end
	local top = volume.CFrame:PointToWorldSpace(local_)
	local exclude: { Instance } = { volume }
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(exclude, runtime)
	end
	local world = workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("Decor")
	if decor then
		table.insert(exclude, decor) -- деревья и камни: существа появляются на земле
	end
	for _, other in CollectionService:GetTagged(Tags.ZONE_VOLUME) do
		table.insert(exclude, other)
	end
	rayParams.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(top, Vector3.new(0, -(size.Y + 20), 0), rayParams)
	-- Только на рельеф (не на «море» под картой, пока Terrain ещё не готов к лучам) и не в воду (пруд, ручей).
	if result == nil or result.Instance ~= workspace.Terrain or result.Material == Enum.Material.Water then
		return nil
	end
	return result.Position
end

local function spawnCreature(zone: ZoneRuntime): boolean
	if #zone.species == 0 then
		return false
	end
	-- Ночные виды (nightOnly) появляются только ночью (атрибут workspace.IsNight от DayNightService).
	local night = workspace:GetAttribute("IsNight") == true
	local eligible = {}
	for _, id in zone.species do
		if night or not Species[id].nightOnly then
			table.insert(eligible, id)
		end
	end
	if #eligible == 0 then
		return false
	end
	-- Редкие виды появляются реже (Rarity.spawnWeight: Common 40 … Mythic 1); погода (туман, буря…) поднимает шанс редких.
	local weather = WeatherService:ForZone(zone.id)
	local speciesId = Rarity.pick(eligible, function(id)
		return Species[id].rarity
	end, random:NextNumber(), function(order)
		return Weather.rarityBoost(order, weather.rareMult)
	end) :: string
	-- Мифический — не больше одного на зону одновременно.
	if Species[speciesId].rarity == "Mythic" then
		for _, creature in CreatureService:All() do
			if creature.speciesId == speciesId and creature.state == "Wild" then
				return false
			end
		end
	end
	local zoneDef = Zones[zone.id]
	local habitatId = Species[speciesId].habitat
	local habitat = if habitatId and zoneDef and zoneDef.habitats then zoneDef.habitats[habitatId] else nil
	local point = randomGroundPoint(zone.volume, habitat)
	if point == nil then
		return false
	end
	local yaw = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	local hunger = random:NextNumber(0, 50)
	return CreatureService:Spawn(speciesId, CFrame.new(point + Vector3.new(0, 2.5, 0)) * yaw, {
		zoneId = zone.id,
		hunger = hunger,
		variant = Variants.roll(random:NextNumber(), weather.rainbowMult),
		-- Обитатели своего места далеко от него не уходят.
		wanderRadius = if habitat then math.max(habitat.radius * 0.7, 8) else nil,
	}) ~= nil
end

local function spawnFood(zone: ZoneRuntime, def: any): boolean
	local foods = def.foods
	if #foods == 0 then
		return false
	end
	local point = randomGroundPoint(zone.volume)
	if point == nil then
		return false
	end
	local itemId = foods[random:NextInteger(1, #foods)]
	return ItemService:Spawn(itemId, CFrame.new(point + Vector3.new(0, 1, 0)), { zoneId = zone.id }) ~= nil
end

local function updateZone(zone: ZoneRuntime, now: number)
	local def = Zones[zone.id]
	if def == nil then
		return
	end
	-- Рассвет: дикие ночные существа тают (пойманные и в загонах остаются).
	if workspace:GetAttribute("IsNight") ~= true then
		for id, creature in CreatureService:All() do
			if creature.state == "Wild" and creature.zoneId == zone.id and creature.species.nightOnly then
				Net.fireAllClients("FxEvent", "release", creature.root.Position, creature.species.color)
				CreatureService:Despawn(id)
			end
		end
	end

	local creatures = CreatureService:CountWild(zone.id)
	local creatureDeficit = def.creatureBudget - creatures
	if creatureDeficit > 0 and (not zone.filled or creatures < def.creatureBudget * S.RESPAWN_THRESHOLD) then
		local toSpawn = if zone.filled then math.min(creatureDeficit, S.MAX_PER_CHECK) else creatureDeficit
		for _ = 1, toSpawn do
			spawnCreature(zone)
		end
	end

	local foods = ItemService:CountInZone(zone.id)
	local foodDeficit = def.foodBudget - foods
	if not zone.filled then
		for _ = 1, foodDeficit do
			spawnFood(zone, def)
		end
	elseif foodDeficit > 0 and now >= zone.nextFoodAt then
		spawnFood(zone, def)
		zone.nextFoodAt = now + random:NextNumber(S.FOOD_RESPAWN_MIN, S.FOOD_RESPAWN_MAX) / foodDeficit
	end
	zone.filled = true
end

local function addZone(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local zoneId = instance:GetAttribute("ZoneId")
	if type(zoneId) ~= "string" or Zones[zoneId] == nil then
		warn(`[SlimeWorld][SpawnService] ZoneVolume {instance:GetFullName()} has invalid ZoneId`)
		return
	end
	zones[instance] = {
		id = zoneId,
		volume = instance,
		species = speciesForZone(zoneId),
		nextFoodAt = 0,
		filled = false,
	}
	updateZone(zones[instance], os.clock())
end

function SpawnService.Start(_self)
	for _, instance in CollectionService:GetTagged(Tags.ZONE_VOLUME) do
		addZone(instance)
	end
	CollectionService:GetInstanceAddedSignal(Tags.ZONE_VOLUME):Connect(addZone)
	CollectionService:GetInstanceRemovedSignal(Tags.ZONE_VOLUME):Connect(function(instance)
		zones[instance :: BasePart] = nil
	end)

	task.spawn(function()
		-- Ждём, пока свежезаписанный Terrain начнёт ловить лучи (иначе существа появлялись бы под землёй).
		local probe = RaycastParams.new()
		probe.FilterType = Enum.RaycastFilterType.Include
		probe.FilterDescendantsInstances = { workspace.Terrain }
		local waited = 0
		while waited < 30 and workspace:Raycast(Vector3.new(0, 80, 0), Vector3.new(0, -120, 0), probe) == nil do
			waited += task.wait(0.5)
		end
		while true do
			task.wait(S.CHECK_INTERVAL)
			local now = os.clock()
			for _, zone in zones do
				updateZone(zone, now)
			end
		end
	end)
end

return SpawnService
