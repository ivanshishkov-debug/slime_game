--!strict
-- Покупки магазина. Цены: SlimeWorld/02_GAMEPLAY/ECONOMY.md.

local Types = require(script.Parent.Parent.Types)

local Upgrades: { [string]: Types.UpgradeDef } = {
	corral_2 = { id = "corral_2", displayName = "Second Corral", category = "Ranch", cost = 300, perCorral = false, description = "Build a second corral on your ranch" },
	corral_3 = { id = "corral_3", displayName = "Third Corral", category = "Ranch", cost = 900, perCorral = false, description = "Build a third corral", requires = { upgrades = { "corral_2" } } },
	corral_level_2 = { id = "corral_level_2", displayName = "Bigger Corral", category = "Ranch", cost = 400, perCorral = true, description = "Comfort capacity 6 → 10 Mellows" },
	auto_feeder = { id = "auto_feeder", displayName = "Auto-Feeder", category = "Ranch", cost = 250, perCorral = true, description = "Holds 30 food and feeds hungry Mellows" },
	high_walls = { id = "high_walls", displayName = "High Walls", category = "Ranch", cost = 350, perCorral = true, description = "Grumpy Mellows can no longer escape" },

	stamina_plus = { id = "stamina_plus", displayName = "Stamina+", category = "Gear", cost = 300, perCorral = false, description = "Sprint 50% longer" },
	puffer_pack = { id = "puffer_pack", displayName = "Puffer Pack", category = "Gear", cost = 800, perCorral = false, description = "Hold jump in the air to glide" },

	gate_gloomwood = { id = "gate_gloomwood", displayName = "Gloomwood Gate", category = "Zone", cost = 1500, perCorral = false, description = "Open the gate to the purple Gloomwood valley", requires = { caughtSpecies = 3, vacuum = "aether" }, unlocksZone = "gloomwood" },
	gate_ember = { id = "gate_ember", displayName = "Ember Reach Gate", category = "Zone", cost = 4000, perCorral = false, description = "Open the eastern pass to the volcanic Ember Reach", requires = { caughtSpecies = 4, upgrades = { "gate_gloomwood" }, vacuum = "nova" }, unlocksZone = "ember" },
}

return table.freeze(Upgrades)
