--!strict
--[[
	Правила покупок (ECONOMY.md) — чистые функции, общие для сервера (проверка) и клиента (отображение).

	Shop.check(data, upgradeId, corralIndex) -> (ok, reason?)
	Shop.isOwned(data, def, corralIndex) -> boolean
	corralIndex важен только для улучшений perCorral (1..число загонов), иначе 0.
]]

local Upgrades = require(script.Parent.Parent.Config.Upgrades)
local Vacuums = require(script.Parent.Parent.Config.Vacuums)
local Materials = require(script.Parent.Parent.Config.Materials)

local Shop = {}

local CORRAL_COUNT_FOR = { corral_2 = 2, corral_3 = 3 }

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
	if def.unlocksZone then
		return data.unlockedZones[def.unlocksZone] == true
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
		elseif id == "auto_collector" then
			return corral.collector == true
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
		if requires.vacuum and not (data.vacuums and data.vacuums.owned[requires.vacuum]) then
			return false, `Requires the {Vacuums.get(requires.vacuum).displayName} vacuum`
		end
	end
	if data.sparks < def.cost then
		return false, "Not enough Sparks"
	end
	for materialId, count in def.materials or {} do
		if ((data.materials or {})[materialId] or 0) < count then
			local material = Materials.byId[materialId]
			return false, `Needs {count} × {if material then material.displayName else materialId}`
		end
	end
	return true, nil
end

Shop.CORRAL_COUNT_FOR = CORRAL_COUNT_FOR

-- Покупка модели пылесоса: по порядку, предыдущая должна быть куплена, зона (если указана) открыта.
function Shop.checkVacuum(data: any, vacuumId: string): (boolean, string?)
	local def = Vacuums.byId[vacuumId]
	if def == nil then
		return false, "Unknown vacuum"
	end
	if data.vacuums.owned[vacuumId] then
		return false, "Already owned"
	end
	local previous = Vacuums.list[def.order - 1]
	if previous and not data.vacuums.owned[previous.id] then
		return false, `Requires {previous.displayName}`
	end
	if def.requiresZone and not data.unlockedZones[def.requiresZone] then
		return false, "Open the next region first"
	end
	if data.sparks < def.cost then
		return false, "Not enough Sparks"
	end
	return true, nil
end

return Shop
