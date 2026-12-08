--!strict
-- Еда, ресурсы и Chord Gems. Цены — базовые, итоговую считает MarketService.

local Types = require(script.Parent.Parent.Types)

local Items: { [string]: Types.ItemDef } = {
	-- Food (не продаётся)
	rootbulb = { id = "rootbulb", displayName = "Rootbulb", kind = "Food", foodCategory = "Veggie", color = Color3.fromHex("C9824F") },
	crunchcap = { id = "crunchcap", displayName = "Crunchcap", kind = "Food", foodCategory = "Veggie", color = Color3.fromHex("5CF2E0") },
	sunberry = { id = "sunberry", displayName = "Sunberry", kind = "Food", foodCategory = "Fruit", color = Color3.fromHex("FFB830") },
	glowmite = { id = "glowmite", displayName = "Glowmite", kind = "Food", foodCategory = "Critter", color = Color3.fromHex("D6FF6B") },
	cinder_plum = { id = "cinder_plum", displayName = "Cinder Plum", kind = "Food", foodCategory = "Fruit", color = Color3.fromHex("C2304A") },
	ashmoth = { id = "ashmoth", displayName = "Ashmoth", kind = "Food", foodCategory = "Critter", color = Color3.fromHex("FF9A3C") },

	-- Resources
	moss_dew = { id = "moss_dew", displayName = "Moss Dew", kind = "Resource", basePrice = 8, color = Color3.fromHex("8BD17C") },
	fizz_crystal = { id = "fizz_crystal", displayName = "Fizz Crystal", kind = "Resource", basePrice = 12, color = Color3.fromHex("FF8A3D") },
	tide_pearl = { id = "tide_pearl", displayName = "Tide Pearl", kind = "Resource", basePrice = 18, color = Color3.fromHex("7FD3FF") },
	thorn_shard = { id = "thorn_shard", displayName = "Thorn Shard", kind = "Resource", basePrice = 28, color = Color3.fromHex("9B5DE5") },
	lumen_drop = { id = "lumen_drop", displayName = "Lumen Drop", kind = "Resource", basePrice = 30, color = Color3.fromHex("CFF6FF") },
	ember_opal = { id = "ember_opal", displayName = "Ember Opal", kind = "Resource", basePrice = 40, color = Color3.fromHex("FF6A2B") },
	magma_pebble = { id = "magma_pebble", displayName = "Magma Pebble", kind = "Resource", basePrice = 34, color = Color3.fromHex("8C5A44") },

	-- Chord Gems
	sprout_spark_chord = { id = "sprout_spark_chord", displayName = "Sprout Spark Chord", kind = "ChordGem", basePrice = 55, color = Color3.fromHex("FFD166") },
	dewdrop_chord = { id = "dewdrop_chord", displayName = "Dewdrop Chord", kind = "ChordGem", basePrice = 70, color = Color3.fromHex("A0F0E0") },
	hearthstone_chord = { id = "hearthstone_chord", displayName = "Hearthstone Chord", kind = "ChordGem", basePrice = 110, color = Color3.fromHex("FFB347") },
}

return table.freeze(Items)
