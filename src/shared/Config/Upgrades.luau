--!strict
-- Покупки магазина. Цены: SlimeWorld/02_GAMEPLAY/ECONOMY.md.

local Types = require(script.Parent.Parent.Types)

local Upgrades: { [string]: Types.UpgradeDef } = {
	corral_2 = { id = "corral_2", displayName = "Second Corral", category = "Ranch", cost = 300, perCorral = false },
	corral_3 = { id = "corral_3", displayName = "Third Corral", category = "Ranch", cost = 900, perCorral = false, requires = { upgrades = { "corral_2" } } },
	corral_level_2 = { id = "corral_level_2", displayName = "Bigger Corral", category = "Ranch", cost = 400, perCorral = true },
	auto_feeder = { id = "auto_feeder", displayName = "Auto-Feeder", category = "Ranch", cost = 250, perCorral = true },
	high_walls = { id = "high_walls", displayName = "High Walls", category = "Ranch", cost = 350, perCorral = true },

	wand_capacity_6 = { id = "wand_capacity_6", displayName = "Wand: 6 Bubbles", category = "Wand", cost = 500, perCorral = false },
	wand_capacity_8 = { id = "wand_capacity_8", displayName = "Wand: 8 Bubbles", category = "Wand", cost = 1500, perCorral = false, requires = { upgrades = { "wand_capacity_6" } } },
	wand_range = { id = "wand_range", displayName = "Wand: Long Reach", category = "Wand", cost = 400, perCorral = false },

	stamina_plus = { id = "stamina_plus", displayName = "Stamina+", category = "Gear", cost = 300, perCorral = false },
	puffer_pack = { id = "puffer_pack", displayName = "Puffer Pack", category = "Gear", cost = 800, perCorral = false },

	gate_gloomwood = { id = "gate_gloomwood", displayName = "Gloomwood Gate", category = "Zone", cost = 1500, perCorral = false, requires = { caughtSpecies = 3 } },
}

return table.freeze(Upgrades)
