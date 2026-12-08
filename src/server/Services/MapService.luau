--!strict
--[[
	MapService — процедурная карта MVP (MAP_DESIGN.md), строится в Init, чтобы зоны были готовы к Start других сервисов.

	Хаб (0,0,0) 120×120 · 6 участков ранчо по кругу (R=150) с мостами · Mossmeadow на востоке 360×360 ·
	Gloomwood севернее Mossmeadow 160×160 за вратами (тег Gate, RequiresUpgrade = gate_gloomwood).
	Земля — Parts с верхом на Y = 0. Падение ниже FALL_HEIGHT убивает (возрождение в хабе → телепорт на участок).

	API:
		MapService:GetPlot(index) -> PlotLayout     -- index 1..PLOT_COUNT
		MapService.PLOT_COUNT
		MapService:GetHub() -> { shop: BasePart, sellBin: BasePart }
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage.Shared.Tags)

export type PlotLayout = {
	index: number,
	center: Vector3, -- точка на земле
	corralCenters: { Vector3 },
	binPosition: Vector3,
	signPosition: Vector3,
	spawnPosition: Vector3,
	folder: Folder, -- сюда RanchService строит загоны
}

local PLOT_COUNT = 6
local PLOT_RADIUS = 150
local PLOT_SIZE = 80
local PLOT_ANGLES = { 60, 110, 160, 200, 250, 300 } -- градусы от +X к +Z; восток свободен для Mossmeadow
local CORRAL_OFFSETS = { Vector3.new(-20, 0, -20), Vector3.new(12, 0, -20), Vector3.new(-20, 0, 14) }
local FALL_HEIGHT = -100
local GROUND_THICKNESS = 4

local COLORS = {
	hub = Color3.fromHex("B7D98B"),
	plot = Color3.fromHex("A8D38A"),
	meadow = Color3.fromHex("8FCB6B"),
	gloom = Color3.fromHex("4E5D4A"),
	bridge = Color3.fromHex("C89F6E"),
	trunk = Color3.fromHex("8A5A3B"),
	leaves = Color3.fromHex("5FB14F"),
	gloomLeaves = Color3.fromHex("5B3F7A"),
	rock = Color3.fromHex("9C9A93"),
	water = Color3.fromHex("6CC3E8"),
	lantern = Color3.fromHex("FFD27A"),
	kiosk = Color3.fromHex("F28C6B"),
	bin = Color3.fromHex("6B8CF2"),
}

local MapService = {
	Name = "MapService",
	PLOT_COUNT = PLOT_COUNT,
}

local world: Folder
local decor: Folder
local plots: { PlotLayout } = {}
local hub: { shop: BasePart, sellBin: BasePart }
local random = Random.new(709)

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function ground(name: string, center: Vector3, sizeX: number, sizeZ: number, color: Color3, parent: Instance): Part
	return part({
		Name = name,
		Size = Vector3.new(sizeX, GROUND_THICKNESS, sizeZ),
		CFrame = CFrame.new(center.X, -GROUND_THICKNESS / 2, center.Z),
		Color = color,
		Material = Enum.Material.Grass,
	}, parent)
end

local function bridge(from: Vector3, to: Vector3, width: number)
	local flatFrom = Vector3.new(from.X, 0, from.Z)
	local flatTo = Vector3.new(to.X, 0, to.Z)
	local length = (flatTo - flatFrom).Magnitude
	local mid = (flatFrom + flatTo) / 2
	part({
		Name = "Bridge",
		Size = Vector3.new(width, 1, length),
		CFrame = CFrame.lookAt(mid, flatTo) * CFrame.new(0, -0.6, 0), -- чуть ниже земли, без мерцания на стыке
		Color = COLORS.bridge,
		Material = Enum.Material.WoodPlanks,
	}, world)
end

local function tree(position: Vector3, scale: number, leafColor: Color3)
	part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8 * scale, 1.6 * scale, 1.6 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, 4 * scale, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = COLORS.trunk,
		Material = Enum.Material.Wood,
	}, decor)
	part({
		Name = "Leaves",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 7 * scale,
		Position = position + Vector3.new(0, 9 * scale, 0),
		Color = leafColor,
		Material = Enum.Material.Grass,
		CanCollide = false,
		CanQuery = false,
	}, decor)
end

local function rock(position: Vector3, size: number)
	part({
		Name = "Rock",
		Size = Vector3.new(size, size * 0.6, size * 0.8),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.25, 0)) * CFrame.Angles(0, random:NextNumber(0, math.pi), 0),
		Color = COLORS.rock,
		Material = Enum.Material.Slate,
	}, decor)
end

local function sign(text: string, position: Vector3, parent: Instance): Part
	local post = part({
		Name = "Sign",
		Size = Vector3.new(8, 3, 0.6),
		Position = position + Vector3.new(0, 4, 0),
		Color = COLORS.bridge,
		Material = Enum.Material.WoodPlanks,
	}, parent)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(220, 50)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.MaxDistance = 150
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = billboard
	billboard.Parent = post
	return post
end

local function zoneVolume(zoneId: string, center: Vector3, sizeX: number, sizeZ: number)
	local volume = part({
		Name = `Zone_{zoneId}`,
		Size = Vector3.new(sizeX, 40, sizeZ),
		Position = center + Vector3.new(0, 20, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, world)
	volume:SetAttribute("ZoneId", zoneId)
	CollectionService:AddTag(volume, Tags.ZONE_VOLUME)
end

local function scatter(center: Vector3, half: number, count: number, fn: (Vector3) -> ())
	for _ = 1, count do
		local x = random:NextNumber(-half, half)
		local z = random:NextNumber(-half, half)
		fn(center + Vector3.new(x, 0, z))
	end
end

local function buildHub()
	ground("Hub", Vector3.zero, 120, 120, COLORS.hub, world)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(0, 0.5, 24)
	spawn.Color = COLORS.lantern
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = world

	-- Великий Фонарь — ориентир хаба.
	part({ Name = "LanternPole", Size = Vector3.new(3, 30, 3), Position = Vector3.new(0, 15, 0), Color = COLORS.trunk, Material = Enum.Material.Wood }, world)
	local lamp = part({ Name = "Lantern", Shape = Enum.PartType.Ball, Size = Vector3.one * 9, Position = Vector3.new(0, 33, 0), Color = COLORS.lantern, Material = Enum.Material.Neon }, world)
	local light = Instance.new("PointLight")
	light.Range = 40
	light.Brightness = 2
	light.Color = COLORS.lantern
	light.Parent = lamp

	local shop = part({ Name = "ShopKiosk", Size = Vector3.new(14, 8, 8), Position = Vector3.new(-22, 4, -28), Color = COLORS.kiosk, Material = Enum.Material.WoodPlanks }, world)
	sign("Shop", Vector3.new(-22, 4, -24), world)
	local sellBin = part({ Name = "HubExchangeBin", Size = Vector3.new(8, 5, 8), Position = Vector3.new(22, 2.5, -28), Color = COLORS.bin, Material = Enum.Material.Metal }, world)
	sign("Exchange Bin", Vector3.new(22, 4, -24), world)
	hub = { shop = shop, sellBin = sellBin }

	sign("Mossmeadow →", Vector3.new(52, 0, 8), world)
end

local function buildPlots()
	for index, angle in PLOT_ANGLES do
		local radians = math.rad(angle)
		local center = Vector3.new(math.cos(radians) * PLOT_RADIUS, 0, math.sin(radians) * PLOT_RADIUS)
		center = Vector3.new(math.floor(center.X + 0.5), 0, math.floor(center.Z + 0.5))
		local folder = Instance.new("Folder")
		folder.Name = `Plot{index}`
		folder.Parent = world
		ground("Ground", center, PLOT_SIZE, PLOT_SIZE, COLORS.plot, folder)
		bridge(Vector3.zero, center, 12)

		local corralCenters = {}
		for _, offset in CORRAL_OFFSETS do
			table.insert(corralCenters, center + offset)
		end
		local layout: PlotLayout = {
			index = index,
			center = center,
			corralCenters = corralCenters,
			binPosition = center + Vector3.new(26, 0, 22),
			signPosition = center + Vector3.new(26, 0, 6),
			spawnPosition = center + Vector3.new(14, 3, 26),
			folder = folder,
		}
		plots[index] = layout
		tree(center + Vector3.new(-32, 0, 34), 1, COLORS.leaves)
		tree(center + Vector3.new(34, 0, -34), 0.8, COLORS.leaves)
	end
end

local function buildMeadow()
	local center = Vector3.new(330, 0, 0)
	ground("Mossmeadow", center, 360, 360, COLORS.meadow, world)
	bridge(Vector3.new(55, 0, 0), Vector3.new(155, 0, 0), 14)
	zoneVolume("mossmeadow", center, 340, 340)

	-- Холмы: полузакопанные шары.
	for _ = 1, 10 do
		local size = random:NextNumber(30, 60)
		local position = center + Vector3.new(random:NextNumber(-140, 140), -size * 0.35, random:NextNumber(-140, 140))
		part({ Name = "Hill", Shape = Enum.PartType.Ball, Size = Vector3.one * size, Position = position, Color = COLORS.meadow, Material = Enum.Material.Grass }, world)
	end
	part({ Name = "Tidepool", Size = Vector3.new(50, 0.2, 40), Position = center + Vector3.new(110, 0.1, 90), Color = COLORS.water, Material = Enum.Material.Glass, Transparency = 0.2, CanCollide = false, CanQuery = false }, decor)
	scatter(center, 165, 45, function(position)
		tree(position, random:NextNumber(0.8, 1.4), COLORS.leaves)
	end)
	scatter(center, 165, 25, function(position)
		rock(position, random:NextNumber(2, 6))
	end)
end

local function buildGloomwood()
	local center = Vector3.new(330, 0, -300)
	ground("Gloomwood", center, 160, 160, COLORS.gloom, world)
	bridge(Vector3.new(330, 0, -175), Vector3.new(330, 0, -225), 14)
	zoneVolume("gloomwood", center, 150, 150)

	local gate = part({
		Name = "GloomwoodGate",
		Size = Vector3.new(16, 16, 1),
		Position = Vector3.new(330, 8, -200),
		Color = Color3.fromHex("9B5DE5"),
		Material = Enum.Material.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_gloomwood")
	CollectionService:AddTag(gate, Tags.GATE)
	sign("Gloomwood Gate — buy in Shop", Vector3.new(330, 0, -190), world)

	-- Гигантский гриб — ориентир.
	part({ Name = "MushroomStem", Shape = Enum.PartType.Cylinder, Size = Vector3.new(40, 8, 8), CFrame = CFrame.new(center + Vector3.new(0, 20, -20)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromHex("E8DCC8") }, decor)
	part({ Name = "MushroomCap", Shape = Enum.PartType.Ball, Size = Vector3.new(36, 16, 36), Position = center + Vector3.new(0, 42, -20), Color = COLORS.gloomLeaves, Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false }, decor)
	scatter(center, 70, 20, function(position)
		tree(position, random:NextNumber(0.9, 1.5), COLORS.gloomLeaves)
	end)
end

local function removeTemplateParts()
	-- Шаблонное место Roblox: базовая плита и точка появления перекрыли бы карту (только в этой игровой сессии).
	for _, child in workspace:GetChildren() do
		if child.Name == "Baseplate" or (child:IsA("SpawnLocation") and child.Parent ~= world) then
			child:Destroy()
		end
	end
end

function MapService.Init(_self)
	removeTemplateParts()
	world = Instance.new("Folder")
	world.Name = "World"
	decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = world
	buildHub()
	buildPlots()
	buildMeadow()
	buildGloomwood()
	world.Parent = workspace
	pcall(function()
		workspace.FallenPartsDestroyHeight = FALL_HEIGHT
	end)
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.5
	Lighting.OutdoorAmbient = Color3.fromHex("9A9AB0")
end

function MapService.GetPlot(_self, index: number): PlotLayout
	return plots[index]
end

function MapService.GetHub(_self): { shop: BasePart, sellBin: BasePart }
	return hub
end

function MapService.GetDecor(_self): Folder
	return decor
end

return MapService
