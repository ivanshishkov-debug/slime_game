--!strict
-- Интеграционный тест реестра: создаёт настоящее существо далеко от карты и удаляет его.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Tags = require(ReplicatedStorage.Shared.Tags)
local CreatureService = require(ServerScriptService.Server.Services.CreatureService) :: any
local ItemService = require(ServerScriptService.Server.Services.ItemService) :: any

local FAR_AWAY = CFrame.new(5000, 500, 5000)

return function(t)
	local before = CreatureService:Count()
	local creature = CreatureService:Spawn("mossbun", FAR_AWAY, { hunger = 42.7 })
	t.check("spawned", creature ~= nil)
	if creature == nil then
		return
	end
	t.check("count increased", CreatureService:Count() == before + 1)
	t.check("model tagged", CollectionService:HasTag(creature.model, Tags.CREATURE) and CollectionService:HasTag(creature.model, Tags.WAND_TARGET))
	t.check("attributes", creature.model:GetAttribute("SpeciesId") == "mossbun" and creature.model:GetAttribute("Hunger") == 42)

	local saved = CreatureService:Serialize(creature.id)
	t.check("serialize", saved ~= nil and saved.speciesId == "mossbun" and saved.hunger == 42)

	CreatureService:SetHunger(creature, 250)
	t.check("hunger clamped", creature.hunger == 100 and creature.model:GetAttribute("Hunger") == 100)

	CreatureService:Despawn(creature.id)
	t.check("despawned", CreatureService:Get(creature.id) == nil and creature.model.Parent == nil and CreatureService:Count() == before)
	t.check("unknown species rejected", CreatureService:Spawn("dragon", FAR_AWAY) == nil)

	local item = ItemService:Spawn("sunberry", FAR_AWAY, { zoneId = "test_zone" })
	t.check("item spawned in zone", item ~= nil and ItemService:CountInZone("test_zone") == 1)
	if item then
		ItemService:Despawn(item.uid)
	end
	t.check("item despawned", ItemService:CountInZone("test_zone") == 0)
end
