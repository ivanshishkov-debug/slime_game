--!strict
-- Точка входа сервера: загружает все модули из Server/Services.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ModuleLoader = require(Shared:WaitForChild("Util"):WaitForChild("ModuleLoader"))

local result = ModuleLoader.load(script.Parent:FindFirstChild("Services"), "Service")
-- Init всех сервисов завершён (Start идут в своих потоках) — тесты ждут этот флаг.
script.Parent:SetAttribute("ServicesReady", true)

local loadedCount = 0
for _ in result.modules do
	loadedCount += 1
end

print(`{Constants.LOG_PREFIX} Server started, version {Constants.GAME_VERSION}, services: {loadedCount}, failed: {#result.failed}`)
