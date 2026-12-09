--!strict
--[[
	SettingsService — настройки игрока из окна Settings: SettingsUpdate(music, sfx), значения 0..1.
	Клиент применяет громкость сразу и шлёт изменения с задержкой (не чаще ~2 раз в секунду).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)

local DataService = require(script.Parent.DataService)

local SettingsService = {
	Name = "SettingsService",
}

local function volume(value: unknown): boolean
	return Guard.number(value, 0, 1)
end

function SettingsService.Start(_self)
	Net.onServerEvent("SettingsUpdate", { volume, volume }, { perSecond = 3, burst = 6 }, function(player: Player, music: number, sfx: number)
		DataService:Update(player, { "settings" }, function()
			return { music = music, sfx = sfx }
		end)
	end)
end

return SettingsService
