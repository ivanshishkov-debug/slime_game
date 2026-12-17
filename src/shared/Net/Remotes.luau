--!strict
--[[
	Единый каталог Remotes. Добавлять Remote можно только здесь.
	kind: "Event" (RemoteEvent) | "Function" (RemoteFunction, только C→S) | "Unreliable" (UnreliableRemoteEvent)
	Описание аргументов и проверок — в SlimeWorld/01_ARCHITECTURE/NETWORK_ARCHITECTURE.md.
]]

export type RemoteKind = "Event" | "Function" | "Unreliable"

local Remotes: { [string]: RemoteKind } = table.freeze({
	-- C → S
	WandCapture = "Event",
	WandRelease = "Event",
	ShopPurchase = "Function",
	VacuumAction = "Function", -- (action: "buy"|"equip", vacuumId) -> { ok, reason? }
	SaveSettings = "Event", -- (changes: { [key]: value }) — Config/Settings, проверка на сервере
	RedeemCode = "Function", -- (code) -> { ok, reason?, rewards? }
	CommunityCheck = "Function", -- () -> { status: "member"|"guest"|"error"|"unset" } (CommunityService)
	NewsSeen = "Event", -- (newsId)
	SkinAction = "Function", -- (action: "equip"|"open", skinId?) -> { ok, reason?, skinId?, duplicate?, refund? }
	Travel = "Event", -- (dest: "shop"|"sell"|"home") быстрый телепорт из HUD, кулдаун 4 с
	RebirthRequest = "Function", -- () -> { ok, reason? }: перерождение ранчо (Logic/Rebirth)
	RequestDeliver = "Function", -- (index 1..3) -> { ok, reason? }: сдать заказ рынка
	DailyClaim = "Function", -- (index 0..3) -> { ok, reason?, reward? }: 0 — награда дня, 1..3 — задание (Logic/Daily)
	StoreAction = "Function", -- (action: "buy"|"refresh", itemId?) -> { ok, reason?, state? } — покупки за Robux (PurchaseService)
	LoadoutAction = "Function", -- (action: "save"|"apply"|"clear", index) -> { ok, reason? } — наборы пылесоса (VacuumService)
	CorralAction = "Function", -- (action: "take"|"collect"|"fill", corral, speciesId?, variant?) -> { ok, reason? } (RanchService)
	GoalClaim = "Function", -- (achievementId) -> { ok, reason?, rewards? } — забрать ступень достижения (GoalsService)
	BackpackAction = "Function", -- (action: "buy"|"equip", id) -> { ok, reason? } — скины рюкзака (BackpackService)
	TutorialAction = "Event", -- (action: "next"|"skip"|"restart", step) — обучение с гидом (TutorialService)
	DevCommand = "Event", -- только Studio: клиент шлёт dev-команду (сервер в опубликованной игре её игнорирует)
	-- S → C
	DataInit = "Event",
	DataDelta = "Event",
	MarketPrices = "Event",
	Notify = "Event",
	StoreEvent = "Event", -- (kind: "granted"|"cancelled"|"failed"|"revoked", itemId, lines?) — итог покупки за Robux
	GoalEvent = "Event", -- (kind: "step", title, reward) — пройден шаг пути (GoalsController)
	Caught = "Event", -- (speciesId, variant?, isNew, newRare, creatureId): окно поимки у поймавшего
	FxEvent = "Unreliable",
	-- Исследование и бои (PROMPT 03)
	ExploreEvent = "Event", -- (kind: "chest"|"secret"|"rite"|"denied", id, payload?) — награды и открытия
	CombatEvent = "Event", -- (kind: "hit"|"ko"|"boss"|"bossHp"|"bossEnd", ...) — удары по игроку, полоса здоровья босса
	CombatFx = "Unreliable", -- (kind: "telegraph"|"impact"|"windup"|"slam"|"spit"|"puddle"|"pop"|"drain", ...) — предупреждения атак и эффекты
	Drain = "Event", -- C→S (targetId?: string): зажал атаку — высасывать цель; nil — отпустил (CombatService)
	BossShoot = "Event", -- C→S (): бросить в босса подобранный снаряд (BossService, Bosses.AMMO)
	Dash = "Event", -- C→S (): рывок-уворот — неуязвимость на миг; удар в это окно = идеальный уворот (CombatService)
	DevBoss = "Event", -- C→S (action, bossId, arg?): Boss Lab — только Studio и разработчики (DevBossService)
})

return Remotes
