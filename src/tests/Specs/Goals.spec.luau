--!strict
-- Цели (PROMPT 08): Config/Goals, Logic/Goals.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local GoalsConfig = require(Shared.Config.Goals)
local Goals = require(Shared.Logic.Goals)
local WorldAreas = require(Shared.Config.WorldAreas)
local Bosses = require(Shared.Config.Bosses)
local Zones = require(Shared.Config.Zones)
local Upgrades = require(Shared.Config.Upgrades)
local Vacuums = require(Shared.Config.Vacuums)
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

return function(t)
	-- Конфиг: все счётчики и ссылки существуют.
	local bad = {}
	local ids = {}
	for _, step in GoalsConfig.JOURNEY do
		if ids[step.id] then
			table.insert(bad, `{step.id}: duplicate`)
		end
		ids[step.id] = true
		if not Goals.hasMetric(step.metric) or step.goal < 1 or step.reward <= 0 then
			table.insert(bad, step.id)
		end
		local boss = string.match(step.metric, "^boss_(%w+)$")
		if boss and Bosses.byId[boss] == nil then
			table.insert(bad, `{step.id}: boss {boss}`)
		end
		local zone = string.match(step.metric, "^zone_(%w+)$")
		if zone and Zones[zone] == nil then
			table.insert(bad, `{step.id}: zone {zone}`)
		end
		local area = step.guide and string.match(step.guide, "^area:([%w_]+)$")
		if area and WorldAreas.byId[area] == nil then
			table.insert(bad, `{step.id}: area {area}`)
		end
		local need = step.need
		if need and (if need.kind == "vacuum" then Vacuums.byId[need.id] == nil else Upgrades[need.id] == nil) then
			table.insert(bad, `{step.id}: need {need.id}`)
		end
	end
	t.check("journey config valid", #bad == 0, table.concat(bad, ", "))

	bad = {}
	for _, def in GoalsConfig.ACHIEVEMENTS do
		local previous = 0
		for _, tier in def.tiers do
			if tier.goal <= previous or tier.sparks <= 0 then
				table.insert(bad, def.id)
			end
			previous = tier.goal
		end
		if not Goals.hasMetric(def.metric) then
			table.insert(bad, `{def.id}: metric`)
		end
	end
	t.check("achievements config valid", #bad == 0, table.concat(bad, ", "))

	-- Новый игрок.
	local data = deepCopy(Template)
	local step, index = Goals.currentStep(data)
	t.check("new player starts at step 1", index == 1 and step ~= nil and step.id == "first_catch")
	t.check("step 1 not done", not Goals.stepDone(data, step :: any))
	t.check("nothing to claim", Goals.pendingCount(data) == 0)

	data.stats.caught = 12
	data.mellowdex = {
		mossbun = { seen = true, caught = true, shimmer = true },
		pebblet = { seen = true, caught = true },
		fizzpip = { seen = true },
		gnashling = { seen = true, caught = true, defeated = 2 },
	}
	t.check("step 1 done after a catch", Goals.stepDone(data, step :: any))
	t.check("kinds: only caught, no aggressive", Goals.metric(data, "kinds") == 2)
	t.check("variants counted by kind", Goals.metric(data, "variants") == 1)
	t.check("vacuum count", Goals.metric(data, "vacuums") == 1)
	t.check("boss wins", Goals.metric(data, "boss_mirebell") == 0)
	data.exploration.bosses.mirebell = { wins = 2, last = 0 }
	t.check("boss wins read from profile", Goals.metric(data, "boss_mirebell") == 2)
	t.check("zone metric", Goals.metric(data, "zone_gloomwood") == 0 and Goals.metric(data, "zone_mossmeadow") == 1)
	t.check("unknown metric is 0", Goals.metric(data, "nope") == 0 and not Goals.hasMetric("nope"))

	local catcher = GoalsConfig.byId.catcher
	t.check("tier 1 claimable", Goals.canClaim(data, catcher))
	data.achievements.catcher = 1
	t.check("tier 2 needs more", not Goals.canClaim(data, catcher))
	data.achievements.catcher = #catcher.tiers
	t.check("finished achievement has no tier", Goals.nextTier(data, catcher) == nil and not Goals.canClaim(data, catcher))

	data.guideStep = #GoalsConfig.JOURNEY + 1
	t.check("journey can be finished", Goals.currentStep(data) == nil)

	data.sparks = 120
	local gust: any = nil
	for _, s in GoalsConfig.JOURNEY do
		if s.id == "gust" then
			gust = s
		end
	end
	t.check("missing sparks for a purchase", Goals.missingSparks(data, gust) == Vacuums.byId.gust.cost - 120)
	data.sparks = 1e6
	t.check("missing sparks never negative", Goals.missingSparks(data, gust) == 0)
end
