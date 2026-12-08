--!strict
--[[
	DayNightService — мягкая смена дня и ночи (сервер ведёт Lighting.ClockTime, клиенты получают его репликацией).
	Цикл CYCLE_SECONDS: день (06:00–18:30) занимает DAY_SHARE цикла, ночь — остаток и проходит быстрее.
	Ночь «светлая»: голубоватый OutdoorAmbient держит мир читаемым, фонари и светящиеся грибы становятся заметны.
	Атрибут workspace.IsNight (bool) — для будущих ночных видов (Glimmerwisp) и UI.

	API:
		DayNightService:SetClock(hours)   -- перемотка (dev-команда «time»)
]]

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local CYCLE_SECONDS = 16 * 60
local DAY_SHARE = 0.78
local DAY_START, DAY_END = 6, 18.5
local TICK = 0.5
local START_CLOCK = 10

local DAY_AMBIENT = Color3.fromHex("A7ADB8")
local NIGHT_AMBIENT = Color3.fromHex("7F8DBA")
local DAY_BRIGHTNESS, NIGHT_BRIGHTNESS = 2.4, 1.1

local DayNightService = {
	Name = "DayNightService",
}

local phase = 0 -- 0..1 по циклу, 0 = рассвет (DAY_START)
local wasNight: boolean? = nil

-- Фаза цикла → время суток: равномерно по дню, быстрее по ночи.
local function clockFor(t: number): number
	if t < DAY_SHARE then
		return DAY_START + (DAY_END - DAY_START) * (t / DAY_SHARE)
	end
	local nightLength = 24 - (DAY_END - DAY_START)
	return (DAY_END + nightLength * ((t - DAY_SHARE) / (1 - DAY_SHARE))) % 24
end

local function phaseFor(hours: number): number
	local h = hours % 24
	if h >= DAY_START and h <= DAY_END then
		return (h - DAY_START) / (DAY_END - DAY_START) * DAY_SHARE
	end
	local nightLength = 24 - (DAY_END - DAY_START)
	local intoNight = (h - DAY_END) % 24
	return DAY_SHARE + intoNight / nightLength * (1 - DAY_SHARE)
end

local function applyNight(isNight: boolean)
	if wasNight == isNight then
		return
	end
	wasNight = isNight
	workspace:SetAttribute("IsNight", isNight)
	TweenService:Create(Lighting, TweenInfo.new(20, Enum.EasingStyle.Sine), {
		OutdoorAmbient = if isNight then NIGHT_AMBIENT else DAY_AMBIENT,
		Brightness = if isNight then NIGHT_BRIGHTNESS else DAY_BRIGHTNESS,
	}):Play()
end

local function update()
	local clock = clockFor(phase)
	Lighting.ClockTime = clock
	applyNight(clock < DAY_START + 0.3 or clock > DAY_END - 0.5)
end

function DayNightService.SetClock(_self, hours: number)
	phase = phaseFor(hours)
	update()
end

function DayNightService.Start(_self)
	phase = phaseFor(START_CLOCK)
	update()
	task.spawn(function()
		while true do
			task.wait(TICK)
			phase = (phase + TICK / CYCLE_SECONDS) % 1
			update()
		end
	end)
end

return DayNightService
