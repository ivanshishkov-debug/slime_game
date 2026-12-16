--!strict
--[[
	TimeOfDayController — как выглядит время суток у этого игрока (только клиент).
	Сервер ведёт Lighting.ClockTime (DayNightService); здесь по нему плавно смешиваются ключевые кадры:
	рассвет (розовый), утро, полдень, золотой час, закат (оранжевый), сумерки (сиреневые), ночь (синяя, светлая).
	Меняет: Lighting.Brightness / OutdoorAmbient / Ambient / ColorShift_Top, отдельный ColorCorrection «TimeGrade»
	(складывается с оттенком зоны из AmbienceController), силу Bloom и SunRays, цвет и плотность облаков
	(Terrain.Clouds), число звёзд. Пасмурная погода (WeatherLook.overcast) приглушает солнце и сгущает облака.
	Атмосферу (туман) не трогает — она за AmbienceController.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local AmbienceController = require(script.Parent.AmbienceController)

local STEP = 0.2 -- с между пересчётами (ClockTime меняется медленно)

type Key = {
	t: number, -- часы
	brightness: number,
	outdoor: Color3,
	ambient: Color3,
	shiftTop: Color3,
	tint: Color3,
	saturation: number,
	contrast: number,
	rays: number,
	bloom: number,
	cloud: Color3,
	stars: number,
}

local function key(t, brightness, outdoor, ambient, shiftTop, tint, saturation, contrast, rays, bloom, cloud, stars): Key
	return {
		t = t,
		brightness = brightness,
		outdoor = Color3.fromHex(outdoor),
		ambient = Color3.fromHex(ambient),
		shiftTop = Color3.fromHex(shiftTop),
		tint = Color3.fromHex(tint),
		saturation = saturation,
		contrast = contrast,
		rays = rays,
		bloom = bloom,
		cloud = Color3.fromHex(cloud),
		stars = stars,
	}
end

-- Ключевые кадры по часам (по кругу). Ночь светлая и синяя: мир читается, светящиеся грибы и слаймы «горят».
-- stylua: ignore
local KEYS: { Key } = {
	key(0,    1.15, "7C8ECC", "505A80", "000000", "D6DEFF", -0.08, 0.02, 0.00, 0.85, "8D97C8", 3000),
	key(4.8,  1.15, "7C8ECC", "505A80", "000000", "D6DEFF", -0.08, 0.02, 0.00, 0.85, "8D97C8", 3000),
	key(6.0,  1.85, "D0A0BC", "6E6684", "FF9A8A", "FFD6D2",  0.04, 0.02, 0.14, 0.6,  "FFC2C8", 600),
	key(7.5,  2.2,  "B8B0BC", "6E7480", "FFD0A8", "FFF4EA",  0.00, 0.00, 0.10, 0.45, "FFF1EA", 0),
	key(10,   2.45, "A7ADB8", "6E7480", "FFF2DC", "FFFFFF",  0.00, 0.00, 0.06, 0.4,  "FFFFFF", 0),
	key(14,   2.55, "A9B0BC", "6E7480", "FFF4E0", "FFFFFF",  0.00, 0.00, 0.05, 0.4,  "FFFFFF", 0),
	key(16.6, 2.3,  "C8A888", "74707A", "FFB45E", "FFE6C6",  0.06, 0.02, 0.16, 0.45, "FFEBD2", 0),
	key(18.0, 1.75, "C08E98", "6C6080", "FF8E5A", "FFD4C0",  0.06, 0.03, 0.22, 0.55, "FFB08E", 0),
	key(19.0, 1.3,  "9282BC", "585478", "B07CFF", "E8D8FF",  0.00, 0.02, 0.06, 0.7,  "C2A2E0", 1200),
	key(20.5, 1.15, "7C8ECC", "505A80", "000000", "D6DEFF", -0.08, 0.02, 0.00, 0.85, "8D97C8", 3000),
}

local TimeOfDayController = {
	Name = "TimeOfDayController",
}

local grade: ColorCorrectionEffect
local overcastNow = 0

local function lerpNum(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function sample(clock: number): Key
	local h = clock % 24
	local n = #KEYS
	for i = 1, n do
		local a = KEYS[i]
		local b = KEYS[i % n + 1]
		local bt = if b.t <= a.t then b.t + 24 else b.t
		local ht = if h < a.t then h + 24 else h
		if ht >= a.t and ht < bt then
			local k = (ht - a.t) / (bt - a.t)
			k = k * k * (3 - 2 * k) -- плавный вход и выход
			return {
				t = h,
				brightness = lerpNum(a.brightness, b.brightness, k),
				outdoor = a.outdoor:Lerp(b.outdoor, k),
				ambient = a.ambient:Lerp(b.ambient, k),
				shiftTop = a.shiftTop:Lerp(b.shiftTop, k),
				tint = a.tint:Lerp(b.tint, k),
				saturation = lerpNum(a.saturation, b.saturation, k),
				contrast = lerpNum(a.contrast, b.contrast, k),
				rays = lerpNum(a.rays, b.rays, k),
				bloom = lerpNum(a.bloom, b.bloom, k),
				cloud = a.cloud:Lerp(b.cloud, k),
				stars = lerpNum(a.stars, b.stars, k),
			}
		end
	end
	return KEYS[1]
end

local POLAR_CLOCK = 20.4 -- звёзды, луна и синие сумерки
-- Свет Everwinter: лунный и почти нейтральный, чтобы снег был белым, а бирюза и сирень — от фонарей и сияния.
local POLAR = key(0, 1.5, "8C92B4", "666A8C", "0A1418", "F3F0FF", 0.02, 0.06, 0, 0.42, "8D97C8", 4200)
local GREY = Color3.fromHex("9AA2AE")

local function apply()
	local polar = AmbienceController:GetZone() == "everwinter"
	local s = if polar then POLAR else sample(Lighting.ClockTime)
	-- Пасмурность меняется плавно, даже если погода переключилась резко.
	local target = AmbienceController:GetWeatherLook().overcast or 0
	overcastNow += (target - overcastNow) * 0.08
	local o = overcastNow

	Lighting.Brightness = s.brightness * (1 - 0.35 * o)
	Lighting.OutdoorAmbient = s.outdoor:Lerp(GREY, 0.4 * o)
	Lighting.Ambient = s.ambient
	Lighting.ColorShift_Top = s.shiftTop:Lerp(Color3.new(0, 0, 0), o)

	grade.TintColor = s.tint
	grade.Saturation = s.saturation - 0.1 * o
	grade.Contrast = s.contrast

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = s.bloom
		bloom.Threshold = 1.5 - (s.bloom - 0.4) -- ночью светится больше мелочей
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = s.rays * (1 - o)
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.StarCount = math.floor(s.stars * (1 - o))
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds.Color = s.cloud:Lerp(GREY, 0.5 * o)
		clouds.Cover = 0.5 + 0.35 * o
		clouds.Density = 0.45 + 0.4 * o
	end
end

function TimeOfDayController.Init(_self)
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "TimeGrade"
	grade.Parent = Lighting
end

function TimeOfDayController.Start(_self)
	local acc = STEP
	RunService.Heartbeat:Connect(function(dt)
		-- В Everwinter ночь не кончается: солнце сервера здесь не действует (только у этого игрока).
		if AmbienceController:GetZone() == "everwinter" then
			Lighting.ClockTime = POLAR_CLOCK
		end
		acc += dt
		if acc >= STEP then
			acc = 0
			apply()
		end
	end)
end

return TimeOfDayController
