--!strict
-- Промокоды, настройки, миграция v2→v3, обитатели видов, новости.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local CodesLogic = require(Shared.Logic.Codes)
local Settings = require(Shared.Config.Settings)
local Species = require(Shared.Config.Species)
local Zones = require(Shared.Config.Zones)
local Items = require(Shared.Config.Items)
local News = require(Shared.Config.News)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local Codes = require(ServerScriptService.Server.Config.Codes)
local Migrations = require(ServerScriptService.Server.Data.Migrations)

return function(t)
	-- Промокоды.
	local now = os.time({ year = 2027, month = 1, day = 15, hour = 12 })
	local data = { redeemedCodes = {}, rebirths = 0 }
	t.check("code normalize", CodesLogic.normalize(" welcome ") == "WELCOME")
	t.check("code unknown", not (CodesLogic.check(nil, data, now)))
	t.check("code ok", (CodesLogic.check({ id = "A", rewards = {} }, data, now)))
	t.check("code used", not (CodesLogic.check({ id = "A", rewards = {} }, { redeemedCodes = { A = true } }, now)))
	t.check("code expired", not (CodesLogic.check({ id = "B", rewards = {}, expires = "2027-01-14" }, data, now)))
	t.check("code last day valid", (CodesLogic.check({ id = "B", rewards = {}, expires = "2027-01-15" }, data, now)))
	t.check("code not started", not (CodesLogic.check({ id = "C", rewards = {}, starts = "2027-02-01" }, data, now)))
	t.check("code rebirths", not (CodesLogic.check({ id = "D", rewards = {}, minRebirths = 2 }, data, now)))
	local codesOk = true
	for id, def in Codes.byId do
		if id ~= string.upper(def.id) or #def.rewards == 0 then
			codesOk = false
		end
		for _, reward in def.rewards do
			local badSkin = reward.kind == "skin" and VacuumSkins.byId[reward.id :: string] == nil
			local badFood = reward.kind == "food" and Items[reward.id :: string] == nil
			local badSparks = reward.kind == "sparks" and (reward.amount or 0) <= 0
			if badSkin or badFood or badSparks then
				codesOk = false
			end
		end
		if def.expires and CodesLogic.parseDate(def.expires) == nil then
			codesOk = false
		end
	end
	t.check("codes config valid", codesOk)

	-- Настройки.
	t.check("settings clamp", Settings.validate("music", 5) == 1)
	t.check("settings NaN", Settings.validate("music", 0 / 0) == nil)
	t.check("settings choice", Settings.validate("graphics", "Low") == "Low" and Settings.validate("graphics", "Ultra") == nil)
	t.check("settings toggle false", Settings.validate("motion", false) == false)
	t.check("settings unknown key", Settings.validate("hack", 1) == nil)
	local defaultsOk = true
	for _, def in Settings.list do
		if Settings.validate(def.key, def.default) ~= def.default then
			defaultsOk = false
		end
	end
	t.check("settings defaults valid", defaultsOk)

	-- Миграция v2 → v3 сохраняет громкость и добавляет поля.
	local old: { [string]: any } = { schemaVersion = 2, settings = { music = 0.1, sfx = 0.3 } }
	local ok = Migrations.run(old, Migrations.STEPS, Migrations.CURRENT_VERSION)
	t.check("migrate v3", ok and old.settings.music == 0.1 and old.settings.sfx == 0.3 and old.settings.graphics ~= nil and type(old.redeemedCodes) == "table" and old.newsSeen == 0)

	-- Обитатели: у каждого вида с habitat есть такой участок в его зоне; все ресурсы/еда существуют.
	local habitatsOk, itemsOk = true, true
	for id, def in Species do
		if def.habitat then
			local zone = Zones[def.zoneId]
			if zone == nil or zone.habitats == nil or zone.habitats[def.habitat] == nil then
				habitatsOk = false
				warn("bad habitat", id)
			end
		end
		if Items[def.resourceId] == nil or Items[def.favoriteFood] == nil then
			itemsOk = false
			warn("bad item", id)
		end
	end
	t.check("species habitats exist", habitatsOk)
	t.check("species items exist", itemsOk)
	local mythicPerZone: { [string]: number } = {}
	for _, def in Species do
		if def.rarity == "Mythic" then
			mythicPerZone[def.zoneId] = (mythicPerZone[def.zoneId] or 0) + 1
		end
	end
	t.check("mythic in gloomwood and ember", (mythicPerZone.gloomwood or 0) >= 1 and (mythicPerZone.ember or 0) >= 1)

	-- Новости: id убывают сверху вниз, есть все поля.
	local newsOk = true
	for index, item in News do
		if index > 1 and item.id >= News[index - 1].id then
			newsOk = false
		end
		if item.title == "" or item.body == "" or not string.match(item.date, "^%d%d%d%d%-%d%d%-%d%d$") then
			newsOk = false
		end
	end
	t.check("news ordered and complete", newsOk)
end
