--!strict
local CallLog = require(script.Parent.Parent.CallLog)

return {
	Name = "Beta",
	Init = function(_self)
		table.insert(CallLog, "Init:Beta")
	end,
	Start = function(_self)
		table.insert(CallLog, "Start:Beta")
	end,
}
