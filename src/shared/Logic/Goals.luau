--!strict
--[[
	Goals — чистая логика целей (Config/Goals), общая для сервера и клиента. Ничего не хранит и не меняет:
	все счётчики читаются из профиля, поэтому цели нельзя «накрутить» отдельно от самой игры.

	Goals.metric(data, name) -> number
	Goals.currentStep(data) -> (Step?, index)          -- nil — путь пройден
	Goals.stepProgress(data, step) -> (done, goal)
	Goals.nextTier(data, achievement) -> (Tier?, index)  -- следующая незабранная ступень
	Goals.canClaim(data, achievement) -> boolean
	Goals.pendingCount(data) -> number                  -- сколько наград можно забрать сейчас
	Goals.missingSparks(data, step) -> number?          -- сколько не хватает на покупку шага
]]

local Config = script.Parent.Parent.Config
local GoalsConfig = require(Config.Goals)
local Species = require(Config.Species)
local Exploration = require(Config.Exploration)
local Upgrades = require(Config.Upgrades)
local Vacuums = require(Config.Vacuums)
local VacuumSkins = require(Config.VacuumSkins)

local Goals = {}

type Metric = (data: any) -> number

local function countWhere(map: any, test: (any, any) -> boolean): number
	local n = 0
	for key, value in map or {} do
		if test(key, value) then
			n += 1
		end
	end
	return n
end

local function stat(name: string): Metric
	return function(data)
		return (data.stats and data.stats[name]) or 0
	end
end

local function corralsWith(field: string): Metric
	return function(data)
		return countWhere(data.ranch and data.ranch.corrals, function(_, corral)
			return corral[field] == true
		end)
	end
end

local METRICS: { [string]: Metric } = {
	caught = stat("caught"),
	sold = stat("sold"),
	requests = stat("requests"),
	defeated = stat("defeated"),
	chests = stat("chests"),
	bosses = stat("bosses"),
	rebirths = function(data)
		return data.rebirths or 0
	end,
	-- Любое открытие в Everwinter засчитывает визит: секрет, сундук, очаг или пойманный там слайм.
	everwinter_visits = function(data)
		local exploration = data.exploration or {}
		local n = countWhere(exploration.secrets, function(id, found)
			return found == true and Exploration.secrets[id] ~= nil and Exploration.secrets[id].zone == "everwinter"
		end)
		n += countWhere(exploration.chests, function(id)
			return Exploration.chests[id] ~= nil and Exploration.chests[id].zone == "everwinter"
		end)
		return n + countWhere(data.mellowdex, function(id, entry)
			return entry.caught == true and Species[id] ~= nil and Species[id].zoneId == "everwinter"
		end)
	end,
	-- Агрессивных ловить нельзя, в «пойманные виды» они не входят.
	kinds = function(data)
		return countWhere(data.mellowdex, function(id, entry)
			return entry.caught == true and Species[id] ~= nil and not Species[id].hostile
		end)
	end,
	variants = function(data)
		return countWhere(data.mellowdex, function(_, entry)
			return entry.shimmer == true or (entry.variants ~= nil and next(entry.variants) ~= nil)
		end)
	end,
	penned = function(data)
		local n = 0
		for _, corral in (data.ranch and data.ranch.corrals) or {} do
			n += #corral.creatures
		end
		return n
	end,
	corrals = function(data)
		return #((data.ranch and data.ranch.corrals) or {})
	end,
	feeders = corralsWith("feeder"),
	collectors = corralsWith("collector"),
	vacuums = function(data)
		return countWhere(data.vacuums and data.vacuums.owned, function(id, owned)
			return owned == true and Vacuums.byId[id] ~= nil
		end)
	end,
	skins = function(data)
		return countWhere(data.skins and data.skins.owned, function(id, owned)
			return owned == true and VacuumSkins.byId[id] ~= nil
		end)
	end,
	secrets = function(data)
		return countWhere(data.exploration and data.exploration.secrets, function(_, found)
			return found == true
		end)
	end,
	relics = function(data)
		return countWhere(data.exploration and data.exploration.relics, function(_, found)
			return found == true
		end)
	end,
}

function Goals.hasMetric(name: string): boolean
	return METRICS[name] ~= nil or string.match(name, "^boss_%w+$") ~= nil or string.match(name, "^zone_%w+$") ~= nil
end

function Goals.metric(data: any, name: string): number
	local fn = METRICS[name]
	if fn then
		return fn(data)
	end
	local boss = string.match(name, "^boss_(%w+)$")
	if boss then
		local record = data.exploration and data.exploration.bosses and data.exploration.bosses[boss]
		return if record then record.wins or 0 else 0
	end
	local zone = string.match(name, "^zone_(%w+)$")
	if zone then
		return if data.unlockedZones and data.unlockedZones[zone] then 1 else 0
	end
	return 0
end

function Goals.currentStep(data: any): (GoalsConfig.Step?, number)
	local index = data.guideStep or 1
	return GoalsConfig.JOURNEY[index], index
end

function Goals.stepProgress(data: any, step: GoalsConfig.Step): (number, number)
	return math.min(Goals.metric(data, step.metric), step.goal), step.goal
end

function Goals.stepDone(data: any, step: GoalsConfig.Step): boolean
	return Goals.metric(data, step.metric) >= step.goal
end

function Goals.nextTier(data: any, def: GoalsConfig.Achievement): (GoalsConfig.Tier?, number)
	local claimed = (data.achievements and data.achievements[def.id]) or 0
	return def.tiers[claimed + 1], claimed + 1
end

function Goals.canClaim(data: any, def: GoalsConfig.Achievement): boolean
	local tier = Goals.nextTier(data, def)
	return tier ~= nil and Goals.metric(data, def.metric) >= tier.goal
end

function Goals.pendingCount(data: any): number
	local n = 0
	for _, def in GoalsConfig.ACHIEVEMENTS do
		if Goals.canClaim(data, def) then
			n += 1
		end
	end
	return n
end

function Goals.missingSparks(data: any, step: GoalsConfig.Step): number?
	local need = step.need
	if need == nil then
		return nil
	end
	local cost = if need.kind == "vacuum" then (Vacuums.byId[need.id] and Vacuums.byId[need.id].cost) else (Upgrades[need.id] and Upgrades[need.id].cost)
	if cost == nil then
		return nil
	end
	return math.max(cost - (data.sparks or 0), 0)
end

return Goals
