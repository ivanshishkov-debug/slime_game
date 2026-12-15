--!strict
--[[
	Скины рюкзака для слаймов (BACKPACK_SKINS.md). Только внешний вид: вместимость сумки задаёт Logic/Capacity.
	Каждый рюкзак — своя форма и своя «жизнь» слаймов внутри (shared/Visual/BackpackModels, client BackpackController).

	Откуда берётся:
	  cost     — покупка за Sparks (окно Collection, вкладка Backpacks);
	  rebirths — сколько перерождений нужно для покупки;
	  source   — не продаётся: текст, где получить (награда босса).
	motion — как ведут себя слаймы: "sit" (сидят и дышат), "peek" (выглядывают), "float" (плавают),
	  "tube" (ездят вверх-вниз), "nap" (спят), "orbit" (летают по кругу).
]]

export type BackpackDef = {
	id: string,
	displayName: string,
	rarity: string,
	theme: string,
	motion: string,
	color: Color3, -- цвет карточки
	cost: number?,
	rebirths: number?,
	source: string?,
}

local list: { BackpackDef } = {
	{ id = "explorer", displayName = "Explorer Pack", rarity = "Common", motion = "sit", color = Color3.fromHex("C9A06A"), theme = "Waxed canvas, a bedroll and one big window, so your Mellows can see where you are going." },
	{ id = "picnic", displayName = "Picnic Basket", rarity = "Common", motion = "peek", color = Color3.fromHex("E8B86A"), cost = 600, theme = "Woven by hand. Everyone rides with their head out, like dogs in a car." },
	{ id = "fishbowl", displayName = "Wandering Fishbowl", rarity = "Uncommon", motion = "float", color = Color3.fromHex("6CC8F0"), cost = 1500, theme = "Round glass, real pebbles, a tiny castle. Mellows float, nobody asked why." },
	{ id = "toadstool", displayName = "Toadstool Cottage", rarity = "Uncommon", motion = "sit", color = Color3.fromHex("E8584A"), cost = 2500, theme = "A mushroom with a round window and a chimney. Somebody sits on the roof." },
	{ id = "snail", displayName = "Snail Caravan", rarity = "Rare", motion = "sit", color = Color3.fromHex("F0A6C0"), cost = 4000, theme = "A borrowed shell with three portholes. The snail wants it back some day." },
	{ id = "greenhouse", displayName = "Pocket Greenhouse", rarity = "Rare", motion = "sit", color = Color3.fromHex("7FCB7A"), cost = 4500, theme = "Copper and glass, curled ferns inside. Humid, warm, very popular." },
	{ id = "cloud_nest", displayName = "Cloud Nest", rarity = "Epic", motion = "nap", color = Color3.fromHex("D9E8FF"), cost = 7500, theme = "A small cloud on straps. Anyone who gets in falls asleep at once." },
	{ id = "geode", displayName = "Amethyst Heart", rarity = "Epic", motion = "float", color = Color3.fromHex("A57BFF"), cost = 9000, theme = "Plain rock from the front. Turn around and it is a cave full of light." },
	{ id = "neon_tubes", displayName = "Neon Lift", rarity = "Epic", motion = "tube", color = Color3.fromHex("27F2FF"), cost = 10000, theme = "Three glass lifts with humming rings. The Mellows race each other." },
	{ id = "frost_lantern", displayName = "Winter Lantern", rarity = "Legendary", motion = "float", color = Color3.fromHex("A8F4FF"), source = "Defeat Hoarhorn in Everwinter", theme = "A lantern of old ice. It keeps the night out and the Mellows warm." },
	{ id = "orrery", displayName = "Little Orrery", rarity = "Legendary", motion = "orbit", color = Color3.fromHex("FFD36B"), cost = 20000, rebirths = 1, theme = "Brass rings around a small sun. Your Mellows are the planets now." },
}

local byId: { [string]: BackpackDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

local DEFAULT = "explorer"

return table.freeze({
	DEFAULT = DEFAULT,
	list = table.freeze(list),
	byId = table.freeze(byId),
	get = function(id: string?): BackpackDef
		return byId[id or DEFAULT] or byId[DEFAULT]
	end,
	-- Можно ли купить (сервер и окно коллекции).
	check = function(data: any, id: string): (boolean, string?)
		local def = byId[id]
		if def == nil then
			return false, "Unknown backpack"
		elseif data.backpacks.owned[id] then
			return false, "Owned"
		elseif def.cost == nil then
			return false, def.source or "Not for sale"
		elseif (data.rebirths or 0) < (def.rebirths or 0) then
			return false, "Rebirth once to buy it"
		elseif data.sparks < (def.cost :: number) then
			return false, "Not enough Sparks"
		end
		return true, nil
	end,
})
