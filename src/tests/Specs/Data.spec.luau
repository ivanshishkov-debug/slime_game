--!strict
-- Надёжность данных (PROMPT 08): Sanitize, миграция v6 → v7, доход за отсутствие, полнота списков Rebirth.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Rebirth = require(Shared.Logic.Rebirth)
local Offline = require(Shared.Logic.Offline)
local Gameplay = require(Shared.Config.Gameplay)
local Harmony = require(Shared.Logic.Harmony)
local Migrations = require(ServerScriptService.Server.Data.Migrations)
local Sanitize = require(ServerScriptService.Server.Data.Sanitize)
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
	-- ===== Перерождение: ни одно поле не забыто =====
	local listed = {}
	local twice = {}
	for _, list in { Rebirth.KEEP, Rebirth.RESET } do
		for _, key in list do
			if listed[key] then
				table.insert(twice, key)
			end
			listed[key] = true
		end
	end
	local forgotten = {}
	for key in Template :: any do
		if key ~= "rebirths" and not listed[key] then
			table.insert(forgotten, key)
		end
	end
	t.check("every profile field is KEEP or RESET", #forgotten == 0, table.concat(forgotten, ", "))
	t.check("no field in both lists", #twice == 0, table.concat(twice, ", "))

	local veteran = deepCopy(Template)
	veteran.sparks = 1e6
	veteran.unlockedZones.gloomwood = true
	veteran.exploration.relics.kiln_key = true
	veteran.exploration.bosses.mirebell = { wins = 3, last = 5 }
	veteran.materials.glimmer_ore = 7
	veteran.daily.streak = 6
	veteran.achievements.catcher = 2
	local after = Rebirth.apply(veteran, Template)
	t.check("rebirth keeps relics, bosses, materials", after.exploration.relics.kiln_key and after.exploration.bosses.mirebell.wins == 3 and after.materials.glimmer_ore == 7)
	t.check("rebirth keeps streak and achievements", after.daily.streak == 6 and after.achievements.catcher == 2)

	-- ===== Sanitize =====
	local clean = deepCopy(Template)
	t.check("clean profile is untouched", #Sanitize.run(clean, Template) == 0)

	local broken = deepCopy(Template)
	broken.sparks = 0 / 0
	broken.stats.sold = -5
	broken.vacuums.equipped = "ghost"
	broken.skins.equipped = "nope"
	broken.bubbles[1] = { kind = "item", itemId = "deleted_item", count = 3 }
	broken.bubbles[2] = { kind = "item", itemId = "moss_dew", count = 4 }
	broken.slimeBag = { { kind = "creature", speciesId = "mossbun", hunger = 0 / 0 }, { kind = "creature", speciesId = "unicorn", hunger = 1 } }
	broken.ranch.corrals[1].creatures = { { speciesId = "pebblet", hunger = 5 }, "junk" }
	broken.ranch.corrals[1].drops = { moss_dew = 3, ghost = 9 }
	broken.ranch.corrals[1].collector = nil
	broken.requests = { { itemId = "ghost", count = 2, reward = 5 }, { itemId = "moss_dew", count = 2, reward = 5 } }
	broken.daily = "oops"
	local fixes = Sanitize.run(broken, Template)
	t.check("repairs are reported", #fixes > 0)
	t.check("NaN sparks → default", broken.sparks == Template.sparks)
	t.check("negative stat → default", broken.stats.sold == 0)
	t.check("unknown vacuum and skin → starter", broken.vacuums.equipped == "breeze" and broken.skins.equipped == "graphite")
	t.check("unknown item slot emptied, good one kept", broken.bubbles[1].kind == "empty" and (broken.bubbles[2] :: any).count == 4)
	t.check("bag keeps known creature, fixes hunger", #broken.slimeBag == 1 and broken.slimeBag[1].hunger == 0)
	t.check("corral keeps known creature", #broken.ranch.corrals[1].creatures == 1)
	t.check("corral drops cleaned", broken.ranch.corrals[1].drops.moss_dew == 3 and broken.ranch.corrals[1].drops.ghost == nil)
	t.check("new corral field added inside array", broken.ranch.corrals[1].collector == false)
	t.check("bad order removed", #broken.requests == 1)
	t.check("wrong type replaced by template", type(broken.daily) == "table")
	t.check("second run finds nothing", #Sanitize.run(broken, Template) == 0)

	-- ===== Миграция v6 → v7 =====
	local old = deepCopy(Template)
	old.schemaVersion = 6
	old.achievements = nil
	old.stats = { caught = 4, sold = 2, earned = 50, requests = 0 }
	old.exploration.chests = { m_wreck = 5, m_picnic = 6 }
	old.exploration.bosses = { mirebell = { wins = 3, last = 0 }, slagback = { wins = 1, last = 0 } }
	old.mellowdex = { gnashling = { seen = true, defeated = 4 } }
	old.settings.graphics = "High"
	local ok = Migrations.run(old)
	t.check("v6 → v7 runs", ok and old.schemaVersion == Migrations.CURRENT_VERSION)
	t.check("counters restored from saved progress", old.stats.chests == 2 and old.stats.bosses == 4 and old.stats.defeated == 4 and old.stats.caught == 4)
	t.check("old default graphics → Auto", old.settings.graphics == "Auto")

	-- ===== Доход загона за отсутствие =====
	local function corral(props: any): any
		local c = deepCopy(Template.ranch.corrals[1])
		c.feeder, c.collector = true, true
		c.feederStock = { itemId = "rootbulb", count = 30 }
		for _ = 1, 4 do
			table.insert(c.creatures, { speciesId = "mossbun", hunger = 0 })
		end
		for key, value in props do
			c[key] = value
		end
		return c
	end
	local night = 8 * 3600
	local result = Offline.simulate(corral({}), night, "Content")
	t.check("offline: feeder eaten, drops gathered", result.eaten > 0 and result.gained > 0)
	t.check("offline: favourite food doubles drops", result.drops.moss_dew == result.gained and result.gained <= result.eaten * Gameplay.Creature.FAVORITE_FOOD_DROPS)
	t.check("offline: collector limit holds", Offline.total(result.drops) <= Gameplay.Corral.DROPS_LIMIT)
	t.check("offline: food adds up", result.eaten + result.stock.count == 30)
	local original = corral({})
	Offline.simulate(original, night, "Content")
	t.check("offline: input not mutated", original.feederStock.count == 30 and next(original.drops) == nil)
	t.check("offline: week is no better than the cap", Offline.simulate(corral({}), 7 * 86400, "Content").gained == result.gained)
	t.check("offline: nothing without collector", Offline.simulate(corral({ collector = false }), night, "Content").gained == 0)
	t.check("offline: nothing without feeder", Offline.simulate(corral({ feeder = false }), night, "Content").gained == 0)
	t.check("offline: nothing when Grumpy", Offline.simulate(corral({}), night, "Grumpy").eaten == 0)
	t.check("offline: nothing for a quick rejoin", Offline.simulate(corral({}), 60, "Content").gained == 0)
	t.check("offline: wrong food is not eaten", Offline.simulate(corral({ feederStock = { itemId = "sunberry", count = 30 } }), night, "Content").eaten == 0)
	t.check("offline: Happy beats Content", Offline.simulate(corral({ feederStock = { itemId = "rootbulb", count = 10 } }), night, "Happy").gained > Offline.simulate(corral({ feederStock = { itemId = "rootbulb", count = 10 } }), night, "Content").gained)

	-- ===== Гармония: слагаемые сходятся с итогом =====
	local members = {}
	for _, id in { "mossbun", "mossbun", "fizzpip", "puddlepuff" } do
		table.insert(members, { speciesId = id, hunger = 0 })
	end
	local sum = 50
	for _, part in Harmony.breakdown(members, 2) do
		sum += part.delta
	end
	t.check("harmony breakdown adds up", math.clamp(math.floor(sum + 0.5), 0, 100) == (Harmony.compute(members, 2)))
end
