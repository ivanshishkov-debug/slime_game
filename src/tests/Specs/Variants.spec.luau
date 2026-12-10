--!strict
-- Редкие варианты: броски, суммарный шанс, поведение.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local Species = require(ReplicatedStorage.Shared.Config.Species)
local Behavior = require(ReplicatedStorage.Shared.Logic.Behavior)

return function(t)
	local total = 0
	for _, id in Variants.ORDER do
		local def = Variants.defs[id]
		t.check(`variant {id} defined`, def ~= nil and def.id == id)
		total += def.chance
		t.check(`variant {id} produce >= 2`, def.produce >= 2)
	end
	t.check("rare total chance 2..6%", total >= 0.02 and total <= 0.06, tostring(total))
	t.check("roll 0 gives rarest (rainbow)", Variants.roll(0) == "rainbow")
	t.check("roll 0.5 gives nothing", Variants.roll(0.5) == nil)
	t.check("roll just below total gives shimmer", Variants.roll(total - 1e-6) == "shimmer")
	t.check("get(nil) is nil", Variants.get(nil) == nil)

	local sproutling = Species.sproutling
	t.check("swift always flees", (Behavior.react(sproutling, "swift", 15)) == "flee")
	t.check("giant keeps species temperament (curious)", (Behavior.react(sproutling, "giant", 12)) == "approach")

	local meadow = 0
	for _, def in Species do
		if def.zoneId == "mossmeadow" and not def.hostile then -- агрессивный Gnashling — отдельно (HostileService)
			meadow += 1
		end
	end
	t.check("mossmeadow has 13 friendly species", meadow == 13, tostring(meadow)) -- PROMPT 05: + Cloverkin
end
