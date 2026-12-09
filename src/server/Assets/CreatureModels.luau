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
local Variants = require(ReplicatedStorage.Shared.Config.Variants)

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
	sproutling = 2.4,
	petalpuff = 2.8,
	honeyblob = 3.2,
	buzzlet = 2.3,
	pebblet = 2.4,
	mushmallow = 2.9,
	dandelune = 2.4,
	hopskip = 2.8,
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
	local size = (SIZES[speciesId] or 3) * 1.25 -- крупнее, чтобы не терялись в объёмной траве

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
	local clear = { fizzpip = true, puddlepuff = true, glimmerwisp = true, boulderbub = true, dandelune = true }
	if not clear[speciesId] then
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
	elseif speciesId == "sproutling" then
		-- Росток: стебелёк с двумя листиками, веснушки.
		piece(model, body, "Stem", Vector3.new(0.06, 0.28, 0.06) * size, CFrame.new(0, top + 0.1 * size, 0.02 * size), Color3.fromHex("5E9E3A"))
		for _, side in { -1, 1 } do
			orb(model, body, "Leaf", Vector3.new(0.3, 0.07, 0.16) * size, CFrame.new(side * 0.14 * size, top + 0.24 * size, 0.02 * size) * CFrame.Angles(0, 0, math.rad(side * 25)), Color3.fromHex("6CC64C"), Enum.Material.SmoothPlastic)
		end
		face(model, body, size)
		for index, x in { -0.3, -0.26, 0.26, 0.3 } do
			local y = -0.02 + (index % 2) * 0.03
			orb(model, body, "Freckle", Vector3.new(0.03, 0.03, 0.02) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.008 * size), Color3.fromHex("7BA34A"))
		end
	elseif speciesId == "petalpuff" then
		-- Цветочная корона: шесть лепестков вокруг жёлтой серединки.
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			orb(model, body, "Petal", Vector3.new(0.3, 0.07, 0.16) * size, CFrame.new(math.cos(a) * 0.17 * size, top + 0.02 * size, math.sin(a) * 0.17 * size) * CFrame.Angles(0, -a, math.rad(18)), if i % 2 == 0 then Color3.fromHex("FF7FB0") else Color3.fromHex("FFD1E3"))
		end
		orb(model, body, "FlowerHeart", Vector3.new(0.16, 0.09, 0.16) * size, CFrame.new(0, top + 0.05 * size, 0), Color3.fromHex("FFD23F"))
		face(model, body, size)
	elseif speciesId == "honeyblob" then
		-- Медовый: янтарное тело, капли мёда стекают с макушки, соты на боку.
		shell.Color = Color3.fromHex("FFB52E")
		for index, offset in { Vector3.new(-0.2, 0, 0.1), Vector3.new(0.18, -0.03, 0.05), Vector3.new(0.02, 0.02, 0.25) } do
			orb(model, body, `Drip{index}`, Vector3.new(0.12, 0.22, 0.12) * size, CFrame.new(offset.X * size, top - 0.08 * size + offset.Y * size, offset.Z * size), Color3.fromHex("FF9A1F"), Enum.Material.Glass, 0.1)
		end
		orb(model, body, "HoneyCap", Vector3.new(0.6, 0.14, 0.6) * size, CFrame.new(0, top - 0.03 * size, 0.04 * size), Color3.fromHex("FF9A1F"), Enum.Material.Glass, 0.1)
		face(model, body, size)
	elseif speciesId == "buzzlet" then
		-- Жужжалка: полоски, крылышки, усики с огоньками.
		for _, y in { 0.3, -0.3 } do
			local d = math.sqrt(math.max(1 - (y / (SHELL_HEIGHT / 2)) ^ 2, 0)) + 0.03
			orb(model, body, "Stripe", Vector3.new(d, 0.09, d) * size, CFrame.new(0, (-SHELL_DROP + y) * size, 0), INK)
		end
		for _, side in { -1, 1 } do
			orb(model, body, "Wing", Vector3.new(0.34, 0.5, 0.05) * size, CFrame.new(side * 0.24 * size, top + 0.05 * size, 0.3 * size) * CFrame.Angles(math.rad(-20), math.rad(side * 30), math.rad(side * -30)), Color3.fromHex("E6F7FF"), Enum.Material.Glass, 0.35)
			piece(model, body, "Antenna", Vector3.new(0.04, 0.26, 0.04) * size, CFrame.new(side * 0.1 * size, top + 0.1 * size, -0.08 * size) * CFrame.Angles(math.rad(-15), 0, math.rad(side * -20)), INK)
			orb(model, body, "AntennaTip", Vector3.one * 0.08 * size, CFrame.new(side * 0.15 * size, top + 0.23 * size, -0.12 * size), Color3.fromHex("FFE14D"), Enum.Material.Neon)
		end
		face(model, body, size)
	elseif speciesId == "pebblet" then
		-- Галечка: гладкие речные камешки на спине.
		for index, offset in { Vector3.new(-0.12, 0, 0.12), Vector3.new(0.14, -0.03, 0.16), Vector3.new(0, 0.02, 0.3), Vector3.new(0.02, 0.03, -0.02) } do
			orb(model, body, `Pebble{index}`, Vector3.new(0.22, 0.09, 0.18) * size, CFrame.new(offset.X * size, top + offset.Y * size - 0.03 * size, offset.Z * size) * CFrame.Angles(0, index, 0), if index % 2 == 0 then Color3.fromHex("C9D3DC") else Color3.fromHex("7D8C99"), Enum.Material.Slate)
		end
		face(model, body, size, 0.02)
	elseif speciesId == "mushmallow" then
		-- Грибок: широкая красная шляпка в белый горошек.
		local capY = top + 0.02 * size
		orb(model, body, "Cap", Vector3.new(1.12, 0.42, 1.12) * size, CFrame.new(0, capY, 0.02 * size), Color3.fromHex("E8543F"))
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2
			local r = if i == 7 then 0 else 0.3
			orb(model, body, "CapDot", Vector3.new(0.13, 0.05, 0.13) * size, CFrame.new(math.cos(a) * r * size, capY + (if i == 7 then 0.2 else 0.15) * size, math.sin(a) * r * size) * CFrame.Angles(math.cos(a) * r * -0.9, 0, math.sin(a) * r * 0.9), WHITE)
		end
		face(model, body, size, -0.02)
	elseif speciesId == "dandelune" then
		-- Одуванчик: лёгкое тело и пушистая головка семян.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.3
		piece(model, body, "Stem", Vector3.new(0.05, 0.16, 0.05) * size, CFrame.new(0, top + 0.06 * size, 0), Color3.fromHex("8FCF6A"))
		for i = 1, 14 do
			local a = i * 2.4
			local h = (i / 14) * 2 - 1
			local r = math.sqrt(1 - h * h) * 0.22
			orb(model, body, "Fluff", Vector3.one * 0.13 * size, CFrame.new(math.cos(a) * r * size, top + (0.24 + h * 0.18) * size, math.sin(a) * r * size), WHITE, Enum.Material.Neon, 0.3)
		end
		face(model, body, size)
	elseif speciesId == "hopskip" then
		-- Прыгунок-лягушонок: глаза-бугорки на макушке, широкая улыбка, листик кувшинки.
		for _, side in { -1, 1 } do
			local bump = CFrame.new(side * 0.17 * size, top - 0.02 * size, -0.12 * size)
			orb(model, body, "EyeBump", Vector3.new(0.26, 0.22, 0.24) * size, bump, def.color)
			orb(model, body, "Eye", Vector3.new(0.14, 0.16, 0.08) * size, bump * CFrame.new(0, 0.02 * size, -0.1 * size), INK)
			orb(model, body, "Shine", Vector3.new(0.05, 0.05, 0.03) * size, bump * CFrame.new(-side * 0.02 * size, 0.06 * size, -0.14 * size), WHITE, Enum.Material.Neon)
			orb(model, body, "Blush", Vector3.new(0.12, 0.06, 0.04) * size, CFrame.new(side * 0.3 * size, -0.05 * size, surfaceZ(size, side * 0.3, -0.05) + 0.01 * size), BLUSH, nil, 0.25)
		end
		for i = -2, 2 do
			local mx, my = i * 0.05, 0.0 + math.abs(i) * 0.018
			orb(model, body, "Mouth", Vector3.new(0.06, 0.03, 0.05) * size, CFrame.new(mx * size, my * size, surfaceZ(size, mx, my) + 0.012 * size) * CFrame.Angles(0, 0, math.rad(i * -18)), INK)
		end
		orb(model, body, "LilyPad", Vector3.new(0.42, 0.04, 0.42) * size, CFrame.new(0.04 * size, top + 0.02 * size, 0.16 * size), Color3.fromHex("3E9E5A"))
		for index, offset in { Vector3.new(0.3, 0.05, 0.2), Vector3.new(-0.32, -0.08, 0.15), Vector3.new(0.12, -0.2, 0.34) } do
			local dir = offset.Unit
			orb(model, body, `Spot{index}`, Vector3.new(0.12, 0.1, 0.04) * size, CFrame.new(dir.X * 0.49 * size, (dir.Y * SHELL_HEIGHT / 2 - SHELL_DROP) * size, dir.Z * 0.49 * size) * CFrame.lookAt(Vector3.zero, dir).Rotation, Color3.fromHex("2F8F55"))
		end
	end

	return model
end

-- Редкие варианты (Config/Variants): shimmer — золотой блеск; giant — крупнее; swift — мельче, с ветерком; rainbow — переливается.
local SHIMMER_GOLD = Color3.fromHex("FFE27A")
function CreatureModels.applyVariant(model: Model, variant: string)
	local shell = model:FindFirstChild("Shell") :: BasePart?
	local body = model.PrimaryPart
	if shell == nil or body == nil then
		return
	end
	local def = Variants.get(variant)
	if def and def.scale ~= 1 then
		model:ScaleTo(model:GetScale() * def.scale)
	end
	if variant == "swift" then
		-- Шустрый: голубые «ветерки» за спиной.
		local wind = Instance.new("ParticleEmitter")
		wind.Name = "SwiftWind"
		wind.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		wind.Color = ColorSequence.new(Color3.fromHex("BFEFFF"))
		wind.LightEmission = 0.6
		wind.Rate = 14
		wind.Lifetime = NumberRange.new(0.3, 0.5)
		wind.Speed = NumberRange.new(0, 0.5)
		wind.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
		wind.Parent = shell
		return
	elseif variant == "rainbow" then
		-- Радужный: цвет переливается на клиенте (CreatureVisualController), здесь — искры всех цветов.
		shell.Reflectance = 0.25
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "RainbowSparkles"
		sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("FF5A5A")),
			ColorSequenceKeypoint.new(0.33, Color3.fromHex("FFE14D")),
			ColorSequenceKeypoint.new(0.66, Color3.fromHex("5AD7FF")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("C77DFF")),
		})
		sparkles.LightEmission = 1
		sparkles.Rate = 12
		sparkles.Lifetime = NumberRange.new(0.8, 1.4)
		sparkles.Speed = NumberRange.new(0.5, 1.5)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
		sparkles.Parent = shell
		return
	elseif variant ~= "shimmer" then
		return -- giant: только размер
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
