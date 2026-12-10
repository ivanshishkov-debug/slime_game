--!strict
--[[
	Модели предметов (мягкий стиль: шары и эллипсоиды; ресурсы — гранёные кристаллы). Физика и цель палочки — один корневой Part (его возвращает create);
	детали (листики, шляпка, сердцевина) — дочерние эллипсоиды, приваренные, без коллизий, массы и лучей.
	  Еда: Rootbulb — корнеплод с ботвой, Sunberry — ягода с листком, Crunchcap — грибок, Glowmite — светлячок.
	  Ресурсы: стеклянный кристалл с неоновой сердцевиной; Chord Gem — крупнее, с ореолом.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)
local Gameplay = require(ReplicatedStorage.Shared.Config.Gameplay)

local ItemModels = {}

local LEAF = Color3.fromHex("4FC944")

local function detail(root: Part, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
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
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = root
	return part
end

local function sphereMesh(part: BasePart, scale: Vector3?)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = scale or Vector3.one
	mesh.Parent = part
end

local function orb(root: Part, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?)
	local part = detail(root, name, size, offset, color, material, transparency)
	sphereMesh(part)
	return part
end

-- ===== Меши еды из Blender (PROMPT 04b) =====
-- Лежат в ServerStorage.FoodMeshes (импорт art/blender/food_models.fbx, сохранены в месте, не в Rojo).
-- Части называются "<itemId>_<Part><N>"; цвет и материал задаются здесь по имени части. Нет папки — старая модель.
local ServerStorage = game:GetService("ServerStorage")

local function hex(h: string): Color3
	return Color3.fromHex(h)
end
local NEON = Enum.Material.Neon
local GLASS = Enum.Material.Glass
type Look = { color: Color3?, material: Enum.Material?, transparency: number? }
local MESH_LOOKS: { [string]: { [string]: Look } } = {
	rootbulb = { Body = {}, Tail = { color = hex("A8693E") }, Leaf = { color = hex("6FCB5A") } },
	crunchcap = { Stem = { color = hex("FFF6E5") }, Cap = {}, Spot = { color = hex("FFFFFF") } },
	sunberry = { Berry = {}, Leaf = { color = hex("5DB84A") }, Stalk = { color = hex("6B4A2A") } },
	glowmite = {
		Body = { material = NEON },
		Head = { color = hex("4A3A5E") },
		Eye = { color = hex("FFF6D6"), material = NEON },
		Wing = { color = hex("FFFFFF"), material = GLASS, transparency = 0.45 },
		Antenna = { color = hex("4A3A5E") },
		Tip = { material = NEON },
	},
	cinder_plum = { Body = {}, Stalk = { color = hex("3A2A22") }, Leaf = { color = hex("6E7A3A") }, Ember = { color = hex("FFB347"), material = NEON } },
	-- PROMPT 05: еда Frostveil — те же меши, своя раскраска (MESH_ALIAS).
	snowroot = { Body = {}, Tail = { color = hex("B9C8DA") }, Leaf = { color = hex("4F9E8A") } },
	frostberry = { Berry = { material = Enum.Material.Glass, transparency = 0.15 }, Leaf = { color = hex("CFEFFF") }, Stalk = { color = hex("5A6B7A") } },
	ashmoth = {
		Body = { color = hex("6A5550") },
		Head = { color = hex("4A3A40") },
		Wing = {},
		Spot = { color = hex("FFF1C8"), material = NEON },
		Antenna = { color = hex("3B2A4D") },
	},
}

local MESH_ALIAS: { [string]: string } = { snowroot = "rootbulb", frostberry = "sunberry" }

type MeshGroup = { parts: { MeshPart }, center: Vector3, extent: number }
local groups: { [string]: MeshGroup }? = nil

local function meshGroups(): { [string]: MeshGroup }
	if groups then
		return groups
	end
	local found: { [string]: MeshGroup } = {}
	local folder = ServerStorage:FindFirstChild("FoodMeshes")
	if folder then
		for _, d in folder:GetDescendants() do
			local id = d:IsA("MeshPart") and string.match(d.Name, "^(.-)_[%a]+%d*$")
			if id and MESH_LOOKS[id] then
				local group = found[id] or { parts = {}, center = Vector3.zero, extent = 1 }
				table.insert(group.parts, d :: MeshPart)
				found[id] = group
			end
		end
		for _, group in found do
			local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, part in group.parts do
				local half = part.Size / 2
				low = low:Min(part.Position - half)
				high = high:Max(part.Position + half)
			end
			group.center = (low + high) / 2
			local span = high - low
			group.extent = math.max(span.X, span.Y, span.Z)
		end
	end
	groups = found
	return found
end

-- Собрать еду из мешей поверх корня-шара (корень невидим, только физика). false — мешей нет.
local function meshFood(root: Part, itemId: string, size: number): boolean
	local group = meshGroups()[MESH_ALIAS[itemId] or itemId]
	if group == nil then
		return false
	end
	local scale = size * 1.3 / group.extent
	local looks = MESH_LOOKS[itemId]
	root.Shape = Enum.PartType.Ball
	root.Size = Vector3.one * size
	root.Transparency = 1
	for _, source in group.parts do
		local part = source:Clone()
		part.Anchored = false
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.CastShadow = true
		part.Size = source.Size * scale
		part.CFrame = root.CFrame * CFrame.new((source.Position - group.center) * scale) * source.CFrame.Rotation
		local kind = string.match(source.Name, "_(%a+)%d*$") or "Body"
		local look = looks[kind] or {}
		part.Color = look.color or root.Color
		part.Material = look.material or Enum.Material.SmoothPlastic
		part.Transparency = look.transparency or 0
		-- Weld с явным C0 (не WeldConstraint): часть встаёт на место, даже если корень двигали до попадания в мир.
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = part
		weld.C0 = root.CFrame:ToObjectSpace(part.CFrame)
		weld.Parent = part
		part.Parent = root
	end
	return true
end

local function food(root: Part, itemId: string, size: number)
	local half = size / 2
	root.Shape = Enum.PartType.Ball
	root.Size = Vector3.one * size
	if itemId == "rootbulb" or itemId == "snowroot" then
		-- Корнеплод: вытянутый шар, хвостик снизу, ботва сверху.
		sphereMesh(root, Vector3.new(0.9, 1.05, 0.9))
		orb(root, "Tail", Vector3.new(0.25, 0.5, 0.25) * size, CFrame.new(0, -half * 0.95, 0), root.Color)
		for _, side in { -1, 0, 1 } do
			orb(root, "Leaf", Vector3.new(0.14, 0.55, 0.3) * size, CFrame.new(side * 0.12 * size, half + 0.22 * size, 0) * CFrame.Angles(0, 0, math.rad(-side * 22)), LEAF)
		end
	elseif itemId == "sunberry" or itemId == "frostberry" then
		root.Material = Enum.Material.SmoothPlastic
		root.Reflectance = 0.1
		orb(root, "Shine", Vector3.new(0.22, 0.16, 0.1) * size, CFrame.new(-size * 0.18, size * 0.2, -size * 0.36), Color3.fromHex("FFF3B0"), Enum.Material.Neon)
		orb(root, "Leaf", Vector3.new(0.45, 0.1, 0.25) * size, CFrame.new(0.12 * size, half * 0.95, 0) * CFrame.Angles(0, math.rad(30), math.rad(-15)), LEAF)
	elseif itemId == "crunchcap" then
		-- Грибок: ножка и шляпка-купол с пятнышками (корень невидим — только физика).
		local capColor = root.Color
		root.Transparency = 1
		orb(root, "Stem", Vector3.new(0.4, 0.7, 0.4) * size, CFrame.new(0, -0.12 * size, 0), Color3.fromHex("FFF6E5"))
		orb(root, "Cap", Vector3.new(1, 0.55, 1) * size, CFrame.new(0, 0.22 * size, 0), capColor)
		for index, offset in { Vector3.new(0.22, 0.42, 0.1), Vector3.new(-0.18, 0.4, -0.15), Vector3.new(0.02, 0.48, -0.22) } do
			orb(root, `Spot{index}`, Vector3.new(0.16, 0.06, 0.16) * size, CFrame.new(offset * size), Color3.new(1, 1, 1))
		end
	elseif itemId == "cinder_plum" then
		-- Тёмная слива с тлеющим бликом и черенком.
		root.Reflectance = 0.15
		orb(root, "Shine", Vector3.new(0.2, 0.14, 0.1) * size, CFrame.new(-size * 0.18, size * 0.18, -size * 0.36), Color3.fromHex("FF9A5C"), Enum.Material.Neon)
		detail(root, "Stalk", Vector3.new(0.08, 0.3, 0.08) * size, CFrame.new(0, half + 0.1 * size, 0) * CFrame.Angles(0, 0, math.rad(12)), Color3.fromHex("3A2A22"))
		orb(root, "Leaf", Vector3.new(0.35, 0.08, 0.2) * size, CFrame.new(0.14 * size, half + 0.08 * size, 0) * CFrame.Angles(0, math.rad(20), math.rad(-20)), Color3.fromHex("6E7A3A"))
	elseif itemId == "ashmoth" then
		-- Мотылёк: тёмное тельце, светящиеся оранжевые крылья.
		root.Size = Vector3.one * size * 0.55
		root.Color = Color3.fromHex("2E2624")
		for _, side in { -1, 1 } do
			orb(root, "Wing", Vector3.new(0.65, 0.06, 0.5) * size, CFrame.new(side * size * 0.38, size * 0.12, 0) * CFrame.Angles(0, math.rad(side * 15), math.rad(side * 25)), Color3.fromHex("FF9A3C"), Enum.Material.Neon, 0.15)
		end
	elseif itemId == "glowmite" then
		root.Size = Vector3.one * size * 0.7
		root.Material = Enum.Material.Neon
		for _, side in { -1, 1 } do
			orb(root, "Wing", Vector3.new(0.6, 0.06, 0.4) * size, CFrame.new(side * size * 0.38, size * 0.18, 0) * CFrame.Angles(0, 0, math.rad(side * 20)), Color3.new(1, 1, 1), Enum.Material.Glass, 0.4)
		end
	end
end


function ItemModels.create(itemId: string): Part
	local def = Items[itemId]
	assert(def, `unknown item {itemId}`)

	local part = Instance.new("Part")
	part.Name = def.displayName
	part.Color = def.color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CustomPhysicalProperties = PhysicalProperties.new(0.5, 0.8, 0.2, 1, 1)

	if def.kind == "Food" then
		local size = Gameplay.Item.FOOD_SIZE
		if not meshFood(part, itemId, size) then
			food(part, itemId, size)
		end
	else
		local chord = def.kind == "ChordGem"
		local size = if chord then Gameplay.Item.CHORD_SIZE else Gameplay.Item.RESOURCE_SIZE
		part.Size = Vector3.one * size
		part.Material = Enum.Material.Glass
		part.Transparency = 0.15
		part.CFrame = CFrame.Angles(math.rad(45), 0, math.rad(45))
		detail(part, "Core", Vector3.one * size * 0.5, CFrame.identity, def.color, Enum.Material.Neon)
		if chord then
			detail(part, "Halo", Vector3.one * size * 1.35, CFrame.Angles(0, math.rad(45), 0), def.color, Enum.Material.ForceField, 0.3)
		end
		local light = Instance.new("PointLight")
		light.Color = def.color
		light.Range = if chord then 8 else 4
		light.Brightness = 1
		light.Parent = part
	end

	return part
end

return ItemModels
