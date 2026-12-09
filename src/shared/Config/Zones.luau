--!strict
-- Игровые зоны и бюджеты спавна. SlimeWorld/02_GAMEPLAY/WORLD.md.

local Types = require(script.Parent.Parent.Types)

local Zones: { [string]: Types.ZoneDef } = {
	hub = { id = "hub", displayName = "Lantern Landing", creatureBudget = 0, foodBudget = 0, foods = {} },
	plots = { id = "plots", displayName = "Ranch Plots", creatureBudget = 0, foodBudget = 0, foods = {} },
	mossmeadow = {
		id = "mossmeadow",
		displayName = "Mossmeadow",
		resistCap = 5, -- 5-й пылесос (Aether Relic) ловит всех на лугу
		creatureBudget = 42, -- 12 видов
		foodBudget = 40,
		foods = { "rootbulb", "sunberry", "glowmite" },
	},
	gloomwood = {
		id = "gloomwood",
		displayName = "Gloomwood",
		resistCap = 6,
		habitats = {
			glowcap_grove = { displayName = "Glowcap Grove", center = Vector3.new(-50, 0, -600), radius = 45 },
			moonpool = { displayName = "Moonpool", center = Vector3.new(70, 0, -520), radius = 32 },
			lantern_glade = { displayName = "Lantern Glade", center = Vector3.new(-95, 0, -465), radius = 30 },
			bramble = { displayName = "Bramble Thicket", center = Vector3.new(95, 0, -650), radius = 35 },
			elder_roots = { displayName = "Elder Roots", center = Vector3.new(-115, 0, -675), radius = 30 },
			crystal_hollow = { displayName = "Crystal Hollow", center = Vector3.new(135, 0, -700), radius = 12 },
		},
		gateUpgrade = "gate_gloomwood",
		creatureBudget = 26, -- 8 видов
		foodBudget = 20,
		foods = { "crunchcap", "glowmite" },
	},
	ember = {
		id = "ember",
		displayName = "Ember Reach",
		resistCap = 7,
		habitats = {
			ash_forest = { displayName = "Ash Forest", center = Vector3.new(515, 0, 100), radius = 50 },
			cinder_flats = { displayName = "Cinder Flats", center = Vector3.new(520, 0, -95), radius = 50 },
			lava_fields = { displayName = "Lava Fields", center = Vector3.new(620, 0, 55), radius = 45 },
			terraces = { displayName = "Basalt Terraces", center = Vector3.new(705, 0, 105), radius = 38 },
			volcano_slopes = { displayName = "Volcano Slopes", center = Vector3.new(682, 0, -95), radius = 74, minRadius = 54 },
			caldera_ledge = { displayName = "Caldera Ledge", center = Vector3.new(735, 0, -145), radius = 9 },
		},
		gateUpgrade = "gate_ember",
		creatureBudget = 28, -- 8 видов
		foodBudget = 22,
		foods = { "cinder_plum", "ashmoth" },
	},
}

return table.freeze(Zones)
