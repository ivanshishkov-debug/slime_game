--!strict
local ServerScriptService = game:GetService("ServerScriptService")

local Migrations = require(ServerScriptService.Server.Data.Migrations)
local Template = require(ServerScriptService.Server.Data.Template) :: any

return function(t)
	local steps = {
		[1] = function(data)
			data.renamed = data.old
			data.old = nil
		end,
		[2] = function(data)
			data.added = true
		end,
	}

	local data: { [string]: any } = { schemaVersion = 1, old = "x" }
	local ok = Migrations.run(data, steps, 3)
	t.check("runs all steps", ok and data.schemaVersion == 3 and data.renamed == "x" and data.old == nil and data.added == true)

	local current: { [string]: any } = { schemaVersion = 3 }
	t.check("current version untouched", (Migrations.run(current, steps, 3)) and current.schemaVersion == 3)

	local newer: { [string]: any } = { schemaVersion = 4 }
	t.check("newer version rejected", not (Migrations.run(newer, steps, 3)) and newer.schemaVersion == 4)

	t.check("missing step rejected", not (Migrations.run({ schemaVersion = 1 }, {}, 2)))
	t.check("missing version rejected", not (Migrations.run({}, steps, 3)))
	t.check("template at current version", Template.schemaVersion == Migrations.CURRENT_VERSION)
	t.check("template bubbles match capacity", #Template.bubbles == Template.wandCapacity)
	t.check("template has empty slime bag", type(Template.slimeBag) == "table" and #Template.slimeBag == 0)

	-- v4 → v5: существа из пузырей переезжают в сумку.
	local old: { [string]: any } = {
		schemaVersion = 4,
		bubbles = { { kind = "creature", speciesId = "mossbun", hunger = 4 }, { kind = "item", itemId = "sunberry", count = 2 } },
	}
	Migrations.STEPS[4](old)
	t.check("v5 moves creatures to bag", #old.slimeBag == 1 and old.slimeBag[1].speciesId == "mossbun" and old.bubbles[1].kind == "empty" and old.bubbles[2].count == 2)
end
