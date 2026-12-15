--!strict
-- Общие типы контента и данных игрока. Схема данных описана в SlimeWorld/01_ARCHITECTURE/DATABASE.md.

export type FoodCategory = "Veggie" | "Fruit" | "Critter"
export type Diet = FoodCategory | "Omnivore"
export type Temperament = "Calm" | "Energetic" | "Shy" | "Grumpy"
export type ItemKind = "Food" | "Resource" | "ChordGem"
export type UpgradeCategory = "Wand" | "Ranch" | "Gear" | "Zone" | "Bag"

export type SpeciesDef = {
	id: string,
	displayName: string,
	zoneId: string,
	diet: Diet,
	favoriteFood: string,
	resourceId: string,
	temperament: Temperament,
	likes: { string }, -- id видов; свой id = «социальный» вид
	dislikes: { string },
	loner: boolean, -- бонус, если в загоне только этот вид (≤ лимита)
	jumpsWallsWhenGrumpy: boolean,
	hungerPerSecond: number,
	hop: { height: number, interval: number, speed: number },
	wild: { flee: number?, fleeSpeed: number?, curious: number? }?, -- поведение в дикой природе (Logic/Behavior)
	nightOnly: boolean?, -- дикие появляются только ночью и тают на рассвете
	hostile: boolean?, -- агрессивный (Config/Hostiles): появляется через HostileService, а не обычным спавном
	resist: number, -- 1..7: нужная мощность пылесоса (Logic/Suction)
	rarity: string, -- Config/Rarity: частота появления и оформление
	description: string?, -- описание для Mellowdex
	habitat: string?, -- id места обитания в зоне (Zones.habitats); nil — вся зона
	color: Color3,
}

export type ItemDef = {
	id: string,
	displayName: string,
	kind: ItemKind,
	foodCategory: FoodCategory?, -- только для Food
	basePrice: number?, -- только для Resource/ChordGem
	color: Color3,
}

export type UpgradeRequirement = {
	upgrades: { string }?, -- нужны купленные улучшения
	caughtSpecies: number?, -- минимум пойманных видов в Mellowdex
	vacuum: string?, -- нужна модель пылесоса (Config/Vacuums), чтобы ловить существ новой зоны
}

export type UpgradeDef = {
	id: string,
	displayName: string,
	category: UpgradeCategory,
	cost: number,
	perCorral: boolean, -- покупается отдельно для каждого загона
	description: string?, -- одна строка для карточки магазина
	unlocksZone: string?, -- покупка открывает зону (data.unlockedZones[zone] = true)
	materials: { [string]: number }?, -- кроме Sparks нужны материалы (Config/Materials)
	requires: UpgradeRequirement?,
	bagSlots: number?, -- категория Bag: + места в сумке для слаймов (Logic/Capacity)
}

export type HabitatDef = {
	displayName: string,
	center: Vector3, -- XZ на карте (Y не важен)
	radius: number,
	minRadius: number?, -- кольцо (склоны вулкана)
}

export type ZoneDef = {
	id: string,
	displayName: string,
	gateUpgrade: string?, -- id улучшения, открывающего зону
	rebirths: number?, -- зона открыта тем, кто переродился столько раз (Everwinter)
	creatureBudget: number,
	foods: { string }, -- id еды, которая появляется в зоне
	foodBudget: number,
	resistCap: number?, -- потолок resist в зоне (редкие варианты не требуют пылесос сильнее)
	habitats: { [string]: HabitatDef }?, -- места обитания видов (Species.habitat): точка и радиус на карте
}

export type ChordDef = {
	speciesA: string,
	speciesB: string,
	resourceId: string,
}

-- ===== Данные игрока (схема v1) =====

export type BubbleSlot = { kind: "empty" } | { kind: "creature", speciesId: string, hunger: number, variant: string? } | {
	kind: "item",
	itemId: string,
	count: number,
}

export type PennedCreature = { speciesId: string, hunger: number }

export type CorralData = {
	level: number,
	feeder: boolean,
	highWalls: boolean,
	feederStock: { itemId: string?, count: number },
	creatures: { PennedCreature },
	collector: boolean?, -- Auto-Collector: ресурсы загона сами складываются в drops
	drops: { [string]: number }, -- содержимое Auto-Collector: itemId → штук
}

-- Покупки за Robux (Config/Store, Logic/StoreRules). passes — кэш владения, источник правды — MarketplaceService.
export type StoreData = {
	passes: { [string]: boolean },
	receipts: { [string]: boolean },
	receiptOrder: { string },
	bought: { [string]: number },
	tempBagUntil: number,
	donated: number,
}

export type PlayerData = {
	schemaVersion: number,
	sparks: number,
	bubbles: { BubbleSlot },
	slimeBag: { BubbleSlot }, -- сумка для слаймов: только { kind = "creature" }, без пустых
	wandCapacity: number,
	vacuums: { owned: { [string]: boolean }, equipped: string }, -- модели пылесосов (Config/Vacuums)
	skins: { owned: { [string]: boolean }, equipped: string, opened: number }, -- косметика (Config/VacuumSkins), сохраняется при перерождении
	backpacks: { owned: { [string]: boolean }, equipped: string }, -- скины рюкзака (Config/BackpackSkins), косметика
	tutorial: { step: number, done: boolean, rewarded: boolean }, -- обучение с гидом (Config/Tutorial, TutorialService)
	upgrades: { [string]: number },
	unlockedZones: { [string]: boolean },
	ranch: { corrals: { CorralData } },
	mellowdex: { [string]: { seen: boolean, caught: boolean, shimmer: boolean?, count: number?, variants: { [string]: boolean }? } },
	requests: { { itemId: string, count: number, reward: number } },
	lanterns: { [string]: boolean },
	guideStep: number,
	rebirths: number,
	stats: { caught: number, sold: number, earned: number, requests: number, defeated: number, chests: number, bosses: number },
	settings: { [string]: any }, -- Config/Settings
	redeemedCodes: { [string]: boolean },
	newsSeen: number,
	daily: { lastClaimDay: number, streak: number, questDay: number, quests: { { id: string, base: number, claimed: boolean } } },
	-- Исследование (v4, PROMPT 03): Config/Exploration, Logic/Loot.PlayerExploration
	exploration: {
		chests: { [string]: number },
		secrets: { [string]: boolean },
		relics: { [string]: boolean },
		rites: { [string]: { [string]: boolean } },
		ritesDone: { [string]: boolean },
		bosses: { [string]: { wins: number, last: number } },
		zoneBonus: { [string]: boolean },
	},
	materials: { [string]: number }, -- Config/Materials (не в баке)
	achievements: { [string]: number }, -- Config/Goals: id → сколько ступеней уже забрано
	lastSeen: number, -- os.time() последней минуты в игре (доход загонов за время отсутствия)
	store: StoreData,
	loadouts: { { vacuum: string?, skin: string? } },
}

return {}
