--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AimMath = require(ReplicatedStorage.Shared.Logic.AimMath)

return function(t)
	local origin = Vector3.zero
	local forward = Vector3.new(0, 0, -1)
	local candidates = {
		{ position = Vector3.new(0, 0, -10), ref = "center" },
		{ position = Vector3.new(1, 0, -10), ref = "slightly_right" }, -- ~5.7°
		{ position = Vector3.new(5, 0, -10), ref = "wide" }, -- ~26.6°
		{ position = Vector3.new(0, 0, -50), ref = "far" },
		{ position = Vector3.new(0, 0, 10), ref = "behind" },
	}

	local narrow = AimMath.rank(origin, forward, origin, candidates, 6, 28)
	t.check("narrow cone keeps 2", #narrow == 2, tostring(#narrow))
	t.check("best is center", narrow[1] and narrow[1].ref == "center")
	t.check("second is slightly_right", narrow[2] and narrow[2].ref == "slightly_right")

	local wide = AimMath.rank(origin, forward, origin, candidates, 30, 28)
	t.check("wide cone includes wide", #wide == 3)
	t.check("out of range excluded", table.find((function()
		local refs = {}
		for _, c in wide do
			table.insert(refs, c.ref)
		end
		return refs
	end)(), "far") == nil)

	local fromPlayer = AimMath.rank(origin, forward, Vector3.new(0, 0, -40), candidates, 6, 28)
	t.check("range measured from player", fromPlayer[1] and fromPlayer[1].ref == "far")
	t.check("non-unit direction ok", #AimMath.rank(origin, forward * 5, origin, candidates, 6, 28) == 2)
	t.check("empty candidates", #AimMath.rank(origin, forward, origin, {}, 6, 28) == 0)
end
