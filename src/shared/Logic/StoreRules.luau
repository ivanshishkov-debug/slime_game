--!strict
--[[
	StoreRules — правила магазина за Robux (SHOP_SYSTEM.md). Чистые функции: сервер проверяет и выдаёт,
	клиент только показывает статусы.

	status(data, item, now, isStudio) -> { owned, canBuy, reason?, label }
	rewardUpdates(data, item, now) -> (updates: { { path, value } }, lines: { string })
	    Что изменить в данных при выдаче награды. Сервер применяет updates через DataService:Update.
	receiptSeen(storeData, purchaseId) -> boolean
	withReceipt(storeData, purchaseId, keep) -> (receipts, order)  — запомнить PurchaseId, старые вытесняются.
]]

local Store = require(script.Parent.Parent.Config.Store)
local VacuumSkins = require(script.Parent.Parent.Config.VacuumSkins)
local Capacity = require(script.Parent.Capacity)

local StoreRules = {}

export type Status = { owned: boolean, canBuy: boolean, reason: string?, label: string }

local function storeData(data: any): any
	return data.store or {}
end

function StoreRules.boughtCount(data: any, itemId: string): number
	return (storeData(data).bought or {})[itemId] or 0
end

-- Цена для кнопки: «99 R$» (R$ — принятое сокращение Robux).
function StoreRules.priceText(item: any): string
	return `{item.price} R$`
end

function StoreRules.status(data: any, item: any, now: number, isStudio: boolean?): Status
	if item == nil or not item.enabled then
		return { owned = false, canBuy = false, reason = "Unavailable", label = "Unavailable" }
	end
	if item.kind == "gamepass" and Capacity.passOwned(data, item.id) then
		return { owned = true, canBuy = false, reason = "Already owned", label = "Owned" }
	end
	if item.limit and StoreRules.boughtCount(data, item.id) >= item.limit then
		return { owned = true, canBuy = false, reason = "Already purchased", label = "Purchased" }
	end
	if item.requires and item.requires.pass and not Capacity.passOwned(data, item.requires.pass) then
		local needed = Store.byId[item.requires.pass]
		local reason = `Requires {if needed then needed.displayName else item.requires.pass}`
		return { owned = false, canBuy = false, reason = reason, label = "Locked" }
	end
	if item.reward.tempBag then
		local left = Capacity.tempBagLeft(data, now)
		if left + item.reward.tempBag.minutes * 60 > Store.TEMP_BAG_MAX_MINUTES * 60 then
			return { owned = false, canBuy = false, reason = `Booster maxed ({Store.TEMP_BAG_MAX_MINUTES // 60} h)`, label = "Maxed" }
		end
	end
	if item.robloxId <= 0 and not (isStudio and Store.STUDIO_SANDBOX) then
		return { owned = false, canBuy = false, reason = "Coming soon", label = "Soon" }
	end
	return { owned = false, canBuy = true, reason = nil, label = StoreRules.priceText(item) }
end

-- Обновления данных при выдаче награды товара. Не меняет data.
function StoreRules.rewardUpdates(data: any, item: any, now: number): ({ { path: { string }, value: any } }, { string })
	local updates: { { path: { string }, value: any } } = {}
	local lines: { string } = {}
	local reward = item.reward
	local store = storeData(data)

	if item.kind == "gamepass" then
		local passes = table.clone(store.passes or {})
		passes[item.id] = true
		table.insert(updates, { path = { "store", "passes" }, value = passes })
		table.insert(lines, `{item.displayName} unlocked!`)
	else
		local bought = table.clone(store.bought or {})
		bought[item.id] = (bought[item.id] or 0) + 1
		table.insert(updates, { path = { "store", "bought" }, value = bought })
	end

	if reward.sparks and reward.sparks > 0 then
		table.insert(updates, { path = { "sparks" }, value = data.sparks + reward.sparks })
		table.insert(lines, `+{reward.sparks} Sparks`)
	end
	if reward.skin and VacuumSkins.byId[reward.skin] and not data.skins.owned[reward.skin] then
		table.insert(updates, { path = { "skins", "owned", reward.skin }, value = true })
		table.insert(lines, `Skin: {VacuumSkins.byId[reward.skin].displayName}`)
	end
	if reward.tempBag then
		local from = math.max(now, store.tempBagUntil or 0)
		local untilTime = math.min(from + reward.tempBag.minutes * 60, now + Store.TEMP_BAG_MAX_MINUTES * 60)
		table.insert(updates, { path = { "store", "tempBagUntil" }, value = untilTime })
		table.insert(lines, `+{reward.tempBag.slots} bag slots for {math.floor((untilTime - now) / 60 + 0.5)} min`)
	end
	if reward.thanks then
		table.insert(updates, { path = { "store", "donated" }, value = (store.donated or 0) + item.price })
		table.insert(lines, "Thank you for supporting SlimeWorld!")
	end
	return updates, lines
end

function StoreRules.receiptSeen(store: any, purchaseId: string): boolean
	return (store.receipts or {})[purchaseId] == true
end

-- Новая история чеков: purchaseId добавлен, самые старые сверх keep удалены.
function StoreRules.withReceipt(store: any, purchaseId: string, keep: number): ({ [string]: boolean }, { string })
	local receipts = table.clone(store.receipts or {})
	local order = table.clone(store.receiptOrder or {})
	if not receipts[purchaseId] then
		receipts[purchaseId] = true
		table.insert(order, purchaseId)
	end
	while #order > keep do
		receipts[table.remove(order, 1) :: string] = nil
	end
	return receipts, order
end

-- Карточки категории: товары за Robux + ссылки на товары за Sparks (для будущего UI из Figma).
function StoreRules.itemsIn(categoryId: string): { any }
	local result = {}
	for _, item in Store.ITEMS do
		local listed = item.category == categoryId
		for _, extra in item.alsoIn or {} do
			if extra == categoryId then
				listed = true
			end
		end
		if listed and item.enabled then
			table.insert(result, item)
		end
	end
	table.sort(result, function(a, b)
		return a.order < b.order
	end)
	return result
end

return StoreRules
