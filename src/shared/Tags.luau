--!strict
-- Имена тегов CollectionService. Только отсюда, без строковых литералов в коде.

return table.freeze({
	WAND_TARGET = "WandTarget", -- всё, что можно поймать палочкой (существа, еда, ресурсы)
	CREATURE = "Creature",
	ITEM = "Item",
	ZONE_VOLUME = "ZoneVolume", -- невидимый Part зоны с атрибутом ZoneId
	GATE = "Gate", -- барьер зоны; атрибут RequiresUpgrade — у кого есть улучшение, у того барьер проходим (клиент)
	NO_SPAWN = "NoSpawn", -- невидимый Part: внутри дикие существа и еда не появляются (участки игроков)
})
