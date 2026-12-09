--!strict
--[[
	Модели Меллоу из примитивов (ADR-008), стиль «мягкое желе».
	• «Body» — шар физики (невидимый).
	• «Shell» — видимое тело-эллипсоид (SpecialMesh Sphere; клиент сжимает/растягивает её при прыжках), глянцевый блик.
	• Мордочка и детали вида — эллипсоиды и кристаллы, приваренные WeldConstraint, без коллизий и массы.
	AlignOrientation держит существо вертикально; лицо смотрит в −Z (по направлению прыжка).
	Шаблоны строятся один раз и клонируются.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Species = require(ReplicatedStorage.Shared.Config.Species)

local CreatureModels = {}

local templates: { [string]: Model } = {}

local INK = Color3.fromHex("2B2140")
local WHITE = Color3.new(1, 1, 1)
local BLUSH = Color3.fromHex("FF8FB1")

local SIZES: { [string]: number } = {
	mossbun = 3,
	fizzpip = 2.5,
	puddlepuff = 2.8,
	thornback = 3.6,
	emberkin = 2.6,
	glimmerwisp = 2.4,
	boulderbub = 4.2,
}

local function piece(model: Model, body: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.CFrame = body.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = part
	weld.Parent = part
	part.Parent = model
	return part
end

local SHELL_HEIGHT = 0.86 -- высота эллипсоида относительно ширины
local SHELL_DROP = 0.06 -- центр тела ниже центра шара (доля size)

-- Эллипсоид: деталь со SpecialMesh Sphere.
local function orb(model: Model, body: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local part = piece(model, body, name, size, offset, color, material, transparency)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- Точка на передней поверхности тела (−Z) для смещений x, y (доли size).
local function surfaceZ(size: number, x: number, y: number): number
	local r = 0.5
	local v = SHELL_HEIGHT / 2
	local k = 1 - (x / r) ^ 2 - ((y + SHELL_DROP) / v) ^ 2
	return -r * math.sqrt(math.max(k, 0)) * size
end

-- Мордочка: круглые глаза с бликами, улыбка, румянец; блик-«глянец» на теле.
local function face(model: Model, body: BasePart, size: number, eyeY: number?)
	local y = eyeY or 0.06
	for _, side in { -1, 1 } do
		local x = side * 0.19
		local eye = CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.04 * size)
		-- Крупные блестящие глаза (два блика) — главное, что делает слайма милым.
		orb(model, body, "Eye", Vector3.new(0.17, 0.25, 0.1) * size, eye, INK)
		orb(model, body, "Shine", Vector3.new(0.07, 0.07, 0.04) * size, eye * CFrame.new(-side * 0.03 * size, 0.06 * size, -0.045 * size), WHITE, Enum.Material.Neon)
		orb(model, body, "Shine", Vector3.new(0.035, 0.035, 0.03) * size, eye * CFrame.new(side * 0.03 * size, -0.05 * size, -0.045 * size), WHITE, Enum.Material.Neon)
		local bx, by = side * 0.31, y - 0.11
		orb(model, body, "Blush", Vector3.new(0.12, 0.06, 0.04) * size, CFrame.new(bx * size, by * size, surfaceZ(size, bx, by) + 0.01 * size), BLUSH, nil, 0.25)
	end
	-- Улыбка дугой из трёх капель.
	for i = -1, 1 do
		local mx, my = i * 0.045, y - 0.15 + math.abs(i) * 0.022
		orb(model, body, "Mouth", Vector3.new(0.06, 0.035, 0.05) * size, CFrame.new(mx * size, my * size, surfaceZ(size, mx, my) + 0.012 * size) * CFrame.Angles(0, 0, math.rad(i * -28)), INK)
	end
	local gx, gy = -0.2, 0.24
	orb(model, body, "Gloss", Vector3.new(0.16, 0.08, 0.05) * size, CFrame.new(gx * size, gy * size, surfaceZ(size, gx, gy) + 0.012 * size) * CFrame.Angles(math.rad(-30), 0, math.rad(20)), WHITE, nil, 0.35)
end


local function build(speciesId: string): Model
	local def = Species[speciesId]
	assert(def, `unknown species {speciesId}`)
	local size = SIZES[speciesId] or 3

	local model = Instance.new("Model")
	model.Name = def.displayName

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * size
	body.Transparency = 1
	body.CustomPhysicalProperties = PhysicalProperties.new(0.7, 1.2, 0.05, 1, 1)
	body.Parent = model
	model.PrimaryPart = body

	local attachment = Instance.new("Attachment")
	attachment.Name = "RootAttachment"
	attachment.Parent = body
	local align = Instance.new("AlignOrientation")
	align.Name = "Upright"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e6
	align.Responsiveness = 25
	align.Parent = body

	-- Видимое тело: глянцевый эллипсоид, чуть приплюснутый, нижний край у земли.
	local shell = orb(model, body, "Shell", Vector3.new(1, SHELL_HEIGHT, 1) * size, CFrame.new(0, -SHELL_DROP * size, 0), def.color)
	shell.CastShadow = true
	shell.Reflectance = 0.08
	-- Желе: полупрозрачная глянцевая оболочка поверх плотного ядра (глубина цвета, как у мармелада).
	if speciesId == "mossbun" or speciesId == "thornback" or speciesId == "emberkin" then
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.18
		orb(model, body, "Jelly", Vector3.new(0.84, SHELL_HEIGHT * 0.8, 0.84) * size, CFrame.new(0, -SHELL_DROP * size - 0.04 * size, 0.02 * size), def.color:Lerp(Color3.new(0, 0, 0), 0.12))
	end
	local top = (SHELL_HEIGHT / 2 - SHELL_DROP) * size -- верх тела относительно центра шара

	if speciesId == "mossbun" then
		-- Шапочка мха и уши-листья.
		orb(model, body, "Moss", Vector3.new(0.82, 0.24, 0.82) * size, CFrame.new(0, top - 0.06 * size, 0.04 * size), Color3.fromHex("4E9F3D"), Enum.Material.LeafyGrass)
		for _, side in { -1, 1 } do
			orb(model, body, "Ear", Vector3.new(0.16, 0.5, 0.3) * size, CFrame.new(side * 0.24 * size, top + 0.12 * size, 0.05 * size) * CFrame.Angles(0, 0, math.rad(-side * 25)), Color3.fromHex("6CC45E"))
		end
		face(model, body, size)
	elseif speciesId == "fizzpip" then
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.2
		for index, offset in { Vector3.new(0.22, -0.18, 0.15), Vector3.new(-0.2, 0.02, 0.12), Vector3.new(0.05, 0.16, 0.2), Vector3.new(-0.1, -0.22, -0.05), Vector3.new(0.15, 0.05, -0.18) } do
			orb(model, body, `Fizz{index}`, Vector3.one * 0.11 * size, CFrame.new(offset * size), Color3.fromHex("FFE29A"), Enum.Material.Neon)
		end
		-- Искорка-антенна.
		piece(model, body, "Antenna", Vector3.new(0.05, 0.3, 0.05) * size, CFrame.new(0, top + 0.12 * size, 0.05 * size) * CFrame.Angles(math.rad(12), 0, 0), Color3.fromHex("C85A1E"))
		orb(model, body, "Spark", Vector3.one * 0.15 * size, CFrame.new(0, top + 0.29 * size, 0.08 * size), Color3.fromHex("FFD23F"), Enum.Material.Neon)
		face(model, body, size)
	elseif speciesId == "puddlepuff" then
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.35
		orb(model, body, "Core", Vector3.one * 0.42 * size, CFrame.new(0, -0.08 * size, 0.06 * size), Color3.fromHex("CFF4FF"), Enum.Material.Neon, 0.35)
		-- Капля на макушке.
		orb(model, body, "Drop", Vector3.new(0.2, 0.3, 0.2) * size, CFrame.new(0, top + 0.08 * size, 0), Color3.fromHex("7FD3FF"), Enum.Material.Glass, 0.2)
		face(model, body, size, 0.02)
	elseif speciesId == "thornback" then
		-- Кристаллические шипы по спине и сердитые брови.
		for index, offset in {
			CFrame.new(0, top + 0.05 * size, 0.12 * size),
			CFrame.new(-0.22 * size, top - 0.05 * size, 0.18 * size),
			CFrame.new(0.22 * size, top - 0.05 * size, 0.18 * size),
			CFrame.new(0, top - 0.15 * size, 0.38 * size),
		} do
			piece(model, body, `Thorn{index}`, Vector3.new(0.13, 0.32, 0.13) * size, offset * CFrame.Angles(math.rad(-25), math.rad(45), 0), Color3.fromHex("D4B0FF"), Enum.Material.Glass, 0.05)
		end
		face(model, body, size)
		for _, side in { -1, 1 } do
			local x, y = side * 0.19, 0.22
			piece(model, body, "Brow", Vector3.new(0.18, 0.04, 0.05) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.02 * size) * CFrame.Angles(0, 0, math.rad(side * 20)), INK)
		end
	elseif speciesId == "glimmerwisp" then
		-- Ночной огонёк: прозрачное тело с ледяным ядром, кристаллики-«ушки», холодное свечение.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.45
		orb(model, body, "Core", Vector3.one * 0.46 * size, CFrame.new(0, -0.04 * size, 0.04 * size), Color3.fromHex("8FF3FF"), Enum.Material.Neon, 0)
		for _, side in { -1, 1 } do
			piece(model, body, "Crystal", Vector3.new(0.12, 0.34, 0.12) * size, CFrame.new(side * 0.2 * size, top + 0.1 * size, 0.05 * size) * CFrame.Angles(0, math.rad(45), math.rad(-side * 20)), Color3.fromHex("C9B8FF"), Enum.Material.Neon, 0)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("9FE3FF")
		glow.Range = 12
		glow.Brightness = 1.3
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "emberkin" then
		-- Уголёк: тёмно-красное глянцевое тело, светящиеся «трещинки», огонёк-хохолок.
		shell.Reflectance = 0.15
		for index, offset in { Vector3.new(0.3, -0.05, -0.2), Vector3.new(-0.32, 0.02, -0.12), Vector3.new(0.15, -0.22, 0.3), Vector3.new(-0.2, 0.15, 0.3) } do
			local dir = offset.Unit
			local spot = CFrame.lookAt(Vector3.zero, dir) -- плашка «прилегает» к поверхности
			orb(model, body, `Glow{index}`, Vector3.new(0.14, 0.12, 0.05) * size, CFrame.new(dir.X * 0.48 * size, (dir.Y * SHELL_HEIGHT / 2 - SHELL_DROP) * size, dir.Z * 0.48 * size) * spot.Rotation, Color3.fromHex("FFB347"), Enum.Material.Neon)
		end
		orb(model, body, "Flame", Vector3.new(0.22, 0.38, 0.22) * size, CFrame.new(0, top + 0.12 * size, 0.06 * size), Color3.fromHex("FFC24A"), Enum.Material.Neon)
		orb(model, body, "FlameCore", Vector3.new(0.12, 0.2, 0.12) * size, CFrame.new(0, top + 0.06 * size, 0.02 * size), Color3.fromHex("FFF1C2"), Enum.Material.Neon)
		local warmth = Instance.new("PointLight")
		warmth.Color = Color3.fromHex("FF8A3D")
		warmth.Range = 8
		warmth.Brightness = 0.8
		warmth.Parent = shell
		face(model, body, size)
	elseif speciesId == "boulderbub" then
		-- Валунчик: каменная шкурка, камешки на спине, сонные глаза.
		shell.Material = Enum.Material.Slate
		shell.Reflectance = 0
		for index, offset in { Vector3.new(-0.18, 0, 0.12), Vector3.new(0.2, -0.03, 0.18), Vector3.new(0.02, 0.04, 0.32), Vector3.new(-0.3, -0.1, 0.32) } do
			orb(model, body, `Pebble{index}`, Vector3.new(0.2, 0.12, 0.18) * size, CFrame.new(offset.X * size, top + offset.Y * size - 0.04 * size, offset.Z * size), Color3.fromHex("5E4E44"), Enum.Material.Slate)
		end
		orb(model, body, "Moss", Vector3.new(0.3, 0.07, 0.26) * size, CFrame.new(0.05 * size, top - 0.01 * size, -0.05 * size), Color3.fromHex("6E8F4A"), Enum.Material.LeafyGrass)
		face(model, body, size, 0.02)
		for _, side in { -1, 1 } do
			local x, y = side * 0.19, 0.08
			orb(model, body, "Lid", Vector3.new(0.17, 0.09, 0.08) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.015 * size), def.color:Lerp(Color3.new(0, 0, 0), 0.25))
		end
	end

	return model
end

-- Редкий вариант «shimmer»: светлее, глянцевее, золотые искры и свечение.
local SHIMMER_GOLD = Color3.fromHex("FFE27A")
function CreatureModels.applyVariant(model: Model, variant: string)
	if variant ~= "shimmer" then
		return
	end
	local shell = model:FindFirstChild("Shell") :: BasePart?
	local body = model.PrimaryPart
	if shell == nil or body == nil then
		return
	end
	shell.Color = shell.Color:Lerp(SHIMMER_GOLD, 0.35)
	shell.Reflectance = 0.3
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "Shimmer"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(SHIMMER_GOLD)
	sparkles.LightEmission = 1
	sparkles.Rate = 8
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Parent = shell
	local glow = Instance.new("PointLight")
	glow.Color = SHIMMER_GOLD
	glow.Range = 10
	glow.Brightness = 1.2
	glow.Parent = shell
end

function CreatureModels.get(speciesId: string): Model
	local template = templates[speciesId]
	if template == nil then
		template = build(speciesId)
		templates[speciesId] = template
	end
	return template:Clone()
end

return CreatureModels
