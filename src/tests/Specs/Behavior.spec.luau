--!strict
-- Behavior (реакция диких Меллоу на игрока) и вариант shimmer в пузырях.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Behavior = require(ReplicatedStorage.Shared.Logic.Behavior)
local Bubbles = require(ReplicatedStorage.Shared.Logic.Bubbles)
local Species = require(ReplicatedStorage.Shared.Config.Species)

return function(t)
	local fizzpip, mossbun = Species.fizzpip, Species.mossbun

	t.check("fizzpip flees a close player", (Behavior.react(fizzpip, nil, 10)) == "flee")
	t.check("fizzpip ignores a far player", (Behavior.react(fizzpip, nil, 30)) == nil)
	t.check("mossbun is curious", (Behavior.react(mossbun, nil, 12)) == "approach")
	t.check("curious creature stops near the player", (Behavior.react(mossbun, nil, 3)) == nil)
	t.check("shimmer always flees", (Behavior.react(mossbun, "shimmer", 12)) == "flee")
	local _, speed = Behavior.react(mossbun, "shimmer", 12)
	t.check("shimmer flees fast", speed >= Behavior.SHIMMER_SPEED)

	local away = Behavior.fleeDirection(Vector3.new(10, 0, 0), Vector3.zero, 0)
	t.check("flee direction points away from threat", away:Dot(Vector3.xAxis) > 0.99)
	t.check("flee direction is horizontal", math.abs(away.Y) < 1e-6)

	local bubbles = { { kind = "empty" }, { kind = "empty" } } :: any
	local inserted = Bubbles.withInserted(bubbles, 2, { kind = "creature", speciesId = "mossbun", hunger = 5, variant = "shimmer" } :: any, 10)
	t.check("variant stored in bubble", inserted ~= nil and (inserted[1] :: any).variant == "shimmer")
	local _, taken = Bubbles.withTaken(inserted :: any, 1)
	t.check("variant survives release", taken ~= nil and (taken :: any).variant == "shimmer")
	local decoded = Bubbles.decode(Bubbles.encode(inserted :: any))
	t.check("encoded creature decodes", (decoded[1] :: any).speciesId == "mossbun")
	t.check("encoded variant decodes", (decoded[1] :: any).variant == "shimmer")
	local plain = Bubbles.decode("c:fizzpip;i:sunberry:3;")
	t.check("plain creature has no variant", (plain[1] :: any).kind == "creature" and (plain[1] :: any).variant == nil)
	t.check("items still decode", (plain[2] :: any).count == 3)
end
