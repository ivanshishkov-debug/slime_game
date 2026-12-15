--!strict
-- Шаблон данных нового игрока (схема v1). ProfileStore:Reconcile() дополняет старые профили недостающими полями.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local Gameplay = require(ReplicatedStorage.Shared.Config.Gameplay)
local Migrations = require(script.Parent.Migrations)
local Settings = require(ReplicatedStorage.Shared.Config.Settings)

local bubbles: { Types.BubbleSlot } = {}
for _ = 1, Gameplay.Wand.BASE_CAPACITY do
	table.insert(bubbles, { kind = "empty" })
end

local template: Types.PlayerData = {
	schemaVersion = Migrations.CURRENT_VERSION,
	sparks = Gameplay.Economy.STARTING_SPARKS,
	bubbles = bubbles,
	slimeBag = {},
	wandCapacity = Gameplay.Wand.BASE_CAPACITY,
	vacuums = { owned = { breeze = true }, equipped = "breeze" },
	skins = { owned = { graphite = true }, equipped = "graphite", opened = 0 },
	backpacks = { owned = { explorer = true }, equipped = "explorer" }, -- BackpackService
	tutorial = { step = 1, done = false, rewarded = false }, -- TutorialService
	upgrades = {},
	unlockedZones = { hub = true, plots = true, mossmeadow = true },
	ranch = {
		corrals = {
			{
				level = 1,
				feeder = false,
				highWalls = false,
				collector = false,
				feederStock = { count = 0 },
				creatures = {},
				drops = {},
			},
		},
	},
	mellowdex = {},
	requests = {}, -- заказы рынка (Logic/Requests), заполняет RequestService
	lanterns = {},
	guideStep = 1, -- шаг пути новичка (Config/Goals.JOURNEY), ведёт GoalsService
	rebirths = 0, -- перерождения (Logic/Rebirth): множитель Sparks
	stats = { caught = 0, sold = 0, earned = 0, requests = 0, defeated = 0, chests = 0, bosses = 0 },
	achievements = {}, -- достижения: id → забранные ступени (GoalsService, Config/Goals)
	lastSeen = 0, -- os.time() последней минуты в игре (DataService), для дохода загонов за время отсутствия
	settings = Settings.defaults(),
	redeemedCodes = {}, -- id использованных промокодов (CodeService)
	newsSeen = 0, -- id последней прочитанной новости (Config/News)
	daily = { lastClaimDay = 0, streak = 0, questDay = 0, quests = {} }, -- Logic/Daily, ведёт DailyService
	exploration = { chests = {}, secrets = {}, relics = {}, rites = {}, ritesDone = {}, bosses = {}, zoneBonus = {} }, -- ExplorationService, BossService
	materials = {}, -- Config/Materials
	-- Магазин за Robux (PROMPT 06, Logic/StoreRules): владение gamepasses (кэш, сверяется с Roblox при входе),
	-- обработанные PurchaseId (защита от повторной выдачи), счётчики покупок, временный буст сумки, сумма поддержки.
	store = { passes = {}, receipts = {}, receiptOrder = {}, bought = {}, tempBagUntil = 0, donated = 0 },
	loadouts = {}, -- сохранённые наборы пылесоса { vacuum, skin } (VacuumService, Logic/Capacity.loadouts)
}

return template
