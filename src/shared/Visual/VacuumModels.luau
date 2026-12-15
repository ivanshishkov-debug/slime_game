--!strict
--[[
	VacuumModels — 3D-модели пылесосов из примитивов (общие для сервера и клиента: инструмент в руке и превью в UI).

	VacuumModels.build(styleId) -> Model   — силуэт модели (Config/Vacuums.style), детали размечены атрибутом Role;
	VacuumModels.applySkin(model, skin)    — раскраска по ролям (Config/VacuumSkins), детали скина (SkinOrnaments), частицы;
	VacuumModels.makeTool(vacuumId, skinId) -> Tool — инструмент для персонажа.

	Оси модели: −Z — вперёд (насадка), +Y — вверх, начало координат — точка хвата правой рукой.
	Все детали приварены к невидимой «Rig»; Rig соединён с Handle через Weld "RigWeld" (клиент анимирует его C0:
	доставание, отдача при всасывании). Детали с атрибутом Spin (град/с) крутятся на клиенте через свои Weld.
	В насадке — Attachment "Mouth" (точка всасывания); "Fill" — светящийся уровень контейнера (клиент масштабирует).
]]

local Vacuums = require(script.Parent.Parent.Config.Vacuums)
local VacuumSkins = require(script.Parent.Parent.Config.VacuumSkins)
local SkinOrnaments = require(script.Parent.SkinOrnaments)

local VacuumModels = {}

VacuumModels.TOOL_NAME = "Vacuum"

local M = Enum.Material
local Y90 = CFrame.Angles(0, math.rad(90), 0) -- ось цилиндра X → Z
local Z90 = CFrame.Angles(0, 0, math.rad(90)) -- ось цилиндра X → Y

type Builder = {
	model: Model,
	rig: Part,
}

local function newPart(b: Builder, role: string, shape: Enum.PartType, size: Vector3, cframe: CFrame, spin: number?, spinCenter: CFrame?): Part
	local part = Instance.new("Part")
	part.Name = role
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = role ~= "Glow" and role ~= "Tank" and role ~= "Fill"
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("Role", role)
	if spin then
		-- Вращающаяся деталь: обычный Weld (клиент меняет C0), а не WeldConstraint.
		-- Вращение вокруг оси Z центра spinCenter (по умолчанию — вокруг своей оси Z).
		part:SetAttribute("Spin", spin)
		part:SetAttribute("SpinCenter", spinCenter or cframe)
		local weld = Instance.new("Weld")
		weld.Name = "SpinWeld"
		weld.Part0 = b.rig
		weld.Part1 = part
		weld.C0 = cframe
		weld.Parent = part
	else
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = b.rig
		weld.Part1 = part
		weld.Parent = part
	end
	part.Parent = b.model
	return part
end

local function box(b: Builder, role: string, size: Vector3, cframe: CFrame, spin: number?, spinCenter: CFrame?): Part
	return newPart(b, role, Enum.PartType.Block, size, cframe, spin, spinCenter)
end

local function ball(b: Builder, role: string, d: number, pos: Vector3): Part
	return newPart(b, role, Enum.PartType.Ball, Vector3.one * d, CFrame.new(pos))
end

-- Цилиндр вдоль оси Z (вперёд-назад).
local function cylZ(b: Builder, role: string, length: number, d: number, pos: Vector3, spin: number?): Part
	return newPart(b, role, Enum.PartType.Cylinder, Vector3.new(length, d, d), CFrame.new(pos) * Y90, spin)
end

-- Цилиндр вдоль оси Y (вверх).
local function cylY(b: Builder, role: string, length: number, d: number, pos: Vector3): Part
	return newPart(b, role, Enum.PartType.Cylinder, Vector3.new(length, d, d), CFrame.new(pos) * Z90)
end

-- Кольцо (тор) из сегментов. axisCF — ориентация плоскости кольца (по умолчанию кольцо вокруг оси Z).
local function ring(b: Builder, role: string, d: number, thickness: number, center: CFrame, segments: number?, spin: number?)
	local n = segments or 12
	local r = d / 2
	local segLength = 2 * math.pi * r / n + 0.02
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		local offset = center * CFrame.Angles(0, 0, a) * CFrame.new(0, r, 0)
		box(b, role, Vector3.new(segLength, thickness, thickness), offset, spin, center)
	end
end

local function mouth(b: Builder, z: number, y: number, d: number)
	-- Тёмный «зев» насадки и точка всасывания.
	cylZ(b, "Dark", 0.05, d, Vector3.new(0, y, z))
	local attachment = Instance.new("Attachment")
	attachment.Name = "Mouth"
	attachment.CFrame = CFrame.new(0, y, z - 0.05)
	attachment.Parent = b.rig
end

local function grip(b: Builder)
	-- Рукоять под корпусом (её держит рука) и спусковая клавиша.
	box(b, "Dark", Vector3.new(0.3, 0.95, 0.42), CFrame.new(0, 0.02, 0.12) * CFrame.Angles(math.rad(-12), 0, 0))
	box(b, "Accent", Vector3.new(0.14, 0.26, 0.12), CFrame.new(0, 0.12, -0.18))
end

local function fill(b: Builder, size: Vector3, at: Vector3 | CFrame, shape: Enum.PartType?)
	local cframe = if typeof(at) == "CFrame" then at else CFrame.new(at :: Vector3)
	local part = newPart(b, "Fill", shape or Enum.PartType.Ball, size, cframe)
	part:SetAttribute("FullSize", size)
	return part
end

-- ===== Силуэты =====

local STYLES: { [string]: (Builder) -> () } = {}

-- Breeze Compact: капсула, короткая насадка с раструбом, стеклянный шар-контейнер сверху.
STYLES.compact = function(b)
	cylZ(b, "Body", 1.7, 0.95, Vector3.new(0, 0.55, 0.45))
	ball(b, "Body", 0.95, Vector3.new(0, 0.55, 1.3))
	ball(b, "Body", 0.95, Vector3.new(0, 0.55, -0.4))
	for _, z in { -0.1, 0.75 } do
		cylZ(b, "Trim", 0.16, 1.02, Vector3.new(0, 0.55, z))
	end
	for i = 0, 2 do
		box(b, "Dark", Vector3.new(0.06, 0.42, 0.1), CFrame.new(0.47, 0.55, 0.85 + i * 0.18))
		box(b, "Dark", Vector3.new(0.06, 0.42, 0.1), CFrame.new(-0.47, 0.55, 0.85 + i * 0.18))
	end
	ball(b, "Tank", 0.72, Vector3.new(0, 1.08, 0.55))
	cylY(b, "Trim", 0.12, 0.6, Vector3.new(0, 0.82, 0.55))
	fill(b, Vector3.one * 0.5, Vector3.new(0, 1.05, 0.55))
	cylZ(b, "Accent", 1.0, 0.48, Vector3.new(0, 0.5, -1.0))
	cylZ(b, "Glow", 0.07, 0.6, Vector3.new(0, 0.5, -1.25))
	cylZ(b, "Accent", 0.28, 0.74, Vector3.new(0, 0.5, -1.62))
	mouth(b, -1.77, 0.5, 0.6)
	ball(b, "Glow", 0.14, Vector3.new(0, 0.95, 1.25))
	grip(b)
end

-- Gust Hauler: массивный бак-бочка, широкий раструб, ручка для переноски, выхлопные трубы, манометр.
STYLES.heavy = function(b)
	cylZ(b, "Body", 1.7, 1.35, Vector3.new(0, 0.78, 0.6))
	for _, z in { -0.28, 1.47 } do
		cylZ(b, "Trim", 0.16, 1.45, Vector3.new(0, 0.78, z))
	end
	for _, z in { 0.25, 0.95 } do
		cylZ(b, "Accent", 0.1, 1.4, Vector3.new(0, 0.78, z))
	end
	box(b, "Tank", Vector3.new(0.06, 0.55, 0.85), CFrame.new(0.68, 0.78, 0.6))
	fill(b, Vector3.new(0.04, 0.45, 0.75), Vector3.new(0.7, 0.78, 0.6), Enum.PartType.Block)
	box(b, "Dark", Vector3.new(0.2, 0.14, 1.1), CFrame.new(0, 1.62, 0.6))
	for _, z in { 0.12, 1.08 } do
		box(b, "Dark", Vector3.new(0.16, 0.25, 0.14), CFrame.new(0, 1.48, z))
	end
	for _, x in { -0.38, 0.38 } do
		cylY(b, "Trim", 0.55, 0.24, Vector3.new(x, 1.5, 1.25))
		cylY(b, "Dark", 0.05, 0.18, Vector3.new(x, 1.78, 1.25))
	end
	cylZ(b, "Body", 0.85, 0.78, Vector3.new(0, 0.62, -0.62))
	cylZ(b, "Glow", 0.07, 0.86, Vector3.new(0, 0.62, -0.95))
	cylZ(b, "Accent", 0.32, 1.12, Vector3.new(0, 0.62, -1.2))
	cylZ(b, "Trim", 0.08, 1.2, Vector3.new(0, 0.62, -1.38))
	mouth(b, -1.43, 0.62, 0.96)
	local gauge = newPart(b, "Trim", Enum.PartType.Cylinder, Vector3.new(0.08, 0.42, 0.42), CFrame.new(-0.7, 0.92, 0.25))
	gauge.Name = "Gauge"
	box(b, "Glow", Vector3.new(0.03, 0.03, 0.16), CFrame.new(-0.75, 0.95, 0.25) * CFrame.Angles(math.rad(40), 0, 0))
	grip(b)
end

-- Cyclone Pro: обтекаемый корпус, две боковые турбины (крутятся), длинная насадка с кольцами, световая полоса.
STYLES.advanced = function(b)
	cylZ(b, "Body", 2.1, 0.74, Vector3.new(0, 0.52, 0.35))
	ball(b, "Body", 0.74, Vector3.new(0, 0.52, 1.4))
	box(b, "Glow", Vector3.new(0.07, 0.06, 1.9), CFrame.new(0, 0.9, 0.35))
	for _, x in { -0.62, 0.62 } do
		local center = CFrame.new(x, 0.52, 0.65)
		ring(b, "Trim", 0.68, 0.09, center, 12)
		cylZ(b, "Dark", 0.3, 0.6, Vector3.new(x, 0.52, 0.65))
		for k = 0, 2 do
			box(b, "Accent", Vector3.new(0.52, 0.1, 0.04), center * CFrame.new(0, 0, -0.16) * CFrame.Angles(0, 0, k * math.pi / 3), 540, center)
		end
		cylZ(b, "Glow", 0.04, 0.16, Vector3.new(x, 0.52, 0.49))
		box(b, "Body", Vector3.new(math.abs(x) - 0.3, 0.16, 0.3), CFrame.new(x / 2, 0.52, 0.65))
	end
	cylZ(b, "Tank", 0.85, 0.42, Vector3.new(0, 0.95, 0.75))
	fill(b, Vector3.new(0.7, 0.3, 0.3), CFrame.new(0, 0.95, 0.75) * Y90, Enum.PartType.Cylinder)
	cylZ(b, "Accent", 1.55, 0.4, Vector3.new(0, 0.48, -1.35))
	for _, z in { -0.85, -1.3, -1.75 } do
		cylZ(b, "Trim", 0.07, 0.54, Vector3.new(0, 0.48, z))
	end
	cylZ(b, "Glow", 0.06, 0.5, Vector3.new(0, 0.48, -1.95))
	cylZ(b, "Accent", 0.2, 0.62, Vector3.new(0, 0.48, -2.12))
	mouth(b, -2.23, 0.48, 0.5)
	grip(b)
end

-- Tempest X-7: открытая рама, грозовое ядро в стеклянной сфере, катушки на насадке, антенна.
STYLES.experimental = function(b)
	for _, x in { -0.42, 0.42 } do
		for _, y in { 0.15, 0.98 } do
			box(b, "Trim", Vector3.new(0.09, 0.09, 1.75), CFrame.new(x, y, 0.45))
		end
	end
	for _, z in { -0.38, 1.28 } do
		box(b, "Body", Vector3.new(0.95, 0.95, 0.12), CFrame.new(0, 0.56, z))
	end
	ball(b, "Tank", 0.86, Vector3.new(0, 0.56, 0.45))
	fill(b, Vector3.one * 0.55, Vector3.new(0, 0.56, 0.45))
	ring(b, "Glow", 1.0, 0.05, CFrame.new(0, 0.56, 0.45) * CFrame.Angles(math.rad(90), 0, 0), 14, 120)
	cylZ(b, "Body", 1.6, 0.32, Vector3.new(0, 0.56, -1.15))
	for k = 0, 3 do
		ring(b, "Accent", 0.6, 0.07, CFrame.new(0, 0.56, -0.62 - k * 0.32), 10)
	end
	cylZ(b, "Glow", 0.05, 0.36, Vector3.new(0, 0.56, -1.92))
	cylZ(b, "Trim", 0.18, 0.66, Vector3.new(0, 0.56, -1.98))
	mouth(b, -2.08, 0.56, 0.52)
	box(b, "Body", Vector3.new(0.08, 0.6, 0.7), CFrame.new(0, 1.2, 1.0) * CFrame.Angles(math.rad(-25), 0, 0))
	cylY(b, "Dark", 0.75, 0.05, Vector3.new(0.3, 1.35, 1.2))
	ball(b, "Glow", 0.13, Vector3.new(0.3, 1.74, 1.2))
	grip(b)
end

-- Aether Relic: древний корпус с латунными поясами и светящимися рунами, гранёный кристалл, насадка-рог, полумесяцы.
STYLES.ancient = function(b)
	cylZ(b, "Body", 1.55, 1.0, Vector3.new(0, 0.62, 0.55))
	for _, z in { -0.15, 0.55, 1.25 } do
		cylZ(b, "Trim", 0.12, 1.08, Vector3.new(0, 0.62, z))
	end
	for i = 0, 2 do
		for _, x in { -0.5, 0.5 } do
			box(b, "Glow", Vector3.new(0.03, 0.18, 0.08), CFrame.new(x, 0.62 + (i - 1) * 0.2, 0.2 + i * 0.05) * CFrame.Angles(0, 0, math.rad(i * 25)))
			box(b, "Glow", Vector3.new(0.03, 0.08, 0.2), CFrame.new(x, 0.55, 0.9 + i * 0.12))
		end
	end
	local gem = box(b, "Tank", Vector3.new(0.48, 0.48, 0.48), CFrame.new(0, 1.3, 0.55) * CFrame.Angles(math.rad(45), 0, math.rad(45)))
	gem.Name = "Tank"
	fill(b, Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, 1.3, 0.55) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Enum.PartType.Block)
	cylY(b, "Trim", 0.16, 0.5, Vector3.new(0, 1.05, 0.55))
	for _, side in { -1, 1 } do
		for k = 0, 4 do
			local a = math.rad(-60 + k * 30)
			box(b, "Accent", Vector3.new(0.08, 0.12, 0.26), CFrame.new(side * (0.62 + math.cos(a) * 0.32), 0.62 + math.sin(a) * 0.55, 1.15) * CFrame.Angles(0, 0, a))
		end
	end
	local steps = { { -0.5, 0.52 }, { -0.85, 0.6 }, { -1.15, 0.72 }, { -1.4, 0.88 }, { -1.6, 1.05 } }
	for _, step in steps do
		cylZ(b, "Accent", 0.32, step[2], Vector3.new(0, 0.6, step[1]))
	end
	cylZ(b, "Glow", 0.06, 0.95, Vector3.new(0, 0.6, -1.3))
	mouth(b, -1.77, 0.6, 0.92)
	grip(b)
end

-- Nova Core: стеклянная сфера со звездой внутри, две орбиты (крутятся), лепестковая насадка.
STYLES.cosmic = function(b)
	ball(b, "Tank", 1.15, Vector3.new(0, 0.68, 0.55))
	fill(b, Vector3.one * 0.6, Vector3.new(0, 0.68, 0.55))
	ring(b, "Trim", 1.45, 0.07, CFrame.new(0, 0.68, 0.55) * CFrame.Angles(math.rad(70), 0, math.rad(20)), 16, 90)
	ring(b, "Glow", 1.3, 0.05, CFrame.new(0, 0.68, 0.55) * CFrame.Angles(math.rad(110), math.rad(30), 0), 16, -140)
	cylZ(b, "Body", 0.5, 0.75, Vector3.new(0, 0.6, -0.15))
	cylZ(b, "Body", 0.45, 0.75, Vector3.new(0, 0.6, 1.2))
	cylZ(b, "Accent", 1.2, 0.42, Vector3.new(0, 0.6, -0.95))
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		box(b, "Accent", Vector3.new(0.12, 0.42, 0.04), CFrame.new(0, 0.6, -1.6) * CFrame.Angles(0, 0, a) * CFrame.new(0, 0.32, 0) * CFrame.Angles(math.rad(-35), 0, 0))
	end
	cylZ(b, "Glow", 0.06, 0.5, Vector3.new(0, 0.6, -1.5))
	mouth(b, -1.6, 0.6, 0.45)
	grip(b)
end

-- Singularity Engine: тёмная сфера с аккреционным диском, наружное кольцо, насадка-портал.
STYLES.singularity = function(b)
	ball(b, "Dark", 1.05, Vector3.new(0, 0.7, 0.55))
	local disc = newPart(b, "Glow", Enum.PartType.Cylinder, Vector3.new(0.04, 1.9, 1.9), CFrame.new(0, 0.7, 0.55) * Z90, 60, CFrame.new(0, 0.7, 0.55) * CFrame.Angles(math.rad(90), 0, 0))
	disc.Transparency = 0.35
	ring(b, "Trim", 2.05, 0.08, CFrame.new(0, 0.7, 0.55) * CFrame.Angles(math.rad(90), 0, 0), 20, -45)
	ball(b, "Tank", 0.5, Vector3.new(0, 1.35, 0.85))
	fill(b, Vector3.one * 0.36, Vector3.new(0, 1.35, 0.85))
	cylZ(b, "Body", 1.0, 0.5, Vector3.new(0, 0.62, -0.5))
	cylZ(b, "Body", 0.4, 0.7, Vector3.new(0, 0.62, 1.4))
	ring(b, "Glow", 1.0, 0.09, CFrame.new(0, 0.62, -1.15), 16, 200)
	ring(b, "Trim", 1.2, 0.06, CFrame.new(0, 0.62, -1.15), 16)
	mouth(b, -1.12, 0.62, 0.78)
	grip(b)
end

-- ===== Сборка, скин, инструмент =====

function VacuumModels.build(styleId: string): Model
	local model = Instance.new("Model")
	model.Name = "VacuumModel"
	local rig = Instance.new("Part")
	rig.Name = "Rig"
	rig.Size = Vector3.one * 0.2
	rig.Transparency = 1
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.Massless = true
	rig.CFrame = CFrame.identity
	rig.Parent = model
	model.PrimaryPart = rig
	local builder = STYLES[styleId] or STYLES.compact
	builder({ model = model, rig = rig })
	model:SetAttribute("Style", styleId)
	return model
end

local EFFECTS: { [string]: { texture: string, rate: number, speed: NumberRange, lifetime: NumberRange, size: number, accel: Vector3?, emission: number? } } = {
	sparkle = { texture = "rbxasset://textures/particles/sparkles_main.dds", rate = 6, speed = NumberRange.new(0.2, 0.6), lifetime = NumberRange.new(0.6, 1.1), size = 0.25, emission = 1 },
	stars = { texture = "rbxasset://textures/particles/sparkles_main.dds", rate = 9, speed = NumberRange.new(0.1, 0.4), lifetime = NumberRange.new(1, 1.6), size = 0.18, emission = 1 },
	embers = { texture = "rbxasset://textures/particles/fire_main.dds", rate = 10, speed = NumberRange.new(0.6, 1.4), lifetime = NumberRange.new(0.5, 0.9), size = 0.16, accel = Vector3.new(0, 2.5, 0), emission = 1 },
	snow = { texture = "rbxasset://textures/particles/sparkles_main.dds", rate = 7, speed = NumberRange.new(0.2, 0.5), lifetime = NumberRange.new(1, 1.6), size = 0.14, accel = Vector3.new(0, -1, 0), emission = 0.4 },
	bubbles = { texture = "rbxasset://textures/particles/sparkles_main.dds", rate = 5, speed = NumberRange.new(0.3, 0.7), lifetime = NumberRange.new(0.8, 1.3), size = 0.2, accel = Vector3.new(0, 1.5, 0), emission = 0.3 },
	wisps = { texture = "rbxasset://textures/particles/smoke_main.dds", rate = 6, speed = NumberRange.new(0.2, 0.5), lifetime = NumberRange.new(0.8, 1.3), size = 0.35, accel = Vector3.new(0, 1, 0), emission = 1 },
	bolts = { texture = "rbxasset://textures/particles/sparkles_main.dds", rate = 14, speed = NumberRange.new(1.5, 3), lifetime = NumberRange.new(0.1, 0.25), size = 0.22, emission = 1 },
}

local function surface(part: BasePart, spec: any)
	part.Color = spec.color
	part.Material = spec.material
	part.Reflectance = spec.reflectance or 0
end

function VacuumModels.applySkin(model: Model, skinId: string?)
	local skin = VacuumSkins.get(skinId)
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local role = part:GetAttribute("Role")
		if role == "Body" then
			surface(part, skin.body)
		elseif role == "Trim" then
			surface(part, skin.trim)
		elseif role == "Accent" then
			surface(part, skin.accent)
		elseif role == "Dark" then
			surface(part, skin.dark)
		elseif role == "Glow" then
			part.Color = skin.glow
			part.Material = M.Neon
		elseif role == "Tank" then
			part.Color = skin.tank
			part.Material = M.Glass
			part.Transparency = 0.45
			part.Reflectance = 0.15
		elseif role == "Fill" then
			part.Color = skin.glow
			part.Material = M.Neon
			part.Transparency = 0.15
		end
	end
	local rig = model.PrimaryPart
	if rig == nil then
		return
	end
	SkinOrnaments.apply(model, skin.id, (model:GetAttribute("Style") :: string?) or "compact")
	local old = rig:FindFirstChild("SkinEffect")
	if old then
		old:Destroy()
	end
	local light = rig:FindFirstChild("SkinLight") :: PointLight?
	if light == nil then
		local created = Instance.new("PointLight")
		created.Name = "SkinLight"
		created.Range = 5
		created.Brightness = 0.6
		created.Shadows = false
		created.Parent = rig
		light = created
	end
	(light :: PointLight).Color = skin.glow
	local effect = skin.effect and EFFECTS[skin.effect]
	if effect then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SkinEffect"
		emitter.Texture = effect.texture
		emitter.Color = ColorSequence.new(skin.effectColor or skin.glow)
		emitter.LightEmission = effect.emission or 1
		emitter.Rate = effect.rate
		emitter.Speed = effect.speed
		emitter.Lifetime = effect.lifetime
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = effect.accel or Vector3.zero
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, effect.size), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		emitter.Parent = rig
		-- Объём излучения — вокруг корпуса.
		rig.Size = Vector3.new(1.2, 1.2, 2.2)
	end
	model:SetAttribute("Skin", skin.id)
	model:SetAttribute("SkinAnim", skin.anim or "")
	model:SetAttribute("GlowColor", skin.glow)
end

-- Инструмент: невидимый Handle в точке хвата, модель приварена к нему через RigWeld.
function VacuumModels.makeTool(vacuumId: string?, skinId: string?): Tool
	local def = Vacuums.get(vacuumId)
	local tool = Instance.new("Tool")
	tool.Name = VacuumModels.TOOL_NAME
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool.Grip = CFrame.new(0, -0.1, 0.05)
	tool:SetAttribute("VacuumId", def.id)
	tool:SetAttribute("SkinId", VacuumSkins.get(skinId).id)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, 0.6, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = tool

	local model = VacuumModels.build(def.style)
	VacuumModels.applySkin(model, skinId)
	local rig = model.PrimaryPart :: BasePart
	model:PivotTo(handle.CFrame)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "RigWeld"
	weld.Part0 = handle
	weld.Part1 = rig
	weld.C0 = CFrame.identity
	weld.Parent = rig
	model.Parent = tool
	return tool
end

return VacuumModels
