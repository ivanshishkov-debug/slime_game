--!strict
local CallLog = require(script.Parent.Parent.CallLog)

return {
	Name = "Alpha",
	Init = function(_self)
		table.insert(CallLog, "Init:Alpha")
	end,
	Start = function(_self)
		table.insert(CallLog, "Start:Alpha")
	end,
}
