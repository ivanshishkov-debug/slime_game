--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModuleLoader = require(ReplicatedStorage.Shared.Util.ModuleLoader)
local Fixtures = script.Parent.Parent:WaitForChild("Fixtures")
local CallLog = require(Fixtures:WaitForChild("CallLog")) :: { string }

return function(t)
	print("[TEST] ModuleLoader: 2 warnings below are [expected] (BrokenInitService, NotAModule)")
	local result = ModuleLoader.load(Fixtures:WaitForChild("LoaderModules"), "TestFixture")
	task.wait() -- дать Start-потокам отработать

	local expectedLog = { "Init:Alpha", "Init:Beta", "Start:Alpha", "Start:Beta" }
	t.check("call order", table.concat(CallLog, ",") == table.concat(expectedLog, ","), table.concat(CallLog, ","))
	t.check("Alpha loaded", result.modules.Alpha ~= nil)
	t.check("Beta loaded", result.modules.Beta ~= nil)
	t.check("BrokenInit excluded", result.modules.BrokenInit == nil)
	t.check(
		"failed list",
		table.find(result.failed, "BrokenInit") ~= nil and table.find(result.failed, "NotAModule") ~= nil,
		table.concat(result.failed, ",")
	)
	t.check("missing container is safe", next(ModuleLoader.load(nil, "TestFixture").modules) == nil)
end
