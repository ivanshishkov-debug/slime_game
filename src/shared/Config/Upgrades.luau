--!strict
-- Покупки магазина. Цены: SlimeWorld/02_GAMEPLAY/ECONOMY.md.

local Types = require(script.Parent.Parent.Types)

local Upgrades: { [string]: Types.UpgradeDef } = {
	corral_2 = { id = "corral_2", displayName = "Second Corral", category = "Ranch", cost = 300, perCorral = false, description = "Build a second corral on your ranch" },
	corral_3 = { id = "corral_3", displayName = "Third Corral", category = "Ranch", cost = 900, perCorral = false, description = "Build a third corral", requires = { upgrades = { "corral_2" } } },
	corral_level_2 = { id = "corral_level_2", displayName = "Bigger Corral", category = "Ranch", cost = 400, perCorral = true, description = "Comfort capacity 6 → 10 Mellows" },
	auto_feeder = { id = "auto_feeder", displayName = "Auto-Feeder", category = "Ranch", cost = 250, perCorral = true, description = "Holds 30 food and feeds hungry Mellows" },
	auto_collector = { id = "auto_collector", displayName = "Auto-Collector", category = "Ranch", cost = 600, perCorral = true, description = "Gathers drops (up to 50). With a stocked feeder it works while you are away" },
	high_walls = { id = "high_walls", displayName = "High Walls", category = "Ranch", cost = 350, perCorral = true, description = "Grumpy Mellows can no longer escape" },

	stamina_plus = { id = "stamina_plus", displayName = "Stamina+", category = "Gear", cost = 300, perCorral = false, description = "Sprint 50% longer" },
	puffer_pack = { id = "puffer_pack", displayName = "Puffer Pack", category = "Gear", cost = 800, perCorral = false, description = "Press jump again in the air and hold it to glide" },
	-- Сумка для слаймов за Sparks (PROMPT 06): бесплатный путь 24 → 32 места. Gamepasses дают сверху (Config/Store).
	bag_stitch_1 = { id = "bag_stitch_1", displayName = "Bag Stitching", category = "Bag", cost = 2000, perCorral = false, bagSlots = 4, description = "Slime bag +4 slots (24 → 28)" },
	bag_stitch_2 = { id = "bag_stitch_2", displayName = "Bag Stitching II", category = "Bag", cost = 6000, perCorral = false, bagSlots = 4, description = "Slime bag +4 more slots (28 → 32)", requires = { upgrades = { "bag_stitch_1" } } },
	-- Снаряжение за материалы исследования (PROMPT 03, Config/Materials).
	seeker_lens = { id = "seeker_lens", displayName = "Seeker Lens", category = "Gear", cost = 600, materials = { glimmer_ore = 4 }, perCorral = false, description = "Reveals veiled chests and pings unopened chests nearby" },
	thistle_guard = { id = "thistle_guard", displayName = "Thistle Guard", category = "Gear", cost = 900, materials = { thistle_heart = 1, glimmer_ore = 3 }, perCorral = false, description = "Bark padding: take 35% less damage and half the knockback" },
	kiln_nozzle = { id = "kiln_nozzle", displayName = "Kiln Nozzle", category = "Gear", cost = 3000, materials = { slag_core = 1, ancient_gear = 2 }, perCorral = false, description = "Fired-clay nozzle: drain foes and bosses 40% faster" },

	gate_gloomwood = { id = "gate_gloomwood", displayName = "Gloomwood Gate", category = "Zone", cost = 1500, perCorral = false, description = "Open the gate to the purple Gloomwood valley", requires = { caughtSpecies = 3, vacuum = "aether" }, unlocksZone = "gloomwood" },
	gate_frostveil = { id = "gate_frostveil", displayName = "Frostveil Pass", category = "Zone", cost = 2500, perCorral = false, description = "Open the western pass to the snowy Frostveil valley", requires = { caughtSpecies = 4, upgrades = { "gate_gloomwood" }, vacuum = "aether" }, unlocksZone = "frostveil" },
	gate_ember = { id = "gate_ember", displayName = "Ember Reach Gate", category = "Zone", cost = 4000, perCorral = false, description = "Open the eastern pass to the volcanic Ember Reach", requires = { caughtSpecies = 4, upgrades = { "gate_gloomwood" }, vacuum = "nova" }, unlocksZone = "ember" },
}

return table.freeze(Upgrades)
