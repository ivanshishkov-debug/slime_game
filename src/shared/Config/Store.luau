--!strict
--[[
	Store — единый каталог магазина (SlimeWorld/02_GAMEPLAY/SHOP_SYSTEM.md). Цены и состав меняются ТОЛЬКО здесь.

	Категории (CATEGORIES): gamepasses, products, vacuums, skins, inventory, offers, donation.
	Товары за Robux описаны ниже (ITEMS). Товары за Sparks не дублируются: каталог строит их ссылки
	из Config/Vacuums (vacuums), Config/VacuumSkins (skins) и Config/Upgrades (inventory, category = "Bag").

	Поля товара за Robux:
	  id          — уникальный ключ (по нему клиент просит покупку, сервер хранит владение);
	  category    — ключ из CATEGORIES (товар может показываться и в доп. категории: alsoIn);
	  kind        — "gamepass" (постоянная, MarketplaceService.UserOwnsGamePassAsync)
	                | "product" (повторная, ProcessReceipt) | "donation" (product без игровой награды);
	  robloxId    — Gamepass ID / Developer Product ID из Creator Dashboard. 0 = ещё не создан
	                (в опубликованной игре кнопка покажет «Coming soon»; в Studio работает песочница);
	  price       — цена в Robux для показа (реальную цену списывает Roblox по robloxId — держите их равными);
	  reward      — что выдаёт сервер (см. Logic/StoreRules.rewardUpdates);
	  limit       — максимум покупок product на аккаунт (nil = без лимита);
	  requires    — условия (например, { pass = "big_bag" } — не продавать без Big Bag);
	  enabled     — false = скрыт и не продаётся;
	  art         — имя иконки в атласе UI/ImageAtlas (лист art/store/store_sheet.png);
	  icon        — rbxassetid отдельной картинки (пока ""), glyph/accent — запасная иконка, если картинки нет.
]]

export type Reward = {
	sparks: number?,
	bagSlots: number?, -- постоянная прибавка к сумке (gamepass)
	stackBonus: number?, -- прибавка к стопке в пузыре (gamepass Extra Storage)
	loadoutSlots: number?, -- прибавка к наборам пылесоса (gamepass)
	vip: boolean?,
	collector: boolean?,
	skin: string?, -- выдать скин (Config/VacuumSkins)
	tempBag: { slots: number, minutes: number }?, -- временная сумка (product)
	thanks: boolean?, -- донат: только благодарность
}

export type StoreItem = {
	id: string,
	category: string,
	alsoIn: { string }?,
	kind: "gamepass" | "product" | "donation",
	displayName: string,
	description: string,
	price: number,
	robloxId: number,
	reward: Reward,
	limit: number?,
	requires: { pass: string? }?,
	enabled: boolean,
	order: number,
	icon: string,
	art: string?, -- ячейка атласа UI/ImageAtlas (нарисованная иконка); icon — отдельная картинка, если есть
	glyph: string,
	accent: string,
	badge: string?, -- «BEST VALUE», «ONE TIME» и т.п.
}

local CATEGORIES = {
	{ id = "gamepasses", displayName = "Gamepasses", description = "Permanent perks, bought once." },
	{ id = "products", displayName = "Sparks Packs", description = "Repeatable Robux purchases." },
	{ id = "vacuums", displayName = "Vacuum Upgrades", description = "Stronger vacuums for Sparks." },
	{ id = "skins", displayName = "Vacuum Skins", description = "Looks only — no stat changes." },
	{ id = "inventory", displayName = "Inventory Upgrades", description = "More room for Mellows and resources." },
	{ id = "offers", displayName = "Special Offers", description = "Limited bundles." },
	{ id = "donation", displayName = "Support", description = "Support the developers. No in-game rewards." },
}

local ITEMS: { StoreItem } = {
	-- ===== Gamepasses (постоянные) =====
	{
		id = "expanded_bag", category = "gamepasses", alsoIn = { "inventory" }, kind = "gamepass",
		displayName = "Expanded Bag", description = "+8 slots in your slime bag, forever.",
		price = 99, robloxId = 2118037331, reward = { bagSlots = 8 }, enabled = true, order = 1,
		art = "st_expanded_bag", icon = "", glyph = "+8", accent = "8E5CFF",
	},
	{
		id = "big_bag", category = "gamepasses", alsoIn = { "inventory" }, kind = "gamepass",
		displayName = "Big Bag", description = "+16 slots in your slime bag, forever. Stacks with Expanded Bag.",
		price = 199, robloxId = 2116969458, reward = { bagSlots = 16 }, enabled = true, order = 2,
		art = "st_big_bag", icon = "", glyph = "+16", accent = "6B3FE0", badge = "BEST VALUE",
	},
	{
		id = "vip", category = "gamepasses", kind = "gamepass",
		displayName = "VIP", description = "Gold VIP title and chat tag, sparkle aura, gold HUD trim and the Royal Gilt vacuum skin. Cosmetic only.",
		price = 249, robloxId = 2117209468, reward = { vip = true, skin = "royal_gilt" }, enabled = true, order = 3,
		art = "st_vip", icon = "", glyph = "VIP", accent = "FFC83D",
	},
	{
		id = "extra_storage", category = "gamepasses", alsoIn = { "inventory" }, kind = "gamepass",
		displayName = "Extra Storage", description = "Each bubble holds 40 food or resources instead of 20.",
		price = 149, robloxId = 2117605530, reward = { stackBonus = 20 }, enabled = true, order = 4,
		art = "st_extra_storage", icon = "", glyph = "x2", accent = "3DB8FF",
	},
	{
		id = "extra_loadout", category = "gamepasses", alsoIn = { "inventory" }, kind = "gamepass",
		displayName = "Extra Vacuum Loadout", description = "+2 saved vacuum loadouts (vacuum + skin) to swap in one tap.",
		price = 99, robloxId = 2117281471, reward = { loadoutSlots = 2 }, enabled = true, order = 5,
		art = "st_extra_loadout", icon = "", glyph = "+2", accent = "4DD68C",
	},
	{
		id = "collector_pack", category = "gamepasses", kind = "gamepass",
		displayName = "Collector Pack", description = "Gold Mellowdex frames, a Collector title and the Prism Archive vacuum skin. Cosmetic only.",
		price = 149, robloxId = 2116855522, reward = { collector = true, skin = "prism_archive" }, enabled = true, order = 6,
		art = "st_collector_pack", icon = "", glyph = "DEX", accent = "FF7AC8",
	},

	-- ===== Developer Products (повторные) =====
	{
		id = "sparks_small", category = "products", kind = "product",
		displayName = "Pouch of Sparks", description = "+1,500 Sparks.",
		price = 49, robloxId = 3743205651, reward = { sparks = 1500 }, enabled = true, order = 1,
		art = "st_sparks_small", icon = "", glyph = "1.5K", accent = "FFC83D",
	},
	{
		id = "sparks_medium", category = "products", kind = "product",
		displayName = "Crate of Sparks", description = "+3,500 Sparks.",
		price = 99, robloxId = 3743205909, reward = { sparks = 3500 }, enabled = true, order = 2,
		art = "st_sparks_medium", icon = "", glyph = "3.5K", accent = "FFA62B",
	},
	{
		id = "sparks_large", category = "products", kind = "product",
		displayName = "Vault of Sparks", description = "+10,000 Sparks.",
		price = 249, robloxId = 3743206168, reward = { sparks = 10000 }, enabled = true, order = 3,
		art = "st_sparks_large", icon = "", glyph = "10K", accent = "FF7A1A", badge = "BEST VALUE",
	},
	{
		id = "temp_bag", category = "products", alsoIn = { "inventory" }, kind = "product",
		displayName = "Bag Booster (1 h)", description = "+12 slime bag slots for 60 minutes. Buying again adds time (up to 4 h). Slimes are never lost when it ends.",
		price = 10, robloxId = 3743206675, reward = { tempBag = { slots = 12, minutes = 60 } }, enabled = true, order = 4,
		art = "st_temp_bag", icon = "", glyph = "1h", accent = "B38CFF",
	},

	-- ===== Special Offers =====
	{
		id = "starter_bundle", category = "offers", kind = "product",
		displayName = "Starter Bundle", description = "2,500 Sparks + the Meadow Bloom vacuum skin. One per account.",
		price = 79, robloxId = 3743207071, reward = { sparks = 2500, skin = "meadow_bloom" }, limit = 1, enabled = true, order = 1,
		art = "st_starter_bundle", icon = "", glyph = "PACK", accent = "4DD68C", badge = "ONE TIME",
	},

	-- ===== Donation (без игровых наград) =====
	{ id = "donate_10", category = "donation", kind = "donation", displayName = "Thank you!", description = "Support SlimeWorld with 10 Robux.", price = 10, robloxId = 3743208065, reward = { thanks = true }, enabled = true, order = 1, art = "st_donate_small", icon = "", glyph = "10", accent = "FF7AC8" },
	{ id = "donate_25", category = "donation", kind = "donation", displayName = "Big thanks!", description = "Support SlimeWorld with 25 Robux.", price = 25, robloxId = 3743208278, reward = { thanks = true }, enabled = true, order = 2, art = "st_donate_small", icon = "", glyph = "25", accent = "FF7AC8" },
	{ id = "donate_50", category = "donation", kind = "donation", displayName = "Huge thanks!", description = "Support SlimeWorld with 50 Robux.", price = 50, robloxId = 3743208749, reward = { thanks = true }, enabled = true, order = 3, art = "st_donate_big", icon = "", glyph = "50", accent = "FF5CA8" },
	{ id = "donate_100", category = "donation", kind = "donation", displayName = "You're a legend!", description = "Support SlimeWorld with 100 Robux.", price = 100, robloxId = 3743208997, reward = { thanks = true }, enabled = true, order = 4, art = "st_donate_big", icon = "", glyph = "100", accent = "FF3D8B" },
}

local byId: { [string]: StoreItem } = {}
local byPassId: { [number]: StoreItem } = {}
local byProductId: { [number]: StoreItem } = {}
for _, item in ITEMS do
	assert(byId[item.id] == nil, `Store: duplicate id {item.id}`)
	byId[item.id] = table.freeze(item)
	if item.robloxId > 0 then
		if item.kind == "gamepass" then
			byPassId[item.robloxId] = item
		else
			byProductId[item.robloxId] = item
		end
	end
end

return table.freeze({
	CATEGORIES = CATEGORIES,
	ITEMS = ITEMS,
	byId = byId,
	byPassId = byPassId,
	byProductId = byProductId,
	-- Studio: товары с robloxId = 3743208997 «покупаются» через песочницу (тот же путь выдачи и ProcessReceipt).
	-- В опубликованной игре (RunService:IsStudio() == false) песочница выключена всегда.
	STUDIO_SANDBOX = true,
	RECEIPT_HISTORY = 200, -- сколько последних PurchaseId помнить (защита от повторной выдачи)
	TEMP_BAG_MAX_MINUTES = 240,
	-- Вместимость (Logic/Capacity): база и бесплатные улучшения за Sparks живут в Gameplay и Upgrades.
	LOADOUT_BASE = 2,
})
