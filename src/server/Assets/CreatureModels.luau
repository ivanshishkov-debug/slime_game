--!strict
--[[
	Модели Меллоу из примитивов (ADR-008), блочный стиль под карту.
	• «Body» — шар физики (невидимый): плавные прыжки и перекаты без застревания на углах плиток.
	• «Shell» — видимый куб-тело (клиент сжимает/растягивает его SpecialMesh при прыжках).
	• Мордочка и детали вида — кубики, приваренные WeldConstraint, без коллизий и массы.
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

-- Мордочка на передней грани (−Z): квадратные глаза с бликом, ротик, румянец.
local function face(model: Model, body: BasePart, size: number, eyeY: number?)
	local front = -size * 0.45 - 0.03 -- передняя грань Shell (куб 0.9 × size)
	local y = eyeY or size * 0.08
	for _, side in { -1, 1 } do
		local eye = CFrame.new(side * size * 0.2, y, front)
		piece(model, body, "Eye", Vector3.new(size * 0.14, size * 0.2, 0.06), eye, INK)
		piece(model, body, "Shine", Vector3.new(size * 0.06, size * 0.06, 0.04), eye * CFrame.new(side * -size * 0.03, size * 0.05, -0.04), WHITE, Enum.Material.Neon)
		piece(model, body, "Blush", Vector3.new(size * 0.12, size * 0.06, 0.04), CFrame.new(side * size * 0.33, y - size * 0.14, front), BLUSH)
	end
	piece(model, body, "Mouth", Vector3.new(size * 0.12, size * 0.05, 0.05), CFrame.new(0, y - size * 0.17, front), INK)
end

local function build(speciesId: string): Model
	local def = Species[speciesId]
	assert(def, `unknown species {speciesId}`)
	local size = SIZES[speciesId] or 3
	local half = size / 2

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

	-- Видимое тело: куб чуть меньше шара (углы не торчат сквозь землю).
	local shell = piece(model, body, "Shell", Vector3.one * size * 0.9, CFrame.new(0, -size * 0.04, 0), def.color)
	shell.CastShadow = true

	if speciesId == "mossbun" then
		-- Мох сверху и уши-листочки.
		piece(model, body, "Moss", Vector3.new(size * 0.94, size * 0.18, size * 0.94), CFrame.new(0, half * 0.82, 0), Color3.fromHex("4FA84A"))
		for _, side in { -1, 1 } do
			piece(model, body, "Ear", Vector3.new(size * 0.16, size * 0.5, size * 0.3), CFrame.new(side * size * 0.28, half + size * 0.2, 0) * CFrame.Angles(0, 0, math.rad(-side * 18)), Color3.fromHex("5FBF55"))
			piece(model, body, "EarTip", Vector3.new(size * 0.17, size * 0.14, size * 0.31), CFrame.new(side * size * 0.33, half + size * 0.42, 0) * CFrame.Angles(0, 0, math.rad(-side * 18)), Color3.fromHex("3E8F3A"))
		end
		face(model, body, size)
	elseif speciesId == "fizzpip" then
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.12
		for index, offset in { Vector3.new(0.3, -0.25, 0.25), Vector3.new(-0.35, 0.05, 0.2), Vector3.new(0.05, 0.3, 0.35), Vector3.new(-0.2, -0.35, -0.1) } do
			piece(model, body, `Fizz{index}`, Vector3.one * 0.3, CFrame.new(offset), Color3.fromHex("FFE29A"), Enum.Material.Neon)
		end
		-- Искорка-антенна.
		piece(model, body, "Antenna", Vector3.new(0.12, 0.7, 0.12), CFrame.new(0, half + 0.3, 0), Color3.fromHex("C85A1E"))
		piece(model, body, "Spark", Vector3.one * 0.38, CFrame.new(0, half + 0.75, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), Color3.fromHex("FFD23F"), Enum.Material.Neon)
		face(model, body, size)
	elseif speciesId == "puddlepuff" then
		shell.Material = Enum.Material.Glass
		shell.Transparency = 0.3
		piece(model, body, "Core", Vector3.one * size * 0.45, CFrame.new(0, -size * 0.08, 0), Color3.fromHex("CFF4FF"), Enum.Material.Neon, 0.35)
		-- Капля на макушке.
		piece(model, body, "Drop", Vector3.one * size * 0.22, CFrame.new(0, half + size * 0.1, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), Color3.fromHex("7FD3FF"), Enum.Material.Glass, 0.15)
		face(model, body, size, size * 0.02)
	elseif speciesId == "thornback" then
		-- Кристаллические шипы по спине и сердитые брови.
		for index, offset in {
			CFrame.new(0, half + 0.25, half * 0.3),
			CFrame.new(-size * 0.28, half + 0.1, half * 0.5),
			CFrame.new(size * 0.28, half + 0.1, half * 0.5),
			CFrame.new(0, half * 0.6, half + 0.15),
		} do
			piece(model, body, `Thorn{index}`, Vector3.new(0.5, 1.1, 0.5), offset * CFrame.Angles(math.rad(-25), math.rad(45), 0), Color3.fromHex("D4B0FF"), Enum.Material.Glass, 0.05)
		end
		face(model, body, size)
		for _, side in { -1, 1 } do
			piece(model, body, "Brow", Vector3.new(size * 0.2, size * 0.05, 0.06), CFrame.new(side * size * 0.2, size * 0.24, -size * 0.45 - 0.05) * CFrame.Angles(0, 0, math.rad(side * 20)), INK)
		end
	end

	return model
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
