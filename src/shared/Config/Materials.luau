--!strict
--[[
	Материалы улучшений (PROMPT 03). Не физические предметы: лежат «в рюкзаке» data.materials, а не в баке.
	Источники — сундуки, секреты, боссы (Config/Exploration, Config/Bosses); траты — улучшения (Config/Upgrades.materials).
	На рынке не продаются: их ценность — в прогрессе.
]]

export type MaterialDef = { id: string, displayName: string, description: string, color: Color3, rarity: string, icon: string }

local list: { MaterialDef } = {
	{ id = "glimmer_ore", displayName = "Glimmer Ore", rarity = "Uncommon", icon = "ore", color = Color3.fromHex("8FD3FF"), description = "Glittering rock found in chests. Used for gear upgrades." },
	{ id = "ancient_gear", displayName = "Ancient Gear", rarity = "Rare", icon = "gear", color = Color3.fromHex("D9A35E"), description = "A brass cog from a forgotten machine. Rare chests and bosses." },
	{ id = "thistle_heart", displayName = "Thistle Heart", rarity = "Rare", icon = "thistle", color = Color3.fromHex("9CCB5A"), description = "Dropped by Old Thistlehide in Bramble Hollow." },
	{ id = "mire_pearl", displayName = "Mire Pearl", rarity = "Rare", icon = "pearl", color = Color3.fromHex("B48CFF"), description = "Dropped by Mirebell in Whisperbog." },
	{ id = "slag_core", displayName = "Slag Core", rarity = "Rare", icon = "core", color = Color3.fromHex("FF8A3D"), description = "Dropped by Slagback on the Obsidian Shelf." },
	{ id = "matriarch_glass", displayName = "Matriarch Glass", rarity = "Epic", icon = "lantern", color = Color3.fromHex("FFD58A"), description = "A shard of the Lantern Matriarch's crown." },
	{ id = "kiln_ember", displayName = "Kiln Ember", rarity = "Legendary", icon = "flame", color = Color3.fromHex("FF5A2A"), description = "A never-cooling ember from Kilnmother's heart." },
	{ id = "winter_heart", displayName = "Winter Heart", rarity = "Legendary", icon = "winter_heart", color = Color3.fromHex("8FE9FF"), description = "It beats once a minute. Shed by Hoarhorn in Everwinter." },
}

local byId: { [string]: MaterialDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
})
