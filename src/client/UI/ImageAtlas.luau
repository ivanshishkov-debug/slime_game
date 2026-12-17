--!strict
--[[
	ImageAtlas — нарисованные иконки из двух загруженных картинок-атласов (PROMPT 04b).
	  MENU  — 4×4 по 256 px: иллюстрации кнопок меню (сгенерированы в Figma AI, фон убран, art/menu/).
	  ITEMS — 8×8 по 128 px: еда, ресурсы, Chord Gems, материалы, улучшения, валюта (art/icons/make_icons.py).
	Порядок ячеек ITEMS совпадает со списком ATLAS в make_icons.py — при добавлении иконки дописать в оба места.

	ImageAtlas.has(name) -> boolean
	ImageAtlas.apply(frame, name) -> ImageLabel?   — картинка на всю рамку (рамка остаётся прозрачной)
	ImageAtlas.itemName(itemId) / upgradeName(upgradeId) -> string?   — имя ячейки или nil
]]

local MENU_IMAGE = "rbxassetid://75526274142459"
local ITEMS_IMAGE = "rbxassetid://74182053027984"

type Cell = { image: string, x: number, y: number, size: number }

local ImageAtlas = {}

local cells: { [string]: Cell } = {}

local MENU_ORDER = {
	"market", "bag", "dex", "vacuum",
	"atlas", "daily", "settings", "home",
	"store", "sell", "news", "codes",
	"help", "gift", "skins", "slime",
}
for index, name in MENU_ORDER do
	local i = index - 1
	cells[name] = { image = MENU_IMAGE, x = (i % 4) * 256, y = (i // 4) * 256, size = 256 }
end

local ITEMS_ORDER = {
	"spark", "vigor", "chest", "capsule", "relic",
	"rootbulb", "crunchcap", "sunberry", "glowmite", "cinder_plum", "ashmoth",
	"moss_dew", "fizz_crystal", "tide_pearl", "thorn_shard", "lumen_drop", "dusk_pollen", "spore_glow", "ink_pearl",
	"moth_silk", "hollow_feather", "veil_essence", "star_geode", "cinder_flake", "ash_dust", "magma_drop", "scorch_plume",
	"pyre_core", "sun_shard", "ember_opal", "magma_pebble", "sprout_seed", "petal_dust", "river_stone", "spore_cap",
	"honey_drop", "buzz_nectar", "seed_fluff", "lily_gem", "gnash_fang",
	"sprout_spark_chord", "dewdrop_chord", "hearthstone_chord",
	"glimmer_ore", "ancient_gear", "thistle_heart", "mire_pearl", "slag_core", "matriarch_glass", "kiln_ember",
	"up_corral_2", "up_corral_3", "up_corral_level_2", "up_auto_feeder", "up_high_walls", "up_stamina_plus",
	"up_puffer_pack", "up_seeker_lens", "up_thistle_guard", "up_kiln_nozzle", "up_gate_gloomwood", "up_gate_ember",
}
for index, name in ITEMS_ORDER do
	local i = index - 1
	cells[name] = { image = ITEMS_IMAGE, x = (i % 8) * 128, y = (i // 8) * 128, size = 128 }
end

-- PROMPT 05: второй атлас 512x512 (4x4 по 128), art/icons/make_icons.py ATLAS2.
local ITEMS2_IMAGE = "rbxassetid://136930851206094"
local ITEMS2_ORDER = {
	"snowroot", "frostberry", "snow_puff", "pine_resin", "frost_shard", "spring_salt", "aurora_silk", "yeti_tuft",
	"polar_star", "clover_leaf", "wick_wax", "geyser_pearl", "up_gate_frostveil",
}
for index, name in ITEMS2_ORDER do
	local i = index - 1
	cells[name] = { image = ITEMS2_IMAGE, x = (i % 4) * 128, y = (i // 4) * 128, size = 128 }
end

-- PROMPT 09: третий атлас 512x512 (4x4 по 128), make_icons.py ATLAS3.
local ITEMS3_IMAGE = "rbxassetid://85958525866787"
local ITEMS3_ORDER = {
	"hush_flake", "warm_yarn", "globe_glass", "night_ribbon", "velvet_tine", "frozen_wish", "winter_chord", "winter_heart",
	"up_auto_collector", "tab_backpacks", "guide_button",
}
for index, name in ITEMS3_ORDER do
	local i = index - 1
	cells[name] = { image = ITEMS3_IMAGE, x = (i % 4) * 128, y = (i // 4) * 128, size = 128 }
end

-- PROMPT 10: иконки тач-кнопок, 1024x512 (4x2 по 256), make_icons.py ATLAS4.
local ACTIONS_IMAGE = "rbxassetid://72864889019768"
for index, name in { "act_catch", "act_release", "act_drain", "act_sprint", "act_dash", "act_throw" } do
	local i = index - 1
	cells[name] = { image = ACTIONS_IMAGE, x = (i % 4) * 256, y = (i // 4) * 256, size = 256 }
end

-- Старые имена UI/Icons (материалы и пр.) → ячейки атласа.
local ALIASES: { [string]: string } = {
	ore = "glimmer_ore",
	gear = "ancient_gear",
	thistle = "thistle_heart",
	pearl = "mire_pearl",
	core = "slag_core",
	lantern = "matriarch_glass",
	flame = "kiln_ember",
	fang = "gnash_fang",
	creatures = "slime",
	skin = "skins",
	menu = "slime", -- кнопка главного меню в доке
}

local function resolve(name: string): Cell?
	return cells[name] or cells[ALIASES[name] or ""]
end

function ImageAtlas.has(name: string): boolean
	return resolve(name) ~= nil
end

function ImageAtlas.apply(frame: GuiObject, name: string): ImageLabel?
	local cell = resolve(name)
	if cell == nil then
		return nil
	end
	local image = Instance.new("ImageLabel")
	image.Name = "Art"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = cell.image
	image.ImageRectOffset = Vector2.new(cell.x, cell.y)
	image.ImageRectSize = Vector2.new(cell.size, cell.size)
	image.ScaleType = Enum.ScaleType.Fit
	image.ZIndex = frame.ZIndex + 1
	image.Parent = frame
	return image
end

function ImageAtlas.itemName(itemId: string): string?
	return if cells[itemId] then itemId else nil
end

function ImageAtlas.upgradeName(upgradeId: string): string?
	local name = "up_" .. upgradeId
	return if cells[name] then name else nil
end

-- PROMPT 06b: магазин — лист 4x4 по 256 px (Figma AI, фон вырезан art/key_white.py), art/store/store_sheet.png.
local STORE_IMAGE = "rbxassetid://70950260537851"
local STORE_ORDER = {
	"st_expanded_bag", "st_big_bag", "st_vip", "st_extra_storage",
	"st_extra_loadout", "st_collector_pack", "st_sparks_small", "st_sparks_medium",
	"st_sparks_large", "st_temp_bag", "st_starter_bundle", "st_donate_small",
	"st_donate_big", "up_bag_stitch_1", "up_bag_stitch_2", "st_loadouts",
}
for index, name in STORE_ORDER do
	local i = index - 1
	cells[name] = { image = STORE_IMAGE, x = (i % 4) * 256, y = (i // 4) * 256, size = 256 }
end
-- Разделы магазина (PROMPT 06c): вкладки, капсула, перерождение, закрытый скин, загон, категории улучшений, буст.
-- Лист art/store/shop_sheet.png (Figma AI → key_white.py → repack_grid.py), 4×4 по 256.
local SHOP_IMAGE = "rbxassetid://130911836597064"
local SHOP_ORDER = {
	"tab_store", "tab_vacuums", "tab_skins", "tab_upgrades",
	"tab_special", "tab_orders", "tab_prices", "sec_passes",
	"sk_capsule", "rebirth", "skin_locked", "corral",
	"cat_ranch", "cat_gear", "cat_zone", "boost",
}
for index, name in SHOP_ORDER do
	local i = index - 1
	cells[name] = { image = SHOP_IMAGE, x = (i % 4) * 256, y = (i // 4) * 256, size = 256 }
end

ImageAtlas.NAMES = {}
for name in cells do
	table.insert(ImageAtlas.NAMES, name)
end
table.sort(ImageAtlas.NAMES)

return ImageAtlas
