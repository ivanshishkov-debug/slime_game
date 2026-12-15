--!strict
--[[
	AmbientParticlesController — атмосферные частицы вокруг игрока (только клиент, ParticleEmitter):
	невидимый «объём» 90×8×90 studs следует за персонажем, в нём рождаются частицы по зоне и времени суток:
	  • Mossmeadow днём — редкий светлый пух, плывёт по ветру;
	  • Mossmeadow / Gloomwood ночью — светлячки, медленно мигают;
	  • Gloomwood — светящиеся споры поднимаются вверх;
	  • Ember Reach — искры взлетают от земли, от неё же поднимаются тёплые струйки дыма.
	Текстуры — встроенные в клиент Roblox (rbxasset://textures/particles/...).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AmbienceController = require(script.Parent.AmbienceController)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local VOLUME = Vector3.new(90, 8, 90)
local CHECK_INTERVAL = 1

local AmbientParticlesController = {
	Name = "AmbientParticlesController",
}

local player = Players.LocalPlayer
local volume: Part
local emitters: { [string]: ParticleEmitter } = {}
local rates: { [string]: number } = {}

local function emitter(name: string, rate: number, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = SPARKLE
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.LightInfluence = 0
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = volume
	emitters[name] = e
	rates[name] = rate
	return e
end

local function build()
	volume = Instance.new("Part")
	volume.Name = "AmbientParticles"
	volume.Anchored = true
	volume.CanCollide = false
	volume.CanQuery = false
	volume.CanTouch = false
	volume.CastShadow = false
	volume.Transparency = 1
	volume.Size = VOLUME
	volume.Parent = workspace

	emitter("Fluff", 14, {
		Color = ColorSequence.new(Color3.fromHex("FFFDF0")),
		LightEmission = 0.6,
		Brightness = 1.5,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.38), NumberSequenceKeypoint.new(1, 0.3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.35), NumberSequenceKeypoint.new(0.8, 0.45), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(6, 9),
		Speed = NumberRange.new(0.3, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(1.2, 0.15, 0.4),
		Drag = 0.6,
		RotSpeed = NumberRange.new(-40, 40),
	})
	emitter("Fireflies", 18, {
		Color = ColorSequence.new(Color3.fromHex("E6FF7A")),
		LightEmission = 1,
		Brightness = 3,
		Size = NumberSequence.new(0.42),
		-- Мигание: несколько вспышек за жизнь.
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.1, 0.05),
			NumberSequenceKeypoint.new(0.3, 0.1),
			NumberSequenceKeypoint.new(0.42, 0.85),
			NumberSequenceKeypoint.new(0.55, 0.85),
			NumberSequenceKeypoint.new(0.65, 0),
			NumberSequenceKeypoint.new(0.85, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(0.2, 0.6),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 1,
	})
	emitter("Spores", 16, {
		Color = ColorSequence.new(Color3.fromHex("7DF9FF"), Color3.fromHex("FF8CEB")),
		LightEmission = 1,
		Brightness = 3,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.6), NumberSequenceKeypoint.new(1, 0.3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(6, 10),
		Speed = NumberRange.new(0.2, 0.5),
		SpreadAngle = Vector2.new(30, 30),
		Acceleration = Vector3.new(0, 0.35, 0),
		Drag = 0.5,
	})
	-- Frostveil: редкие крупные снежинки медленно кружатся всегда (метель — погодой).
	emitter("Flakes", 14, {
		Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("DDEBFF")),
		LightEmission = 0.4,
		Brightness = 1.5,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0.2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(0.4, 1),
		SpreadAngle = Vector2.new(60, 60),
		Acceleration = Vector3.new(0.3, -0.9, 0.2),
		Drag = 0.4,
	})
	-- Everwinter: ледяная пыль мерцает в свете сияния и медленно поднимается.
	emitter("Diamonds", 26, {
		Color = ColorSequence.new(Color3.fromHex("BDF6FF"), Color3.fromHex("D9C2FF")),
		LightEmission = 1,
		Brightness = 2.5,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.24), NumberSequenceKeypoint.new(1, 0.1) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(0.4, 0.8), NumberSequenceKeypoint.new(0.6, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(0.2, 0.6),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0.2, 0.18, 0.1),
		Drag = 0.5,
	})
	emitter("Embers", 20, {
		Color = ColorSequence.new(Color3.fromHex("FFD27A"), Color3.fromHex("FF4A1C")),
		LightEmission = 1,
		Brightness = 2,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(2, 3.5),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(20, 20),
		Acceleration = Vector3.new(0.6, 2.2, 0),
		Drag = 0.3,
	})
	-- Ember Reach: тёплые струйки дыма медленно поднимаются от земли (жар).
	emitter("Smolder", 5, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromHex("8A6458"), Color3.fromHex("C9A08C")),
		LightEmission = 0,
		LightInfluence = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.75), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(0.8, 1.6),
		SpreadAngle = Vector2.new(15, 15),
		Acceleration = Vector3.new(0.4, 0.3, 0),
		RotSpeed = NumberRange.new(-20, 20),
		Rotation = NumberRange.new(0, 360),
	})
end

local function refresh()
	local zone = AmbienceController:GetZone()
	local clock = Lighting.ClockTime
	local night = clock >= 18.5 or clock < 6
	local on = {
		Fluff = zone == "meadow" and not night,
		Fireflies = (zone == "meadow" or zone == "gloomwood") and night,
		Spores = zone == "gloomwood",
		Embers = zone == "ember",
		Smolder = zone == "ember",
		Flakes = zone == "frostveil" or zone == "everwinter",
		Diamonds = zone == "everwinter",
	}
	for name, e in emitters do
		e.Rate = if on[name] then rates[name] else 0
	end
end

function AmbientParticlesController.Start(_self)
	build()
	refresh()
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			refresh()
		end
	end)
	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			-- Низ объёма — у ног персонажа, частицы от земли до ~8 studs.
			volume.CFrame = CFrame.new(root.Position + Vector3.new(0, VOLUME.Y / 2 - 2.5, 0))
		end
	end)
end

return AmbientParticlesController
