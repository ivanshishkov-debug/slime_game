--!strict
-- Rebirth — перерождение ранчо.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rebirth = require(ReplicatedStorage.Shared.Logic.Rebirth)

return function(t)
	t.check("cost grows", Rebirth.cost(0) == 15000 and Rebirth.cost(1) > Rebirth.cost(0) and Rebirth.cost(2) > Rebirth.cost(1))
	t.check("cost rounded to 100", Rebirth.cost(3) % 100 == 0)
	t.check("multiplier 1 / 1.25 / 1.5", Rebirth.multiplier(0) == 1 and Rebirth.multiplier(1) == 1.25 and Rebirth.multiplier(2) == 1.5)
	t.check("multiplier nil → 1", Rebirth.multiplier(nil) == 1)

	local template = {
		schemaVersion = 1,
		sparks = 0,
		upgrades = {},
		unlockedZones = { hub = true, plots = true, mossmeadow = true },
		ranch = { corrals = { { level = 1, creatures = {} } } },
		mellowdex = {},
		lanterns = {},
		stats = { caught = 0 },
		settings = { music = 0.5 },
		guideStep = 1,
		bubbles = { { kind = "empty" } },
		requests = {},
	}
	local data = {
		schemaVersion = 1,
		sparks = 20000,
		upgrades = { gate_gloomwood = 1, corral_2 = 1 },
		unlockedZones = { hub = true, plots = true, mossmeadow = true, gloomwood = true },
		ranch = { corrals = { { level = 2, creatures = { { speciesId = "mossbun" } } }, { level = 1, creatures = {} } } },
		mellowdex = { mossbun = { seen = true, caught = true } },
		lanterns = { a = true },
		stats = { caught = 40 },
		settings = { music = 0.1 },
		guideStep = 5,
		bubbles = { { kind = "item", itemId = "moss_dew", count = 3 } },
		requests = { { itemId = "moss_dew", count = 3, reward = 50 } },
	}
	local ok = Rebirth.check(data)
	t.check("check ok with gloomwood and enough sparks", ok)
	local poor = table.clone(data)
	poor.sparks = 100
	t.check("check fails without sparks", not (Rebirth.check(poor)))
	local early = table.clone(data)
	early.unlockedZones = { mossmeadow = true }
	t.check("check fails without gloomwood", not (Rebirth.check(early)))

	local after = Rebirth.apply(data, template)
	t.check("rebirths +1", after.rebirths == 1)
	t.check("sparks and upgrades reset", after.sparks == 0 and next(after.upgrades) == nil)
	t.check("zones and corrals reset", after.unlockedZones.gloomwood == nil and #after.ranch.corrals == 1)
	t.check("bubbles and requests reset", after.bubbles[1].kind == "empty" and #after.requests == 0)
	t.check("mellowdex, stats, settings kept", after.mellowdex.mossbun.caught and after.stats.caught == 40 and after.settings.music == 0.1)
	t.check("input and template not mutated", data.sparks == 20000 and template.sparks == 0 and after.mellowdex ~= data.mellowdex)
	t.check("second rebirth counts", Rebirth.apply(after, template).rebirths == 2)
end
