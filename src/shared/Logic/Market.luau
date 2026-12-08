--!strict
--[[
	Динамический рынок (ECONOMY.md) — чистые функции.
	price = round(base × demand × dailyMod); продажа снижает спрос, со временем он восстанавливается к 1.
]]

local Gameplay = require(script.Parent.Parent.Config.Gameplay)

local M = Gameplay.Market

local Market = {}

function Market.price(basePrice: number, demand: number, dailyMod: number): number
	return math.max(1, math.floor(basePrice * demand * dailyMod + 0.5))
end

function Market.afterSale(demand: number, count: number): number
	return math.max(M.DEMAND_MIN, demand - M.DEMAND_DROP_PER_SALE * count)
end

function Market.recover(demand: number): number
	return math.clamp(demand + (M.DEMAND_START - demand) * M.RECOVERY_RATE, M.DEMAND_MIN, M.DEMAND_MAX)
end

-- Детерминированный множитель дня для ресурса: одинаков на всех серверах в один UTC-день.
function Market.dailyMod(day: number, resourceId: string): number
	local hash = day * 31
	for i = 1, #resourceId do
		hash = (hash * 33 + string.byte(resourceId, i)) % 2147483647
	end
	local unit = (hash % 10000) / 9999
	return M.DAILY_MOD_MIN + (M.DAILY_MOD_MAX - M.DAILY_MOD_MIN) * unit
end

return Market
