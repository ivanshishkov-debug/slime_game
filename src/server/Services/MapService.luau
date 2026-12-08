--!strict
--[[
	MapService — процедурная карта MVP (MAP_DESIGN.md), строится в Init, чтобы зоны были готовы к Start других сервисов.

	Парящие острова из Terrain (трава сверху, полоса земли, каменное основание сужается вниз) над морем облаков:
	хаб (0,0,0) 120×120 с мощёной площадью · 6 участков ранчо по кругу (R=150) · Mossmeadow на востоке 360×360 ·
	Gloomwood севернее Mossmeadow 160×160 за вратами (тег Gate, RequiresUpgrade = gate_gloomwood).
	Поверхность земли — Y = 0. Мосты с перилами. Декор (деревья, кусты, цветы, облака) — в World.Decor:
	без коллизий и без попадания лучей (CanQuery = false), SpawnService его игнорирует.
	Падение ниже FALL_HEIGHT убивает (возрождение в хабе → телепорт на участок).

	API:
		MapService:GetPlot(index) -> PlotLayout     -- index 1..PLOT_COUNT
		MapService.PLOT_COUNT
		MapService:GetHub() -> { shop: BasePart, sellBin: BasePart }
		MapService:GetDecor() -> Folder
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
local HUB_SIZE = 120
local PLOT_ANGLES = { 60, 110, 160, 200, 250, 300 } -- градусы от +X к +Z; восток свободен для Mossmeadow
local CORRAL_OFFSETS = { Vector3.new(-20, 0, -20), Vector3.new(12, 0, -20), Vector3.new(-20, 0, 14) }
local FALL_HEIGHT = -100
local MEADOW_CENTER = Vector3.new(330, 0, 0)
local MEADOW_SIZE = 360
local GLOOM_CENTER = Vector3.new(330, 0, -300)
local GLOOM_SIZE = 160

local M = Enum.Material

local TERRAIN_COLORS: { [Enum.Material]: Color3 } = {
	[M.LeafyGrass] = Color3.fromHex("8CCB5E"), -- основная трава (на Grass Roblox рисует высокие травинки)
	[M.Mud] = Color3.fromHex("5A5272"), -- земля Gloomwood
	[M.Ground] = Color3.fromHex("A67C55"),
	[M.Rock] = Color3.fromHex("8E879A"),
	[M.Pavement] = Color3.fromHex("E2D3B6"),
	[M.Sand] = Color3.fromHex("EBD6A0"),
}

local COLORS = {
	wood = Color3.fromHex("B9875A"),
	woodDark = Color3.fromHex("8A5E3C"),
	trunk = Color3.fromHex("7E5537"),
	stone = Color3.fromHex("C9C2B6"),
	lantern = Color3.fromHex("FFD27A"),
	coral = Color3.fromHex("F28C6B"),
	cream = Color3.fromHex("FFF4E0"),
	bin = Color3.fromHex("5E86E6"),
	binDark = Color3.fromHex("3E5FB0"),
	cloud = Color3.fromHex("FFFFFF"),
}
local LEAVES = { Color3.fromHex("6CC452"), Color3.fromHex("86D45E"), Color3.fromHex("5BAF4A"), Color3.fromHex("A3DC6B") }
local GLOOM_LEAVES = { Color3.fromHex("6B4C9A"), Color3.fromHex("7E5BB0"), Color3.fromHex("543C7E") }
local FLOWERS = {
	Color3.fromHex("FF8FB1"),
	Color3.fromHex("FFD166"),
	Color3.fromHex("FFFFFF"),
	Color3.fromHex("B69CFF"),
	Color3.fromHex("FF9F68"),
}
local GLOW = { Color3.fromHex("7DF9FF"), Color3.fromHex("FF7DE9"), Color3.fromHex("B8FF7D") }

local MapService = {
	Name = "MapService",
	PLOT_COUNT = PLOT_COUNT,
}

local terrain: Terrain
local world: Folder
local decor: Folder
local plots: { PlotLayout } = {}
local hub: { shop: BasePart, sellBin: BasePart }
local random = Random.new(709)

-- ===== Примитивы =====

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

-- Декор: без коллизий и лучей (не мешает прицелу и спавну).
local function deco(props: { [string]: any }): Part
	local p = part(props, decor)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function pick<T>(list: { T }): T
	return list[random:NextInteger(1, #list)]
end

local function flat(position: Vector3): Vector3
	return Vector3.new(position.X, 0, position.Z)
end

-- Расстояние от центра квадрата до его края в направлении direction (горизонтальном, единичном).
local function edgeDistance(half: number, direction: Vector3): number
	return half / math.max(math.abs(direction.X), math.abs(direction.Z))
end

-- ===== Terrain =====

-- Парящий остров: верхний слой травы, полоса земли, каменное основание, сужающееся книзу.
local function island(center: Vector3, sizeX: number, sizeZ: number, topMaterial: Enum.Material)
	terrain:FillBlock(CFrame.new(center.X, -2, center.Z), Vector3.new(sizeX, 4, sizeZ), topMaterial)
	terrain:FillBlock(CFrame.new(center.X, -6, center.Z), Vector3.new(sizeX - 2, 4, sizeZ - 2), M.Ground)
	local layers = { 0.92, 0.78, 0.6, 0.38, 0.18 }
	for index, scale in layers do
		local y = -8 - (index - 0.5) * 7
		terrain:FillBlock(CFrame.new(center.X, y, center.Z), Vector3.new(sizeX * scale, 7, sizeZ * scale), M.Rock)
	end
end

-- Полоса другого материала по поверхности (тропинка) от a к b.
local function path(a: Vector3, b: Vector3, width: number, material: Enum.Material)
	local from, to = flat(a), flat(b)
	local length = (to - from).Magnitude
	if length < 1 then
		return
	end
	local mid = (from + to) / 2
	terrain:FillBlock(CFrame.lookAt(mid, to) * CFrame.new(0, -2, 0), Vector3.new(width, 4, length), material)
end

local function hill(position: Vector3, radius: number, material: Enum.Material)
	terrain:FillBall(Vector3.new(position.X, -radius * 0.62, position.Z), radius, material)
end

-- ===== Постройки =====

local function bridge(from: Vector3, to: Vector3, width: number)
	local a, b = flat(from), flat(to)
	local length = (b - a).Magnitude
	local frame = CFrame.lookAt((a + b) / 2, b)
	part({ Name = "BridgeDeck", Size = Vector3.new(width, 1, length), CFrame = frame * CFrame.new(0, -0.5, 0), Color = COLORS.wood, Material = M.WoodPlanks }, world)
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 0.3)
		part({ Name = "Rail", Size = Vector3.new(0.6, 0.6, length), CFrame = frame * CFrame.new(x, 3, 0), Color = COLORS.woodDark, Material = M.Wood }, world)
		-- Невидимый борт: не даёт упасть с моста ни игрокам, ни существам.
		part({ Name = "RailGuard", Size = Vector3.new(0.6, 3, length), CFrame = frame * CFrame.new(x, 1.5, 0), Transparency = 1, CanQuery = false }, world)
		local posts = math.max(2, math.floor(length / 8))
		for i = 0, posts do
			local z = -length / 2 + length * i / posts
			deco({ Name = "RailPost", Size = Vector3.new(0.8, 3.4, 0.8), CFrame = frame * CFrame.new(x, 1.7, z), Color = COLORS.woodDark, Material = M.Wood })
		end
	end
end

-- Мост между двумя квадратными островами: только над пустотой (+ заход по 3 studs на сушу).
local function bridgeBetween(centerA: Vector3, halfA: number, centerB: Vector3, halfB: number, width: number)
	local direction = (flat(centerB) - flat(centerA)).Unit
	local start = flat(centerA) + direction * (edgeDistance(halfA, direction) - 3)
	local finish = flat(centerB) - direction * (edgeDistance(halfB, direction) - 3)
	bridge(start, finish, width)
end

local function sign(text: string, position: Vector3, parent: Instance, facing: Vector3?): Part
	local look = facing or Vector3.new(0, 0, 1)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(9, 3, 0.5),
		CFrame = CFrame.lookAt(position + Vector3.new(0, 4.5, 0), position + Vector3.new(0, 4.5, 0) + look),
		Color = COLORS.wood,
		Material = M.WoodPlanks,
	}, parent)
	for _, x in { -3.5, 3.5 } do
		deco({ Name = "SignPost", Size = Vector3.new(0.6, 4.5, 0.6), CFrame = board.CFrame * CFrame.new(x, -2.25, 0.3), Color = COLORS.woodDark, Material = M.Wood })
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(240, 50)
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
	billboard.Parent = board
	return board
end

-- ===== Декор =====

local function tree(position: Vector3, scale: number, palette: { Color3 })
	local height = 7 * scale
	deco({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, 1.5 * scale, 1.5 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = COLORS.trunk,
		Material = M.Wood,
	})
	-- Коллизия ствола отдельно: невидимая, чтобы сквозь дерево не проходили.
	part({ Name = "TrunkCollider", Size = Vector3.new(1.4 * scale, height, 1.4 * scale), Position = position + Vector3.new(0, height / 2, 0), Transparency = 1, CanQuery = false }, decor)
	local crown = position + Vector3.new(0, height + 1.5 * scale, 0)
	deco({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * 7 * scale, Position = crown, Color = pick(palette), Material = M.Grass })
	for _ = 1, 3 do
		local offset = Vector3.new(random:NextNumber(-2.6, 2.6), random:NextNumber(-1.5, 1), random:NextNumber(-2.6, 2.6)) * scale
		deco({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * random:NextNumber(4, 5.5) * scale, Position = crown + offset, Color = pick(palette), Material = M.Grass })
	end
end

local function bush(position: Vector3, palette: { Color3 })
	for _ = 1, random:NextInteger(2, 3) do
		local size = random:NextNumber(2.2, 3.8)
		local offset = Vector3.new(random:NextNumber(-1.4, 1.4), size * 0.3, random:NextNumber(-1.4, 1.4))
		deco({ Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.one * size, Position = position + offset, Color = pick(palette), Material = M.Grass, CastShadow = false })
	end
end

local function flowers(position: Vector3)
	local color = pick(FLOWERS)
	for _ = 1, random:NextInteger(3, 6) do
		local offset = Vector3.new(random:NextNumber(-2, 2), 0.45, random:NextNumber(-2, 2))
		deco({ Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, Position = position + offset, Color = color, Material = M.SmoothPlastic, CastShadow = false })
	end
end

local function rock(position: Vector3, size: number)
	part({
		Name = "Rock",
		Size = Vector3.new(size, size * 0.6, size * 0.8),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.22, 0))
			* CFrame.Angles(random:NextNumber(-0.2, 0.2), random:NextNumber(0, math.pi), random:NextNumber(-0.2, 0.2)),
		Color = COLORS.stone,
		Material = M.Slate,
	}, decor)
end

local function glowMushroom(position: Vector3)
	local height = random:NextNumber(1.2, 2.6)
	deco({ Name = "ShroomStem", Size = Vector3.new(0.5, height, 0.5), Position = position + Vector3.new(0, height / 2, 0), Color = COLORS.cream, Material = M.SmoothPlastic })
	deco({ Name = "ShroomCap", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 0.9, 1.8) * (height / 1.8), Position = position + Vector3.new(0, height, 0), Color = pick(GLOW), Material = M.Neon })
end

local function cloud(position: Vector3, size: number)
	for _ = 1, random:NextInteger(3, 5) do
		local offset = Vector3.new(random:NextNumber(-size, size) * 0.6, random:NextNumber(-size, size) * 0.15, random:NextNumber(-size, size) * 0.6)
		deco({
			Name = "Cloud",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1, 0.55, 1) * random:NextNumber(size * 0.6, size),
			Position = position + offset,
			Color = COLORS.cloud,
			Material = M.SmoothPlastic,
			Transparency = 0.1,
			CastShadow = false,
		})
	end
end

-- Случайные точки в квадрате; skip(point) → true, чтобы пропустить (тропинки, пруд, загоны).
local function scatter(center: Vector3, half: number, count: number, fn: (Vector3) -> (), skip: ((Vector3) -> boolean)?)
	local placed, attempts = 0, 0
	while placed < count and attempts < count * 4 do
		attempts += 1
		local point = center + Vector3.new(random:NextNumber(-half, half), 0, random:NextNumber(-half, half))
		if skip == nil or not skip(point) then
			fn(point)
			placed += 1
		end
	end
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

-- ===== Области =====

local function buildHub()
	island(Vector3.zero, HUB_SIZE, HUB_SIZE, M.LeafyGrass)
	terrain:FillCylinder(CFrame.new(0, -2, 0), 4, 24, M.Pavement)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 0.6, 10)
	spawn.Position = Vector3.new(0, 0.3, 16)
	spawn.Color = COLORS.lantern
	spawn.Material = M.SmoothPlastic
	spawn.Transparency = 0.3
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = world

	-- Великий Фонарь — ориентир хаба.
	part({ Name = "LanternBase", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 10, 10), CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.stone, Material = M.Cobblestone }, world)
	part({ Name = "LanternPole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(28, 2.2, 2.2), CFrame = CFrame.new(0, 16, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.woodDark, Material = M.Wood }, world)
	deco({ Name = "LanternRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 12, 12), CFrame = CFrame.new(0, 30, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.woodDark, Material = M.Wood })
	local lamp = deco({ Name = "Lantern", Shape = Enum.PartType.Ball, Size = Vector3.one * 8, Position = Vector3.new(0, 34, 0), Color = COLORS.lantern, Material = M.Neon })
	deco({ Name = "LanternCap", Size = Vector3.new(6, 1.2, 6), Position = Vector3.new(0, 38.6, 0), Color = COLORS.woodDark, Material = M.Wood })
	local light = Instance.new("PointLight")
	light.Range = 45
	light.Brightness = 1.5
	light.Color = COLORS.lantern
	light.Parent = lamp
	for i = 1, 8 do
		local angle = i / 8 * math.pi * 2
		flowers(Vector3.new(math.cos(angle) * 8, 0, math.sin(angle) * 8))
	end

	-- Ларёк магазина: прилавок, столбы, полосатый навес, крыша.
	local shopCenter = Vector3.new(-24, 0, -30)
	local shop = part({ Name = "ShopKiosk", Size = Vector3.new(14, 4, 7), Position = shopCenter + Vector3.new(0, 2, 0), Color = COLORS.wood, Material = M.WoodPlanks }, world)
	deco({ Name = "Counter", Size = Vector3.new(15, 0.6, 8), Position = shopCenter + Vector3.new(0, 4.3, 0.4), Color = COLORS.woodDark, Material = M.Wood })
	for _, x in { -6.8, 6.8 } do
		for _, z in { -3.2, 3.2 } do
			part({ Name = "KioskPost", Size = Vector3.new(0.8, 9, 0.8), Position = shopCenter + Vector3.new(x, 4.5, z), Color = COLORS.woodDark, Material = M.Wood }, world)
		end
	end
	for i = 0, 7 do
		deco({
			Name = "Awning",
			Size = Vector3.new(2, 0.3, 9),
			CFrame = CFrame.new(shopCenter + Vector3.new(-7 + i * 2, 9.4, 0.6)) * CFrame.Angles(math.rad(-12), 0, 0),
			Color = if i % 2 == 0 then COLORS.coral else COLORS.cream,
			Material = M.Fabric,
		})
	end
	for i = 1, 5 do
		deco({ Name = "Goods", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Position = shopCenter + Vector3.new(-5 + i * 1.8, 5.2, 2.5), Color = pick(FLOWERS), Material = M.SmoothPlastic })
	end
	sign("Shop", shopCenter + Vector3.new(0, 0, 6), world)

	local binCenter = Vector3.new(24, 0, -30)
	local sellBin = part({ Name = "HubExchangeBin", Size = Vector3.new(8, 4, 8), Position = binCenter + Vector3.new(0, 2, 0), Color = COLORS.bin, Material = M.Metal }, world)
	deco({ Name = "BinRim", Size = Vector3.new(8.8, 0.8, 8.8), Position = binCenter + Vector3.new(0, 4.2, 0), Color = COLORS.binDark, Material = M.Metal })
	sign("Exchange Bin", binCenter + Vector3.new(0, 0, 6), world)
	hub = { shop = shop, sellBin = sellBin }

	sign("Mossmeadow →", Vector3.new(50, 0, 10), world, Vector3.new(-1, 0, 0))
	path(Vector3.new(24, 0, 0), Vector3.new(HUB_SIZE / 2, 0, 0), 10, M.Pavement)

	scatter(Vector3.zero, 54, 10, function(position)
		bush(position, LEAVES)
	end, function(point)
		return point.Magnitude < 32
	end)
end

local function buildPlots()
	for index, angle in PLOT_ANGLES do
		local radians = math.rad(angle)
		local raw = Vector3.new(math.cos(radians) * PLOT_RADIUS, 0, math.sin(radians) * PLOT_RADIUS)
		local center = Vector3.new(math.floor(raw.X + 0.5), 0, math.floor(raw.Z + 0.5))
		local folder = Instance.new("Folder")
		folder.Name = `Plot{index}`
		folder.Parent = world

		island(center, PLOT_SIZE, PLOT_SIZE, M.LeafyGrass)
		bridgeBetween(Vector3.zero, HUB_SIZE / 2, center, PLOT_SIZE / 2, 12)
		local toHub = (Vector3.zero - flat(center)).Unit
		path(center + toHub * edgeDistance(PLOT_SIZE / 2, toHub), center + toHub * 8, 8, M.Ground)
		path(Vector3.zero + (flat(center)).Unit * 24, flat(center).Unit * edgeDistance(HUB_SIZE / 2, flat(center).Unit), 8, M.Pavement)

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

		-- Декор по краям участка, мимо загонов и бака.
		local function occupied(point: Vector3): boolean
			for _, corral in corralCenters do
				local d = point - corral
				if math.abs(d.X) < 17 and math.abs(d.Z) < 17 then
					return true
				end
			end
			return (point - layout.binPosition).Magnitude < 10 or (point - layout.spawnPosition).Magnitude < 6
		end
		scatter(center, 36, 2, function(position)
			tree(position, random:NextNumber(0.8, 1.1), LEAVES)
		end, occupied)
		scatter(center, 37, 5, function(position)
			bush(position, LEAVES)
		end, occupied)
		scatter(center, 37, 6, flowers, occupied)
	end
end

local function buildMeadow()
	local center = MEADOW_CENTER
	local half = MEADOW_SIZE / 2
	island(center, MEADOW_SIZE, MEADOW_SIZE, M.LeafyGrass)
	bridgeBetween(Vector3.zero, HUB_SIZE / 2, center, half, 14)
	path(Vector3.new(center.X - half, 0, 0), center + Vector3.new(-60, 0, 0), 9, M.Ground)
	zoneVolume("mossmeadow", center, MEADOW_SIZE - 20, MEADOW_SIZE - 20)

	local pond = center + Vector3.new(110, 0, 90)
	terrain:FillBlock(CFrame.new(pond.X, -2.5, pond.Z), Vector3.new(58, 5, 48), M.Sand)
	terrain:FillBlock(CFrame.new(pond.X, -3, pond.Z), Vector3.new(48, 6, 38), M.Water)

	local function busy(point: Vector3): boolean
		local d = point - pond
		return (math.abs(d.X) < 32 and math.abs(d.Z) < 27) or (math.abs(point.Z) < 8 and point.X < center.X - 50)
	end

	-- Холмы — гладкий Terrain.
	for _ = 1, 12 do
		local radius = random:NextNumber(14, 30)
		local position = center + Vector3.new(random:NextNumber(-140, 140), 0, random:NextNumber(-140, 140))
		if not busy(position) then
			hill(position, radius, M.LeafyGrass)
		end
	end
	scatter(center, half - 12, 45, function(position)
		tree(position, random:NextNumber(0.85, 1.4), LEAVES)
	end, busy)
	scatter(center, half - 10, 35, function(position)
		bush(position, LEAVES)
	end, busy)
	scatter(center, half - 8, 50, flowers, busy)
	scatter(center, half - 12, 22, function(position)
		rock(position, random:NextNumber(2, 6))
	end, busy)
end

local function buildGloomwood()
	local center = GLOOM_CENTER
	island(center, GLOOM_SIZE, GLOOM_SIZE, M.Mud)
	bridgeBetween(MEADOW_CENTER, MEADOW_SIZE / 2, center, GLOOM_SIZE / 2, 14)
	path(Vector3.new(center.X, 0, center.Z + GLOOM_SIZE / 2), center + Vector3.new(0, 0, 30), 8, M.Ground)
	zoneVolume("gloomwood", center, GLOOM_SIZE - 10, GLOOM_SIZE - 10)

	local gateZ = MEADOW_CENTER.Z - MEADOW_SIZE / 2 - 20
	local gate = part({
		Name = "GloomwoodGate",
		Size = Vector3.new(14, 16, 1),
		Position = Vector3.new(center.X, 8, gateZ),
		Color = Color3.fromHex("9B5DE5"),
		Material = M.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_gloomwood")
	CollectionService:AddTag(gate, Tags.GATE)
	for _, x in { -7.5, 7.5 } do
		part({ Name = "GatePillar", Size = Vector3.new(2, 18, 2), Position = Vector3.new(center.X + x, 9, gateZ), Color = Color3.fromHex("5B3F7A"), Material = M.Slate }, world)
	end
	sign("Gloomwood Gate — buy in Shop", Vector3.new(center.X + 12, 0, MEADOW_CENTER.Z - MEADOW_SIZE / 2 + 8), world)

	-- Гигантский гриб — ориентир.
	local landmark = center + Vector3.new(-30, 0, -30)
	part({ Name = "MushroomStem", Shape = Enum.PartType.Cylinder, Size = Vector3.new(40, 9, 9), CFrame = CFrame.new(landmark + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.cream }, world)
	deco({ Name = "MushroomCap", Shape = Enum.PartType.Ball, Size = Vector3.new(40, 16, 40), Position = landmark + Vector3.new(0, 42, 0), Color = Color3.fromHex("7E5BB0"), Material = M.SmoothPlastic })
	for _ = 1, 10 do
		deco({ Name = "CapSpot", Shape = Enum.PartType.Ball, Size = Vector3.one * random:NextNumber(3, 5), Position = landmark + Vector3.new(random:NextNumber(-13, 13), 47, random:NextNumber(-13, 13)), Color = COLORS.cream, Material = M.SmoothPlastic })
	end

	local function busy(point: Vector3): boolean
		return (point - landmark).Magnitude < 14 or math.abs(point.X - center.X) < 7 and point.Z > center.Z + 20
	end
	scatter(center, 70, 22, function(position)
		tree(position, random:NextNumber(0.9, 1.5), GLOOM_LEAVES)
	end, busy)
	scatter(center, 72, 40, glowMushroom, busy)
	scatter(center, 72, 12, function(position)
		bush(position, GLOOM_LEAVES)
	end, busy)
end

local function buildSky()
	-- Море облаков под островами.
	for _ = 1, 45 do
		local position = Vector3.new(random:NextNumber(-350, 650), random:NextNumber(-70, -40), random:NextNumber(-500, 350))
		cloud(position, random:NextNumber(25, 55))
	end

	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.2
	Lighting.Ambient = Color3.fromHex("6E6A80")
	Lighting.OutdoorAmbient = Color3.fromHex("B4AECB")
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.GlobalShadows = true

	local function effect<T>(className: string): T
		local existing = Lighting:FindFirstChildOfClass(className)
		if existing then
			return existing :: any
		end
		local created = Instance.new(className :: any)
		created.Parent = Lighting
		return created :: any
	end
	local atmosphere: Atmosphere = effect("Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromHex("F7E6D8")
	atmosphere.Decay = Color3.fromHex("B49BDB")
	atmosphere.Glare = 0.25
	atmosphere.Haze = 1.2
	local grading: ColorCorrectionEffect = effect("ColorCorrectionEffect")
	grading.Saturation = 0.15
	grading.Contrast = 0.05
	grading.Brightness = 0.02
	grading.TintColor = Color3.fromHex("FFF8F0")
	local bloom: BloomEffect = effect("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.3
	local rays: SunRaysEffect = effect("SunRaysEffect")
	rays.Intensity = 0.05
	rays.Spread = 0.6

	pcall(function()
		local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
		clouds.Cover = 0.5
		clouds.Density = 0.6
		clouds.Color = Color3.fromHex("FFFFFF")
		clouds.Parent = terrain
	end)
end

local function removeTemplateParts()
	-- Шаблонное место Roblox: базовая плита и точка появления перекрыли бы карту (только в этой игровой сессии).
	for _, child in workspace:GetChildren() do
		if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end
end

function MapService.Init(_self)
	removeTemplateParts()
	terrain = workspace.Terrain
	for material, color in TERRAIN_COLORS do
		terrain:SetMaterialColor(material, color)
	end
	pcall(function()
		(terrain :: any).Decoration = false -- без высоких травинок: в них терялись еда и ресурсы
	end)
	terrain.WaterColor = Color3.fromHex("63C7E8")
	terrain.WaterTransparency = 0.5

	world = Instance.new("Folder")
	world.Name = "World"
	decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = world
	buildHub()
	buildPlots()
	buildMeadow()
	buildGloomwood()
	buildSky()
	world.Parent = workspace
	pcall(function()
		workspace.FallenPartsDestroyHeight = FALL_HEIGHT
	end)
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
