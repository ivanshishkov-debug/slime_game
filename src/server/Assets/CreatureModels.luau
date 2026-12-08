--!strict
--[[
	Модели Меллоу из примитивов (ADR-008). Корневая часть — «Body» (шар, физика), остальное — декор,
	приваренный WeldConstraint, без коллизий и массы. AlignOrientation держит существо вертикально,
	AI задаёт поворот по направлению прыжка через атрибут CFrame AlignOrientation.
	Шаблоны строятся один раз и клонируются.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Species = require(ReplicatedStorage.Shared.Config.Species)

local CreatureModels = {}

local templates: { [string]: Model } = {}

local EYE_COLOR = Color3.fromHex("2B2235")
local SHINE_COLOR = Color3.new(1, 1, 1)

local function decor(parent: Model, body: BasePart, name: string, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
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
	part.Parent = parent
	return part
end

local function addEyes(model: Model, body: BasePart, radius: number)
	for _, side in { -1, 1 } do
		local eyeOffset = CFrame.new(side * radius * 0.38, radius * 0.25, -radius * 0.86)
		decor(model, body, "Eye", Enum.PartType.Ball, Vector3.one * radius * 0.32, eyeOffset, EYE_COLOR)
		decor(model, body, "Shine", Enum.PartType.Ball, Vector3.one * radius * 0.11, eyeOffset * CFrame.new(radius * 0.06, radius * 0.07, -radius * 0.12), SHINE_COLOR, Enum.Material.Neon)
	end
end

local function build(speciesId: string): Model
	local def = Species[speciesId]
	assert(def, `unknown species {speciesId}`)

	local diameter = if speciesId == "fizzpip" then 2.5 elseif speciesId == "thornback" then 3.5 else 3
	local radius = diameter / 2

	local model = Instance.new("Model")
	model.Name = def.displayName

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * diameter
	body.Color = def.color
	body.Material = Enum.Material.SmoothPlastic
	body.CustomPhysicalProperties = PhysicalProperties.new(0.7, 1.2, 0.05, 1, 1)
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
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

	addEyes(model, body, radius)

	if speciesId == "mossbun" then
		body.Material = Enum.Material.Fabric
		for _, side in { -1, 1 } do
			decor(model, body, "Ear", Enum.PartType.Block, Vector3.new(0.3, 1.4, 0.8),
				CFrame.new(side * radius * 0.55, radius * 0.95, 0) * CFrame.Angles(0, 0, math.rad(-side * 25)), Color3.fromHex("5FA55A"))
		end
	elseif speciesId == "fizzpip" then
		body.Material = Enum.Material.Glass
		body.Transparency = 0.15
		for index, offset in { Vector3.new(0.3, -0.2, 0.2), Vector3.new(-0.35, 0.1, 0.15), Vector3.new(0.05, 0.35, 0.35) } do
			decor(model, body, `Fizz{index}`, Enum.PartType.Ball, Vector3.one * 0.35, CFrame.new(offset), Color3.fromHex("FFE29A"), Enum.Material.Neon)
		end
	elseif speciesId == "puddlepuff" then
		body.Material = Enum.Material.Glass
		body.Transparency = 0.3
		decor(model, body, "Core", Enum.PartType.Ball, Vector3.one * radius * 0.8, CFrame.new(0, -0.2, 0), Color3.fromHex("CFF4FF"), Enum.Material.Neon, 0.4)
	elseif speciesId == "thornback" then
		for index, offset in { CFrame.new(0, radius * 0.9, radius * 0.2), CFrame.new(-0.55, radius * 0.75, radius * 0.45), CFrame.new(0.55, radius * 0.75, radius * 0.45) } do
			decor(model, body, `Thorn{index}`, Enum.PartType.Block, Vector3.new(0.5, 1.3, 0.5),
				offset * CFrame.Angles(math.rad(-20), math.rad(45), 0), Color3.fromHex("B48CFF"), Enum.Material.Glass, 0.1)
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
