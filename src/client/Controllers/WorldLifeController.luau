--!strict
--[[
	WorldLifeController — мир «дышит» (только клиент, ничего не реплицируется):
	  • прикосновение: цветы, кусты и ледяные папоротники расступаются перед идущими;
	  • ветер: кроны деревьев и кусты рядом с камерой покачиваются (порывы, у каждого своя фаза);
	    сила растёт с погодой (WeatherController:GetWind) — в бурю качаются заметно сильнее;
	  • шаги: пыль из-под ног цвета земли под персонажем (трава, песок, снег, пепел), облачко при приземлении;
	  • вода: брызги при входе в воду и расходящиеся круги, пока персонаж плывёт или бредёт.
	Graphics Quality «Low» выключает качание, Particle Effects «Off» — пыль и брызги.
	Декор берётся из workspace.World.Decor (MapService): модели деревьев и кустов из NatureAssets и запасные «шары»
	Leaves / Bush. Части сдвигаются локально (CFrame якорных частей), исходное положение запоминается.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local WeatherController = require(script.Parent.WeatherController)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local SWAY_RADIUS = 170 -- studs от камеры
local SWAY_MAX = 140 -- сколько объектов качается одновременно (ближайшие)
local SWAY_MEDIUM = 45 -- то же на среднем качестве (телефоны)
local RESCAN = 1.5 -- с между пересборкой ближнего набора
local STEP_DISTANCE = 2.4 -- studs между облачками пыли
local FX_RADIUS = 120

local TREES: { [string]: boolean } = { OakTree = true, BirchTree = true, AutumnTree = true, TallPine = true, DeadTree = true }
local BUSHES: { [string]: boolean } = { Bush = true, BerryBush = true, FloweringBush = true, DryBush = true, Sunflowers = true }

local WorldLifeController = {
	Name = "WorldLifeController",
}

-- ===== Ветер =====

type Feet = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	attach: Attachment,
	dust: ParticleEmitter,
	ripple: ParticleEmitter,
	splash: ParticleEmitter,
	last: Vector3,
	travelled: number,
	inWater: boolean,
}

local feet: { [Model]: Feet } = {}

type Swayer = {
	pivot: Vector3, -- точка у земли, вокруг которой наклоняется
	parts: { BasePart },
	origin: { CFrame },
	amp: number, -- радиан при обычном ветре
	freq: number,
	phase: number,
	soft: boolean, -- трава, цветы, кусты: расступаются перед игроком
	push: Vector3, -- текущий наклон от прохожих (сглаженный)
}

local swayers: { Swayer } = {}
local known: { [Instance]: boolean } = {}
local active: { Swayer } = {}
local wasActive: { [Swayer]: boolean } = {}
local random = Random.new()

local function makeSwayer(parts: { BasePart }, pivot: Vector3, amp: number, freq: number, soft: boolean?)
	if #parts == 0 then
		return
	end
	local origin = {}
	for i, p in parts do
		origin[i] = p.CFrame
	end
	table.insert(swayers, {
		pivot = pivot,
		parts = parts,
		origin = origin,
		amp = amp,
		freq = freq * random:NextNumber(0.85, 1.15),
		phase = random:NextNumber(0, math.pi * 2),
		soft = soft == true,
		push = Vector3.zero,
	})
end

local function addModel(model: Model)
	local tree = TREES[model.Name]
	local bush = BUSHES[model.Name]
	if not tree and not bush then
		return
	end
	local box, size = model:GetBoundingBox()
	local bottom = box.Position.Y - size.Y / 2
	local pivot = Vector3.new(box.Position.X, bottom, box.Position.Z)
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "TrunkCollider" then
			-- У деревьев качается только крона: части, чей низ выше трети высоты (ствол стоит).
			local low = d.Position.Y - d.Size.Y / 2
			if bush or low > bottom + size.Y * 0.3 then
				table.insert(parts, d)
			end
		end
	end
	if tree then
		makeSwayer(parts, pivot, math.rad(1.1), 0.55)
	else
		makeSwayer(parts, pivot, math.rad(2.6), 0.9, true)
	end
end

local function addLoose(part: BasePart)
	-- Запасной декор из шаров: крона «Leaves» и кусты «Bush» качаются каждая сама по себе.
	local bottom = part.Position - Vector3.new(0, part.Size.Y / 2 + (if part.Name == "Leaves" then 6 else 0), 0)
	makeSwayer({ part }, bottom, if part.Name == "Leaves" then math.rad(1.2) else math.rad(2.4), 0.7, part.Name ~= "Leaves")
end

local function scanDecor()
	local world = workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("Decor")
	if not decor then
		return
	end
	local children = decor:GetChildren()
	for index, child in children do
		if not known[child] and child.Name == "Stem" and child:IsA("BasePart") then
			-- Цветок: стебель, венчик и серединка созданы подряд (MapService.flowers).
			known[child] = true
			local parts: { BasePart } = { child }
			for step = 1, 2 do
				local near = children[index + step]
				if near and near:IsA("BasePart") and (near.Name == "Flower" or near.Name == "FlowerCore") and (near.Position - child.Position).Magnitude < 2 then
					table.insert(parts, near)
				end
			end
			makeSwayer(parts, child.Position - Vector3.new(0, child.Size.Y / 2, 0), math.rad(5), 1.3, true)
		elseif not known[child] and child.Name == "Winter_fern" and child:IsA("BasePart") then
			known[child] = true
			makeSwayer({ child }, child.Position - Vector3.new(0, child.Size.Y / 2, 0), math.rad(1.6), 0.8, true)
		elseif not known[child] then
			if child:IsA("Model") then
				known[child] = true
				addModel(child)
			elseif child:IsA("BasePart") and (child.Name == "Leaves" or child.Name == "Bush") then
				known[child] = true
				addLoose(child)
			end
		end
	end
end

local function restore(s: Swayer)
	workspace:BulkMoveTo(s.parts, s.origin, Enum.BulkMoveMode.FireCFrameChanged)
end

local function pickActive()
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	local near: { { s: Swayer, d: number } } = {}
	local level = ClientSettings.graphicsLevel()
	local enabled = level ~= "Low"
	local limit = if level == "High" then SWAY_MAX else SWAY_MEDIUM
	if enabled then
		for _, s in swayers do
			local d = (s.pivot - eye).Magnitude
			if d < SWAY_RADIUS and s.parts[1].Parent ~= nil then
				table.insert(near, { s = s, d = d })
			end
		end
		table.sort(near, function(a, b)
			return a.d < b.d
		end)
	end
	local nextActive: { Swayer } = {}
	local nextSet: { [Swayer]: boolean } = {}
	for i = 1, math.min(#near, limit) do
		table.insert(nextActive, near[i].s)
		nextSet[near[i].s] = true
	end
	-- Ушедшие из набора возвращаются на место, чтобы не застыть наклонёнными.
	for s in wasActive do
		if not nextSet[s] and s.parts[1].Parent ~= nil then
			restore(s)
		end
	end
	active, wasActive = nextActive, nextSet
end

local windBlend = 0
local partsBuf: { BasePart } = {}
local cfBuf: { CFrame } = {}

local function sway(now: number, dt: number)
	if #active == 0 then
		return
	end
	local target = 1 + WeatherController:GetWind() * 5
	windBlend += (target - windBlend) * math.min(1, dt * 0.5)
	-- Порыв: медленная волна силы ветра на всю округу.
	local gust = 0.75 + 0.25 * math.sin(now * 0.31) + 0.15 * math.sin(now * 0.83 + 1.7)
	local strength = windBlend * gust
	table.clear(partsBuf)
	table.clear(cfBuf)
	local walkers: { Vector3 } = {}
	for _, f in feet do
		table.insert(walkers, f.root.Position)
	end
	local n = 0
	for _, s in active do
		local t = now * s.freq * (0.8 + 0.2 * windBlend) + s.phase
		local a = s.amp * strength * (math.sin(t) + 0.35 * math.sin(t * 2.3 + 0.6))
		local b = s.amp * strength * 0.45 * math.sin(t * 0.7 + 2.1)
		-- Ветер в основном с запада (вдоль +X): наклон вокруг оси Z, чуть-чуть вокруг X.
		-- Прохожий: растение отклоняется от него и упруго возвращается.
		local lean = Vector3.zero
		if s.soft then
			for _, at in walkers do
				local dx, dz = s.pivot.X - at.X, s.pivot.Z - at.Z
				local d = math.sqrt(dx * dx + dz * dz)
				if d < 4.2 and math.abs(at.Y - s.pivot.Y) < 7 then
					local force = (1 - d / 4.2) * 0.85 / math.max(d, 0.35)
					lean += Vector3.new(dx * force, 0, dz * force)
				end
			end
			s.push = s.push:Lerp(lean, math.min(1, dt * (if lean.Magnitude > s.push.Magnitude then 16 else 5)))
			if s.push.Magnitude > 0.01 then
				b += math.clamp(s.push.Z, -0.9, 0.9)
				a += math.clamp(s.push.X, -0.9, 0.9)
			end
		end
		local rot = CFrame.new(s.pivot) * CFrame.Angles(b, 0, -a - s.amp * 0.4 * (strength - 1)) * CFrame.new(-s.pivot)
		for i, p in s.parts do
			n += 1
			partsBuf[n] = p
			cfBuf[n] = rot * s.origin[i]
		end
	end
	workspace:BulkMoveTo(partsBuf, cfBuf, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ===== Шаги и вода =====


local function particle(parent: Instance, name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = 0
	e.LightInfluence = 1
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- Цвет пыли по материалу земли (у материалов со своей текстурой цвет рельефа белый — берём отсюда).
local M = Enum.Material
local DUST: { [Enum.Material]: string } = {
	[M.Grass] = "B5DC8A",
	[M.LeafyGrass] = "B9DE92",
	[M.Ground] = "D9BC8E",
	[M.Sand] = "F4E6BC",
	[M.Rock] = "C4CBD4",
	[M.Basalt] = "9A8CBC",
	[M.Slate] = "9C8E88",
	[M.Sandstone] = "BC8A70",
	[M.Cobblestone] = "DCCEB2",
	[M.Mud] = "A68ED2",
	[M.Salt] = "C2AEE6",
	[M.Limestone] = "B2A4E6",
	[M.Concrete] = "9A9290",
	[M.Snow] = "FFFFFF",
	[M.Glacier] = "E6F7FF",
	[M.CrackedLava] = "6A5A58",
	[M.Asphalt] = "7A6C68",
}
local dustColors: { [Enum.Material]: Color3 } = {}
local function dustColor(material: Enum.Material): Color3
	local cached = dustColors[material]
	if cached then
		return cached
	end
	local hex = DUST[material]
	local color = if hex then Color3.fromHex(hex) else Color3.fromHex("D9C7A8")
	dustColors[material] = color
	return color
end

local function attachFeet(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid or feet[character] then
		return
	end
	local attach = Instance.new("Attachment")
	attach.Name = "WorldLifeFeet"
	attach.Position = Vector3.new(0, -(root.Size.Y / 2 + humanoid.HipHeight) + 0.2, 0)
	attach.Parent = root
	local dust = particle(attach, "StepDust", {
		Texture = SMOKE,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(1.5, 3),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -2, 0),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
	})
	local ripple = particle(attach, "Ripple", {
		Texture = SMOKE,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular, -- плоско на воде
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.01),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromHex("E8F8FF")),
		Lifetime = NumberRange.new(1.1, 1.5),
		LightInfluence = 0.4,
		LightEmission = 0.3,
	})
	local splash = particle(attach, "Splash", {
		Texture = SPARKLE,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.1) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromHex("DFF6FF"), Color3.fromHex("8FD8FF")),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(8, 14),
		SpreadAngle = Vector2.new(35, 35),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -40, 0),
		LightEmission = 0.4,
	})
	local entry: Feet = {
		character = character,
		root = root,
		humanoid = humanoid,
		attach = attach,
		dust = dust,
		ripple = ripple,
		splash = splash,
		last = root.Position,
		travelled = 0,
		inWater = false,
	}
	feet[character] = entry
	humanoid.StateChanged:Connect(function(_, new)
		local scale = ClientSettings.particleScale()
		if scale <= 0 then
			return
		end
		if new == Enum.HumanoidStateType.Landed and humanoid.FloorMaterial ~= Enum.Material.Water then
			entry.dust.Color = ColorSequence.new(dustColor(humanoid.FloorMaterial))
			entry.dust:Emit(math.ceil(8 * scale))
		end
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			feet[character] = nil
		end
	end)
end

local function stepFx()
	local scale = ClientSettings.particleScale()
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	for _, f in feet do
		local pos = f.root.Position
		local moved = Vector3.new(pos.X - f.last.X, 0, pos.Z - f.last.Z).Magnitude
		f.last = pos
		if scale <= 0 or (pos - eye).Magnitude > FX_RADIUS or moved > 20 then
			continue -- телепорт или далеко — без эффектов
		end
		local material = f.humanoid.FloorMaterial
		local swimming = f.humanoid:GetState() == Enum.HumanoidStateType.Swimming
		local wet = swimming or material == Enum.Material.Water
		if wet and not f.inWater then
			f.splash:Emit(math.ceil(14 * scale))
			f.ripple:Emit(2)
		end
		f.inWater = wet
		f.travelled += moved
		if f.travelled < STEP_DISTANCE then
			continue
		end
		f.travelled = 0
		if wet then
			f.ripple:Emit(1)
		elseif material ~= Enum.Material.Air and material ~= Enum.Material.Plastic and material ~= Enum.Material.SmoothPlastic then
			f.dust.Color = ColorSequence.new(dustColor(material))
			local puffs = if material == Enum.Material.Snow or material == Enum.Material.Sand then 3 else 2
			f.dust:Emit(math.max(1, math.floor(puffs * scale + 0.5)))
		end
	end
end

function WorldLifeController.Start(_self)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(attachFeet, character)
		end)
		if player.Character then
			task.spawn(attachFeet, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)

	task.spawn(function()
		while true do
			scanDecor()
			pickActive()
			task.wait(RESCAN)
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		sway(os.clock(), dt)
		stepFx()
	end)
end

return WorldLifeController
