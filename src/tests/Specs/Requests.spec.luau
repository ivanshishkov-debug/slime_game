--!strict
-- Requests — заказы рынка.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Requests = require(ReplicatedStorage.Shared.Logic.Requests)
local Items = require(ReplicatedStorage.Shared.Config.Items)

return function(t)
	local fresh = { mellowdex = {}, requests = {} }
	local pool0 = Requests.pool(fresh)
	t.check("empty Mellowdex → moss_dew fallback", #pool0 == 1 and pool0[1] == "moss_dew")

	local data = {
		mellowdex = { mossbun = { seen = true, caught = true }, fizzpip = { seen = true, caught = true }, thornback = { seen = true, caught = false } },
		requests = {},
	}
	local pool = Requests.pool(data)
	t.check("pool = resources of caught species only", #pool == 2 and table.find(pool, "moss_dew") ~= nil and table.find(pool, "fizz_crystal") ~= nil)

	local rng = Random.new(1)
	local list = Requests.fill(data, rng)
	t.check("fill up to SLOTS", #list == Requests.SLOTS)
	local valid = true
	for _, r in list do
		local price = Items[r.itemId].basePrice :: number
		if r.count < 2 or r.count > 10 or r.reward <= price * r.count then
			valid = false
		end
	end
	t.check("count in range and reward beats plain selling", valid)
	t.check("different items while pool allows", list[1].itemId ~= list[2].itemId)

	local bubbles = {
		{ kind = "item", itemId = "moss_dew", count = 3 },
		{ kind = "creature", speciesId = "mossbun", hunger = 0 },
		{ kind = "item", itemId = "moss_dew", count = 4 },
		{ kind = "empty" },
	}
	t.check("countIn sums stacks", Requests.countIn(bubbles, "moss_dew") == 7)
	t.check("take fails when not enough", Requests.take(bubbles, "moss_dew", 8) == nil)
	local after = Requests.take(bubbles, "moss_dew", 5)
	t.check("take empties first stack", after ~= nil and after[1].kind == "empty")
	t.check("take leaves remainder", after ~= nil and after[3].count == 2)
	t.check("take keeps creatures", after ~= nil and after[2].kind == "creature")
	t.check("take does not mutate input", bubbles[1].count == 3)
end
