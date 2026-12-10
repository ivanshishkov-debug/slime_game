--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bubbles = require(ReplicatedStorage.Shared.Logic.Bubbles)

local function empty(n: number): { any }
	local result = {}
	for i = 1, n do
		result[i] = { kind = "empty" }
	end
	return result
end

return function(t)
	local start = empty(4)
	local withCreature, slot = Bubbles.withInserted(start, 4, { kind = "creature", speciesId = "mossbun", hunger = 10 }, 20)
	t.check("creature goes to first empty", withCreature ~= nil and slot == 1 and (withCreature :: any)[1].speciesId == "mossbun")
	t.check("input not mutated", start[1].kind == "empty")

	local b = withCreature :: any
	local s
	b, s = Bubbles.withInserted(b, 4, { kind = "item", itemId = "sunberry" }, 20)
	t.check("item to next empty", s == 2 and b[2].count == 1)
	b, s = Bubbles.withInserted(b, 4, { kind = "item", itemId = "sunberry" }, 20)
	t.check("same item stacks", s == 2 and b[2].count == 2)
	b, s = Bubbles.withInserted(b, 4, { kind = "item", itemId = "rootbulb" }, 20)
	t.check("other item new slot", s == 3)

	local full = b
	full[2].count = 20
	local overflow, overflowSlot = Bubbles.withInserted(full, 4, { kind = "item", itemId = "sunberry" }, 20)
	t.check("full stack overflows to empty slot", overflow ~= nil and overflowSlot == 4)

	local capped = Bubbles.withInserted(empty(8), 0, { kind = "item", itemId = "sunberry" }, 20)
	t.check("capacity limits slots", capped == nil)
	local packed = { { kind = "creature", speciesId = "a", hunger = 0 }, { kind = "creature", speciesId = "b", hunger = 0 } }
	t.check("no space returns nil", Bubbles.withInserted(packed, 2, { kind = "creature", speciesId = "c", hunger = 0 }, 20) == nil)

	local afterTake, taken = Bubbles.withTaken(b, 2)
	t.check("take one from stack", taken ~= nil and (taken :: any).itemId == "sunberry" and (afterTake :: any)[2].count == 19)
	local afterCreature, creature = Bubbles.withTaken(b, 1)
	t.check("take creature empties slot", creature ~= nil and (creature :: any).hunger == 10 and (afterCreature :: any)[1].kind == "empty")
	t.check("take empty slot is nil", Bubbles.withTaken(empty(4), 3) == nil)
	t.check("take out of range is nil", Bubbles.withTaken(empty(4), 9) == nil)

	local encoded = Bubbles.encode(b)
	t.check("encode", encoded == "c:mossbun;i:sunberry:20;i:rootbulb:1;", encoded)
	local decoded = Bubbles.decode(encoded) :: any
	t.check("decode roundtrip", #decoded == 4 and decoded[1].speciesId == "mossbun" and decoded[2].count == 20 and decoded[4].kind == "empty")

	-- Сумка для слаймов
	local bag = Bubbles.bagInserted({}, 2, { kind = "creature", speciesId = "mossbun", hunger = 3 }) :: any
	t.check("bag insert", bag ~= nil and #bag == 1 and bag[1].speciesId == "mossbun")
	bag = Bubbles.bagInserted(bag, 2, { kind = "creature", speciesId = "zipling", hunger = 0, variant = "shimmer" }) :: any
	t.check("bag full is nil", Bubbles.bagInserted(bag, 2, { kind = "creature", speciesId = "mossbun", hunger = 0 }) == nil)
	t.check("bag rejects items", Bubbles.bagInserted({}, 5, { kind = "item", itemId = "sunberry" }) == nil)
	local rest, taken = Bubbles.bagTaken(bag, 1)
	t.check("bag take shifts", rest ~= nil and #rest == 1 and (rest :: any)[1].speciesId == "zipling" and taken ~= nil and (taken :: any).speciesId == "mossbun")
	t.check("bag take keeps input", #bag == 2)
	t.check("bag take out of range", Bubbles.bagTaken(bag, 5) == nil)
end
