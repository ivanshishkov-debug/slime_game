--!strict
-- Намеренно падает в Init: не должен получить Start и не должен мешать остальным.
local CallLog = require(script.Parent.Parent.CallLog)

return {
	Name = "BrokenInit",
	Init = function(_self)
		error("intentional test failure")
	end,
	Start = function(_self)
		table.insert(CallLog, "Start:BrokenInit")
	end,
}
