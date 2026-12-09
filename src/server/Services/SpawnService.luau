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
local SHIMMER_CHANCE = 0.02 -- редкий вариант дикого Меллоу
local random = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function speciesForZone(zoneId: string): { string }
	local list = {}
	for id, def in Species do
		if def.zoneId == zoneId then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

local function randomGroundPoint(volume: BasePart): Vector3?
	local size = volume.Size
	-- Атрибут ExcludeRadius: внутри этого радиуса от центра зоны (ранчо, хаб) дикие не появляются.
	local excludeRadius = volume:GetAttribute("ExcludeRadius")
	local local_ = Vector3.zero
	for _ = 1, 12 do
		local_ = Vector3.new(random:NextNumber(-0.5, 0.5) * size.X, size.Y / 2, random:NextNumber(-0.5, 0.5) * size.Z)
		if type(excludeRadius) ~= "number" or Vector3.new(local_.X, 0, local_.Z).Magnitude >= excludeRadius then
			break
		end
	end
	if type(excludeRadius) == "number" and Vector3.new(local_.X, 0, local_.Z).Magnitude < excludeRadius then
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
	-- Не в воде (пруд, ручей): луч упирается в поверхность воды — такую точку отбрасываем.
	if result == nil or result.Material == Enum.Material.Water then
		return nil
	end
	return result.Position
end

local function spawnCreature(zone: ZoneRuntime): boolean
	if #zone.species == 0 then
		return false
	end
	local point = randomGroundPoint(zone.volume)
	if point == nil then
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
	local speciesId = eligible[random:NextInteger(1, #eligible)]
	local yaw = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	local hunger = random:NextNumber(0, 50)
	return CreatureService:Spawn(speciesId, CFrame.new(point + Vector3.new(0, 2.5, 0)) * yaw, {
		zoneId = zone.id,
		hunger = hunger,
		variant = if random:NextNumber() < SHIMMER_CHANCE then "shimmer" else nil,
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
