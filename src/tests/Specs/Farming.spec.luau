--!strict
-- Harmony, Market, Shop — чистая логика фермы и экономики.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logic = ReplicatedStorage.Shared.Logic
local Harmony = require(Logic.Harmony)
local Market = require(Logic.Market)
local Shop = require(Logic.Shop)

local function members(list: { string }, hunger: number?): { any }
	local result = {}
	for _, id in list do
		table.insert(result, { speciesId = id, hunger = hunger or 0 })
	end
	return result
end

local function newData(): any
	return {
		sparks = 0,
		wandCapacity = 4,
		vacuums = { owned = { breeze = true }, equipped = "breeze" },
		upgrades = {},
		unlockedZones = { mossmeadow = true },
		mellowdex = {},
		ranch = { corrals = { { level = 1, feeder = false, highWalls = false, creatures = {} } } },
	}
end

return function(t)
	-- Harmony
	local emptyValue, emptyMood = Harmony.compute({}, 6)
	t.check("empty corral is Content", emptyValue == 50 and emptyMood == "Content")

	local twoMoss = Harmony.compute(members({ "mossbun", "mossbun" }), 6)
	t.check("social pair + fed → Happy range", twoMoss == 50 + 12 + 15)

	local hungryMoss = Harmony.compute(members({ "mossbun", "mossbun" }, 90), 6)
	t.check("hungry loses fed bonus", hungryMoss == 62)

	local badValue, badMood = Harmony.compute(members({ "fizzpip", "puddlepuff", "thornback" }, 90), 6)
	t.check("three dislike pairs are Grumpy", badValue == 0 and badMood == "Grumpy")

	local crowd = Harmony.compute(members({ "mossbun", "mossbun", "mossbun", "mossbun", "mossbun", "mossbun", "mossbun", "mossbun" }), 6)
	t.check("crowding penalty", crowd == 50 + 12 + 15 - 10)

	local loners = Harmony.compute(members({ "thornback", "thornback" }), 6)
	t.check("loner bonus", loners == 50 + 15 + 20)
	local tooMany = Harmony.compute(members({ "thornback", "thornback", "thornback", "thornback", "thornback" }), 6)
	t.check("loner penalty over limit", tooMany == 50 + 15 - 20)

	local chordMembers = members({ "mossbun", "mossbun", "puddlepuff", "puddlepuff" })
	local _, chordMood = Harmony.compute(chordMembers, 6)
	t.check("chord pair is Happy", chordMood == "Happy")
	t.check("chord available", Harmony.chordFor(chordMembers, "Happy") == "dewdrop_chord")
	t.check("no chord when Content", Harmony.chordFor(chordMembers, "Content") == nil)
	t.check("no chord with one each", Harmony.chordFor(members({ "mossbun", "puddlepuff" }), "Happy") == nil)

	-- Market
	t.check("price rounds", Market.price(8, 1, 1) == 8 and Market.price(10, 0.95, 1) == 10)
	t.check("price at least 1", Market.price(1, 0.4, 0.85) == 1)
	t.check("sale lowers demand", Market.afterSale(1, 10) < 1)
	t.check("demand floor", Market.afterSale(0.41, 100) == 0.4)
	t.check("recover moves toward 1", Market.recover(0.5) > 0.5 and Market.recover(0.5) < 1)
	local mod = Market.dailyMod(20000, "moss_dew")
	t.check("daily mod in range", mod >= 0.85 and mod <= 1.15)
	t.check("daily mod deterministic", mod == Market.dailyMod(20000, "moss_dew"))

	-- Shop
	local data = newData()
	local ok, reason = Shop.check(data, "corral_2", 0)
	t.check("no sparks", not ok and reason == "Not enough Sparks")
	data.sparks = 10000
	t.check("can buy corral 2", (Shop.check(data, "corral_2", 0)))
	t.check("corral 3 needs corral 2", not (Shop.check(data, "corral_3", 0)))
	t.check("per-corral needs index", not (Shop.check(data, "auto_feeder", 0)))
	t.check("per-corral with index", (Shop.check(data, "auto_feeder", 1)))
	data.ranch.corrals[1].feeder = true
	local _, ownedReason = Shop.check(data, "auto_feeder", 1)
	t.check("feeder owned", ownedReason == "Already owned")
	data.wandCapacity = 6
	t.check("gate needs species", not (Shop.check(data, "gate_gloomwood", 0)))
	data.mellowdex = { mossbun = { caught = true }, fizzpip = { caught = true }, puddlepuff = { caught = true } }
	local _, needVacuum = Shop.check(data, "gate_gloomwood", 0)
	t.check("gate needs the 5th vacuum", needVacuum ~= nil and string.find(needVacuum, "Aether") ~= nil, needVacuum)
	data.vacuums.owned.aether = true
	t.check("gate after 3 species and Aether", (Shop.check(data, "gate_gloomwood", 0)))

	-- Vacuums
	t.check("vacuum: skip a tier refused", not (Shop.checkVacuum(data, "cyclone")))
	t.check("vacuum: next tier ok", (Shop.checkVacuum(data, "gust")))
	t.check("vacuum: starter already owned", not (Shop.checkVacuum(data, "breeze")))
	t.check("vacuum: zone tier needs zone", not (Shop.checkVacuum({ sparks = 1e9, vacuums = { owned = { aether = true } }, unlockedZones = {} }, "nova")))
	t.check("unknown item", not (Shop.check(data, "nope", 0)))
end
