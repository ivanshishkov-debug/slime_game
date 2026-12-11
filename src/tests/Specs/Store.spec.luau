--!strict
-- Магазин за Robux, вместимость, чеки (PROMPT 06): Config/Store, Logic/Capacity, Logic/StoreRules, миграция v5 → v6.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Store = require(Shared.Config.Store)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local Gameplay = require(Shared.Config.Gameplay)
local Capacity = require(Shared.Logic.Capacity)
local StoreRules = require(Shared.Logic.StoreRules)
local Bubbles = require(Shared.Logic.Bubbles)
local Capsule = require(Shared.Logic.Capsule)
local Rebirth = require(Shared.Logic.Rebirth)
local Migrations = require(ServerScriptService.Server.Data.Migrations)
local Template = require(ServerScriptService.Server.Data.Template)

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for k, v in value do
		result[k] = deepCopy(v)
	end
	return result
end

local function fresh(): any
	return deepCopy(Template)
end

local function apply(data: any, updates: { any })
	for _, update in updates do
		local node = data
		for i = 1, #update.path - 1 do
			node = node[update.path[i]]
		end
		node[update.path[#update.path]] = update.value
	end
end

return function(t)
	-- ===== Конфиг =====
	local categories = {}
	for _, category in Store.CATEGORIES do
		categories[category.id] = true
	end
	local configOk, configWhy = true, ""
	for _, item in Store.ITEMS do
		local why = nil
		if not categories[item.category] then
			why = "unknown category"
		elseif item.price <= 0 or item.price ~= math.floor(item.price) then
			why = "bad price"
		elseif type(item.robloxId) ~= "number" or item.robloxId < 0 then
			why = "bad robloxId"
		elseif item.kind == "gamepass" and item.limit ~= nil then
			why = "gamepass with limit"
		elseif item.kind == "donation" and (item.reward.sparks or item.reward.skin or item.reward.bagSlots or item.reward.tempBag) then
			why = "donation gives gameplay rewards"
		elseif item.reward.skin and not (VacuumSkins.byId[item.reward.skin] and VacuumSkins.byId[item.reward.skin].exclusive) then
			why = "reward skin missing or not exclusive"
		end
		for _, extra in item.alsoIn or {} do
			if not categories[extra] then
				why = "unknown alsoIn"
			end
		end
		if why then
			configOk, configWhy = false, `{item.id}: {why}`
		end
	end
	t.check("store config valid", configOk, configWhy)
	t.check("all 7 categories present", #Store.CATEGORIES == 7)
	t.check("store skins never drop from capsules", (function()
		for i = 0, 40 do
			for k = 0, 10 do
				local skin = VacuumSkins.byId[Capsule.roll(i / 40.001, k / 10.001)]
				if skin.store then
					return false
				end
			end
		end
		return true
	end)())
	t.check("prompt prices kept (99/199/249/149/99/149)", Store.byId.expanded_bag.price == 99 and Store.byId.big_bag.price == 199 and Store.byId.vip.price == 249
		and Store.byId.extra_storage.price == 149 and Store.byId.extra_loadout.price == 99 and Store.byId.collector_pack.price == 149)

	-- ===== Вместимость =====
	local data = fresh()
	local now = 1_000_000
	t.check("bag base = Gameplay.Wand.BAG_CAPACITY", Capacity.bag(data, now) == Gameplay.Wand.BAG_CAPACITY)
	data.upgrades.bag_stitch_1 = 1
	data.upgrades.bag_stitch_2 = 1
	t.check("free Sparks path reaches 32", Capacity.bag(data, now) == 32, tostring(Capacity.bag(data, now)))
	data.store.passes.expanded_bag = true
	t.check("Expanded Bag +8", Capacity.bag(data, now) == 40)
	data.store.passes.big_bag = true
	t.check("Big Bag stacks +16 (no double count)", Capacity.bag(data, now) == 56)
	data.store.passes.big_bag = true -- повторная отметка не прибавляет
	t.check("re-flagging a pass changes nothing", Capacity.bag(data, now) == 56)
	data.store.tempBagUntil = now + 60
	t.check("booster adds slots while active", Capacity.bag(data, now) == 56 + Capacity.tempBagSlots())
	t.check("booster expires", Capacity.bag(data, now + 61) == 56)
	t.check("bag ceiling covers everything", Capacity.bagCeiling() >= 56 + Capacity.tempBagSlots())
	t.check("stack 20 → 40 with Extra Storage", Capacity.stackMax(fresh()) == 20 and Capacity.stackMax({ store = { passes = { extra_storage = true } } }) == 40)
	t.check("loadouts 2 → 4 with pass", Capacity.loadouts(fresh()) == 2 and Capacity.loadouts({ store = { passes = { extra_loadout = true } } }) == 4)
	t.check("unknown pass flag ignored", Capacity.bag({ store = { passes = { not_a_pass = true } }, upgrades = {} }, now) == Gameplay.Wand.BAG_CAPACITY)

	-- Переполнение: ничего не удаляется, новые не влезают.
	local bag = {}
	for i = 1, 30 do
		bag[i] = { kind = "creature", speciesId = "mossbun", hunger = 0 }
	end
	t.check("over-full bag keeps slimes, refuses new", Bubbles.bagInserted(bag, 24, { kind = "creature", speciesId = "mossbun", hunger = 0 }) == nil and #bag == 30)

	-- ===== Статусы =====
	local plain = fresh()
	local unreleased = table.clone(Store.byId.vip)
	unreleased.robloxId = 0
	local status = StoreRules.status(plain, unreleased, now, false)
	t.check("live game without ID: Coming soon", not status.canBuy and status.reason == "Coming soon")
	status = StoreRules.status(plain, Store.byId.vip, now, false)
	t.check("live game with real ID: buyable", status.canBuy)
	local allIds = true
	for _, item in Store.ITEMS do
		if item.enabled and item.robloxId <= 0 then
			allIds = false
		end
	end
	t.check("every enabled item has a Roblox ID", allIds)
	t.check("pass and product lookups", Store.byPassId[2117209468] == Store.byId.vip and Store.byProductId[3743206168] == Store.byId.sparks_large)
	status = StoreRules.status(plain, Store.byId.vip, now, true)
	t.check("Studio sandbox can buy", status.canBuy)
	plain.store.passes.vip = true
	status = StoreRules.status(plain, Store.byId.vip, now, true)
	t.check("owned pass not buyable again", status.owned and not status.canBuy)
	plain.store.bought.starter_bundle = 1
	status = StoreRules.status(plain, Store.byId.starter_bundle, now, true)
	t.check("one-time offer limited", status.owned and not status.canBuy)
	plain.store.tempBagUntil = now + Store.TEMP_BAG_MAX_MINUTES * 60
	status = StoreRules.status(plain, Store.byId.temp_bag, now, true)
	t.check("booster capped", not status.canBuy)
	status = StoreRules.status(plain, Store.byId.sparks_small, now, true)
	t.check("products repeatable", status.canBuy)
	t.check("disabled item not buyable", not StoreRules.status(plain, { enabled = false }, now, true).canBuy)

	-- ===== Награды =====
	local buyer = fresh()
	buyer.sparks = 100
	local updates, lines = StoreRules.rewardUpdates(buyer, Store.byId.sparks_medium, now)
	apply(buyer, updates)
	t.check("sparks pack adds sparks", buyer.sparks == 3600 and #lines >= 1)
	t.check("product purchase counted", buyer.store.bought.sparks_medium == 1)
	apply(buyer, (StoreRules.rewardUpdates(buyer, Store.byId.temp_bag, now)))
	t.check("booster 60 min", buyer.store.tempBagUntil == now + 3600)
	apply(buyer, (StoreRules.rewardUpdates(buyer, Store.byId.temp_bag, now)))
	t.check("booster adds time", buyer.store.tempBagUntil == now + 7200)
	for _ = 1, 5 do
		apply(buyer, (StoreRules.rewardUpdates(buyer, Store.byId.temp_bag, now)))
	end
	t.check("booster time capped", buyer.store.tempBagUntil == now + Store.TEMP_BAG_MAX_MINUTES * 60)
	apply(buyer, (StoreRules.rewardUpdates(buyer, Store.byId.vip, now)))
	t.check("VIP pass flag + skin", buyer.store.passes.vip == true and buyer.skins.owned.royal_gilt == true and Capacity.isVip(buyer))
	local sparksBefore = buyer.sparks
	apply(buyer, (StoreRules.rewardUpdates(buyer, Store.byId.donate_25, now)))
	t.check("donation: no gameplay reward", buyer.sparks == sparksBefore and buyer.store.donated == 25)

	-- ===== Чеки =====
	local store = { receipts = {}, receiptOrder = {} }
	t.check("new receipt not seen", not StoreRules.receiptSeen(store, "abc"))
	store.receipts, store.receiptOrder = StoreRules.withReceipt(store, "abc", 3)
	t.check("receipt remembered", StoreRules.receiptSeen(store, "abc"))
	store.receipts, store.receiptOrder = StoreRules.withReceipt(store, "abc", 3)
	t.check("same receipt recorded once", #store.receiptOrder == 1)
	for _, id in { "b", "c", "d" } do
		store.receipts, store.receiptOrder = StoreRules.withReceipt(store, id, 3)
	end
	t.check("history trimmed to limit", #store.receiptOrder == 3 and not StoreRules.receiptSeen(store, "abc") and StoreRules.receiptSeen(store, "d"))
	t.check("numeric-looking PurchaseId safe", (function()
		local s = { receipts = {}, receiptOrder = {} }
		s.receipts = StoreRules.withReceipt(s, "1e5", 10)
		return s.receipts["1e5"] == true and s.receipts[100000] == nil
	end)())

	-- ===== Сохранения =====
	t.check("template has store and loadouts", type(Template.store) == "table" and type(Template.store.receipts) == "table" and type(Template.loadouts) == "table")
	local old = fresh()
	old.store = nil
	old.loadouts = nil
	old.schemaVersion = 5
	old.slimeBag = { { kind = "creature", speciesId = "mossbun", hunger = 3 } }
	local ok = Migrations.run(old)
	t.check("v5 → v6 adds store, keeps bag", ok and old.schemaVersion == Migrations.CURRENT_VERSION and type(old.store.passes) == "table" and old.store.tempBagUntil == 0 and #old.slimeBag == 1)
	local keepsStore = table.find(Rebirth.KEEP, "store") ~= nil and table.find(Rebirth.KEEP, "loadouts") ~= nil
	t.check("rebirth keeps purchases and receipts", keepsStore)
end
