--!strict
--[[
	DataController — клиентский кэш данных игрока. Источник истины — сервер (DataInit / DataDelta).

	API:
		DataController:Get() -> PlayerData?
		DataController:Observe(key, fn) -> Connection  -- fn(value) сразу (если загружено) и при каждом изменении ключа верхнего уровня
		DataController.Loaded / DataController.Changed (path, value)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local PathUtil = require(Shared:WaitForChild("Util"):WaitForChild("PathUtil"))

local DEBUG_LOG = RunService:IsStudio()

local DataController = {
	Name = "DataController",
	Loaded = Signal.new() :: Signal.Signal<Types.PlayerData>,
	Changed = Signal.new() :: Signal.Signal<{ string }, any>,
}

local data: Types.PlayerData? = nil

function DataController.Start(_self)
	Net.onClientEvent("DataInit", function(snapshot: Types.PlayerData)
		data = snapshot
		if DEBUG_LOG then
			print(`[SlimeWorld][Data] loaded, sparks = {snapshot.sparks}`)
		end
		DataController.Loaded:Fire(snapshot)
	end)

	Net.onClientEvent("DataDelta", function(path: { string }, value: any)
		if data == nil then
			return
		end
		if not PathUtil.set(data, path, value) then
			warn(`[SlimeWorld][Data] bad delta path {table.concat(path, ".")}`)
			return
		end
		if DEBUG_LOG then
			print(`[SlimeWorld][Data] {table.concat(path, ".")} = {value}`)
		end
		DataController.Changed:Fire(path, value)
	end)
end

function DataController.Get(_self): Types.PlayerData?
	return data
end

function DataController.Observe(_self, key: string, handler: (value: any) -> ()): Signal.Connection
	if data then
		task.spawn(handler, (data :: any)[key])
	else
		DataController.Loaded:Once(function(snapshot)
			handler((snapshot :: any)[key])
		end)
	end
	return DataController.Changed:Connect(function(path)
		if path[1] == key and data then
			handler((data :: any)[key])
		end
	end)
end

return DataController
