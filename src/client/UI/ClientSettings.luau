--!strict
--[[
	ClientSettings — текущие настройки на клиенте (data.settings + значения по умолчанию из Config/Settings).
	Читают эффекты и интерфейс: ClientSettings.get(key), particleScale() (0 / 0.4 / 1), motion() (bool).
	Changed: Signal<key, value> — SettingsController вызывает set() при изменении в окне и при загрузке данных.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared:WaitForChild("Config"):WaitForChild("Settings"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local ClientSettings = {
	Changed = Signal.new() :: Signal.Signal<string, any>,
}

local values: { [string]: any } = Settings.defaults()

-- Качество «Auto»: телефоны начинают с Medium; PerformanceController понижает при низком FPS.
local LEVELS = { "Low", "Medium", "High" }
local autoLevel = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 2 else 3

-- Действующий уровень графики: выбранный игроком или подобранный.
function ClientSettings.graphicsLevel(): string
	local chosen = values.graphics
	return if chosen == "Auto" or chosen == nil then LEVELS[autoLevel] else chosen
end

function ClientSettings.lowerAuto()
	if autoLevel > 1 then
		autoLevel -= 1
		ClientSettings.Changed:Fire("graphics", values.graphics)
	end
end

function ClientSettings.get(key: string): any
	return values[key]
end

function ClientSettings.all(): { [string]: any }
	return values
end

function ClientSettings.set(key: string, value: any)
	if values[key] == value then
		return
	end
	values[key] = value
	ClientSettings.Changed:Fire(key, value)
end

function ClientSettings.particleScale(): number
	local p = values.particles
	return if p == "Off" then 0 elseif p == "Reduced" then 0.4 else 1
end

function ClientSettings.motion(): boolean
	return values.motion ~= false
end

return ClientSettings
