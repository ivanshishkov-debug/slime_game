--!strict
-- Игровые зоны и бюджеты спавна. SlimeWorld/02_GAMEPLAY/WORLD.md.

local Types = require(script.Parent.Parent.Types)

local Zones: { [string]: Types.ZoneDef } = {
	hub = { id = "hub", displayName = "Lantern Landing", creatureBudget = 0, foodBudget = 0, foods = {} },
	plots = { id = "plots", displayName = "Ranch Plots", creatureBudget = 0, foodBudget = 0, foods = {} },
	mossmeadow = {
		id = "mossmeadow",
		displayName = "Mossmeadow",
		creatureBudget = 42, -- 12 видов
		foodBudget = 40,
		foods = { "rootbulb", "sunberry", "glowmite" },
	},
	gloomwood = {
		id = "gloomwood",
		displayName = "Gloomwood",
		gateUpgrade = "gate_gloomwood",
		creatureBudget = 12,
		foodBudget = 20,
		foods = { "crunchcap", "glowmite" },
	},
	ember = {
		id = "ember",
		displayName = "Ember Reach",
		gateUpgrade = "gate_ember",
		creatureBudget = 14,
		foodBudget = 22,
		foods = { "cinder_plum", "ashmoth" },
	},
}

return table.freeze(Zones)
