--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hop = require(ReplicatedStorage.Shared.Logic.Hop)

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-3
end

return function(t)
	local g = 196.2
	local v = Hop.velocity(Vector3.new(3, 5, 4), 10, 3, g)
	t.check("horizontal speed", near(Vector3.new(v.X, 0, v.Z).Magnitude, 10))
	t.check("vertical reaches height", near(v.Y * v.Y / (2 * g), 3))
	t.check("vertical-only hop", near(Hop.velocity(Vector3.zero, 10, 2, g).X, 0))

	local random = Random.new(42)
	local home = Vector3.zero
	local inside = Hop.wanderDirection(Vector3.new(5, 0, 0), home, 25, random)
	t.check("wander direction is flat unit", near(inside.Magnitude, 1) and near(inside.Y, 0))

	local pulledHome = true
	for _ = 1, 50 do
		local dir = Hop.wanderDirection(Vector3.new(30, 0, 0), home, 25, random)
		if dir.X >= 0 then
			pulledHome = false
		end
	end
	t.check("outside radius always heads home", pulledHome)
end
