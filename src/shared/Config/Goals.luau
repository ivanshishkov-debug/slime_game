--!strict
--[[
	Цели игрока (PROMPT 08):
	  JOURNEY — «путь»: шаги по порядку, от первой ловли до последнего босса. Один активный шаг виден в HUD,
	    к нему ведёт метка в мире (GuideController), награда выдаётся сама. Номер шага — data.guideStep.
	    Перерождение путь не сбрасывает.
	  ACHIEVEMENTS — достижения со ступенями: копятся всё время, награду забирают в окне Goals.
	    Забранные ступени — data.achievements[id].
	metric — имя счётчика из Logic/Goals.METRICS; goal — сколько нужно.
	guide — куда ведёт метка: "wild" | "newkind" | "corral" | "sell" | "market" | "chest" | "hostile" |
	  "area:<id>" (Config/WorldAreas) | "gate:<имя врат>" | nil (без метки).
	need — улучшение или пылесос, ради которого копят: HUD покажет, сколько ещё нужно Sparks.
]]

export type Step = {
	id: string,
	text: string,
	metric: string,
	goal: number,
	reward: number, -- Sparks
	guide: string?,
	need: { kind: string, id: string }?, -- kind: "upgrade" | "vacuum"
}

export type Tier = { goal: number, sparks: number, capsule: number? }
export type Achievement = { id: string, title: string, text: string, metric: string, art: string, tiers: { Tier } }

local JOURNEY: { Step } = {
	{ id = "first_catch", text = "Aim at a Mellow and hold to catch it", metric = "caught", goal = 1, reward = 25, guide = "wild" },
	{ id = "first_pen", text = "Release it into your corral", metric = "penned", goal = 1, reward = 40, guide = "corral" },
	{ id = "first_sale", text = "Feed it, vacuum the drop, sell it at the market", metric = "sold", goal = 1, reward = 50, guide = "sell" },
	{ id = "kinds_3", text = "Catch 3 kinds of Mellows", metric = "kinds", goal = 3, reward = 80, guide = "newkind" },
	{ id = "sell_15", text = "Sell 15 drops", metric = "sold", goal = 15, reward = 100, guide = "sell" },
	{ id = "order", text = "Deliver a Market order", metric = "requests", goal = 1, reward = 120, guide = "market" },
	{ id = "gust", text = "Buy a stronger vacuum: Gust Hauler", metric = "vacuums", goal = 2, reward = 150, guide = "market", need = { kind = "vacuum", id = "gust" } },
	{ id = "feeder", text = "Get an Auto-Feeder for a corral", metric = "feeders", goal = 1, reward = 120, guide = "market", need = { kind = "upgrade", id = "auto_feeder" } },
	{ id = "chest", text = "Find a treasure chest (hints are in the Atlas)", metric = "chests", goal = 1, reward = 120, guide = "chest" },
	{ id = "corral_2", text = "Build a second corral", metric = "corrals", goal = 2, reward = 150, guide = "market", need = { kind = "upgrade", id = "corral_2" } },
	{ id = "defeat", text = "Drain an aggressive Mellow (hold attack)", metric = "defeated", goal = 1, reward = 150, guide = "hostile" },
	{ id = "collector", text = "Get an Auto-Collector: your ranch works while you are away", metric = "collectors", goal = 1, reward = 200, guide = "market", need = { kind = "upgrade", id = "auto_collector" } },
	{ id = "cyclone", text = "Upgrade to the Cyclone Pro", metric = "vacuums", goal = 3, reward = 300, guide = "market", need = { kind = "vacuum", id = "cyclone" } },
	{ id = "kinds_8", text = "Catch 8 kinds of Mellows", metric = "kinds", goal = 8, reward = 300, guide = "newkind" },
	{ id = "thistlehide", text = "Defeat Old Thistlehide in Bramble Hollow", metric = "boss_thistlehide", goal = 1, reward = 500, guide = "area:bramble_hollow" },
	{ id = "aether", text = "Earn the Aether Relic vacuum", metric = "vacuums", goal = 5, reward = 750, guide = "market", need = { kind = "vacuum", id = "aether" } },
	{ id = "gloomwood", text = "Open the Gloomwood Gate", metric = "zone_gloomwood", goal = 1, reward = 500, guide = "market", need = { kind = "upgrade", id = "gate_gloomwood" } },
	{ id = "mirebell", text = "Defeat Mirebell in Whisperbog", metric = "boss_mirebell", goal = 1, reward = 750, guide = "area:whisperbog" },
	{ id = "frostveil", text = "Open the Frostveil Pass", metric = "zone_frostveil", goal = 1, reward = 750, guide = "market", need = { kind = "upgrade", id = "gate_frostveil" } },
	{ id = "nova", text = "Forge the Nova Core vacuum", metric = "vacuums", goal = 6, reward = 1000, guide = "market", need = { kind = "vacuum", id = "nova" } },
	{ id = "matriarch", text = "Call the Lantern Matriarch at Lantern Hollow", metric = "boss_matriarch", goal = 1, reward = 1000, guide = "area:matriarch_hollow" },
	{ id = "ember", text = "Open the Ember Reach Gate", metric = "zone_ember", goal = 1, reward = 1000, guide = "market", need = { kind = "upgrade", id = "gate_ember" } },
	{ id = "kinds_20", text = "Catch 20 kinds of Mellows", metric = "kinds", goal = 20, reward = 1500, guide = "newkind" },
	{ id = "slagback", text = "Defeat Slagback on the Obsidian Shelf", metric = "boss_slagback", goal = 1, reward = 1250, guide = "area:obsidian_shelf" },
	{ id = "kilnmother", text = "Open the Kiln Seals and defeat Kilnmother", metric = "boss_kilnmother", goal = 1, reward = 2500, guide = "area:kiln_crown" },
	{ id = "rebirth", text = "Rebirth your ranch (Market, Special Items)", metric = "rebirths", goal = 1, reward = 1500, guide = "market" },
	{ id = "everwinter", text = "Find Everwinter: use the Waystone by the Market", metric = "everwinter_visits", goal = 1, reward = 1000, guide = "area:everwinter_vale" },
	{ id = "kinds_35", text = "Catch 35 kinds of Mellows", metric = "kinds", goal = 35, reward = 2500, guide = "newkind" },
	{ id = "hoarhorn", text = "Ring the ice and defeat Hoarhorn", metric = "boss_hoarhorn", goal = 1, reward = 4000, guide = "area:winter_throne" },
}

local ACHIEVEMENTS: { Achievement } = {
	{ id = "catcher", title = "Mellow Wrangler", text = "Catch Mellows", metric = "caught", art = "vacuum", tiers = { { goal = 10, sparks = 100 }, { goal = 50, sparks = 300 }, { goal = 200, sparks = 800 }, { goal = 1000, sparks = 2500, capsule = 1 } } },
	{ id = "collector", title = "Mellowdex Scholar", text = "Catch different kinds", metric = "kinds", art = "dex", tiers = { { goal = 5, sparks = 150 }, { goal = 12, sparks = 400 }, { goal = 24, sparks = 1000 }, { goal = 36, sparks = 3000, capsule = 2 } } },
	{ id = "rare", title = "Shimmer Seeker", text = "Catch rare variants of different kinds", metric = "variants", art = "gift", tiers = { { goal = 1, sparks = 250 }, { goal = 5, sparks = 800 }, { goal = 15, sparks = 2500, capsule = 1 } } },
	{ id = "seller", title = "Market Regular", text = "Sell drops", metric = "sold", art = "sell", tiers = { { goal = 50, sparks = 150 }, { goal = 300, sparks = 500 }, { goal = 1500, sparks = 1500 }, { goal = 5000, sparks = 4000, capsule = 1 } } },
	{ id = "orders", title = "Trusted Supplier", text = "Deliver Market orders", metric = "requests", art = "tab_orders", tiers = { { goal = 5, sparks = 200 }, { goal = 25, sparks = 700 }, { goal = 100, sparks = 2500, capsule = 1 } } },
	{ id = "fighter", title = "Pest Control", text = "Defeat aggressive Mellows", metric = "defeated", art = "gnash_fang", tiers = { { goal = 5, sparks = 200 }, { goal = 40, sparks = 800 }, { goal = 200, sparks = 2500, capsule = 1 } } },
	{ id = "bosses", title = "Giant Slayer", text = "Defeat bosses", metric = "bosses", art = "st_vip", tiers = { { goal = 1, sparks = 300 }, { goal = 5, sparks = 1000 }, { goal = 25, sparks = 4000, capsule = 2 } } },
	{ id = "treasure", title = "Treasure Hunter", text = "Open treasure chests", metric = "chests", art = "chest", tiers = { { goal = 3, sparks = 150 }, { goal = 15, sparks = 600 }, { goal = 50, sparks = 2000, capsule = 1 } } },
	{ id = "explorer", title = "Off the Map", text = "Discover secret places", metric = "secrets", art = "atlas", tiers = { { goal = 3, sparks = 200 }, { goal = 10, sparks = 800 }, { goal = 19, sparks = 2500, capsule = 1 } } },
	{ id = "relics", title = "Relic Keeper", text = "Recover ancient relics", metric = "relics", art = "relic", tiers = { { goal = 1, sparks = 200 }, { goal = 5, sparks = 1000 }, { goal = 10, sparks = 3000 } } },
	{ id = "style", title = "Show-Off", text = "Own vacuum skins", metric = "skins", art = "skins", tiers = { { goal = 4, sparks = 200 }, { goal = 10, sparks = 800 }, { goal = 20, sparks = 2500 } } },
	{ id = "rebirth", title = "Begin Again", text = "Rebirth your ranch", metric = "rebirths", art = "rebirth", tiers = { { goal = 1, sparks = 1000 }, { goal = 3, sparks = 3000, capsule = 1 }, { goal = 5, sparks = 6000, capsule = 2 } } },
}

local byId: { [string]: Achievement } = {}
for _, def in ACHIEVEMENTS do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	JOURNEY = table.freeze(JOURNEY),
	ACHIEVEMENTS = table.freeze(ACHIEVEMENTS),
	byId = table.freeze(byId),
})
