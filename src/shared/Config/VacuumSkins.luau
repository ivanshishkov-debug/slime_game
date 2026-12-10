--!strict
--[[
	Скины пылесосов (VACUUM_SKINS.md). Скин — только внешний вид, на характеристики не влияет.
	Применяется к любой модели по ролям деталей (shared/Visual/VacuumModels):
	  body — корпус, trim — обвязка/кольца, accent — насадка и вставки, glow — светящиеся элементы,
	  tank — стекло контейнера, dark — рукоять/резина.
	effect — частицы ("sparkle"|"stars"|"embers"|"snow"|"bubbles"|"wisps"|"bolts"), anim — анимация на клиенте ("hue"|"pulse"|"flicker").
]]

export type Surface = { color: Color3, material: Enum.Material, reflectance: number? }
export type SkinDef = {
	id: string,
	displayName: string,
	rarity: string,
	theme: string,
	body: Surface,
	trim: Surface,
	accent: Surface,
	dark: Surface,
	glow: Color3,
	tank: Color3,
	effect: string?,
	effectColor: Color3?,
	anim: string?,
	exclusive: boolean?, -- не выпадает из капсул: только за боссов и исследование (Config/Exploration, Config/Bosses)
	store: string?, -- выдаётся покупкой из Config/Store (id товара); в магазине Sparks не продаётся
}

local M = Enum.Material
local function s(hex: string, material: Enum.Material, reflectance: number?): Surface
	return { color = Color3.fromHex(hex), material = material, reflectance = reflectance }
end

local list: { SkinDef } = {
	-- Common
	{ id = "graphite", displayName = "Graphite", rarity = "Common", theme = "Factory standard: graphite shell, steel trim.", body = s("3B3F45", M.SmoothPlastic, 0.05), trim = s("9AA3AD", M.Metal), accent = s("23262B", M.SmoothPlastic), dark = s("17191C", M.Rubber), glow = Color3.fromHex("7FD8FF"), tank = Color3.fromHex("BFE9FF") },
	{ id = "steel", displayName = "Brushed Steel", rarity = "Common", theme = "Plain brushed metal.", body = s("8D959E", M.DiamondPlate), trim = s("5C636B", M.Metal), accent = s("3E444B", M.Metal), dark = s("1E2125", M.Rubber), glow = Color3.fromHex("FFFFFF"), tank = Color3.fromHex("DDE6EE") },
	{ id = "mint", displayName = "Mint Fresh", rarity = "Common", theme = "Clean mint and white.", body = s("9FE6C8", M.SmoothPlastic, 0.05), trim = s("F4FBF8", M.SmoothPlastic), accent = s("54B892", M.SmoothPlastic), dark = s("2D4A40", M.Rubber), glow = Color3.fromHex("C8FFE9"), tank = Color3.fromHex("E2FFF4") },
	{ id = "coral", displayName = "Coral Pop", rarity = "Common", theme = "Warm coral with cream.", body = s("FF8A7A", M.SmoothPlastic, 0.05), trim = s("FFF1E0", M.SmoothPlastic), accent = s("E0604F", M.SmoothPlastic), dark = s("4A2A2A", M.Rubber), glow = Color3.fromHex("FFD3A8"), tank = Color3.fromHex("FFE8DC") },
	-- Uncommon
	{ id = "lemon", displayName = "Lemon Zest", rarity = "Uncommon", theme = "Glossy yellow, black stripes.", body = s("FFD93D", M.SmoothPlastic, 0.12), trim = s("2B2B2B", M.SmoothPlastic), accent = s("FFF4B0", M.SmoothPlastic), dark = s("1C1C1C", M.Rubber), glow = Color3.fromHex("FFF27A"), tank = Color3.fromHex("FFF7C2") },
	{ id = "ranger", displayName = "Forest Ranger", rarity = "Uncommon", theme = "Olive canvas, oak wood, brass.", body = s("6B7F3A", M.Fabric), trim = s("C9A04E", M.Metal), accent = s("8A5A33", M.Wood), dark = s("3A2A1C", M.Leather), glow = Color3.fromHex("D8FF8A"), tank = Color3.fromHex("E7F5C8") },
	{ id = "bubblegum", displayName = "Bubblegum", rarity = "Uncommon", theme = "Pink and sky-blue candy plastic.", body = s("FF9FD0", M.SmoothPlastic, 0.15), trim = s("8FD8FF", M.SmoothPlastic, 0.15), accent = s("FFFFFF", M.SmoothPlastic), dark = s("5A3A6B", M.Rubber), glow = Color3.fromHex("FFC2EC"), tank = Color3.fromHex("FFE0F3"), effect = "bubbles", effectColor = Color3.fromHex("FFD6F0") },
	-- Rare
	{ id = "neon_pulse", displayName = "Neon Pulse", rarity = "Rare", theme = "Matte black with pulsing cyan energy lines.", body = s("15181E", M.SmoothPlastic), trim = s("2A2F38", M.Metal), accent = s("0E1014", M.SmoothPlastic), dark = s("0A0A0C", M.Rubber), glow = Color3.fromHex("27F2FF"), tank = Color3.fromHex("6FF6FF"), anim = "pulse" },
	{ id = "deep_ocean", displayName = "Deep Ocean", rarity = "Rare", theme = "Navy hull, teal glass, rising bubbles.", body = s("123A5C", M.SmoothPlastic, 0.1), trim = s("2FC2B5", M.Metal), accent = s("0B2238", M.SmoothPlastic), dark = s("07131F", M.Rubber), glow = Color3.fromHex("4FFFE0"), tank = Color3.fromHex("5FE3D6"), effect = "bubbles", effectColor = Color3.fromHex("B5FFF6") },
	{ id = "frostbite", displayName = "Frostbite", rarity = "Rare", theme = "Ice-glass shell, white steel, drifting snow.", body = s("BFE8FF", M.Ice, 0.2), trim = s("F2FAFF", M.Metal), accent = s("8FC9EE", M.Glass), dark = s("3E5A70", M.Rubber), glow = Color3.fromHex("C9F3FF"), tank = Color3.fromHex("E8FAFF"), effect = "snow", effectColor = Color3.fromHex("FFFFFF") },
	-- Epic
	{ id = "crystal_prism", displayName = "Crystal Prism", rarity = "Epic", theme = "Faceted crystal body splitting light.", body = s("D9C9FF", M.Glass, 0.3), trim = s("FFFFFF", M.Glass, 0.4), accent = s("A98BFF", M.Glass, 0.3), dark = s("4A3A7A", M.SmoothPlastic), glow = Color3.fromHex("E3D6FF"), tank = Color3.fromHex("F1EBFF"), effect = "sparkle", effectColor = Color3.fromHex("E8DDFF"), anim = "hue" },
	{ id = "volcanic", displayName = "Volcanic Core", rarity = "Epic", theme = "Cooling basalt with glowing magma seams.", body = s("2B2321", M.Basalt), trim = s("4E3A33", M.Slate), accent = s("1A1412", M.Basalt), dark = s("120D0C", M.Rubber), glow = Color3.fromHex("FF6A1F"), tank = Color3.fromHex("FF9A4A"), effect = "embers", effectColor = Color3.fromHex("FF8A2A"), anim = "flicker" },
	{ id = "cybernetic", displayName = "Cybernetic", rarity = "Epic", theme = "White armor plates, red optics, carbon fibre.", body = s("EEF1F4", M.SmoothPlastic, 0.1), trim = s("2B2E33", M.Foil), accent = s("C9CED4", M.Metal), dark = s("141518", M.Foil), glow = Color3.fromHex("FF2E4D"), tank = Color3.fromHex("FF8A9A"), anim = "pulse" },
	-- Legendary
	{ id = "golden_relic", displayName = "Golden Relic", rarity = "Legendary", theme = "Polished gold and carved jade.", body = s("E8B53A", M.Metal, 0.25), trim = s("3FA77A", M.Marble), accent = s("B7861F", M.Metal, 0.2), dark = s("4A3212", M.Leather), glow = Color3.fromHex("7CFFC4"), tank = Color3.fromHex("C8FFE6"), effect = "sparkle", effectColor = Color3.fromHex("FFE08A") },
	{ id = "celestial", displayName = "Celestial Dawn", rarity = "Legendary", theme = "Pearl white, gold filigree, morning rays.", body = s("FBF6EE", M.SmoothPlastic, 0.3), trim = s("F2C96B", M.Metal, 0.3), accent = s("E7DCCB", M.Marble), dark = s("8A7558", M.Leather), glow = Color3.fromHex("FFE9A8"), tank = Color3.fromHex("FFF6D8"), effect = "stars", effectColor = Color3.fromHex("FFF1B8") },
	{ id = "plasma_storm", displayName = "Plasma Storm", rarity = "Legendary", theme = "Violet alloy crackling with plasma.", body = s("3A1F5C", M.Metal, 0.15), trim = s("8A5CFF", M.Metal, 0.2), accent = s("1F1033", M.SmoothPlastic), dark = s("120A1F", M.Rubber), glow = Color3.fromHex("C77DFF"), tank = Color3.fromHex("E0B8FF"), effect = "bolts", effectColor = Color3.fromHex("D9A8FF"), anim = "flicker" },
	-- Mythic
	{ id = "cosmic_void", displayName = "Cosmic Void", rarity = "Mythic", theme = "A slice of night sky: deep void, drifting stars.", body = s("0B0A1A", M.SmoothPlastic, 0.2), trim = s("3B2A7A", M.Metal, 0.3), accent = s("05040D", M.SmoothPlastic), dark = s("05040A", M.Rubber), glow = Color3.fromHex("8A7CFF"), tank = Color3.fromHex("B3A8FF"), effect = "stars", effectColor = Color3.fromHex("FFFFFF"), anim = "hue" },
	{ id = "aurora", displayName = "Aurora Veil", rarity = "Mythic", theme = "Northern lights flowing over frosted glass.", body = s("E9F7FF", M.Glass, 0.3), trim = s("BFFFE8", M.Glass, 0.3), accent = s("9FD8FF", M.Glass, 0.3), dark = s("2A3E57", M.SmoothPlastic), glow = Color3.fromHex("6BFFC4"), tank = Color3.fromHex("CFFFF0"), effect = "wisps", effectColor = Color3.fromHex("8AFFD8"), anim = "hue" },
	{ id = "ancient_spirit", displayName = "Ancient Spirit", rarity = "Mythic", theme = "Moss-grown stone awakened by green spirit fire.", body = s("6E6A60", M.Slate), trim = s("4E7A3A", M.Grass), accent = s("8C877A", M.Cobblestone), dark = s("2E2B26", M.Slate), glow = Color3.fromHex("5BFF7A"), tank = Color3.fromHex("A8FFB8"), effect = "wisps", effectColor = Color3.fromHex("7CFF94"), anim = "pulse" },
	-- Эксклюзивные (PROMPT 03): награды боссов и коллекции реликвий.
	{ id = "bramble_knight", displayName = "Bramble Knight", rarity = "Rare", exclusive = true, theme = "Bark plates and thistle quills from Old Thistlehide.", body = s("5E4A32", M.Wood), trim = s("9C7A4E", M.WoodPlanks), accent = s("6E8F3E", M.Grass), dark = s("2E2418", M.Leather), glow = Color3.fromHex("C7F07A"), tank = Color3.fromHex("E4F7C2") },
	{ id = "lanternlight", displayName = "Lanternlight", rarity = "Epic", exclusive = true, theme = "Moonlit glass and old bronze from the Lantern Matriarch.", body = s("2C2747", M.SmoothPlastic, 0.15), trim = s("B9925A", M.Metal, 0.2), accent = s("3E3566", M.Glass, 0.2), dark = s("16132A", M.Leather), glow = Color3.fromHex("FFD58A"), tank = Color3.fromHex("FFE7B8"), effect = "wisps", effectColor = Color3.fromHex("FFE3A3"), anim = "pulse" },
	{ id = "kilnforged", displayName = "Kilnforged", rarity = "Legendary", exclusive = true, theme = "Fired clay and molten glaze from Kilnmother.", body = s("8A4B2E", M.Slate), trim = s("D9A35E", M.Metal, 0.15), accent = s("4A2618", M.Basalt), dark = s("1F120C", M.Leather), glow = Color3.fromHex("FFB347"), tank = Color3.fromHex("FFD08A"), effect = "embers", effectColor = Color3.fromHex("FFAA4A"), anim = "flicker" },
	{ id = "cartographer", displayName = "Cartographer", rarity = "Legendary", exclusive = true, theme = "Brass compass rings and inked map canvas. For finding every relic.", body = s("E6D3A8", M.Fabric), trim = s("B8863B", M.Metal, 0.25), accent = s("6B4A2B", M.Wood), dark = s("3A2716", M.Leather), glow = Color3.fromHex("7FE0FF"), tank = Color3.fromHex("D2F3FF"), effect = "sparkle", effectColor = Color3.fromHex("FFE3A0") },
	-- Эксклюзивные за покупки магазина (Config/Store): только косметика, из капсул не выпадают.
	{ id = "royal_gilt", displayName = "Royal Gilt", rarity = "Legendary", exclusive = true, store = "vip", theme = "VIP: mirror gold, royal purple velvet, a crown of sparkles.", body = s("F2C14E", M.Metal, 0.35), trim = s("6B2FA8", M.Fabric), accent = s("FFE7A0", M.Metal, 0.3), dark = s("3A1A5C", M.Leather), glow = Color3.fromHex("FFE27A"), tank = Color3.fromHex("FFF3C4"), effect = "sparkle", effectColor = Color3.fromHex("FFE58A"), anim = "pulse" },
	{ id = "prism_archive", displayName = "Prism Archive", rarity = "Epic", exclusive = true, store = "collector_pack", theme = "Collector Pack: specimen glass and catalogue brass.", body = s("DDF3FF", M.Glass, 0.3), trim = s("C99A4A", M.Metal, 0.25), accent = s("FF9AD5", M.Glass, 0.3), dark = s("3B3550", M.Leather), glow = Color3.fromHex("FFB8E8"), tank = Color3.fromHex("FFE3F5"), effect = "sparkle", effectColor = Color3.fromHex("FFD1F0"), anim = "hue" },
	{ id = "meadow_bloom", displayName = "Meadow Bloom", rarity = "Rare", exclusive = true, store = "starter_bundle", theme = "Starter Bundle: clover green, daisy white, soft petals.", body = s("7ED37A", M.SmoothPlastic, 0.1), trim = s("FFFFFF", M.SmoothPlastic), accent = s("FFD84A", M.SmoothPlastic), dark = s("2F4A2A", M.Rubber), glow = Color3.fromHex("E9FF9A"), tank = Color3.fromHex("F2FFD8"), effect = "bubbles", effectColor = Color3.fromHex("FFF6B0") },
}

local byId: { [string]: SkinDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	DEFAULT = "graphite",
	list = table.freeze(list),
	byId = table.freeze(byId),
	get = function(id: string?): SkinDef
		return byId[id or "graphite"] or byId.graphite
	end,
})
