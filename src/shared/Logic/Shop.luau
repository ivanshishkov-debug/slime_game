--!strict
--[[
	Правила покупок (ECONOMY.md) — чистые функции, общие для сервера (проверка) и клиента (отображение).

	Shop.check(data, upgradeId, corralIndex) -> (ok, reason?)
	Shop.isOwned(data, def, corralIndex) -> boolean
	corralIndex важен только для улучшений perCorral (1..число загонов), иначе 0.
]]

local Upgrades = require(script.Parent.Parent.Config.Upgrades)

local Shop = {}

local CORRAL_COUNT_FOR = { corral_2 = 2, corral_3 = 3 }
local CAPACITY_FOR = { wand_capacity_6 = 6, wand_capacity_8 = 8 }

function Shop.caughtSpecies(data: any): number
	local n = 0
	for _, entry in data.mellowdex do
		if entry.caught then
			n += 1
		end
	end
	return n
end

function Shop.isOwned(data: any, def: any, corralIndex: number): boolean
	local id = def.id
	if CORRAL_COUNT_FOR[id] then
		return #data.ranch.corrals >= CORRAL_COUNT_FOR[id]
	end
	if CAPACITY_FOR[id] then
		return data.wandCapacity >= CAPACITY_FOR[id]
	end
	if id == "gate_gloomwood" then
		return data.unlockedZones.gloomwood == true
	end
	if def.perCorral then
		local corral = data.ranch.corrals[corralIndex]
		if corral == nil then
			return false
		end
		if id == "corral_level_2" then
			return corral.level >= 2
		elseif id == "auto_feeder" then
			return corral.feeder
		elseif id == "high_walls" then
			return corral.highWalls
		end
		return false
	end
	return data.upgrades[id] ~= nil
end

function Shop.check(data: any, upgradeId: string, corralIndex: number): (boolean, string?)
	local def = Upgrades[upgradeId]
	if def == nil then
		return false, "Unknown item"
	end
	if def.perCorral and data.ranch.corrals[corralIndex] == nil then
		return false, "Choose a corral"
	end
	if Shop.isOwned(data, def, corralIndex) then
		return false, "Already owned"
	end
	local requires = def.requires
	if requires then
		for _, needed in requires.upgrades or {} do
			local neededDef = Upgrades[needed]
			if neededDef == nil or not Shop.isOwned(data, neededDef, corralIndex) then
				return false, `Requires {if neededDef then neededDef.displayName else needed}`
			end
		end
		if requires.caughtSpecies and Shop.caughtSpecies(data) < requires.caughtSpecies then
			return false, `Catch {requires.caughtSpecies} kinds of Mellows first`
		end
	end
	if data.sparks < def.cost then
		return false, "Not enough Sparks"
	end
	return true, nil
end

Shop.CAPACITY_FOR = CAPACITY_FOR
Shop.CORRAL_COUNT_FOR = CORRAL_COUNT_FOR

return Shop
