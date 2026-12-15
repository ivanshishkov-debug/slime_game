--!strict
--[[
	AmbienceController — локальная атмосфера зоны: цвет дымки (Atmosphere) и оттенок (ColorCorrection)
	плавно меняются, когда игрок входит в Gloomwood (сиреневый туман) или Ember Reach (тёплое марево).
	Границы зон повторяют раскладку MapService (MAP_DESIGN.md): Gloomwood — z < −400, Ember Reach — x > 404, |z| < 300.
	Меняются только свойства эффектов, созданных сервером (MapService.buildSky), и только у этого клиента.
	API: AmbienceController:GetZone() -> "meadow" | "gloomwood" | "ember" | "frostveil" | "everwinter" | "" (до первой проверки).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local Sounds = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

local CHECK_INTERVAL = 0.5
local BLEND = TweenInfo.new(2.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

type Profile = { color: Color3, decay: Color3, density: number, haze: number, tint: Color3, saturation: number }

local PROFILES: { [string]: Profile } = {
	meadow = {
		color = Color3.fromHex("C9E6FF"),
		decay = Color3.fromHex("8CC4F0"),
		density = 0.3,
		haze = 1.2,
		tint = Color3.fromHex("FFFBF2"),
		saturation = 0.12,
	},
	gloomwood = {
		color = Color3.fromHex("8F7CC8"), -- тёмная сиреневая дымка: глубина без «молока» поверх всего
		decay = Color3.fromHex("3E2A66"),
		density = 0.4,
		haze = 1.3,
		tint = Color3.fromHex("ECE4FF"),
		saturation = 0.06,
	},
	frostveil = {
		color = Color3.fromHex("DCEBFF"),
		decay = Color3.fromHex("8FB4E0"),
		density = 0.36,
		haze = 1.6,
		tint = Color3.fromHex("F2F8FF"),
		saturation = 0.05,
	},
	everwinter = {
		color = Color3.fromHex("7D86B8"), -- полярная ночь: приглушённая глубина, из которой светит сияние
		decay = Color3.fromHex("3A3A6E"),
		density = 0.3,
		haze = 0.9,
		tint = Color3.fromHex("FFF6F0"), -- тёплый сдвиг: снег остаётся снегом, а слаймы — цветными
		saturation = -0.04,
	},
	ember = {
		color = Color3.fromHex("FFCBA4"),
		decay = Color3.fromHex("B8563A"),
		density = 0.38,
		haze = 1.8,
		tint = Color3.fromHex("FFEBD8"),
		saturation = 0.1,
	},
}

local AmbienceController = {
	Name = "AmbienceController",
}

local current = ""

local function zoneAt(position: Vector3): string
	if position.Z < -400 then
		return "gloomwood"
	elseif position.X > 404 and math.abs(position.Z) < 300 then
		return "ember"
	elseif position.X < -470 and position.Z < -14 then
		return "everwinter" -- PROMPT 09: за вратами в северном ущелье Frostveil
	elseif position.X < -420 and position.Z > 0 and position.Z < 430 then
		return "frostveil" -- PROMPT 05: западный перевал и снежная долина
	end
	return "meadow"
end

-- Надбавка погоды (WeatherController:SetLook): плотнее туман, другой оттенок. Складывается с профилем зоны.
-- overcast 0..1 — пасмурность: приглушает солнце и сгущает облака (читает TimeOfDayController).
export type WeatherLook = { density: number?, haze: number?, color: Color3?, tint: Color3?, saturation: number?, mix: number?, overcast: number? }
local weatherLook: WeatherLook = {}

local function apply(zone: string)
	local base = PROFILES[zone] or PROFILES.meadow
	local mix = weatherLook.mix or 0.5
	local profile: Profile = {
		color = if weatherLook.color then base.color:Lerp(weatherLook.color, mix) else base.color,
		decay = base.decay,
		density = math.clamp(base.density + (weatherLook.density or 0), 0, 0.85),
		haze = base.haze + (weatherLook.haze or 0),
		tint = if weatherLook.tint then base.tint:Lerp(weatherLook.tint, mix) else base.tint,
		saturation = base.saturation + (weatherLook.saturation or 0),
	}
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local grading = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if atmosphere then
		TweenService:Create(atmosphere, BLEND, {
			Color = profile.color,
			Decay = profile.decay,
			Density = profile.density,
			Haze = profile.haze,
		}):Play()
	end
	if grading then
		TweenService:Create(grading, BLEND, { TintColor = profile.tint, Saturation = profile.saturation }):Play()
	end
end

function AmbienceController.Start(_self)
	local player = Players.LocalPlayer
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local zone = zoneAt(root.Position)
				local audioZone = if zone == "meadow" then "mossmeadow" else zone
				if zone ~= current then
					current = zone
					apply(zone)
					AudioManager.setAmbient(audioZone)
				end
				-- Музыка: по зоне, ночью — ночной плейлист, если он есть (AudioManager сам делает плавный переход).
				local clock = Lighting.ClockTime
				local night = clock >= 19 or clock < 6
				local musicContext = if night and Sounds.music[audioZone .. "_night"] then audioZone .. "_night" else audioZone
				AudioManager.setMusic(musicContext)
			end
		end
	end)
end

function AmbienceController.SetWeatherLook(_self, look: WeatherLook)
	weatherLook = look
	if current ~= "" then
		apply(current)
	end
end

function AmbienceController.GetWeatherLook(_self): WeatherLook
	return weatherLook
end

function AmbienceController.GetZone(_self): string
	return current
end

return AmbienceController
