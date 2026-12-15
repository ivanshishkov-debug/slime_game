--!strict
--[[
	Модели Меллоу из примитивов (ADR-008), стиль «мягкое желе».
	• «Body» — шар физики (невидимый).
	• «Shell» — видимое тело-эллипсоид (SpecialMesh Sphere; клиент сжимает/растягивает её при прыжках), глянцевый блик.
	• Мордочка и детали вида — эллипсоиды и кристаллы, приваренные WeldConstraint, без коллизий и массы.
	AlignOrientation держит существо вертикально; лицо смотрит в −Z (по направлению прыжка).
	Шаблоны строятся один раз и клонируются.
]]

local Shared = script.Parent.Parent

local Species = require(Shared.Config.Species)
local Variants = require(Shared.Config.Variants)

local MeshLibrary = require(script.Parent.MeshLibrary)

local CreatureModels = {}

local templates: { [string]: Model } = {}

local INK = Color3.fromHex("2B2140")
local WHITE = Color3.new(1, 1, 1)
local BLUSH = Color3.fromHex("FF8FB1")

local SIZES: { [string]: number } = {
	gnashling = 3.2,
	thudmaw = 6,
	zipling = 2.2,
	gloopert = 3.4,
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
	duskmote = 2.6,
	sporeling = 2.5,
	inkpuddle = 2.6,
	mothmallow = 2.5,
	hollowhorn = 3.4,
	veilshade = 2.8,
	aurelith = 3,
	cinderpup = 2.6,
	ashling = 2.6,
	magmallow = 3,
	scorchwing = 2.6,
	pyreheart = 4.4,
	solflare = 2.4,
	-- PROMPT 05
	drifflet = 2.8,
	pinepuff = 2.7,
	shardle = 2.6,
	brrbble = 2.6,
	glimmerfrost = 2.5,
	yetling = 3.6,
	polaris = 3,
	-- PROMPT 09: Everwinter
	flurrkin = 2.7,
	mittlet = 2.6,
	globelin = 2.9,
	boreling = 2.5,
	frostfawn = 3,
	wishmallow = 2.6,
	cloverkin = 2.6,
	lumiwick = 2.5,
	geyserling = 2.6,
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


-- ===== Blender-меши (PROMPT 05b, art/blender/slime_models.py) =====
-- Каждый меш вписан в куб 1×1×1 (в ассете — 100 единиц, FBX в сантиметрах). Эллипсоид/брусок детали
-- заменяется на SpecialMesh FileMesh со Scale = размер детали / 100: меш заполняет ту же рамку,
-- поэтому позиции деталей и мордочки не меняются, а сжатие при прыжках (Scale у Shell) работает как раньше.
local MESH_UNIT = 100
local MESH_IDS: { [string]: string } = {
	body = "rbxassetid://125615928462112", -- тело-желе: плоское дно с «юбкой» капель, мягкая макушка
	crystal = "rbxassetid://139710595469969",
	spike = "rbxassetid://120394077183537",
	horn = "rbxassetid://117482260012307",
	flame = "rbxassetid://130819496177131",
	leaf = "rbxassetid://120002287474998",
	clover = "rbxassetid://95799486596855",
}
local MESH_BY_PART: { [string]: string } = {
	Shell = "body",
	Jelly = "body",
	Thorn = "crystal",
	Crystal = "crystal",
	Shard = "crystal",
	Spike = "spike",
	SideSpike = "spike",
	Needle = "spike",
	Horn = "horn",
	Tusk = "horn",
	Flame = "flame",
	TailFlame = "flame",
	Ear = "leaf",
	Leaf = "clover",
}
local MESH_SKIP: { [string]: { [string]: boolean } } = {
	hollowhorn = { Horn = true }, -- рог из бусин — оставить шарами
}

local function applyMeshes(model: Model, speciesId: string)
	local skip = MESH_SKIP[speciesId]
	for _, part in model:GetChildren() do
		local key = part:IsA("BasePart") and MESH_BY_PART[part.Name]
		if key and not (skip and skip[part.Name]) then
			local mesh = part:FindFirstChildOfClass("SpecialMesh") or Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = MESH_IDS[key]
			mesh.Scale = (part :: BasePart).Size / MESH_UNIT
			mesh.Parent = part
		end
	end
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
	local clear = { fizzpip = true, puddlepuff = true, glimmerwisp = true, boulderbub = true, dandelune = true, inkpuddle = true, veilshade = true, aurelith = true, ashling = true, magmallow = true, pyreheart = true, solflare = true, shardle = true, glimmerfrost = true, polaris = true, geyserling = true, globelin = true, boreling = true, frostfawn = true, wishmallow = true }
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
	elseif speciesId == "duskmote" then
		-- Сумеречный пушок: светящиеся веснушки и пушистая чёлка.
		for index, offset in { Vector3.new(0.3, 0.05, -0.25), Vector3.new(-0.34, 0.1, -0.12), Vector3.new(0.18, 0.22, 0.3), Vector3.new(-0.22, -0.15, 0.32), Vector3.new(0.4, -0.12, 0.1) } do
			local dir = offset.Unit
			orb(model, body, `Freckle{index}`, Vector3.new(0.08, 0.08, 0.04) * size, CFrame.new(dir.X * 0.49 * size, (dir.Y * SHELL_HEIGHT / 2 - SHELL_DROP) * size, dir.Z * 0.49 * size) * CFrame.lookAt(Vector3.zero, dir).Rotation, Color3.fromHex("E8D8FF"), Enum.Material.Neon)
		end
		orb(model, body, "Tuft", Vector3.new(0.34, 0.18, 0.28) * size, CFrame.new(0, top + 0.02 * size, -0.05 * size), Color3.fromHex("B49BF0"))
		orb(model, body, "TuftTip", Vector3.new(0.16, 0.14, 0.14) * size, CFrame.new(0.06 * size, top + 0.12 * size, -0.02 * size), Color3.fromHex("CDB8FF"))
		face(model, body, size)
	elseif speciesId == "sporeling" then
		-- Спорыш: светящаяся синяя шляпка с точками, спорки вокруг.
		local capY = top + 0.04 * size
		orb(model, body, "Cap", Vector3.new(0.95, 0.38, 0.95) * size, CFrame.new(0, capY, 0.02 * size), Color3.fromHex("2C6FD1"))
		orb(model, body, "CapRim", Vector3.new(0.98, 0.08, 0.98) * size, CFrame.new(0, capY - 0.12 * size, 0.02 * size), Color3.fromHex("7FD4FF"), Enum.Material.Neon)
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			orb(model, body, "Spot", Vector3.new(0.1, 0.05, 0.1) * size, CFrame.new(math.cos(a) * 0.24 * size, capY + 0.14 * size, math.sin(a) * 0.24 * size), Color3.fromHex("A8F0FF"), Enum.Material.Neon)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("6FD0FF")
		glow.Range = 9
		glow.Brightness = 0.9
		glow.Parent = shell
		face(model, body, size, -0.03)
	elseif speciesId == "inkpuddle" then
		-- Чернильная капля: глянцевое тёмное тело, серебряные глаза, капля-хвостик.
		shell.Reflectance = 0.35
		orb(model, body, "Drip", Vector3.new(0.2, 0.34, 0.2) * size, CFrame.new(0, top + 0.1 * size, 0.12 * size) * CFrame.Angles(math.rad(-20), 0, 0), def.color, Enum.Material.Glass, 0.05)
		for _, side in { -1, 1 } do
			local x, y = side * 0.18, 0.06
			orb(model, body, "Eye", Vector3.new(0.17, 0.2, 0.08) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y)), Color3.fromHex("DDE6F5"), Enum.Material.Neon)
			orb(model, body, "Pupil", Vector3.new(0.07, 0.12, 0.05) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) - 0.035 * size), INK)
		end
	elseif speciesId == "mothmallow" then
		-- Мотылёк: пушистый воротник, широкие пятнистые крылья, перистые усики.
		orb(model, body, "Collar", Vector3.new(0.9, 0.2, 0.9) * size, CFrame.new(0, -0.02 * size, 0), Color3.fromHex("FFFFFF"), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			orb(model, body, "Wing", Vector3.new(0.6, 0.55, 0.05) * size, CFrame.new(side * 0.36 * size, top - 0.02 * size, 0.25 * size) * CFrame.Angles(math.rad(-10), math.rad(side * 35), math.rad(side * -20)), Color3.fromHex("CDB6F2"), Enum.Material.Fabric)
			orb(model, body, "WingEye", Vector3.new(0.18, 0.18, 0.06) * size, CFrame.new(side * 0.4 * size, top + 0.02 * size, 0.27 * size) * CFrame.Angles(math.rad(-10), math.rad(side * 35), 0), Color3.fromHex("7A4FD0"), Enum.Material.Neon)
			orb(model, body, "Feeler", Vector3.new(0.16, 0.24, 0.04) * size, CFrame.new(side * 0.12 * size, top + 0.16 * size, -0.12 * size) * CFrame.Angles(math.rad(-25), 0, math.rad(side * -25)), Color3.fromHex("9A84C8"))
		end
		face(model, body, size)
	elseif speciesId == "hollowhorn" then
		-- Совиный старейшина: закрученные рожки, перьевые «брови», огромные глаза-луны.
		orb(model, body, "Belly", Vector3.new(0.62, 0.55, 0.3) * size, CFrame.new(0, -0.15 * size, -0.32 * size), Color3.fromHex("D9BE96"), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			for k = 0, 2 do
				orb(model, body, "Horn", Vector3.new(0.12, 0.12, 0.12) * size * (1 - k * 0.18), CFrame.new(side * (0.24 + k * 0.08) * size, top + (0.06 + k * 0.1) * size, (0.05 - k * 0.07) * size), Color3.fromHex("EADBC0"))
			end
			local x, y = side * 0.17, 0.12
			orb(model, body, "EyeRing", Vector3.new(0.26, 0.26, 0.05) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y)), Color3.fromHex("F2C14E"))
			orb(model, body, "Eye", Vector3.new(0.14, 0.16, 0.06) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) - 0.03 * size), INK)
			orb(model, body, "Shine", Vector3.new(0.05, 0.05, 0.03) * size, CFrame.new((x - side * 0.03) * size, (y + 0.04) * size, surfaceZ(size, x, y) - 0.06 * size), WHITE, Enum.Material.Neon)
		end
		orb(model, body, "Beak", Vector3.new(0.09, 0.12, 0.1) * size, CFrame.new(0, -0.03 * size, surfaceZ(size, 0, -0.03) - 0.02 * size), Color3.fromHex("E0A43A"))
	elseif speciesId == "veilshade" then
		-- Дух: почти прозрачный, светящееся ядро, «шлейф» снизу.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.55
		orb(model, body, "Core", Vector3.one * 0.38 * size, CFrame.new(0, 0, 0.04 * size), Color3.fromHex("E8FBFF"), Enum.Material.Neon, 0.1)
		for i = 1, 3 do
			orb(model, body, "Wisp", Vector3.new(0.3, 0.16, 0.3) * size * (1 - i * 0.2), CFrame.new(0, (-SHELL_DROP - SHELL_HEIGHT / 2 - 0.02 - i * 0.07) * size, (0.12 + i * 0.14) * size), Color3.fromHex("BEEBFF"), Enum.Material.Glass, 0.4 + i * 0.12)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("BFF3FF")
		glow.Range = 14
		glow.Brightness = 1.4
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "aurelith" then
		-- Живая жеода: каменная корка, кристаллы, звезда внутри.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.25
		orb(model, body, "Star", Vector3.one * 0.3 * size, CFrame.new(0, -0.05 * size, 0.05 * size), Color3.fromHex("FFF3B0"), Enum.Material.Neon)
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2
			local r = if i == 7 then 0 else 0.22
			piece(model, body, "Crystal", Vector3.new(0.12, 0.38 - (i % 3) * 0.06, 0.12) * size, CFrame.new(math.cos(a) * r * size, top + 0.12 * size, math.sin(a) * r * size + 0.05 * size) * CFrame.Angles(math.sin(a) * 0.35, math.rad(45), -math.cos(a) * 0.35), if i % 2 == 0 then Color3.fromHex("FF8BEA") else Color3.fromHex("9FE7FF"), Enum.Material.Neon)
		end
		for index, offset in { Vector3.new(-0.38, -0.2, 0.1), Vector3.new(0.4, -0.25, 0.05), Vector3.new(0, -0.3, 0.4) } do
			orb(model, body, `Crust{index}`, Vector3.new(0.3, 0.16, 0.26) * size, CFrame.new(offset * size), Color3.fromHex("5D4E6E"), Enum.Material.Slate)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("FFB8F2")
		glow.Range = 14
		glow.Brightness = 1.6
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "cinderpup" then
		-- Угольный щенок: висячие ушки, хвост-огонёк, тёплое пузико.
		orb(model, body, "Belly", Vector3.new(0.5, 0.4, 0.2) * size, CFrame.new(0, -0.2 * size, -0.36 * size), Color3.fromHex("FFC48A"))
		for _, side in { -1, 1 } do
			orb(model, body, "Ear", Vector3.new(0.16, 0.36, 0.22) * size, CFrame.new(side * 0.33 * size, top - 0.08 * size, 0.04 * size) * CFrame.Angles(0, 0, math.rad(side * 35)), Color3.fromHex("C9471E"))
		end
		orb(model, body, "TailFlame", Vector3.new(0.18, 0.32, 0.18) * size, CFrame.new(0, 0.05 * size, 0.5 * size) * CFrame.Angles(math.rad(35), 0, 0), Color3.fromHex("FFB347"), Enum.Material.Neon)
		face(model, body, size)
	elseif speciesId == "ashling" then
		-- Пепельный комок: рыхлые «хлопья», угольки-глаза.
		shell.Material = Enum.Material.Fabric
		for i = 1, 6 do
			local a = i * 1.7
			orb(model, body, "Flake", Vector3.new(0.24, 0.14, 0.22) * size, CFrame.new(math.cos(a) * 0.3 * size, top - 0.05 * size + (i % 2) * 0.05 * size, math.sin(a) * 0.3 * size), Color3.fromHex("B5ADA8"), Enum.Material.Fabric)
		end
		for _, side in { -1, 1 } do
			local x, y = side * 0.18, 0.06
			orb(model, body, "Eye", Vector3.new(0.13, 0.15, 0.06) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y)), Color3.fromHex("FF7A2E"), Enum.Material.Neon)
		end
	elseif speciesId == "magmallow" then
		-- Лавовый: стеклянная кожа, внутри светящаяся магма и пузырьки.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.3
		shell.Color = Color3.fromHex("6B1E12")
		orb(model, body, "Magma", Vector3.new(0.78, SHELL_HEIGHT * 0.62, 0.78) * size, CFrame.new(0, -SHELL_DROP * size - 0.08 * size, 0.02 * size), Color3.fromHex("FF5A1F"), Enum.Material.Neon)
		for index, offset in { Vector3.new(0.15, 0.05, 0.1), Vector3.new(-0.18, -0.1, 0.05), Vector3.new(0.05, 0.15, -0.12) } do
			orb(model, body, `Bubble{index}`, Vector3.one * 0.1 * size, CFrame.new(offset * size), Color3.fromHex("FFE08A"), Enum.Material.Neon)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("FF6A2B")
		glow.Range = 10
		glow.Brightness = 1
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "scorchwing" then
		-- Огнекрыл: пламенные крылья, хохолок-перо.
		for _, side in { -1, 1 } do
			orb(model, body, "Wing", Vector3.new(0.7, 0.34, 0.06) * size, CFrame.new(side * 0.45 * size, top - 0.1 * size, 0.2 * size) * CFrame.Angles(0, math.rad(side * 25), math.rad(side * -25)), Color3.fromHex("FF7A1F"), Enum.Material.Neon)
			orb(model, body, "WingTip", Vector3.new(0.32, 0.2, 0.05) * size, CFrame.new(side * 0.75 * size, top + 0.02 * size, 0.28 * size) * CFrame.Angles(0, math.rad(side * 25), math.rad(side * -40)), Color3.fromHex("FFE173"), Enum.Material.Neon)
		end
		for k = 0, 2 do
			orb(model, body, "Crest", Vector3.new(0.08, 0.26 - k * 0.05, 0.08) * size, CFrame.new((k - 1) * 0.07 * size, top + 0.12 * size, (0.02 + k * 0.05) * size) * CFrame.Angles(math.rad(-25), 0, math.rad((k - 1) * -20)), Color3.fromHex("FF3D2E"), Enum.Material.Neon)
		end
		orb(model, body, "Beak", Vector3.new(0.1, 0.08, 0.12) * size, CFrame.new(0, -0.02 * size, surfaceZ(size, 0, -0.02) - 0.03 * size), Color3.fromHex("FFD23F"))
		face(model, body, size)
	elseif speciesId == "pyreheart" then
		-- Обсидиановый великан: каменные пластины, сквозь трещины горит сердце.
		shell.Material = Enum.Material.Basalt
		shell.Reflectance = 0.05
		orb(model, body, "Heart", Vector3.new(0.26, 0.26, 0.12) * size, CFrame.new(0, -0.12 * size, surfaceZ(size, 0, -0.12) + 0.02 * size), Color3.fromHex("FF3B1F"), Enum.Material.Neon)
		for index, offset in { Vector3.new(-0.22, 0.02, 0.1), Vector3.new(0.24, 0.0, 0.14), Vector3.new(0, 0.05, 0.32), Vector3.new(-0.3, -0.12, 0.34), Vector3.new(0.32, -0.1, 0.34) } do
			piece(model, body, `Plate{index}`, Vector3.new(0.24, 0.1, 0.2) * size, CFrame.new(offset.X * size, top + offset.Y * size - 0.05 * size, offset.Z * size) * CFrame.Angles(math.rad(10), index, 0), Color3.fromHex("1A1418"), Enum.Material.Glass)
		end
		for _, side in { -1, 1 } do
			local x, y = side * 0.2, 0.1
			orb(model, body, "Eye", Vector3.new(0.14, 0.08, 0.06) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y)), Color3.fromHex("FFB347"), Enum.Material.Neon)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("FF4A1F")
		glow.Range = 12
		glow.Brightness = 1.2
		glow.Parent = shell
	elseif speciesId == "solflare" then
		-- Маленькое солнце: золотое ядро и корона лучей.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.2
		orb(model, body, "Sun", Vector3.one * 0.6 * size, CFrame.new(0, -0.05 * size, 0.04 * size), Color3.fromHex("FFE35A"), Enum.Material.Neon)
		for i = 1, 10 do
			local a = i / 10 * math.pi * 2
			piece(model, body, "Ray", Vector3.new(0.07, 0.26, 0.07) * size, CFrame.new(math.cos(a) * 0.28 * size, top + 0.06 * size, math.sin(a) * 0.28 * size) * CFrame.Angles(math.sin(a) * 0.6, 0, -math.cos(a) * 0.6), if i % 2 == 0 then Color3.fromHex("FFF4B8") else Color3.fromHex("FFB020"), Enum.Material.Neon)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("FFD86B")
		glow.Range = 18
		glow.Brightness = 2
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "gnashling" then
		-- Агрессивный: тёмное тело, гребень костяных шипов, горящие злые глаза и зубастая ухмылка (без милого румянца).
		local bone = Color3.fromHex("E8DCC4")
		for i = 0, 6 do
			local t = (i - 3) / 3
			local z = t * 0.34 * size
			local y = top - math.abs(t) * 0.12 * size
			local height = (0.34 - math.abs(t) * 0.12) * size
			piece(model, body, "Spike", Vector3.new(0.12 * size, height, 0.2 * size), CFrame.new(0, y + height * 0.3, z) * CFrame.Angles(math.rad(-20 + t * 30), 0, 0), bone, Enum.Material.SmoothPlastic)
		end
		for _, side in { -1, 1 } do
			piece(model, body, "SideSpike", Vector3.new(0.1, 0.24, 0.14) * size, CFrame.new(side * 0.42 * size, -0.02 * size, 0.05 * size) * CFrame.Angles(0, 0, math.rad(side * -70)), bone, Enum.Material.SmoothPlastic)
			local x, y = side * 0.18, 0.08
			local eye = CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.03 * size)
			orb(model, body, "AngryEye", Vector3.new(0.16, 0.12, 0.06) * size, eye, Color3.fromHex("FF7A3A"), Enum.Material.Neon)
			orb(model, body, "Pupil", Vector3.new(0.05, 0.08, 0.03) * size, eye * CFrame.new(0, 0, -0.03 * size), Color3.fromHex("2A0E08"))
			piece(model, body, "Brow", Vector3.new(0.2, 0.05, 0.05) * size, CFrame.new(x * size, (y + 0.1) * size, surfaceZ(size, x, y + 0.1) + 0.03 * size) * CFrame.Angles(0, 0, math.rad(side * 24)), INK)
		end
		-- Ухмылка: тёмный рот и ряд зубов.
		local my = -0.12
		piece(model, body, "Mouth", Vector3.new(0.34, 0.08, 0.04) * size, CFrame.new(0, my * size, surfaceZ(size, 0, my) + 0.01 * size), Color3.fromHex("2A1418"))
		for i = -2, 2 do
			local tx = i * 0.065
			piece(model, body, "Tooth", Vector3.new(0.045, 0.06, 0.03) * size, CFrame.new(tx * size, (my + 0.015) * size, surfaceZ(size, tx, my) + 0.03 * size) * CFrame.Angles(0, 0, math.rad(45)), bone)
		end
	elseif speciesId == "thudmaw" then
		-- Тяжеловес: каменные пластины на спине, тяжёлый лоб, маленькие сердитые глаза, широкая пасть с клыками снизу.
		local stone = Color3.fromHex("8C7A6A")
		for i = 0, 4 do
			local t = (i - 2) / 2
			piece(model, body, "Plate", Vector3.new(0.42 - math.abs(t) * 0.1, 0.1, 0.22) * size, CFrame.new(0, top - math.abs(t) * 0.05 * size, t * 0.3 * size) * CFrame.Angles(math.rad(-18 + t * 22), 0, 0), stone, Enum.Material.Slate)
		end
		piece(model, body, "Brow", Vector3.new(0.56, 0.12, 0.16) * size, CFrame.new(0, 0.16 * size, surfaceZ(size, 0, 0.16) + 0.04 * size) * CFrame.Angles(math.rad(-12), 0, 0), stone, Enum.Material.Slate)
		for _, side in { -1, 1 } do
			local x, y = side * 0.15, 0.06
			local eye = CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.02 * size)
			orb(model, body, "AngryEye", Vector3.new(0.09, 0.07, 0.05) * size, eye, Color3.fromHex("FFB347"), Enum.Material.Neon)
			local fx = side * 0.12
			piece(model, body, "Tusk", Vector3.new(0.06, 0.13, 0.06) * size, CFrame.new(fx * size, -0.11 * size, surfaceZ(size, fx, -0.14) - 0.01 * size) * CFrame.Angles(0, 0, math.rad(side * -12)), Color3.fromHex("EDE3CF"))
			piece(model, body, "Foot", Vector3.new(0.22, 0.1, 0.3) * size, CFrame.new(side * 0.24 * size, -SHELL_DROP * size - SHELL_HEIGHT * 0.42 * size, 0.04 * size), stone, Enum.Material.Slate)
		end
		piece(model, body, "Mouth", Vector3.new(0.4, 0.07, 0.04) * size, CFrame.new(0, -0.16 * size, surfaceZ(size, 0, -0.16) + 0.01 * size), Color3.fromHex("2A1418"))
	elseif speciesId == "zipling" then
		-- Шустрик: обтекаемое тело, длинные откинутые уши-антенны, большие хитрые глаза, «полосы скорости».
		for _, side in { -1, 1 } do
			piece(model, body, "Ear", Vector3.new(0.08, 0.5, 0.12) * size, CFrame.new(side * 0.16 * size, top + 0.12 * size, 0.12 * size) * CFrame.Angles(math.rad(55), 0, math.rad(side * -18)), Color3.fromHex("F5E66A"))
			orb(model, body, "EarTip", Vector3.new(0.12, 0.12, 0.12) * size, CFrame.new(side * 0.22 * size, top + 0.28 * size, 0.36 * size), Color3.fromHex("FF8A3D"), Enum.Material.Neon)
			local x, y = side * 0.16, 0.06
			local eye = CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.03 * size)
			orb(model, body, "Eye", Vector3.new(0.17, 0.2, 0.06) * size, eye, Color3.new(1, 1, 1))
			orb(model, body, "Pupil", Vector3.new(0.08, 0.12, 0.04) * size, eye * CFrame.new(side * 0.02 * size, 0, -0.025 * size), INK)
			piece(model, body, "Brow", Vector3.new(0.16, 0.035, 0.04) * size, CFrame.new(x * size, (y + 0.15) * size, surfaceZ(size, x, y + 0.15) + 0.03 * size) * CFrame.Angles(0, 0, math.rad(side * 20)), INK)
		end
		for i = 1, 3 do
			piece(model, body, "Streak", Vector3.new(0.05, 0.04, 0.3) * size, CFrame.new((i - 2) * 0.12 * size, -0.05 * size + i * 0.04 * size, 0.42 * size), Color3.fromHex("FFF7C2"), Enum.Material.Neon, 0.3)
		end
		piece(model, body, "Smirk", Vector3.new(0.18, 0.04, 0.03) * size, CFrame.new(0.03 * size, -0.12 * size, surfaceZ(size, 0, -0.12) + 0.01 * size) * CFrame.Angles(0, 0, math.rad(-10)), Color3.fromHex("2A1418"))
	elseif speciesId == "gloopert" then
		-- Плевун: полупрозрачное зелёное желе, вытянутый «носик-трубка», капли жижи, прищуренные глаза.
		shell.Transparency = 0.15
		local goo = Color3.fromHex("A6F06A")
		piece(model, body, "Spout", Vector3.new(0.16, 0.16, 0.22) * size, CFrame.new(0, -0.06 * size, surfaceZ(size, 0, -0.06) - 0.08 * size), goo:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.SmoothPlastic)
		orb(model, body, "SpoutHole", Vector3.new(0.1, 0.1, 0.04) * size, CFrame.new(0, -0.06 * size, surfaceZ(size, 0, -0.06) - 0.19 * size), Color3.fromHex("2A3A14"))
		for _, side in { -1, 1 } do
			local x, y = side * 0.17, 0.12
			local eye = CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.03 * size)
			orb(model, body, "AngryEye", Vector3.new(0.15, 0.08, 0.05) * size, eye, Color3.fromHex("F7FFE0"), Enum.Material.Neon)
			orb(model, body, "Pupil", Vector3.new(0.05, 0.05, 0.03) * size, eye * CFrame.new(0, 0, -0.025 * size), INK)
		end
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2
			orb(model, body, "Drip", Vector3.new(0.1, 0.16, 0.1) * size, CFrame.new(math.cos(a) * 0.4 * size, -0.2 * size, math.sin(a) * 0.36 * size), goo, Enum.Material.Glass, 0.25)
		end
		orb(model, body, "GooCore", Vector3.new(0.36, 0.36, 0.36) * size, CFrame.new(0, -0.08 * size, 0.04 * size), Color3.fromHex("E1FF7A"), Enum.Material.Neon, 0.5)
	-- ===== PROMPT 05: Frostveil и новые виды =====
	elseif speciesId == "drifflet" then
		-- Снежок: пушистая «шапка» из снежных комков и румяные щёчки.
		shell.Material = Enum.Material.Snow
		shell.Transparency = 0
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			orb(model, body, "Fluff", Vector3.new(0.34, 0.24, 0.34) * size, CFrame.new(math.cos(a) * 0.2 * size, top - 0.02 * size, math.sin(a) * 0.2 * size + 0.04 * size), Color3.fromHex("FFFFFF"), Enum.Material.Snow)
		end
		orb(model, body, "Fluff", Vector3.new(0.3, 0.26, 0.3) * size, CFrame.new(0, top + 0.1 * size, 0.04 * size), Color3.fromHex("FFFFFF"), Enum.Material.Snow)
		face(model, body, size)
	elseif speciesId == "pinepuff" then
		-- Хвойная корона: зелёные иглы веером и шишечка.
		for i = 1, 9 do
			local a = i / 9 * math.pi * 2
			piece(model, body, "Needle", Vector3.new(0.07, 0.34, 0.07) * size, CFrame.new(math.cos(a) * 0.2 * size, top + 0.08 * size, math.sin(a) * 0.2 * size + 0.04 * size) * CFrame.Angles(math.sin(a) * 0.7, 0, -math.cos(a) * 0.7), Color3.fromHex("2E6B4A"))
		end
		orb(model, body, "Cone", Vector3.new(0.18, 0.24, 0.18) * size, CFrame.new(0, top + 0.12 * size, 0.04 * size), Color3.fromHex("8A5A32"), Enum.Material.Wood)
		orb(model, body, "SnowDust", Vector3.new(0.5, 0.08, 0.5) * size, CFrame.new(0, top + 0.02 * size, 0.04 * size), Color3.fromHex("F4F8FF"), Enum.Material.Snow)
		face(model, body, size)
	elseif speciesId == "shardle" then
		-- Ледышка: прозрачное тело, гребень ледяных кристаллов.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.3
		orb(model, body, "Core", Vector3.one * 0.44 * size, CFrame.new(0, -0.06 * size, 0.05 * size), Color3.fromHex("CFF4FF"), Enum.Material.Neon, 0.4)
		for i = -2, 2 do
			local h = (0.42 - math.abs(i) * 0.08) * size
			piece(model, body, "Shard", Vector3.new(0.12 * size, h, 0.12 * size), CFrame.new(i * 0.1 * size, top + h * 0.25, 0.12 * size + math.abs(i) * 0.04 * size) * CFrame.Angles(math.rad(-15), math.rad(45), math.rad(-i * 12)), Color3.fromHex("BDEBFF"), Enum.Material.Glass, 0.15)
		end
		face(model, body, size)
	elseif speciesId == "brrbble" then
		-- Банщик: тёплое розовое тело, полотенце-тюрбан, пузырьки пара.
		orb(model, body, "Towel", Vector3.new(0.62, 0.26, 0.62) * size, CFrame.new(0, top + 0.02 * size, 0.04 * size), Color3.fromHex("FFFFFF"), Enum.Material.Fabric)
		orb(model, body, "TowelTop", Vector3.new(0.3, 0.22, 0.3) * size, CFrame.new(0.06 * size, top + 0.16 * size, 0.02 * size), Color3.fromHex("FFFFFF"), Enum.Material.Fabric)
		for index, offset in { Vector3.new(0.38, 0.25, 0.1), Vector3.new(-0.42, 0.32, 0), Vector3.new(0.3, 0.5, -0.05) } do
			orb(model, body, `Bubble{index}`, Vector3.one * (0.1 + index * 0.02) * size, CFrame.new(offset * size), Color3.fromHex("DFF6FF"), Enum.Material.Glass, 0.4)
		end
		face(model, body, size, 0.02)
	elseif speciesId == "glimmerfrost" then
		-- Сияние: мятное светящееся ядро, рожки-ленты (мята и сирень).
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.35
		orb(model, body, "Core", Vector3.one * 0.5 * size, CFrame.new(0, -0.05 * size, 0.04 * size), Color3.fromHex("7DFFC4"), Enum.Material.Neon)
		for _, side in { -1, 1 } do
			for k = 0, 2 do
				piece(model, body, "Ribbon", Vector3.new(0.06, 0.16, 0.06) * size, CFrame.new(side * (0.16 + k * 0.05) * size, top + (0.06 + k * 0.12) * size, 0.08 * size) * CFrame.Angles(0, 0, math.rad(-side * (15 + k * 18))), if k == 1 then Color3.fromHex("B48CFF") else Color3.fromHex("7DFFC4"), Enum.Material.Neon)
			end
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("7DFFC4")
		glow.Range = 12
		glow.Brightness = 1.3
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "yetling" then
		-- Йети: косматая шуба из клочков, рожки, синяя мордашка, клыки.
		shell.Material = Enum.Material.Fabric
		shell.Transparency = 0
		for i = 1, 12 do
			local a = i / 12 * math.pi * 2
			local y = (i % 3) * 0.12 - 0.15
			if math.sin(a) < -0.25 then
				continue -- спереди (−Z) мордочка открыта
			end
			orb(model, body, "Fur", Vector3.new(0.3, 0.26, 0.3) * size, CFrame.new(math.cos(a) * 0.4 * size, y * size, math.sin(a) * 0.4 * size), Color3.fromHex("EAF0F8"), Enum.Material.Fabric)
		end
		for _, side in { -1, 1 } do
			piece(model, body, "Horn", Vector3.new(0.08, 0.26, 0.08) * size, CFrame.new(side * 0.22 * size, top + 0.08 * size, 0.08 * size) * CFrame.Angles(0, 0, math.rad(-side * 30)), Color3.fromHex("C9B8A0"))
			piece(model, body, "Fang", Vector3.new(0.05, 0.08, 0.03) * size, CFrame.new(side * 0.06 * size, -0.14 * size, surfaceZ(size, side * 0.06, -0.14) - 0.01 * size), Color3.fromHex("FFFFFF"))
		end
		face(model, body, size, 0.08)
	elseif speciesId == "polaris" then
		-- Полярная звезда: прозрачное тело, звезда-ядро из лучей, нимб.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.3
		-- Звезда внутри, за мордочкой (сдвинута назад), лучи короче — не закрывают глаза.
		orb(model, body, "StarCore", Vector3.one * 0.24 * size, CFrame.new(0, -0.1 * size, 0.16 * size), Color3.fromHex("FFFFFF"), Enum.Material.Neon)
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			piece(model, body, "StarRay", Vector3.new(0.07, 0.2, 0.07) * size, CFrame.new(0, -0.1 * size, 0.16 * size) * CFrame.Angles(0, 0, a) * CFrame.new(0, 0.11 * size, 0), Color3.fromHex("CFF1FF"), Enum.Material.Neon)
		end
		local halo = piece(model, body, "Halo", Vector3.new(0.06, 0.6, 0.6) * size, CFrame.new(0, top + 0.18 * size, 0.04 * size) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("BFE8FF"), Enum.Material.Neon, 0.2)
		halo.Shape = Enum.PartType.Cylinder
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("BFE8FF")
		glow.Range = 16
		glow.Brightness = 1.6
		glow.Parent = shell
		face(model, body, size)
	-- ===== PROMPT 09: Everwinter =====
	elseif speciesId == "flurrkin" then
		-- Соня-сугроб: снежный ночной колпак с помпоном, сонные веки, снежинка на щеке.
		shell.Material = Enum.Material.Snow
		shell.Transparency = 0
		orb(model, body, "Fluff", Vector3.new(0.86, 0.26, 0.86) * size, CFrame.new(0, top - 0.04 * size, 0.03 * size), WHITE, Enum.Material.Snow)
		for k = 0, 3 do
			orb(model, body, "Nightcap", Vector3.new(0.5 - k * 0.1, 0.2, 0.5 - k * 0.1) * size, CFrame.new((k * k * 0.035) * size, top + (0.08 + k * 0.1) * size, (0.06 + k * 0.05) * size), if k % 2 == 0 then Color3.fromHex("6E8FE0") else Color3.fromHex("B9CDFB"), Enum.Material.Fabric)
		end
		orb(model, body, "Pompom", Vector3.one * 0.2 * size, CFrame.new(0.42 * size, top + 0.36 * size, 0.24 * size), WHITE, Enum.Material.Snow)
		face(model, body, size)
		for _, side in { -1, 1 } do
			local x, y = side * 0.19, 0.12
			orb(model, body, "Lid", Vector3.new(0.19, 0.12, 0.09) * size, CFrame.new(x * size, y * size, surfaceZ(size, x, y) + 0.01 * size), Color3.fromHex("C3DAF2"))
		end
	elseif speciesId == "mittlet" then
		-- Искатель рук: две вязаные варежки вместо ушей и полосатый шарф.
		for _, side in { -1, 1 } do
			local mitten = piece(model, body, "Mitten", MeshLibrary.size("mitten", 0.46 * size), CFrame.new(side * 0.4 * size, top - 0.02 * size, 0.04 * size) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0) * CFrame.Angles(0, 0, math.rad(if side > 0 then 24 else 24)), Color3.fromHex("E8503F"), Enum.Material.Fabric)
			MeshLibrary.apply(mitten, "mitten")
			orb(model, body, "Cuff", Vector3.new(0.26, 0.1, 0.2) * size, CFrame.new(side * 0.33 * size, top - 0.2 * size, 0.04 * size) * CFrame.Angles(0, 0, math.rad(-side * 24)), Color3.fromHex("FFF1DC"), Enum.Material.Fabric)
		end
		orb(model, body, "Scarf", Vector3.new(1.02, 0.17, 1.02) * size, CFrame.new(0, -0.27 * size, 0), Color3.fromHex("FFF1DC"), Enum.Material.Fabric)
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2
			orb(model, body, "Stripe", Vector3.new(0.12, 0.185, 0.12) * size, CFrame.new(math.cos(a) * 0.46 * size, -0.27 * size, math.sin(a) * 0.46 * size), Color3.fromHex("E8503F"), Enum.Material.Fabric)
		end
		piece(model, body, "ScarfEnd", Vector3.new(0.18, 0.34, 0.07) * size, CFrame.new(0.26 * size, -0.38 * size, -0.45 * size) * CFrame.Angles(math.rad(8), 0, math.rad(10)), Color3.fromHex("FFF1DC"), Enum.Material.Fabric)
		face(model, body, size, 0.08)
	elseif speciesId == "globelin" then
		-- Снежный шар: слайм внутри стеклянного купола на деревянной подставке, крошечная ёлка и снег.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.12
		shell.Color = Color3.fromHex("8FD9F5")
		orb(model, body, "Dome", Vector3.new(1.32, 1.3, 1.32) * size, CFrame.new(0, 0.04 * size, 0), Color3.fromHex("E8FBFF"), Enum.Material.SmoothPlastic, 0.82).Reflectance = 0.12
		local base = piece(model, body, "Stand", Vector3.new(0.16, 1.1, 1.1) * size, CFrame.new(0, -0.5 * size, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromHex("8A5A40"), Enum.Material.Wood)
		base.Shape = Enum.PartType.Cylinder
		orb(model, body, "SnowFloor", Vector3.new(1.04, 0.16, 1.04) * size, CFrame.new(0, -0.42 * size, 0), WHITE, Enum.Material.Snow)
		local tree = piece(model, body, "TinyPine", Vector3.new(0.3, 0.42, 0.3) * size, CFrame.new(0.4 * size, -0.2 * size, 0.28 * size), Color3.fromHex("2F8F6B"))
		MeshLibrary.apply(tree, "pine")
		for index, offset in { Vector3.new(0.3, 0.42, -0.2), Vector3.new(-0.42, 0.28, 0.1), Vector3.new(0.1, 0.52, 0.2), Vector3.new(-0.2, 0.48, -0.25), Vector3.new(0.46, 0.12, 0.05), Vector3.new(-0.46, -0.05, -0.2) } do
			orb(model, body, `Flake{index}`, Vector3.one * 0.06 * size, CFrame.new(offset * size), WHITE, Enum.Material.Neon)
		end
		face(model, body, size)
	elseif speciesId == "boreling" then
		-- Хвост сияния: тёмное ночное тело со звёздами, лента из трёх светящихся волн.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.22
		orb(model, body, "Core", Vector3.one * 0.5 * size, CFrame.new(0, -0.06 * size, 0.06 * size), Color3.fromHex("3E2FA0"), Enum.Material.SmoothPlastic, 0.1)
		for k = 0, 6 do
			local u = k / 6
			local ribbon = piece(model, body, "Ribbon", Vector3.new(0.06, 0.34 - u * 0.16, 0.2) * size, CFrame.new(math.sin(k * 0.95) * 0.14 * size, (0.12 + math.sin(k * 0.7) * 0.08) * size, (0.46 + k * 0.15) * size) * CFrame.Angles(0, math.cos(k * 0.95) * 0.8, 0), Color3.fromHex("6BFFC4"):Lerp(Color3.fromHex("B48CFF"), u), Enum.Material.Neon, 0.1 + u * 0.4)
			ribbon.CastShadow = false
		end
		for index, offset in { Vector3.new(0.3, 0.2, -0.24), Vector3.new(-0.34, 0.1, -0.18), Vector3.new(0.12, 0.34, 0.02), Vector3.new(-0.16, 0.32, 0.12), Vector3.new(0.38, -0.08, 0.1) } do
			orb(model, body, `Star{index}`, Vector3.one * 0.05 * size, CFrame.new(offset * size), Color3.fromHex("FFF3C2"), Enum.Material.Neon)
		end
		for _, side in { -1, 1 } do
			orb(model, body, "EarTip", Vector3.new(0.14, 0.3, 0.12) * size, CFrame.new(side * 0.24 * size, top + 0.07 * size, 0.04 * size) * CFrame.Angles(0, 0, math.rad(-side * 22)), Color3.fromHex("8C7BFF"))
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("8CFFD8")
		glow.Range = 13
		glow.Brightness = 1.3
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "frostfawn" then
		-- Оленёнок Короны: хрустальные рожки, пятнышки на спине, большие ушки.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.15
		orb(model, body, "Jelly2", Vector3.new(0.8, 0.66, 0.8) * size, CFrame.new(0, -0.08 * size, 0.02 * size), Color3.fromHex("7FD9CF"))
		for _, side in { -1, 1 } do
			local dims = MeshLibrary.size("antler", 0.62 * size)
			local antler = piece(model, body, "Antler", dims, CFrame.new(side * (0.12 * size + dims.X * 0.42), top + dims.Y * 0.42, 0.06 * size) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0), Color3.fromHex("E4FBFF"), Enum.Material.Glass, 0.08)
			MeshLibrary.apply(antler, "antler")
			orb(model, body, "FawnEar", Vector3.new(0.34, 0.16, 0.1) * size, CFrame.new(side * 0.44 * size, top - 0.1 * size, 0.04 * size) * CFrame.Angles(0, 0, math.rad(side * 14)), Color3.fromHex("A8EBDF"))
		end
		for index, offset in { Vector3.new(-0.2, 0.28, 0.26), Vector3.new(0.18, 0.3, 0.22), Vector3.new(0, 0.2, 0.4), Vector3.new(0.3, 0.12, 0.3), Vector3.new(-0.32, 0.1, 0.28) } do
			orb(model, body, `Spot{index}`, Vector3.new(0.12, 0.09, 0.07) * size, CFrame.new(offset * size), WHITE, nil, 0.1)
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("BFFFF5")
		glow.Range = 12
		glow.Brightness = 1.2
		glow.Parent = shell
		face(model, body, size)
		orb(model, body, "Nose", Vector3.new(0.1, 0.07, 0.06) * size, CFrame.new(0, -0.015 * size, surfaceZ(size, 0, -0.015) - 0.01 * size), Color3.fromHex("2B5F73"))
	elseif speciesId == "wishmallow" then
		-- Упавшая звезда: тёплое сияющее тело, звезда-корона, шлейф искр.
		shell.Material = Enum.Material.Neon
		shell.Color = Color3.fromHex("FFE7A6")
		shell.Transparency = 0.12
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			local ray = piece(model, body, "WishStar", MeshLibrary.size("star", (if i == 5 then 0.5 else 0.26) * size), CFrame.new(math.cos(a) * 0.3 * size, top + (if i == 5 then 0.2 else 0.04) * size, math.sin(a) * 0.3 * size) * CFrame.Angles(0, -a, math.rad(i * 14)), if i % 2 == 0 then Color3.fromHex("FFF6D8") else Color3.fromHex("FFD36B"), Enum.Material.Neon)
			MeshLibrary.apply(ray, "star")
		end
		for k = 1, 5 do
			local tail = piece(model, body, "WishTail", MeshLibrary.size("star", (0.3 - k * 0.04) * size), CFrame.new(math.sin(k * 1.4) * 0.16 * size, (0.06 + k * 0.05) * size, (0.5 + k * 0.17) * size) * CFrame.Angles(0, 0, k), Color3.fromHex("BDF6FF"):Lerp(Color3.fromHex("FFD36B"), k / 5), Enum.Material.Neon, 0.1 + k * 0.12)
			MeshLibrary.apply(tail, "star")
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex("FFE7A6")
		glow.Range = 20
		glow.Brightness = 1.8
		glow.Parent = shell
		face(model, body, size)
	elseif speciesId == "cloverkin" then
		-- Клеверок: четырёхлистник на стебельке.
		piece(model, body, "Stem", Vector3.new(0.05, 0.24, 0.05) * size, CFrame.new(0, top + 0.08 * size, 0.04 * size), Color3.fromHex("3E8F3A"))
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2 + math.rad(45)
			orb(model, body, "Leaf", Vector3.new(0.2, 0.05, 0.16) * size, CFrame.new(math.cos(a) * 0.09 * size, top + 0.2 * size, math.sin(a) * 0.09 * size + 0.04 * size) * CFrame.Angles(0, -a, 0), Color3.fromHex("3FBF5A"))
		end
		face(model, body, size)
	elseif speciesId == "lumiwick" then
		-- Свечка: восковые потёки, фитиль и огонёк.
		for index, x in { -0.24, 0.05, 0.28 } do
			orb(model, body, `Drip{index}`, Vector3.new(0.1, 0.22, 0.1) * size, CFrame.new(x * size, top - 0.12 * size, surfaceZ(size, x, 0.2) + 0.05 * size), Color3.fromHex("FFF4D6"))
		end
		piece(model, body, "Wick", Vector3.new(0.04, 0.14, 0.04) * size, CFrame.new(0, top + 0.05 * size, 0.04 * size), Color3.fromHex("3A2A22"))
		orb(model, body, "Flame", Vector3.new(0.14, 0.24, 0.14) * size, CFrame.new(0, top + 0.2 * size, 0.04 * size), Color3.fromHex("FFC24A"), Enum.Material.Neon)
		local warmth = Instance.new("PointLight")
		warmth.Color = Color3.fromHex("FFC27A")
		warmth.Range = 10
		warmth.Brightness = 1
		warmth.Parent = shell
		face(model, body, size)
	elseif speciesId == "geyserling" then
		-- Гейзер: прозрачное голубое тело, кратер-носик на макушке и облачко пара.
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.25
		orb(model, body, "Core", Vector3.one * 0.42 * size, CFrame.new(0, -0.06 * size, 0.05 * size), Color3.fromHex("E6FBFF"), Enum.Material.Neon, 0.45)
		piece(model, body, "Vent", Vector3.new(0.22, 0.12, 0.22) * size, CFrame.new(0, top + 0.02 * size, 0.04 * size), Color3.fromHex("6B5A50"), Enum.Material.Slate)
		for index, offset in { Vector3.new(0, 0.22, 0.04), Vector3.new(0.08, 0.34, 0), Vector3.new(-0.06, 0.42, 0.06) } do
			orb(model, body, `Steam{index}`, Vector3.one * (0.14 + index * 0.04) * size, CFrame.new(offset.X * size, top + offset.Y * size, offset.Z * size), Color3.fromHex("FFFFFF"), nil, 0.35)
		end
		face(model, body, size)
	end

	applyMeshes(model, speciesId)
	CreatureModels.toyMaterials(model)
	return model
end

-- Материалы рельефа (Grass, Slate, Basalt…) подменены мультяшными текстурами MaterialService (assets/textures):
-- на мелких деталях существ они дают тёмные пятна. Существа и боссы — «игрушки»: гладкий пластик,
-- мох и снег — мягкая ткань. Цвет детали не меняется.
local TOY_MATERIAL: { [Enum.Material]: Enum.Material } = {
	[Enum.Material.Grass] = Enum.Material.Fabric,
	[Enum.Material.LeafyGrass] = Enum.Material.Fabric,
	[Enum.Material.Snow] = Enum.Material.Fabric,
	[Enum.Material.Sand] = Enum.Material.Fabric,
	[Enum.Material.Ground] = Enum.Material.Fabric,
	[Enum.Material.Mud] = Enum.Material.SmoothPlastic,
	[Enum.Material.Slate] = Enum.Material.SmoothPlastic,
	[Enum.Material.Basalt] = Enum.Material.SmoothPlastic,
	[Enum.Material.Rock] = Enum.Material.SmoothPlastic,
	[Enum.Material.Sandstone] = Enum.Material.SmoothPlastic,
	[Enum.Material.Cobblestone] = Enum.Material.SmoothPlastic,
	[Enum.Material.Limestone] = Enum.Material.SmoothPlastic,
	[Enum.Material.Salt] = Enum.Material.SmoothPlastic,
	[Enum.Material.Concrete] = Enum.Material.SmoothPlastic,
}

function CreatureModels.toyMaterials(model: Instance)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local toy = TOY_MATERIAL[part.Material]
			if toy then
				part.Material = toy
			end
		end
	end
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

-- Для боссов (server/Assets/BossModels): те же Blender-меши, что у слаймов.
CreatureModels.MESH_IDS = MESH_IDS
CreatureModels.MESH_UNIT = MESH_UNIT

return CreatureModels
