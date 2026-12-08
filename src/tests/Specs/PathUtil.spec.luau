--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PathUtil = require(ReplicatedStorage.Shared.Util.PathUtil)

return function(t)
	local root = { sparks = 5, ranch = { corrals = { { level = 1 } } } }
	t.check("get top-level", PathUtil.get(root, { "sparks" }) == 5)
	t.check("get nested array by string index", PathUtil.get(root, { "ranch", "corrals", "1", "level" }) == 1)
	t.check("get missing returns nil", PathUtil.get(root, { "nope", "x" }) == nil)
	t.check("set top-level", PathUtil.set(root, { "sparks" }, 10) and root.sparks == 10)
	t.check("set nested", PathUtil.set(root, { "ranch", "corrals", "1", "level" }, 2) and root.ranch.corrals[1].level == 2)
	t.check("set into missing parent fails", not PathUtil.set(root, { "missing", "x" }, 1))
	t.check("empty path fails", not PathUtil.set(root, {}, 1))
end
