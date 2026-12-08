--!strict
-- Точка входа клиента: загружает все модули из Client/Controllers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ModuleLoader = require(Shared:WaitForChild("Util"):WaitForChild("ModuleLoader"))

local result = ModuleLoader.load(script.Parent:FindFirstChild("Controllers"), "Controller")

local loadedCount = 0
for _ in result.modules do
	loadedCount += 1
end

print(`{Constants.LOG_PREFIX} Client started, version {Constants.GAME_VERSION}, controllers: {loadedCount}, failed: {#result.failed}`)
