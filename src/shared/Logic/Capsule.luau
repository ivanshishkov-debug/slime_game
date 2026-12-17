--!strict
--[[
	Capsule — капсула со скином пылесоса за Sparks (только игровая валюта).
	roll(r1, r2) — r1 выбирает редкость по Rarity.capsuleWeight, r2 — скин внутри редкости (равновероятно).
	Повтор уже открытого скина возвращает часть цены (DUPLICATE_REFUND по редкости).
	Стартовый скин (VacuumSkins.DEFAULT) из капсулы не выпадает.
]]

local Rarity = require(script.Parent.Parent.Config.Rarity)
local VacuumSkins = require(script.Parent.Parent.Config.VacuumSkins)

local Capsule = {}

Capsule.COST = 750
Capsule.DUPLICATE_REFUND = table.freeze({ Common = 150, Uncommon = 250, Rare = 400, Epic = 600, Legendary = 900, Mythic = 1500 })

local byRarity: { [string]: { string } } = {}
for _, skin in VacuumSkins.list do
	if skin.id ~= VacuumSkins.DEFAULT and not skin.exclusive then
		byRarity[skin.rarity] = byRarity[skin.rarity] or {}
		table.insert(byRarity[skin.rarity], skin.id)
	end
end

function Capsule.rollRarity(r: number): string
	local total = 0
	for _, id in Rarity.ORDER do
		if byRarity[id] then
			total += Rarity.defs[id].capsuleWeight
		end
	end
	local acc = 0
	local x = r * total
	for _, id in Rarity.ORDER do
		if byRarity[id] then
			acc += Rarity.defs[id].capsuleWeight
			if x < acc then
				return id
			end
		end
	end
	return "Common"
end

function Capsule.roll(r1: number, r2: number): string
	local pool = byRarity[Capsule.rollRarity(r1)]
	local index = math.clamp(math.floor(r2 * #pool) + 1, 1, #pool)
	return pool[index]
end

-- Шанс редкости в процентах (для витрины).
function Capsule.odds(): { [string]: number }
	local total = 0
	for _, id in Rarity.ORDER do
		if byRarity[id] then
			total += Rarity.defs[id].capsuleWeight
		end
	end
	local result = {}
	for _, id in Rarity.ORDER do
		if byRarity[id] then
			result[id] = Rarity.defs[id].capsuleWeight / total * 100
		end
	end
	return result
end

-- Точный шанс каждого скина в процентах, от частых к редким (окно UI/CapsuleOdds).
function Capsule.list(): { { id: string, percent: number } }
	local result = {}
	local odds = Capsule.odds()
	for _, rarity in Rarity.ORDER do
		for _, id in byRarity[rarity] or {} do
			table.insert(result, { id = id, percent = odds[rarity] / #byRarity[rarity] })
		end
	end
	return result
end

return Capsule
