--!strict
-- Редкости — общие для существ и косметики (скинов пылесосов).
--   spawnWeight — относительный вес (PROMPT 05c: редкие чаще — Common 30, Rare 19, Epic 11, Legendary 5.5, Mythic 2.2) появления дикого вида этой редкости (SpawnService);
--   capsuleWeight — вес выпадения скина этой редкости из капсулы (Logic/Capsule);
--   color / glow — цвета обозначения в UI; showcase — показывать большое окно поимки.

export type RarityDef = {
	id: string,
	order: number,
	displayName: string,
	color: Color3,
	glow: Color3,
	spawnWeight: number,
	capsuleWeight: number,
	showcase: boolean,
}

local defs: { [string]: RarityDef } = {
	Common = { id = "Common", order = 1, displayName = "Common", color = Color3.fromHex("B8C2CC"), glow = Color3.fromHex("E9EEF2"), spawnWeight = 30, capsuleWeight = 46, showcase = false },
	Uncommon = { id = "Uncommon", order = 2, displayName = "Uncommon", color = Color3.fromHex("6CD46C"), glow = Color3.fromHex("B8F5B0"), spawnWeight = 24, capsuleWeight = 27, showcase = false },
	Rare = { id = "Rare", order = 3, displayName = "Rare", color = Color3.fromHex("4FA8FF"), glow = Color3.fromHex("A9D6FF"), spawnWeight = 19, capsuleWeight = 15, showcase = true },
	Epic = { id = "Epic", order = 4, displayName = "Epic", color = Color3.fromHex("B46BFF"), glow = Color3.fromHex("DDB8FF"), spawnWeight = 11, capsuleWeight = 8, showcase = true },
	Legendary = { id = "Legendary", order = 5, displayName = "Legendary", color = Color3.fromHex("FFB13D"), glow = Color3.fromHex("FFE0A1"), spawnWeight = 5.5, capsuleWeight = 3.2, showcase = true },
	Mythic = { id = "Mythic", order = 6, displayName = "Mythic", color = Color3.fromHex("FF4FA3"), glow = Color3.fromHex("FFC2E2"), spawnWeight = 2.2, capsuleWeight = 0.8, showcase = true },
}

local ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

return table.freeze({
	defs = table.freeze(defs),
	ORDER = table.freeze(ORDER),
	get = function(id: string?): RarityDef
		return defs[id or "Common"] or defs.Common
	end,
	-- Выбор из списка с весом spawnWeight редкости каждого элемента; r в [0, 1).
	-- boost(order) — необязательный множитель веса по порядку редкости (погода: Logic/Weather.rarityBoost).
	pick = function(ids: { string }, rarityOf: (string) -> string, r: number, boost: ((number) -> number)?): string?
		local function weight(id: string): number
			local def = defs[rarityOf(id)] or defs.Common
			return def.spawnWeight * (if boost then boost(def.order) else 1)
		end
		local total = 0
		for _, id in ids do
			total += weight(id)
		end
		local x = r * total
		for _, id in ids do
			x -= weight(id)
			if x < 0 then
				return id
			end
		end
		return ids[#ids]
	end,
})
