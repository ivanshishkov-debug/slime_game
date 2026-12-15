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
	snowroot = { id = "snowroot", displayName = "Snowroot", kind = "Food", foodCategory = "Veggie", color = Color3.fromHex("DCE8F7") },
	frostberry = { id = "frostberry", displayName = "Frostberry", kind = "Food", foodCategory = "Fruit", color = Color3.fromHex("5FA8FF") },

	-- Resources
	moss_dew = { id = "moss_dew", displayName = "Moss Dew", kind = "Resource", basePrice = 8, color = Color3.fromHex("8BD17C") },
	fizz_crystal = { id = "fizz_crystal", displayName = "Fizz Crystal", kind = "Resource", basePrice = 12, color = Color3.fromHex("FF8A3D") },
	tide_pearl = { id = "tide_pearl", displayName = "Tide Pearl", kind = "Resource", basePrice = 18, color = Color3.fromHex("7FD3FF") },
	thorn_shard = { id = "thorn_shard", displayName = "Thorn Shard", kind = "Resource", basePrice = 28, color = Color3.fromHex("9B5DE5") },
	lumen_drop = { id = "lumen_drop", displayName = "Lumen Drop", kind = "Resource", basePrice = 30, color = Color3.fromHex("CFF6FF") },
	-- Gloomwood
	dusk_pollen = { id = "dusk_pollen", displayName = "Dusk Pollen", kind = "Resource", basePrice = 20, color = Color3.fromHex("B39CFF") },
	spore_glow = { id = "spore_glow", displayName = "Spore Glow", kind = "Resource", basePrice = 22, color = Color3.fromHex("5CE1FF") },
	ink_pearl = { id = "ink_pearl", displayName = "Ink Pearl", kind = "Resource", basePrice = 26, color = Color3.fromHex("3A2D6B") },
	moth_silk = { id = "moth_silk", displayName = "Moth Silk", kind = "Resource", basePrice = 27, color = Color3.fromHex("EDE4FF") },
	hollow_feather = { id = "hollow_feather", displayName = "Hollow Feather", kind = "Resource", basePrice = 45, color = Color3.fromHex("8C6B4F") },
	veil_essence = { id = "veil_essence", displayName = "Veil Essence", kind = "Resource", basePrice = 70, color = Color3.fromHex("C9F2FF") },
	star_geode = { id = "star_geode", displayName = "Star Geode", kind = "Resource", basePrice = 120, color = Color3.fromHex("FF7AE6") },
	-- Ember Reach
	cinder_flake = { id = "cinder_flake", displayName = "Cinder Flake", kind = "Resource", basePrice = 30, color = Color3.fromHex("FF8C42") },
	ash_dust = { id = "ash_dust", displayName = "Ash Dust", kind = "Resource", basePrice = 30, color = Color3.fromHex("9A918C") },
	magma_drop = { id = "magma_drop", displayName = "Magma Drop", kind = "Resource", basePrice = 36, color = Color3.fromHex("FF4E1F") },
	scorch_plume = { id = "scorch_plume", displayName = "Scorch Plume", kind = "Resource", basePrice = 55, color = Color3.fromHex("FFC23D") },
	pyre_core = { id = "pyre_core", displayName = "Pyre Core", kind = "Resource", basePrice = 85, color = Color3.fromHex("FF2E2E") },
	sun_shard = { id = "sun_shard", displayName = "Sun Shard", kind = "Resource", basePrice = 150, color = Color3.fromHex("FFE873") },
	ember_opal = { id = "ember_opal", displayName = "Ember Opal", kind = "Resource", basePrice = 40, color = Color3.fromHex("FF6A2B") },
	magma_pebble = { id = "magma_pebble", displayName = "Magma Pebble", kind = "Resource", basePrice = 34, color = Color3.fromHex("8C5A44") },
	sprout_seed = { id = "sprout_seed", displayName = "Sprout Seed", kind = "Resource", basePrice = 7, color = Color3.fromHex("A6E36B") },
	petal_dust = { id = "petal_dust", displayName = "Petal Dust", kind = "Resource", basePrice = 10, color = Color3.fromHex("FFB3D1") },
	river_stone = { id = "river_stone", displayName = "River Stone", kind = "Resource", basePrice = 9, color = Color3.fromHex("9FB4C7") },
	spore_cap = { id = "spore_cap", displayName = "Spore Cap", kind = "Resource", basePrice = 13, color = Color3.fromHex("E8543F") },
	honey_drop = { id = "honey_drop", displayName = "Honey Drop", kind = "Resource", basePrice = 14, color = Color3.fromHex("FFC23D") },
	buzz_nectar = { id = "buzz_nectar", displayName = "Buzz Nectar", kind = "Resource", basePrice = 15, color = Color3.fromHex("FFE14D") },
	seed_fluff = { id = "seed_fluff", displayName = "Seed Fluff", kind = "Resource", basePrice = 16, color = Color3.fromHex("F4F7FF") },
	lily_gem = { id = "lily_gem", displayName = "Lily Gem", kind = "Resource", basePrice = 17, color = Color3.fromHex("4FC27A") },
	-- Frostveil (PROMPT 05)
	snow_puff = { id = "snow_puff", displayName = "Snow Puff", kind = "Resource", basePrice = 22, color = Color3.fromHex("F2F7FF") },
	pine_resin = { id = "pine_resin", displayName = "Pine Resin", kind = "Resource", basePrice = 23, color = Color3.fromHex("E0A646") },
	frost_shard = { id = "frost_shard", displayName = "Frost Shard", kind = "Resource", basePrice = 30, color = Color3.fromHex("8FE3FF") },
	spring_salt = { id = "spring_salt", displayName = "Spring Salt", kind = "Resource", basePrice = 31, color = Color3.fromHex("FFD9C7") },
	aurora_silk = { id = "aurora_silk", displayName = "Aurora Silk", kind = "Resource", basePrice = 55, color = Color3.fromHex("7DFFC4") },
	yeti_tuft = { id = "yeti_tuft", displayName = "Yeti Tuft", kind = "Resource", basePrice = 80, color = Color3.fromHex("D9E4F2") },
	polar_star = { id = "polar_star", displayName = "Polar Star", kind = "Resource", basePrice = 140, color = Color3.fromHex("BFE8FF") },
	-- Everwinter (PROMPT 09)
	hush_flake = { id = "hush_flake", displayName = "Hush Flake", kind = "Resource", basePrice = 42, color = Color3.fromHex("DDF1FF") },
	warm_yarn = { id = "warm_yarn", displayName = "Warm Yarn", kind = "Resource", basePrice = 56, color = Color3.fromHex("FF7A6B") },
	globe_glass = { id = "globe_glass", displayName = "Globe Glass", kind = "Resource", basePrice = 88, color = Color3.fromHex("9BE8FF") },
	night_ribbon = { id = "night_ribbon", displayName = "Night Ribbon", kind = "Resource", basePrice = 120, color = Color3.fromHex("8C7BFF") },
	velvet_tine = { id = "velvet_tine", displayName = "Velvet Tine", kind = "Resource", basePrice = 170, color = Color3.fromHex("6FE3D6") },
	frozen_wish = { id = "frozen_wish", displayName = "Frozen Wish", kind = "Resource", basePrice = 240, color = Color3.fromHex("FFE9A8") },
	-- Новые виды старых земель (PROMPT 05)
	clover_leaf = { id = "clover_leaf", displayName = "Clover Leaf", kind = "Resource", basePrice = 12, color = Color3.fromHex("3FBF5A") },
	wick_wax = { id = "wick_wax", displayName = "Wick Wax", kind = "Resource", basePrice = 38, color = Color3.fromHex("FFE7A8") },
	geyser_pearl = { id = "geyser_pearl", displayName = "Geyser Pearl", kind = "Resource", basePrice = 34, color = Color3.fromHex("BFEFFF") },
	gnash_fang = { id = "gnash_fang", displayName = "Gnash Fang", kind = "Resource", basePrice = 42, color = Color3.fromHex("F2E6D0") }, -- Gnashling (агрессивный)

	-- Chord Gems
	sprout_spark_chord = { id = "sprout_spark_chord", displayName = "Sprout Spark Chord", kind = "ChordGem", basePrice = 55, color = Color3.fromHex("FFD166") },
	dewdrop_chord = { id = "dewdrop_chord", displayName = "Dewdrop Chord", kind = "ChordGem", basePrice = 70, color = Color3.fromHex("A0F0E0") },
	winter_chord = { id = "winter_chord", displayName = "Winter Chord", kind = "ChordGem", basePrice = 190, color = Color3.fromHex("B5F0FF") },
	hearthstone_chord = { id = "hearthstone_chord", displayName = "Hearthstone Chord", kind = "ChordGem", basePrice = 110, color = Color3.fromHex("FFB347") },
}

return table.freeze(Items)
