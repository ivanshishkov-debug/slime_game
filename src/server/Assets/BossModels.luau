--!strict
--[[
	BossModels — модели боссов в стиле слаймов: те же Blender-меши (тело-желе, шипы, рога, листья),
	что и у обычных существ (Visual/CreatureModels), только крупнее и со своим характером.

	Соглашения (их читает BossService.placeModel и клиентский BossVisualController):
	  • у каждой детали атрибут Offset — CFrame относительно центра босса (центр на 0.42·size над землёй);
	  • у каждой детали есть SpecialMesh — клиент анимирует только Mesh.Scale / Mesh.Offset,
	    поэтому не спорит с сервером, который двигает сами детали;
	  • имена деталей задают роль в анимации: Shell/Mantle — тело, Quill — иглы (вздыбливаются),
	    Eye/Shine — глаза (моргают), Brow — брови (хмурятся), Foot — лапы.
	BossModels.build(def) → (model, body) или nil, если для босса новой модели нет.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureModels = require(ReplicatedStorage.Shared.Visual.CreatureModels)

local MESH_IDS = CreatureModels.MESH_IDS
local MESH_UNIT = CreatureModels.MESH_UNIT

local INK = Color3.fromHex("2A1E14")
local WHITE = Color3.fromHex("FFFFFF")

local BossModels = {}

local function part(model: Model, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p:SetAttribute("Offset", offset)
	p.CFrame = offset
	p.Parent = model
	return p
end

-- Эллипсоид (как orb у слаймов).
local function orb(model: Model, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = part(model, name, size, offset, color, material, transparency)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- Деталь с Blender-мешем, вписанным в рамку size.
local function meshed(model: Model, name: string, key: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
	local p = part(model, name, size, offset, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = MESH_IDS[key]
	mesh.Scale = size / MESH_UNIT
	mesh.Parent = p
	return p
end

local function block(model: Model, name: string, size: Vector3, offset: CFrame, color: Color3): Part
	local p = part(model, name, size, offset, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Brick
	mesh.Parent = p
	return p
end

-- Old Thistlehide: старый ворчливый моховой слайм. Мшистая «шуба» на спине, веер игл, листья-уши,
-- насупленные брови, нижние клыки, цветочки во мху. Иглы при замахе встают дыбом (клиент).
local function thistlehide(def: any): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = `Boss_{def.id}`
	local s = def.size
	local c = def.colors
	local rng = Random.new(7) -- одинаковая раскладка игл при каждом запуске

	-- Тело: ширина 1.1, высота 0.86, глубина 1.0 (доли size); низ ≈ на земле (центр на 0.42·size).
	local W, H, D = 1.1, 0.86, 1.0
	local body = meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(), c.body)
	body.Reflectance = 0.04
	-- Точка на поверхности тела по направлению dir (из центра).
	local function surface(dir: Vector3): Vector3
		local d = dir.Unit
		local k = 1 / math.sqrt((d.X / (W / 2)) ^ 2 + (d.Y / (H / 2)) ^ 2 + (d.Z / (D / 2)) ^ 2)
		return d * k * s
	end
	local function frontZ(x: number, y: number): number
		local k = 1 - (x / (W / 2)) ^ 2 - (y / (H / 2)) ^ 2
		return -(D / 2) * math.sqrt(math.max(k, 0)) * s
	end

	-- Мшистая шуба на спине и макушке.
	meshed(model, "Mantle", "body", Vector3.new(W * 0.94, H * 0.55, D * 0.86) * s, CFrame.new(0, s * 0.2, s * 0.08), c.moss, Enum.Material.Grass)

	-- Веер игл: верх и спина, лицо свободно.
	local count = 0
	local attempts = 0
	while count < 22 and attempts < 400 do
		attempts += 1
		local yaw = rng:NextNumber(0, math.pi * 2)
		local pitch = rng:NextNumber(0.45, 1.4)
		local dir = Vector3.new(math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		if dir.Z > -0.25 or dir.Y > 0.75 then
			count += 1
			local at = surface(dir) * 0.92
			local length = s * rng:NextNumber(0.34, 0.52)
			local look = CFrame.lookAt(at, at + dir) * CFrame.Angles(math.rad(-90), 0, 0)
			local color = if count % 3 == 0 then c.quillTip else c.quill
			meshed(model, "Quill", "spike", Vector3.new(s * 0.13, length, s * 0.13), look * CFrame.new(0, length * 0.35, 0), color)
		end
	end

	-- Уши-листья.
	for _, side in { -1, 1 } do
		meshed(model, "Ear", "leaf", Vector3.new(0.2, 0.3, 0.07) * s, CFrame.new(side * 0.36 * s, 0.3 * s, -0.12 * s) * CFrame.Angles(0, 0, math.rad(-side * 38)), c.moss)
	end

	-- Мордочка.
	for _, side in { -1, 1 } do
		local x, y = side * 0.17, 0.03
		local eye = CFrame.new(x * s, y * s, frontZ(x, y) + 0.03 * s)
		orb(model, "Eye", Vector3.new(0.14, 0.17, 0.08) * s, eye, INK)
		orb(model, "Shine", Vector3.new(0.05, 0.05, 0.03) * s, eye * CFrame.new(-side * 0.025 * s, 0.045 * s, -0.04 * s), WHITE, Enum.Material.Neon)
		-- Насупленные брови: внутренний край ниже.
		local bx, by = side * 0.17, 0.15
		block(model, "Brow", Vector3.new(0.22, 0.05, 0.06) * s, CFrame.new(bx * s, by * s, frontZ(bx, by) + 0.01 * s) * CFrame.Angles(0, 0, math.rad(side * 20)), c.brow)
		-- Нижние клыки.
		local tx, ty = side * 0.12, -0.19
		meshed(model, "Tusk", "horn", Vector3.new(0.07, 0.13, 0.07) * s, CFrame.new(tx * s, ty * s, frontZ(tx, ty) - 0.01 * s) * CFrame.Angles(math.rad(-12), 0, math.rad(-side * 12)), c.quillTip)
		-- Лапы.
		for _, back in { -1, 1 } do
			orb(model, "Foot", Vector3.new(0.26, 0.14, 0.28) * s, CFrame.new(side * 0.3 * s, -0.4 * s, back * 0.24 * s), c.moss)
		end
	end
	-- Нос-кнопка и хмурый рот дугой вниз.
	orb(model, "Nose", Vector3.new(0.12, 0.08, 0.07) * s, CFrame.new(0, -0.06 * s, frontZ(0, -0.06) - 0.005 * s), c.body:Lerp(INK, 0.25))
	for i = -1, 1 do
		local mx, my = i * 0.05, -0.15 - math.abs(i) * 0.02
		orb(model, "Mouth", Vector3.new(0.065, 0.03, 0.05) * s, CFrame.new(mx * s, my * s, frontZ(mx, my) + 0.012 * s) * CFrame.Angles(0, 0, math.rad(i * 25)), INK)
	end
	-- Глянцевый блик и цветочки во мху.
	orb(model, "Gloss", Vector3.new(0.16, 0.07, 0.05) * s, CFrame.new(-0.24 * s, 0.2 * s, frontZ(-0.24, 0.2) + 0.012 * s) * CFrame.Angles(math.rad(-30), 0, math.rad(20)), WHITE, nil, 0.4)
	for i, at in { Vector3.new(-0.2, 0.42, 0.05), Vector3.new(0.24, 0.4, 0.15), Vector3.new(0.02, 0.44, 0.28) } do
		orb(model, "Bloom", Vector3.new(0.09, 0.05, 0.09) * s, CFrame.new(at * s), if i == 2 then c.bloomAlt else c.bloom)
	end

	local light = Instance.new("PointLight")
	light.Color = c.glow
	light.Range = s * 1.4
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = body
	model:SetAttribute("Animated", true)
	model:SetAttribute("Size", s)
	model.PrimaryPart = body
	return model, body
end

local BUILDERS: { [string]: (any) -> (Model, BasePart) } = {
	thistlehide = thistlehide,
}

function BossModels.build(def: any): (Model?, BasePart?)
	local builder = BUILDERS[def.id]
	if builder == nil then
		return nil, nil
	end
	return builder(def)
end

return BossModels
