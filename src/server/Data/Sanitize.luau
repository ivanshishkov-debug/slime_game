--!strict
--[[
	Sanitize — проверка загруженного профиля (после Reconcile и Migrations, до выдачи игроку).
	Чинит только то, что сломает игру: NaN и отрицательные числа, неизвестные виды/предметы, битые таблицы.
	Правильные данные не меняет. Каждая правка попадает в список — DataService пишет его в Output.

	Sanitize.run(data, template) -> { string }   -- описания исправлений (пусто — профиль цел)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Species = require(Config.Species)
local Items = require(Config.Items)
local Variants = require(Config.Variants)
local Vacuums = require(Config.Vacuums)
local VacuumSkins = require(Config.VacuumSkins)
local Gameplay = require(Config.Gameplay)
local BackpackSkins = require(Config.BackpackSkins)
local Rebirth = require(ReplicatedStorage.Shared.Logic.Rebirth)

local Sanitize = {}

local MAX_NUMBER = 1e12 -- больше честно не заработать; IntValue и текст HUD держат это число

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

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

local function variantOf(value: any): string?
	return if type(value) == "string" and Variants.get(value) then value else nil
end

-- Существо из сумки / загона: вид известен, голод — число 0..HUNGER_MAX.
local function creature(entry: any): any?
	if type(entry) ~= "table" or type(entry.speciesId) ~= "string" or Species[entry.speciesId] == nil then
		return nil
	end
	local hunger = if isNumber(entry.hunger) then math.clamp(entry.hunger, 0, Gameplay.Creature.HUNGER_MAX) else 0
	local variant = variantOf(entry.variant)
	if hunger == entry.hunger and variant == entry.variant then
		return entry
	end
	local fixed = table.clone(entry)
	fixed.hunger = hunger
	fixed.variant = variant
	return fixed
end

local function creatureList(list: any, label: string, fixes: { string }): { any }
	if type(list) ~= "table" then
		table.insert(fixes, `{label}: not a list`)
		return {}
	end
	local result = {}
	for _, entry in list do
		local ok = creature(entry)
		if ok then
			table.insert(result, ok)
			if ok ~= entry then
				table.insert(fixes, `{label}: repaired a {ok.speciesId}`)
			end
		else
			table.insert(fixes, `{label}: dropped unknown creature {type(entry) == "table" and tostring(entry.speciesId) or type(entry)}`)
		end
	end
	return result
end

local function counts(map: any, label: string, known: (string) -> boolean, fixes: { string }): { [string]: number }
	if type(map) ~= "table" then
		table.insert(fixes, `{label}: not a table`)
		return {}
	end
	local result = {}
	for id, n in map do
		if type(id) == "string" and known(id) and isNumber(n) and n > 0 then
			result[id] = math.floor(math.min(n, MAX_NUMBER))
		elseif not (isNumber(n) and n == 0) then
			table.insert(fixes, `{label}: dropped {tostring(id)}`)
		end
	end
	return result
end

local function isItem(id: string): boolean
	return Items[id] ~= nil
end

function Sanitize.run(data: any, template: any): { string }
	local fixes: { string } = {}

	-- Верхний уровень: поле другого типа, чем в шаблоне, заменяется шаблонным.
	for key, value in template do
		if type(data[key]) ~= type(value) then
			table.insert(fixes, `{key}: {type(data[key])} instead of {type(value)}`)
			data[key] = deepCopy(value)
		end
	end

	for _, key in { "sparks", "rebirths", "newsSeen", "lastSeen", "guideStep" } do
		local value = data[key]
		if not isNumber(value) or value < 0 or value > MAX_NUMBER then
			table.insert(fixes, `{key}: {tostring(value)}`)
			data[key] = if isNumber(value) and value > MAX_NUMBER then MAX_NUMBER else template[key]
		end
	end
	for key, value in template.stats do
		if not isNumber(data.stats[key]) or data.stats[key] < 0 then
			table.insert(fixes, `stats.{key}`)
			data.stats[key] = value
		end
	end

	-- Пылесос и скин: выбранное должно существовать и быть своим.
	local vacuums = data.vacuums
	if type(vacuums.owned) ~= "table" then
		vacuums.owned = {}
		table.insert(fixes, "vacuums.owned")
	end
	vacuums.owned[Vacuums.STARTER] = true
	if Vacuums.byId[vacuums.equipped] == nil or not vacuums.owned[vacuums.equipped] then
		table.insert(fixes, `vacuums.equipped: {tostring(vacuums.equipped)}`)
		vacuums.equipped = Vacuums.STARTER
	end
	local skins = data.skins
	if type(skins.owned) ~= "table" then
		skins.owned = {}
		table.insert(fixes, "skins.owned")
	end
	skins.owned[VacuumSkins.DEFAULT] = true
	if VacuumSkins.byId[skins.equipped] == nil or not skins.owned[skins.equipped] then
		table.insert(fixes, `skins.equipped: {tostring(skins.equipped)}`)
		skins.equipped = VacuumSkins.DEFAULT
	end

	local backpacks = data.backpacks
	if type(backpacks.owned) ~= "table" then
		backpacks.owned = {}
		table.insert(fixes, "backpacks.owned")
	end
	backpacks.owned[BackpackSkins.DEFAULT] = true
	if BackpackSkins.byId[backpacks.equipped] == nil or not backpacks.owned[backpacks.equipped] then
		table.insert(fixes, `backpacks.equipped: {tostring(backpacks.equipped)}`)
		backpacks.equipped = BackpackSkins.DEFAULT
	end
	if not isNumber(data.tutorial.step) or data.tutorial.step < 1 then
		table.insert(fixes, "tutorial.step")
		data.tutorial.step = 1
	end
	Rebirth.unlockZones(data) -- земля за перерождение открыта всегда, когда оно есть

	-- Пузыри: каждый слот — известный предмет/существо с положительным числом, иначе пусто.
	for index, slot in data.bubbles do
		local ok = false
		if type(slot) == "table" then
			if slot.kind == "empty" then
				ok = true
			elseif slot.kind == "item" then
				ok = type(slot.itemId) == "string" and isItem(slot.itemId) and isNumber(slot.count) and slot.count >= 1
			elseif slot.kind == "creature" then
				ok = creature(slot) ~= nil
			end
		end
		if not ok then
			table.insert(fixes, `bubbles[{index}]`)
			data.bubbles[index] = { kind = "empty" }
		end
	end

	local bag = creatureList(data.slimeBag, "slimeBag", fixes)
	for _, entry in bag do
		entry.kind = "creature"
	end
	data.slimeBag = bag

	-- Загоны.
	if type(data.ranch.corrals) ~= "table" or #data.ranch.corrals == 0 then
		table.insert(fixes, "ranch.corrals")
		data.ranch.corrals = deepCopy(template.ranch.corrals)
	end
	local blank = template.ranch.corrals[1]
	for index, corral in data.ranch.corrals do
		if type(corral) ~= "table" then
			table.insert(fixes, `corral {index}`)
			data.ranch.corrals[index] = deepCopy(blank)
			continue
		end
		-- Reconcile не заходит в массивы: новые поля загона добавляем здесь (это не порча данных — без записи в лог).
		for key, value in blank do
			if corral[key] == nil then
				corral[key] = deepCopy(value)
			end
		end
		if not isNumber(corral.level) then
			corral.level = 1
			table.insert(fixes, `corral {index}.level`)
		end
		corral.creatures = creatureList(corral.creatures, `corral {index}`, fixes)
		corral.drops = counts(corral.drops, `corral {index}.drops`, isItem, fixes)
		local stock = corral.feederStock
		if type(stock) ~= "table" or not isNumber(stock.count) or stock.count < 0 or (stock.itemId ~= nil and Items[stock.itemId] == nil) then
			table.insert(fixes, `corral {index}.feederStock`)
			corral.feederStock = { count = 0 }
		end
	end

	-- Заказы рынка на исчезнувшие предметы (RequestService дополнит список новыми).
	for index = #data.requests, 1, -1 do
		local request = data.requests[index]
		if type(request) ~= "table" or Items[request.itemId] == nil or not isNumber(request.count) or not isNumber(request.reward) then
			table.insert(fixes, `requests[{index}]`)
			table.remove(data.requests, index)
		end
	end
	return fixes
end

return Sanitize
