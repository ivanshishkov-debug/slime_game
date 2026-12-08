--!strict
-- Игровые зоны и бюджеты спавна. SlimeWorld/02_GAMEPLAY/WORLD.md.

local Types = require(script.Parent.Parent.Types)

local Zones: { [string]: Types.ZoneDef } = {
	hub = { id = "hub", displayName = "Lantern Landing", creatureBudget = 0, foodBudget = 0 },
	plots = { id = "plots", displayName = "Ranch Plots", creatureBudget = 0, foodBudget = 0 },
	mossmeadow = { id = "mossmeadow", displayName = "Mossmeadow", creatureBudget = 30, foodBudget = 40 },
	gloomwood = { id = "gloomwood", displayName = "Gloomwood", gateUpgrade = "gate_gloomwood", creatureBudget = 12, foodBudget = 20 },
}

return table.freeze(Zones)
