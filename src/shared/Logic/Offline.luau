--!strict
--[[
	Offline — что загон наделал, пока игрока не было (чистая логика, RanchService при входе).
	Работает только загон с Auto-Feeder (есть запас еды) и Auto-Collector (есть куда складывать):
	существа съедают запас кормушки и складывают ресурсы в сборник. Поэтому доход всегда ограничен
	едой (30) и местом в сборнике (DROPS_LIMIT) — «простаивать» неделю не выгоднее, чем ночь.

	Offline.simulate(corral, seconds, mood) -> { stock = { itemId?, count }, drops, gained, eaten }
	  Таблицу corral не меняет.
]]

local Config = script.Parent.Parent.Config
local Species = require(Config.Species)
local Items = require(Config.Items)
local Variants = require(Config.Variants)
local Gameplay = require(Config.Gameplay)
local HarmonyConfig = require(Config.Harmony)
local Diet = require(script.Parent.Diet)

local Offline = {}

Offline.MIN_SECONDS = 5 * 60 -- короткий перезаход ничего не даёт
Offline.MAX_SECONDS = 8 * 3600
Offline.RATE = 0.5 -- вполовину медленнее, чем при игроке

export type Result = { stock: { itemId: string?, count: number }, drops: { [string]: number }, gained: number, eaten: number }

function Offline.total(drops: { [string]: number }): number
	local n = 0
	for _, count in drops do
		n += count
	end
	return n
end

function Offline.simulate(corral: any, seconds: number, mood: string): Result
	local drops = table.clone(corral.drops or {})
	local stock = { itemId = corral.feederStock.itemId, count = corral.feederStock.count }
	local result: Result = { stock = stock, drops = drops, gained = 0, eaten = 0 }
	local multiplier = HarmonyConfig.MULTIPLIER[mood] or 0
	local food = stock.itemId and Items[stock.itemId]
	if not corral.feeder or not corral.collector or food == nil or multiplier <= 0 or seconds < Offline.MIN_SECONDS then
		return result
	end
	local time = math.min(seconds, Offline.MAX_SECONDS) * Offline.RATE
	local space = Gameplay.Corral.DROPS_LIMIT - Offline.total(drops)

	local eaters = {}
	for _, creature in corral.creatures do
		local def = Species[creature.speciesId]
		if def then
			local edible, favorite = Diet.evaluate(def, food)
			if edible then
				local cycle = Gameplay.Creature.HUNGRY_FROM / def.hungerPerSecond + Gameplay.Creature.PRODUCE_DELAY
				local variant = Variants.get(creature.variant)
				table.insert(eaters, {
					resourceId = def.resourceId,
					meals = math.floor(time / cycle),
					per = (if favorite then Gameplay.Creature.FAVORITE_FOOD_DROPS else 1) * (if variant then variant.produce else 1) * multiplier,
					progress = 0,
				})
			end
		end
	end

	-- Кормёжка по кругу: еда достаётся всем поровну, а не первому в списке.
	local round = 0
	while space > 0 and stock.count > 0 do
		round += 1
		local anyone = false
		for _, eater in eaters do
			if round <= eater.meals and stock.count > 0 and space > 0 then
				anyone = true
				stock.count -= 1
				result.eaten += 1
				eater.progress += eater.per
				local whole = math.min(math.floor(eater.progress), space)
				eater.progress -= math.floor(eater.progress)
				if whole > 0 then
					drops[eater.resourceId] = (drops[eater.resourceId] or 0) + whole
					space -= whole
					result.gained += whole
				end
			end
		end
		if not anyone then
			break
		end
	end
	if stock.count <= 0 then
		stock.itemId = nil
	end
	return result
end

return Offline
