--!strict
--[[
	WeatherController — как погода выглядит и звучит у этого игрока (решает сервер: WeatherService, атрибуты workspace).
	Регион — по зоне игрока (AmbienceController:GetZone → Logic/Weather.regionOf).
	  • частицы в «объёме» над игроком: дождь, лепестки, споры, пепел, искры (масштаб — Settings → Particle Effects);
	  • радуга — дуга из 6 цветных Beam над лугом (север, за хабом);
	  • туман и оттенок — надбавка к профилю зоны (AmbienceController:SetWeatherLook);
	  • звук — циклы дождя и ветра (группа Ambient), короткий сигнал при радуге;
	  • чип в правом верхнем углу: иконка, название, сколько осталось; при наведении — эффект погоды.
	Обновление раз в 0.5 с; частицы двигаются за игроком каждый кадр (один CFrame, без перебора).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Weather = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Weather"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Icons = require(UI:WaitForChild("Icons"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local AmbienceController = require(script.Parent.AmbienceController)

local C = Theme.COLORS
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local VOLUME_SIZE = Vector3.new(80, 1, 80)
local VOLUME_HEIGHT = 34
local RAINBOW_CENTER = Vector3.new(0, -10, -360) -- дуга за хабом, над тропой в Gloomwood (видна с ранчо)
local RAINBOW_RADIUS = 230
local RAINBOW_COLORS = { "FF6B6B", "FF9F5A", "FFD93D", "6CD46C", "4FA8FF", "A98BFF" }

type Look = {
	icon: string,
	fx: { [string]: number }?, -- эмиттер → частиц в секунду (при полных частицах)
	rain: number?, -- громкость дождя
	wind: number?, -- громкость ветра
	look: AmbienceController.WeatherLook?,
	rainbow: boolean?,
}

local LOOKS: { [string]: { [string]: Look } } = {
	meadow = {
		clear = { icon = "sun" },
		rain = {
			icon = "rain",
			fx = { rain = 1100 },
			rain = 0.55,
			look = { density = 0.12, haze = 1, color = Color3.fromHex("B8C6D6"), tint = Color3.fromHex("E6EEF8"), saturation = -0.15, mix = 0.6, overcast = 0.75 },
		},
		rainbow = { icon = "rainbow", fx = { glitter = 12 }, rainbow = true, look = { saturation = 0.12, tint = Color3.fromHex("FFF6F0"), mix = 0.3 } },
		breeze = { icon = "petals", fx = { petals = 45 }, wind = 0.15 },
	},
	gloomwood = {
		clear = { icon = "sun" },
		fog = { icon = "fog", fx = { mist = 18 }, wind = 0.2, look = { density = 0.3, haze = 2.5, color = Color3.fromHex("CFC2EE"), mix = 0.6, overcast = 0.4 } },
		spores = { icon = "spores", fx = { spores = 90 }, look = { saturation = 0.1, tint = Color3.fromHex("E6FFF2"), mix = 0.3 } },
	},
	frostveil = {
		clear = { icon = "sun" },
		snowfall = {
			icon = "snow",
			fx = { snow = 220 },
			wind = 0.2,
			look = { density = 0.18, haze = 1.2, color = Color3.fromHex("E8F0FA"), tint = Color3.fromHex("EEF4FF"), saturation = -0.08, mix = 0.6, overcast = 0.5 },
		},
		aurora = { icon = "aurora", fx = { glitter = 20 }, look = { saturation = 0.15, tint = Color3.fromHex("E8FFF6"), mix = 0.35 } },
	},
	everwinter = {
		clear = { icon = "aurora" },
		snowfall = { icon = "snow", fx = { snow = 170 }, look = { density = 0.08, haze = 0.8, color = Color3.fromHex("9FB4E0"), mix = 0.4 } },
		blizzard = {
			icon = "snow",
			fx = { snow = 360, gale = 260 },
			wind = 0.6,
			look = { density = 0.32, haze = 2.4, color = Color3.fromHex("B9C9EA"), tint = Color3.fromHex("E2EAFF"), saturation = -0.12, mix = 0.6, overcast = 0.5 },
		},
		starfall = { icon = "aurora", fx = { glitter = 34 }, look = { saturation = 0.16, tint = Color3.fromHex("FFF6E6"), mix = 0.3 } },
	},
	ember = {
		clear = { icon = "sun" },
		ashfall = {
			icon = "ash",
			fx = { ash = 140 },
			wind = 0.25,
			look = { density = 0.15, color = Color3.fromHex("B9A49A"), tint = Color3.fromHex("E8DDD6"), saturation = -0.12, mix = 0.6, overcast = 0.5 },
		},
		emberstorm = {
			icon = "storm",
			fx = { ash = 160, embers = 110 },
			wind = 0.5,
			look = { density = 0.25, color = Color3.fromHex("FF9C6B"), tint = Color3.fromHex("FFD2B8"), saturation = 0.05, mix = 0.6, overcast = 0.35 },
		},
	},
}

local WeatherController = {
	Name = "WeatherController",
}

local player = Players.LocalPlayer
local volume: Part
local emitters: { [string]: ParticleEmitter } = {}
local rainbowFolder: Folder
local rainbowBeams: { Beam } = {}
local rainSound: Sound?
local windSound: Sound?
local windNow = 0 -- сила ветра погоды (0 — штиль, ~0.5 — буря); качание листвы — WorldLifeController
local currentRegion = ""
local currentId = ""
local chip: Frame
local chipIcon: Frame
local chipName: TextLabel
local chipTime: TextLabel
local chipHint: TextLabel

local function emitter(name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = SPARKLE
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.LightInfluence = 0.3
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = volume
	emitters[name] = e
	return e
end

local function buildEmitters()
	volume = Instance.new("Part")
	volume.Name = "WeatherVolume"
	volume.Anchored = true
	volume.CanCollide = false
	volume.CanQuery = false
	volume.CanTouch = false
	volume.Transparency = 1
	volume.Size = VOLUME_SIZE
	volume.Parent = workspace
	-- Дождь: вытянутые капли летят вниз по направлению движения.
	emitter("rain", {
		Texture = SMOKE, -- мягкая полоса (у искры при вытягивании почти не видно)
		EmissionDirection = Enum.NormalId.Bottom,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Speed = NumberRange.new(70, 80),
		Lifetime = NumberRange.new(0.6, 0.7),
		Size = NumberSequence.new(0.3),
		Squash = NumberSequence.new(-2.5), -- минус = вытянуто вдоль скорости
		Color = ColorSequence.new(Color3.fromHex("D8ECFF")),
		Transparency = NumberSequence.new(0.25),
		LightInfluence = 0.6,
	})
	-- Лепестки: розовые, плывут по ветру и крутятся.
	emitter("petals", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(4, 7),
		Acceleration = Vector3.new(6, -1.5, 2),
		Lifetime = NumberRange.new(5, 7),
		Size = NumberSequence.new(0.35),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-120, 120),
		Color = ColorSequence.new(Color3.fromHex("FFB3D6"), Color3.fromHex("FF86BD")),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.1), NumberSequenceKeypoint.new(0.85, 0.1), NumberSequenceKeypoint.new(1, 1) }),
	})
	-- Искорки после дождя (радуга).
	emitter("glitter", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(1, 2),
		Lifetime = NumberRange.new(3, 5),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("FF8FD8")),
			ColorSequenceKeypoint.new(0.5, Color3.fromHex("8FE8FF")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("FFE38F")),
		}),
		LightEmission = 1,
		LightInfluence = 0,
	})
	-- Туман Gloomwood: большие медленные облачка у земли.
	emitter("mist", {
		Texture = SMOKE,
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(0.5, 1),
		Acceleration = Vector3.new(0.6, -0.4, 0),
		Lifetime = NumberRange.new(8, 11),
		Size = NumberSequence.new(14),
		Color = ColorSequence.new(Color3.fromHex("D9CCF5")),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.82), NumberSequenceKeypoint.new(0.7, 0.82), NumberSequenceKeypoint.new(1, 1) }),
		LightInfluence = 0.8,
	})
	-- Споры: светящиеся зелёные точки медленно поднимаются.
	emitter("spores", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(0.5, 1.5),
		Acceleration = Vector3.new(0, 1.2, 0),
		Lifetime = NumberRange.new(6, 9),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new(Color3.fromHex("9CFFD0"), Color3.fromHex("C9A4FF")),
		LightEmission = 1,
		LightInfluence = 0,
	})
	-- Снегопад (Frostveil): белые хлопья, медленнее дождя, с лёгким сносом.
	emitter("snow", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(6, 10),
		Acceleration = Vector3.new(1.5, 0, 0.8),
		Lifetime = NumberRange.new(4, 6),
		Size = NumberSequence.new(0.32),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("E3EEFF")),
		Transparency = NumberSequence.new(0.1),
		LightInfluence = 0.5,
	})
	-- Метель Everwinter: снег летит почти горизонтально длинными росчерками.
	emitter("gale", {
		EmissionDirection = Enum.NormalId.Bottom,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Speed = NumberRange.new(10, 16),
		Acceleration = Vector3.new(38, -4, 12),
		Lifetime = NumberRange.new(1.6, 2.4),
		Size = NumberSequence.new(0.26),
		Squash = NumberSequence.new(-1.6),
		Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("CFE0FF")),
		Transparency = NumberSequence.new(0.2),
		LightInfluence = 0.4,
	})
	-- Пепел: серые хлопья падают медленно, кружатся.
	emitter("ash", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(5, 9),
		Acceleration = Vector3.new(2.5, 0, 1),
		Lifetime = NumberRange.new(4, 6),
		Size = NumberSequence.new(0.38),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Color = ColorSequence.new(Color3.fromHex("8C8380"), Color3.fromHex("C9C0BA")),
		Transparency = NumberSequence.new(0.15),
	})
	-- Буря: оранжевые искры носятся ветром.
	emitter("embers", {
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(10, 16),
		Acceleration = Vector3.new(14, 6, 3),
		Lifetime = NumberRange.new(2, 3.5),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new(Color3.fromHex("FFD36B"), Color3.fromHex("FF5A2A")),
		LightEmission = 1,
		LightInfluence = 0,
	})
end

-- Радуга: 6 полос-дуг (кривые Безье с «ручками» вверх ≈ полуокружность).
local function buildRainbow()
	rainbowFolder = Instance.new("Folder")
	rainbowFolder.Name = "Rainbow"
	rainbowFolder.Parent = workspace
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(RAINBOW_CENTER)
	anchor.Parent = rainbowFolder
	for index, hex in RAINBOW_COLORS do
		local radius = RAINBOW_RADIUS - (index - 1) * 8
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(-radius, 0, 0)
		a0.Axis = Vector3.yAxis
		a0.SecondaryAxis = Vector3.xAxis
		a0.Parent = anchor
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(radius, 0, 0)
		a1.Axis = Vector3.yAxis
		a1.SecondaryAxis = Vector3.xAxis
		a1.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.CurveSize0 = radius * 4 / 3
		beam.CurveSize1 = -radius * 4 / 3
		beam.Width0 = 8
		beam.Width1 = 8
		beam.Segments = 48
		beam.FaceCamera = true
		beam.LightEmission = 0.5
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(Color3.fromHex(hex))
		beam.Transparency = NumberSequence.new(1)
		beam.Enabled = false
		beam.Parent = anchor
		table.insert(rainbowBeams, beam)
	end
end

-- Радуга проявляется и тает за ~3 с (Transparency у Beam не твинится — шагами).
local rainbowToken = 0
local function setRainbow(visible: boolean)
	rainbowToken += 1
	local token = rainbowToken
	task.spawn(function()
		for step = 0, 20 do
			if token ~= rainbowToken then
				return
			end
			local t = step / 20
			local alpha = if visible then 1 - t * 0.72 else 0.28 + t * 0.72
			for _, beam in rainbowBeams do
				beam.Enabled = true
				beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.12, alpha),
					NumberSequenceKeypoint.new(0.88, alpha),
					NumberSequenceKeypoint.new(1, 1),
				})
			end
			task.wait(0.15)
		end
		if not visible then
			for _, beam in rainbowBeams do
				beam.Enabled = false
			end
		end
	end)
end

local function loopSound(name: string, current: Sound?, volumeTarget: number): Sound?
	local sound = current
	if sound == nil and volumeTarget > 0 then
		sound = AudioManager.loop(name, workspace)
		if sound then
			sound.Volume = 0
		end
	end
	if sound then
		AudioManager.fade(sound, volumeTarget, 2.5)
	end
	return sound
end

local function buildChip()
	local gui = Instance.new("ScreenGui")
	gui.Name = "WeatherChip"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 2
	Theme.autoScale(gui)
	chip = Theme.panel(gui, C.panel, {
		Name = "Chip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 8),
		Size = UDim2.fromOffset(176, 48),
		BackgroundTransparency = 0.05,
	})
	local round = chip:FindFirstChildOfClass("UICorner") :: UICorner
	round.CornerRadius = UDim.new(0.5, 0)
	chipIcon = Instance.new("Frame")
	chipIcon.BackgroundTransparency = 1
	chipIcon.Position = UDim2.fromOffset(6, 4)
	chipIcon.Size = UDim2.fromOffset(40, 40)
	chipIcon.ZIndex = 3
	chipIcon.Parent = chip
	chipName = Theme.label(chip, "", 16, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(50, 4),
		Size = UDim2.new(1, -58, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	chipTime = Theme.label(chip, "", 13, {
		Position = UDim2.fromOffset(50, 25),
		Size = UDim2.new(1, -58, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.muted,
	})
	-- Подсказка-эффект под чипом (наведение мыши или касание).
	chipHint = Theme.label(gui, "", 13, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 60),
		Size = UDim2.fromOffset(240, 34),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = false,
	})
	local outline = Instance.new("UIStroke")
	outline.Color = C.white
	outline.Thickness = 2
	outline.Parent = chipHint
	chip.MouseEnter:Connect(function()
		chipHint.Visible = chipHint.Text ~= ""
	end)
	chip.MouseLeave:Connect(function()
		chipHint.Visible = false
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function setChip(region: string, id: string)
	local def = Weather.get(region, id)
	local look = (LOOKS[region] or LOOKS.meadow)[id] or { icon = "sun" }
	for _, child in chipIcon:GetChildren() do
		child:Destroy()
	end
	Icons.draw(chipIcon, look.icon)
	chipName.Text = def.displayName
	chipHint.Text = def.description
	Theme.pop(chip, 1.12)
end

local function apply(region: string, id: string)
	local look = (LOOKS[region] or LOOKS.meadow)[id] or LOOKS.meadow.clear
	local scale = ClientSettings.particleScale()
	for name, e in emitters do
		e.Rate = ((look.fx and look.fx[name]) or 0) * scale
	end
	rainSound = loopSound("weather_rain", rainSound, look.rain or 0)
	windSound = loopSound("weather_wind", windSound, look.wind or 0)
	windNow = (look.wind or 0) + (look.rain or 0) * 0.5
	AmbienceController:SetWeatherLook(look.look or {})
	local wasRainbow = rainbowBeams[1] ~= nil and rainbowBeams[1].Enabled
	if look.rainbow and not wasRainbow then
		setRainbow(true)
		AudioManager.sting("weather_rainbow")
	elseif not look.rainbow and wasRainbow then
		setRainbow(false)
	end
	setChip(region, id)
end

local function formatLeft(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d left", seconds // 60, seconds % 60)
end

function WeatherController.Start(_self)
	buildEmitters()
	buildRainbow()
	buildChip()
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			volume.CFrame = CFrame.new(root.Position + Vector3.new(0, VOLUME_HEIGHT, 0))
		end
	end)
	ClientSettings.Changed:Connect(function(key)
		if key == "particles" and currentRegion ~= "" then
			apply(currentRegion, currentId)
		end
	end)
	task.spawn(function()
		while true do
			local zone = AmbienceController:GetZone()
			local region = Weather.regionOf(if zone == "" then "meadow" else zone)
			local attr = workspace:GetAttribute(`Weather_{region}`)
			local id = if type(attr) == "string" then attr else "clear"
			if region ~= currentRegion or id ~= currentId then
				currentRegion, currentId = region, id
				apply(region, id)
			end
			local ends = workspace:GetAttribute(`WeatherEnds_{region}`)
			chipTime.Text = if type(ends) == "number" and id ~= "clear" then formatLeft(ends - os.time()) else "Fair weather"
			task.wait(0.5)
		end
	end)
end

function WeatherController.GetWind(_self): number
	return windNow
end

function WeatherController.Current(_self): (string, string)
	return currentRegion, currentId
end

-- Для тестов радуги в Studio без ожидания.
WeatherController._setRainbow = setRainbow

return WeatherController
