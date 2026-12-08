--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Guard = require(ReplicatedStorage.Shared.Util.Guard)

return function(t)
	t.check("number ok", Guard.number(5, 0, 10))
	t.check("number rejects NaN", not Guard.number(0 / 0))
	t.check("number rejects inf", not Guard.number(math.huge))
	t.check("number rejects string", not Guard.number("5"))
	t.check("number range", not Guard.number(11, 0, 10) and not Guard.number(-1, 0, 10))
	t.check("integer rejects fraction", not Guard.integer(1.5))
	t.check("integer ok", Guard.integer(3, 1, 8))
	t.check("string length", Guard.string("abc", 3) and not Guard.string("abcd", 3))
	t.check("boolean", Guard.boolean(false) and not Guard.boolean(nil))
	t.check("vector3 ok", Guard.vector3(Vector3.new(1, 0, 0), 2))
	t.check("vector3 rejects NaN", not Guard.vector3(Vector3.new(0 / 0, 0, 0)))
	t.check("vector3 magnitude", not Guard.vector3(Vector3.new(10, 0, 0), 2))
	t.check("vector3 rejects table", not Guard.vector3({ X = 1, Y = 1, Z = 1 }))
	t.check("oneOf", Guard.oneOf("mossbun", { mossbun = true }) and not Guard.oneOf("x", { mossbun = true }))
	t.check("oneOf nil", not Guard.oneOf(nil, { mossbun = true }))
	t.check("instanceOf", Guard.instanceOf(workspace, "Workspace") and not Guard.instanceOf("x", "Part"))
end
