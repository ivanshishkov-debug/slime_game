--!strict
--[[
	MusicController — фоновая музыка: своя дорожка у каждой зоны (AmbienceController:GetZone),
	ночью (Lighting.ClockTime, ведёт DayNightService) — спокойная ночная. Смена — плавное перекрёстное затухание.
	Дорожки и громкость — Config/Sounds (music_*), общая громкость — группа Music (data.settings.music).
]]

local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))
local Sounds = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))
local AmbienceController = require(script.Parent.AmbienceController)

local CHECK_INTERVAL = 1
local FADE_SECONDS = 2.5
local NIGHT_FROM = 19 -- ClockTime
local NIGHT_TO = 6

local MusicController = {
	Name = "MusicController",
}

local currentName = ""
local currentSound: Sound? = nil

local function isNight(): boolean
	local t = Lighting.ClockTime
	return t >= NIGHT_FROM or t < NIGHT_TO
end

local function trackFor(zone: string): string
	if zone == "" then
		return ""
	end
	-- В Gloomwood и Ember Reach своя музыка и ночью; ночная дорожка — для луга и хаба.
	if zone == "meadow" and isNight() then
		return "music_night"
	end
	return `music_{zone}`
end

local function switchTo(name: string)
	if name == currentName or Sounds[name] == nil then
		return
	end
	currentName = name
	local old = currentSound
	if old then
		Sfx.fade(old, 0, FADE_SECONDS)
		task.delay(FADE_SECONDS + 0.1, function()
			old:Destroy()
		end)
	end
	local sound = Sfx.loop(name, SoundService)
	if sound then
		sound.Volume = 0
		Sfx.fade(sound, Sounds[name].volume, FADE_SECONDS)
	end
	currentSound = sound
end

function MusicController.Start(_self)
	task.spawn(function()
		while true do
			switchTo(trackFor(AmbienceController:GetZone()))
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return MusicController
