--!strict
--[[
	WeatherService — погода по регионам (Logic/Weather). Сервер решает, клиенты рисуют.
	Репликация — атрибуты workspace:
	  Weather_<region> = id состояния ("clear", "rain", "fog", ...);
	  WeatherEnds_<region> = os.time() окончания (для подсказки в HUD).
	При смене погоды игрокам в этом регионе приходит уведомление (Notify) с описанием эффекта.

	API для других сервисов:
	  WeatherService:Get(region) -> WeatherDef
	  WeatherService:ForZone(zoneId) -> WeatherDef   (Config/Zones id)
	  WeatherService:Set(region, id)                 (dev-команда «weather»)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Weather = require(Shared.Logic.Weather)

local WeatherService = {
	Name = "WeatherService",
}

local random = Random.new()
local states: { [string]: { id: string, ends: number } } = {}

local function regionOfPlayer(player: Player): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return nil
	end
	-- Зона игрока по объёмам ZoneVolume (как у спавна); по умолчанию — луг.
	for _, volume in game:GetService("CollectionService"):GetTagged("ZoneVolume") do
		if volume:IsA("BasePart") then
			local localPos = volume.CFrame:PointToObjectSpace(root.Position)
			local half = volume.Size / 2
			if math.abs(localPos.X) <= half.X and math.abs(localPos.Z) <= half.Z then
				local zoneId = volume:GetAttribute("ZoneId")
				if type(zoneId) == "string" and zoneId ~= "hub" and zoneId ~= "plots" then
					return Weather.regionOf(zoneId)
				end
			end
		end
	end
	return "meadow"
end

local function apply(region: string, id: string, duration: number)
	local ends = os.time() + math.floor(duration)
	states[region] = { id = id, ends = ends }
	workspace:SetAttribute(`Weather_{region}`, id)
	workspace:SetAttribute(`WeatherEnds_{region}`, ends)
	local def = Weather.get(region, id)
	if def.description ~= "" then
		for _, player in Players:GetPlayers() do
			if regionOfPlayer(player) == region then
				Net.fireClient("Notify", player, "info", def.description)
			end
		end
	end
end

function WeatherService.Get(_self, region: string): Weather.WeatherDef
	local state = states[region]
	return Weather.get(region, state and state.id or "clear")
end

function WeatherService.ForZone(self, zoneId: string?): Weather.WeatherDef
	return self:Get(Weather.regionOf(zoneId))
end

function WeatherService.Set(_self, region: string, id: string): boolean
	local defs = Weather.byRegion[region]
	if defs == nil or defs[id] == nil then
		return false
	end
	apply(region, id, Weather.duration(region, id, random:NextNumber()))
	return true
end

function WeatherService.Init(_self)
	-- Старт: ясно, первое событие — через случайное время (не все регионы одновременно).
	for _, region in Weather.REGIONS do
		states[region] = { id = "clear", ends = os.time() + random:NextInteger(90, 300) }
		workspace:SetAttribute(`Weather_{region}`, "clear")
		workspace:SetAttribute(`WeatherEnds_{region}`, states[region].ends)
	end
end

function WeatherService.Start(_self)
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.time()
			for _, region in Weather.REGIONS do
				local state = states[region]
				if now >= state.ends then
					local nextId = Weather.nextState(region, state.id, random:NextNumber())
					apply(region, nextId, Weather.duration(region, nextId, random:NextNumber()))
				end
			end
		end
	end)
end

return WeatherService
