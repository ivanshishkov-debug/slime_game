--!strict
--[[
	Capacity — вместимость инвентаря (INVENTORY_SYSTEM.md). Чистые функции, общие для сервера (проверка) и клиента (показ).
	Лимиты раздельные:
	  bag(data, now)       — сумка для слаймов: база Gameplay.Wand.BAG_CAPACITY
	                         + улучшения за Sparks (Config/Upgrades, bagSlots) + gamepasses (Store reward.bagSlots)
	                         + временный буст (data.store.tempBagUntil > now);
	  stackMax(data)       — сколько еды/ресурсов в одном пузыре: Gameplay.Wand.STACK_MAX + gamepass stackBonus;
	  bubbles(data)        — число пузырей (слотов хотбара) = capacity выбранного пылесоса (data.wandCapacity);
	  loadouts(data)       — сохранённые наборы пылесоса: Store.LOADOUT_BASE + gamepass loadoutSlots.
	Если предметов больше лимита (буст кончился, поменяли конфиг), ничего не удаляется: новые просто не влезают.
]]

local Gameplay = require(script.Parent.Parent.Config.Gameplay)
local Upgrades = require(script.Parent.Parent.Config.Upgrades)
local Store = require(script.Parent.Parent.Config.Store)

local Capacity = {}

local function storeData(data: any): any
	return data.store or {}
end

function Capacity.passOwned(data: any, itemId: string): boolean
	local passes = storeData(data).passes
	return passes ~= nil and passes[itemId] == true
end

-- Сумма поля reward по всем купленным gamepasses.
local function passBonus(data: any, field: string): number
	local total = 0
	for itemId, owned in storeData(data).passes or {} do
		local item = Store.byId[itemId]
		if owned == true and item and item.kind == "gamepass" then
			total += ((item.reward :: any)[field] or 0)
		end
	end
	return total
end

function Capacity.tempBagSlots(): number
	local item = Store.byId.temp_bag
	return if item and item.reward.tempBag then item.reward.tempBag.slots else 0
end

-- Секунд временного буста сумки осталось (0 — нет).
function Capacity.tempBagLeft(data: any, now: number): number
	return math.max(0, (storeData(data).tempBagUntil or 0) - now)
end

function Capacity.bagParts(data: any, now: number): { base: number, upgrades: number, passes: number, temp: number }
	local upgrades = 0
	for id in data.upgrades or {} do
		local def = Upgrades[id] :: any
		if def and def.bagSlots then
			upgrades += def.bagSlots
		end
	end
	return {
		base = Gameplay.Wand.BAG_CAPACITY,
		upgrades = upgrades,
		passes = passBonus(data, "bagSlots"),
		temp = if Capacity.tempBagLeft(data, now) > 0 then Capacity.tempBagSlots() else 0,
	}
end

function Capacity.bag(data: any, now: number): number
	local parts = Capacity.bagParts(data, now)
	return parts.base + parts.upgrades + parts.passes + parts.temp
end

-- Верхняя граница сумки при всех улучшениях — для проверки номера слота в Remote.
function Capacity.bagCeiling(): number
	local total = Gameplay.Wand.BAG_CAPACITY + Capacity.tempBagSlots()
	for _, def in Upgrades do
		total += (def :: any).bagSlots or 0
	end
	for _, item in Store.ITEMS do
		if item.kind == "gamepass" then
			total += item.reward.bagSlots or 0
		end
	end
	return total
end

function Capacity.stackMax(data: any): number
	return Gameplay.Wand.STACK_MAX + passBonus(data, "stackBonus")
end

function Capacity.bubbles(data: any): number
	return data.wandCapacity or Gameplay.Wand.BASE_CAPACITY
end

function Capacity.loadouts(data: any): number
	return Store.LOADOUT_BASE + passBonus(data, "loadoutSlots")
end

function Capacity.isVip(data: any): boolean
	return Capacity.passOwned(data, "vip")
end

function Capacity.isCollector(data: any): boolean
	return Capacity.passOwned(data, "collector_pack")
end

-- Сводка для UI: текущее / максимум по каждому лимиту.
function Capacity.summary(data: any, now: number): { [string]: { used: number, max: number } }
	local stack = Capacity.stackMax(data)
	local items = 0
	for _, slot in data.bubbles or {} do
		if slot.kind == "item" then
			items += slot.count or 1
		end
	end
	local saved = 0
	for _, loadout in data.loadouts or {} do
		if loadout.vacuum then
			saved += 1
		end
	end
	return {
		bag = { used = #(data.slimeBag or {}), max = Capacity.bag(data, now) },
		bubbles = { used = items, max = Capacity.bubbles(data) * stack },
		stack = { used = 0, max = stack },
		loadouts = { used = saved, max = Capacity.loadouts(data) },
	}
end

return Capacity
