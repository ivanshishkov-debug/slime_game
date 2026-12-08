--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

return function(t)
	local signal = Signal.new() :: any

	local received: { number } = {}
	local connection = signal:Connect(function(value: number)
		table.insert(received, value)
	end)
	local onceCount = 0
	signal:Once(function()
		onceCount += 1
	end)

	signal:Fire(1)
	signal:Fire(2)
	t.check("Connect receives all fires", #received == 2 and received[1] == 1 and received[2] == 2)
	t.check("Once fires exactly once", onceCount == 1, tostring(onceCount))

	connection:Disconnect()
	signal:Fire(3)
	t.check("Disconnect stops delivery", #received == 2)
	t.check("Connected flag cleared", connection.Connected == false)

	task.delay(0, function()
		signal:Fire("a", 42)
	end)
	local a, b = signal:Wait()
	t.check("Wait returns fired args", a == "a" and b == 42)

	local errored = false
	signal:Connect(function()
		error("[expected] handler error")
	end)
	signal:Connect(function()
		errored = true
	end)
	signal:Fire()
	t.check("error in one handler does not block others", errored)
	signal:DisconnectAll()
end
