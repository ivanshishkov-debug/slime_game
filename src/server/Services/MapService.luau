--!strict
--[[
	MapService — процедурная карта MVP (MAP_DESIGN.md), строится в Init, чтобы зоны были готовы к Start других сервисов.

	Яркий блочный стиль: земля — плитки TILE×TILE с разбросом оттенка («пиксельная» текстура), деревья, холмы-ступеньки,
	горы и облака — из кубов. Материк, края закрыты горами (+ невидимые стены).
	  • Mossmeadow — большой лес-луг WORLD_HALF×2; в центре хаб (рынок: магазин + продажа), вокруг 6 участков ранчо,
	    дальше — дикая зона (ZoneVolume с ExcludeRadius: дикие не появляются у ранчо).
	  • Gloomwood — фиолетовая долина за северным хребтом, проход через врата (тег Gate, RequiresUpgrade = gate_gloomwood).
	Поверхность земли — Y = 0. Декор (кроны, цветы, облака) — в World.Decor: без коллизий и лучей.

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

local TILE = 16
local WORLD_HALF = 400 -- Mossmeadow: x, z ∈ [-400, 400]
local HUB_HALF = 64
local PLOT_COUNT = 6
local PLOT_RADIUS = 152
local PLOT_HALF = 40
local CORRAL_OFFSETS = { Vector3.new(-20, 0, -20), Vector3.new(12, 0, -20), Vector3.new(-20, 0, 14) }
local WILD_EXCLUDE_RADIUS = 240
local GLOOM_MIN = Vector3.new(-160, 0, -720) -- Gloomwood: x ∈ [-160, 160], z ∈ [-720, -400]
local GLOOM_MAX = Vector3.new(160, 0, -400)
local GATE_HALF = 16
local POND_CENTER = Vector3.new(-280, 0, 264)
local POND_HALF = Vector3.new(40, 0, 32)
local FALL_HEIGHT = -100

local M = Enum.Material

local PALETTE = {
	grass = { Color3.fromHex("5FCB3B"), Color3.fromHex("6CD444"), Color3.fromHex("58BF36"), Color3.fromHex("74DA4C") },
	plot = { Color3.fromHex("8BE05A"), Color3.fromHex("96E864"), Color3.fromHex("82D853") },
	dirt = { Color3.fromHex("C48A4E"), Color3.fromHex("B97F45"), Color3.fromHex("CF9657") },
	stone = { Color3.fromHex("D9B98A"), Color3.fromHex("CFAE7E"), Color3.fromHex("E2C497"), Color3.fromHex("C7A473") },
	sand = { Color3.fromHex("F7E39A"), Color3.fromHex("F0D98A") },
	water = { Color3.fromHex("3FB0FF"), Color3.fromHex("4ABBFF") },
	gloom = { Color3.fromHex("9061DB"), Color3.fromHex("8152CC"), Color3.fromHex("9C6EE6"), Color3.fromHex("7849C0") },
	gloomPath = { Color3.fromHex("5E3E94"), Color3.fromHex("664599") },
	leaves = { Color3.fromHex("3FB83A"), Color3.fromHex("4FC944"), Color3.fromHex("37A833"), Color3.fromHex("66D452") },
	gloomLeaves = { Color3.fromHex("C44FE0"), Color3.fromHex("A23FD1"), Color3.fromHex("E06BF0") },
	trunk = { Color3.fromHex("8A5A33"), Color3.fromHex("7A4E2B") },
	rock = { Color3.fromHex("A9B4C2"), Color3.fromHex("97A3B3"), Color3.fromHex("B8C2CE") },
	mountain = { Color3.fromHex("9FB0C4"), Color3.fromHex("93A5BB"), Color3.fromHex("ABBACC"), Color3.fromHex("8FA2B8") },
	flowers = { Color3.fromHex("FF5C8A"), Color3.fromHex("FFD23F"), Color3.fromHex("FFFFFF"), Color3.fromHex("A77BFF"), Color3.fromHex("FF8A3D") },
	glow = { Color3.fromHex("7DF9FF"), Color3.fromHex("FF7DE9"), Color3.fromHex("B8FF7D") },
}

local COLORS = {
	wood = Color3.fromHex("C98E55"),
	woodDark = Color3.fromHex("8A5A33"),
	lantern = Color3.fromHex("FFD95A"),
	red = Color3.fromHex("FF5A4E"),
	cream = Color3.fromHex("FFF6E5"),
	bin = Color3.fromHex("3E8BFF"),
	binDark = Color3.fromHex("2B63C4"),
	snow = Color3.fromHex("F4FAFF"),
	cloud = Color3.fromHex("FFFFFF"),
	gate = Color3.fromHex("B36BFF"),
}

local MapService = {
	Name = "MapService",
	PLOT_COUNT = PLOT_COUNT,
}

local world: Folder
local ground: Folder
local decor: Folder
local plots: { PlotLayout } = {}
local plotCenters: { Vector3 } = {}
local hub: { shop: BasePart, sellBin: BasePart }
local random = Random.new(709)

-- ===== Примитивы =====

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Material = M.SmoothPlastic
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

local function block(position: Vector3, size: Vector3, color: Color3, parent: Instance?): Part
	return part({ Name = "Block", Size = size, Position = position, Color = color }, parent or world)
end

local function inRect(point: Vector3, center: Vector3, halfX: number, halfZ: number): boolean
	return math.abs(point.X - center.X) <= halfX and math.abs(point.Z - center.Z) <= halfZ
end

local function distanceToSegment(point: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local t = math.clamp((point - a):Dot(ab) / ab:Dot(ab), 0, 1)
	local closest = a + ab * t
	return Vector3.new(point.X - closest.X, 0, point.Z - closest.Z).Magnitude
end

-- ===== Раскладка =====

local paths: { { Vector3 } } = {}

local function computeLayout()
	for index = 1, PLOT_COUNT do
		local angle = math.rad((index - 1) * 60)
		local raw = Vector3.new(math.cos(angle), 0, math.sin(angle)) * PLOT_RADIUS
		-- Центр на сетке 16k + 8: края участка совпадают с краями плиток.
		local function snap(v: number): number
			return math.floor((v - 8) / TILE + 0.5) * TILE + 8
		end
		plotCenters[index] = Vector3.new(snap(raw.X), 0, snap(raw.Z))
		table.insert(paths, { Vector3.zero, plotCenters[index] })
		-- Тропы в дикую зону — между участками.
		local between = math.rad((index - 1) * 60 + 30)
		table.insert(paths, { Vector3.zero, Vector3.new(math.cos(between), 0, math.sin(between)) * 300 })
	end
	table.insert(paths, { Vector3.zero, Vector3.new(0, 0, -WORLD_HALF) }) -- к вратам Gloomwood
end

local function onPath(point: Vector3): boolean
	for _, segment in paths do
		if distanceToSegment(point, segment[1], segment[2]) < 7 then
			return true
		end
	end
	return false
end

local function plotAt(point: Vector3): number?
	for index, center in plotCenters do
		if inRect(point, center, PLOT_HALF, PLOT_HALF) then
			return index
		end
	end
	return nil
end

-- Что на плитке Mossmeadow: палитра и смещение по высоте (вода ниже).
local function meadowTile(point: Vector3): ({ Color3 }, number)
	if inRect(point, Vector3.zero, HUB_HALF, HUB_HALF) then
		return PALETTE.stone, 0
	end
	if inRect(point, POND_CENTER, POND_HALF.X - TILE, POND_HALF.Z - TILE) then
		return PALETTE.water, -1
	end
	if inRect(point, POND_CENTER, POND_HALF.X, POND_HALF.Z) then
		return PALETTE.sand, 0
	end
	if plotAt(point) then
		return PALETTE.plot, 0
	end
	if onPath(point) then
		return PALETTE.dirt, 0
	end
	return PALETTE.grass, 0
end

-- ===== Земля =====

local function tiles(minX: number, maxX: number, minZ: number, maxZ: number, classify: (Vector3) -> ({ Color3 }, number))
	for x = minX + TILE / 2, maxX - TILE / 2, TILE do
		for z = minZ + TILE / 2, maxZ - TILE / 2, TILE do
			local point = Vector3.new(x, 0, z)
			local palette, offset = classify(point)
			local tile = part({
				Name = "Tile",
				Size = Vector3.new(TILE, 4, TILE),
				Position = Vector3.new(x, -2 + offset, z),
				Color = pick(palette),
			}, ground)
			if palette == PALETTE.water then
				tile.Material = M.Glass
				tile.Transparency = 0.15
				-- Дно, чтобы вода не была «дырой».
				part({ Name = "PondBed", Size = Vector3.new(TILE, 2, TILE), Position = Vector3.new(x, -5, z), Color = PALETTE.sand[1] }, ground)
			end
		end
	end
end

-- Горная стена: колонны кубов случайной высоты со снежными/травяными шапками.
local function mountainColumn(x: number, z: number, minHeight: number, maxHeight: number, capColor: Color3?)
	local height = random:NextInteger(minHeight, maxHeight) * 4
	block(Vector3.new(x, height / 2 - 4, z), Vector3.new(TILE, height + 8, TILE), pick(PALETTE.mountain), ground)
	local cap = capColor or (if height >= 48 then COLORS.snow else pick(PALETTE.grass))
	block(Vector3.new(x, height + 1, z), Vector3.new(TILE + 0.2, 2, TILE + 0.2), cap, ground)
end

local function wall(position: Vector3, size: Vector3)
	part({ Name = "BoundaryWall", Size = size, Position = position, Transparency = 1, CanQuery = false }, world)
end

local function mountainRing(minX: number, maxX: number, minZ: number, maxZ: number, skip: ((number, number) -> boolean)?)
	for ring = 0, 1 do
		local offset = TILE / 2 + ring * TILE
		local low, high = 4 + ring * 4, 9 + ring * 5
		for x = minX - TILE / 2 - ring * TILE, maxX + TILE / 2 + ring * TILE, TILE do
			for _, z in { minZ - offset, maxZ + offset } do
				if skip == nil or not skip(x, z) then
					mountainColumn(x, z, low, high)
				end
			end
		end
		for z = minZ + TILE / 2, maxZ - TILE / 2, TILE do
			for _, x in { minX - offset, maxX + offset } do
				if skip == nil or not skip(x, z) then
					mountainColumn(x, z, low, high)
				end
			end
		end
	end
end

-- ===== Декор =====

local function tree(position: Vector3, palette: { Color3 }, scale: number)
	local trunkHeight = math.floor(6 * scale + 0.5)
	part({ Name = "Trunk", Size = Vector3.new(2, trunkHeight, 2) * Vector3.new(scale, 1, scale), Position = position + Vector3.new(0, trunkHeight / 2, 0), Color = pick(PALETTE.trunk), CanQuery = false }, decor)
	local top = position + Vector3.new(0, trunkHeight, 0)
	deco({ Name = "Leaves", Size = Vector3.new(8, 4, 8) * scale, Position = top + Vector3.new(0, 1.5 * scale, 0), Color = pick(palette) })
	deco({ Name = "Leaves", Size = Vector3.new(6, 3, 6) * scale, Position = top + Vector3.new(0, 5 * scale, 0), Color = pick(palette) })
	deco({ Name = "Leaves", Size = Vector3.new(3, 2, 3) * scale, Position = top + Vector3.new(0, 7.5 * scale, 0), Color = pick(palette) })
end

local function bush(position: Vector3, palette: { Color3 })
	local size = random:NextNumber(2.5, 4)
	deco({ Name = "Bush", Size = Vector3.new(size, size * 0.7, size), Position = position + Vector3.new(0, size * 0.35, 0), Color = pick(palette), CastShadow = false })
end

local function flowers(position: Vector3)
	local color = pick(PALETTE.flowers)
	for _ = 1, random:NextInteger(3, 6) do
		local offset = Vector3.new(random:NextNumber(-2.5, 2.5), 0, random:NextNumber(-2.5, 2.5))
		deco({ Name = "Stem", Size = Vector3.new(0.2, 0.8, 0.2), Position = position + offset + Vector3.new(0, 0.4, 0), Color = PALETTE.leaves[3], CastShadow = false })
		deco({ Name = "Flower", Size = Vector3.one * 0.7, Position = position + offset + Vector3.new(0, 1, 0), Color = color, CastShadow = false })
	end
end

local function rock(position: Vector3)
	local size = random:NextNumber(2, 5)
	part({ Name = "Rock", Size = Vector3.new(size, size * 0.7, size * 0.9), Position = position + Vector3.new(0, size * 0.35, 0), Color = pick(PALETTE.rock) }, decor)
end

-- Холм-ступенька: слои по 2 studs (существа запрыгивают, игрок — тем более).
local function hill(position: Vector3, size: number, palette: { Color3 })
	local layer = 0
	local current = size
	while current >= 8 do
		block(position + Vector3.new(0, 1 + layer * 2, 0), Vector3.new(current, 2, current), pick(palette))
		layer += 1
		current -= random:NextInteger(2, 3) * 4
	end
end

local function glowMushroom(position: Vector3)
	local height = random:NextNumber(1.2, 2.6)
	deco({ Name = "ShroomStem", Size = Vector3.new(0.6, height, 0.6), Position = position + Vector3.new(0, height / 2, 0), Color = COLORS.cream })
	deco({ Name = "ShroomCap", Size = Vector3.new(2, 0.8, 2) * (height / 1.8), Position = position + Vector3.new(0, height, 0), Color = pick(PALETTE.glow), Material = M.Neon })
end

local function cloud(position: Vector3)
	for _ = 1, random:NextInteger(2, 4) do
		local size = Vector3.new(random:NextInteger(4, 9) * 4, 6, random:NextInteger(3, 6) * 4)
		local offset = Vector3.new(random:NextInteger(-3, 3) * 4, random:NextInteger(0, 1) * 2, random:NextInteger(-2, 2) * 4)
		deco({ Name = "Cloud", Size = size, Position = position + offset, Color = COLORS.cloud, Transparency = 0.1, CastShadow = false })
	end
end

-- Случайные точки в прямоугольнике; skip(point) → true, чтобы пропустить.
local function scatter(minX: number, maxX: number, minZ: number, maxZ: number, count: number, fn: (Vector3) -> (), skip: ((Vector3) -> boolean)?)
	local placed, attempts = 0, 0
	while placed < count and attempts < count * 5 do
		attempts += 1
		local point = Vector3.new(random:NextNumber(minX, maxX), 0, random:NextNumber(minZ, maxZ))
		if skip == nil or not skip(point) then
			fn(point)
			placed += 1
		end
	end
end

local function sign(text: string, position: Vector3, parent: Instance): Part
	local board = part({ Name = "Sign", Size = Vector3.new(8, 3, 0.6), Position = position + Vector3.new(0, 4.5, 0), Color = COLORS.wood }, parent)
	deco({ Name = "SignPost", Size = Vector3.new(0.8, 4, 0.8), Position = position + Vector3.new(0, 2, 0), Color = COLORS.woodDark })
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

local function zoneVolume(zoneId: string, center: Vector3, sizeX: number, sizeZ: number, excludeRadius: number?)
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
	if excludeRadius then
		volume:SetAttribute("ExcludeRadius", excludeRadius)
	end
	CollectionService:AddTag(volume, Tags.ZONE_VOLUME)
end

-- ===== Области =====

local function buildHub()
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.Position = Vector3.new(0, 0.2, 24)
	spawn.Color = COLORS.lantern
	spawn.Material = M.SmoothPlastic
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = world

	-- Великий Фонарь.
	block(Vector3.new(0, 1, 0), Vector3.new(10, 2, 10), pick(PALETTE.rock))
	block(Vector3.new(0, 2.5, 0), Vector3.new(7, 1, 7), pick(PALETTE.rock))
	block(Vector3.new(0, 16, 0), Vector3.new(2.4, 26, 2.4), COLORS.woodDark)
	deco({ Name = "LanternFrame", Size = Vector3.new(8, 1, 8), Position = Vector3.new(0, 29, 0), Color = COLORS.woodDark })
	local lamp = deco({ Name = "Lantern", Size = Vector3.new(6, 6, 6), Position = Vector3.new(0, 32.5, 0), Color = COLORS.lantern, Material = M.Neon })
	deco({ Name = "LanternRoof", Size = Vector3.new(8, 1, 8), Position = Vector3.new(0, 36, 0), Color = COLORS.red })
	deco({ Name = "LanternRoofTop", Size = Vector3.new(4, 1.5, 4), Position = Vector3.new(0, 37.2, 0), Color = COLORS.red })
	local light = Instance.new("PointLight")
	light.Range = 50
	light.Brightness = 1.5
	light.Color = COLORS.lantern
	light.Parent = lamp
	for i = 1, 8 do
		local angle = i / 8 * math.pi * 2
		flowers(Vector3.new(math.cos(angle) * 9, 0, math.sin(angle) * 9))
	end

	-- Рынок: магазин и продажа в одном ларьке (слева — прилавок магазина, справа — приёмный бак).
	local market = Vector3.new(0, 0, -36)
	local shop = part({ Name = "MarketCounter", Size = Vector3.new(16, 4, 6), Position = market + Vector3.new(-6, 2, 0), Color = COLORS.wood }, world)
	deco({ Name = "CounterTop", Size = Vector3.new(17, 0.8, 7), Position = market + Vector3.new(-6, 4.4, 0), Color = COLORS.woodDark })
	local sellBin = part({ Name = "MarketBin", Size = Vector3.new(8, 4, 6), Position = market + Vector3.new(8, 2, 0), Color = COLORS.bin }, world)
	deco({ Name = "BinRim", Size = Vector3.new(8.6, 0.8, 6.6), Position = market + Vector3.new(8, 4.4, 0), Color = COLORS.binDark })
	for _, x in { -14.5, 12.5 } do
		for _, z in { -3, 3 } do
			part({ Name = "MarketPost", Size = Vector3.new(1, 11, 1), Position = market + Vector3.new(x, 5.5, z), Color = COLORS.woodDark }, world)
		end
	end
	for i = 0, 13 do
		deco({ Name = "Awning", Size = Vector3.new(2, 0.6, 9), Position = market + Vector3.new(-14 + i * 2, 11.3, 0.8), Color = if i % 2 == 0 then COLORS.red else COLORS.cream })
	end
	for i = 1, 6 do
		deco({ Name = "Goods", Size = Vector3.one * 1.4, Position = market + Vector3.new(-13 + i * 2.2, 5.5, 1.5), Color = pick(PALETTE.flowers) })
	end
	sign("Market — Shop & Sell", market + Vector3.new(0, 7.5, 3.4), world).Size = Vector3.new(14, 2.4, 0.6)
	hub = { shop = shop, sellBin = sellBin }

	for _, corner in { Vector3.new(-56, 0, -56), Vector3.new(56, 0, -56), Vector3.new(-56, 0, 56), Vector3.new(56, 0, 56) } do
		tree(corner, PALETTE.leaves, 1.1)
	end
	sign("Gloomwood ↑", Vector3.new(10, 0, -60), world)
end

local function buildPlots()
	for index, center in plotCenters do
		local folder = Instance.new("Folder")
		folder.Name = `Plot{index}`
		folder.Parent = world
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

		-- Низкая живая изгородь по периметру — видна граница участка (без коллизии).
		for _, side in { -1, 1 } do
			deco({ Name = "Hedge", Size = Vector3.new(PLOT_HALF * 2, 1.2, 1.2), Position = center + Vector3.new(0, 0.6, side * PLOT_HALF), Color = PALETTE.leaves[2] })
			deco({ Name = "Hedge", Size = Vector3.new(1.2, 1.2, PLOT_HALF * 2), Position = center + Vector3.new(side * PLOT_HALF, 0.6, 0), Color = PALETTE.leaves[2] })
		end
		for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
			local position = center + corner * PLOT_HALF
			part({ Name = "LampPost", Size = Vector3.new(0.8, 6, 0.8), Position = position + Vector3.new(0, 3, 0), Color = COLORS.woodDark }, world)
			deco({ Name = "Lamp", Size = Vector3.new(1.6, 1.6, 1.6), Position = position + Vector3.new(0, 6.6, 0), Color = COLORS.lantern, Material = M.Neon })
		end
		local function occupied(point: Vector3): boolean
			for _, corral in corralCenters do
				if inRect(point, corral, 17, 17) then
					return true
				end
			end
			return (point - layout.binPosition).Magnitude < 10 or (point - layout.spawnPosition).Magnitude < 6 or (point - layout.signPosition).Magnitude < 6
		end
		scatter(center.X - 36, center.X + 36, center.Z - 36, center.Z + 36, 6, flowers, occupied)
	end
end

local function wildSkip(point: Vector3): boolean
	return point.Magnitude < WILD_EXCLUDE_RADIUS - 20 or onPath(point) or inRect(point, POND_CENTER, POND_HALF.X + 4, POND_HALF.Z + 4)
end

local function buildMeadow()
	tiles(-WORLD_HALF, WORLD_HALF, -WORLD_HALF, WORLD_HALF, meadowTile)
	-- Северный хребет общий с Gloomwood — в нём проход с вратами.
	mountainRing(-WORLD_HALF, WORLD_HALF, -WORLD_HALF, WORLD_HALF, function(x, z)
		return z < 0 and math.abs(x) < GATE_HALF
	end)
	-- Невидимые стены по краю; на севере — проём к вратам.
	local span = WORLD_HALF * 2
	wall(Vector3.new(0, 100, WORLD_HALF + 1), Vector3.new(span, 200, 2))
	wall(Vector3.new(-WORLD_HALF - 1, 100, 0), Vector3.new(2, 200, span))
	wall(Vector3.new(WORLD_HALF + 1, 100, 0), Vector3.new(2, 200, span))
	local side = (WORLD_HALF - GATE_HALF) / 2
	for _, sign_ in { -1, 1 } do
		wall(Vector3.new(sign_ * (GATE_HALF + side), 100, -WORLD_HALF - 1), Vector3.new(WORLD_HALF - GATE_HALF, 200, 2))
	end
	zoneVolume("mossmeadow", Vector3.zero, WORLD_HALF * 2 - 24, WORLD_HALF * 2 - 24, WILD_EXCLUDE_RADIUS)

	-- Деревья плотнее к краям («лес»), холмы и камни — в дикой зоне.
	scatter(-WORLD_HALF + 12, WORLD_HALF - 12, -WORLD_HALF + 12, WORLD_HALF - 12, 140, function(position)
		tree(position, PALETTE.leaves, random:NextNumber(0.9, 1.5))
	end, function(point)
		return wildSkip(point) or (point.Magnitude < 280 and random:NextNumber() < 0.6)
	end)
	for _ = 1, 14 do
		local position = Vector3.new(random:NextInteger(-90, 90) * 4, 0, random:NextInteger(-90, 90) * 4)
		if not wildSkip(position) then
			hill(position, random:NextInteger(5, 9) * 4, PALETTE.grass)
		end
	end
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 70, function(position)
		bush(position, PALETTE.leaves)
	end, wildSkip)
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 90, flowers, wildSkip)
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 30, rock, wildSkip)
	-- Деревья вокруг ранчо (между участками).
	scatter(-200, 200, -200, 200, 24, function(position)
		tree(position, PALETTE.leaves, random:NextNumber(0.9, 1.2))
	end, function(point)
		return point.Magnitude < 90 or plotAt(point) ~= nil or onPath(point) or point.Magnitude > 205
	end)
end

local function buildGloomwood()
	local center = (GLOOM_MIN + GLOOM_MAX) / 2
	tiles(GLOOM_MIN.X, GLOOM_MAX.X, GLOOM_MIN.Z, GLOOM_MAX.Z, function(point)
		if math.abs(point.X) < 10 and point.Z > center.Z then
			return PALETTE.gloomPath, 0
		end
		return PALETTE.gloom, 0
	end)
	-- Кольцо гор вокруг долины, кроме южной стороны (там общий хребет с Mossmeadow).
	mountainRing(GLOOM_MIN.X, GLOOM_MAX.X, GLOOM_MIN.Z, GLOOM_MAX.Z, function(_, z)
		return z > GLOOM_MAX.Z - 1
	end)
	local depth = GLOOM_MAX.Z - GLOOM_MIN.Z
	wall(Vector3.new(0, 100, GLOOM_MIN.Z - 1), Vector3.new(GLOOM_MAX.X - GLOOM_MIN.X, 200, 2))
	wall(Vector3.new(GLOOM_MIN.X - 1, 100, center.Z), Vector3.new(2, 200, depth))
	wall(Vector3.new(GLOOM_MAX.X + 1, 100, center.Z), Vector3.new(2, 200, depth))
	zoneVolume("gloomwood", center, GLOOM_MAX.X - GLOOM_MIN.X - 20, GLOOM_MAX.Z - GLOOM_MIN.Z - 20)

	local gate = part({
		Name = "GloomwoodGate",
		Size = Vector3.new(GATE_HALF * 2, 20, 2),
		Position = Vector3.new(0, 10, GLOOM_MAX.Z - TILE),
		Color = COLORS.gate,
		Material = M.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_gloomwood")
	CollectionService:AddTag(gate, Tags.GATE)
	sign("Gloomwood Gate — buy in Shop", Vector3.new(GATE_HALF + 8, 0, -WORLD_HALF + 20), world)

	-- Гигантский гриб из кубов — ориентир.
	local landmark = center + Vector3.new(-50, 0, -40)
	block(landmark + Vector3.new(0, 18, 0), Vector3.new(8, 36, 8), COLORS.cream)
	deco({ Name = "MushroomCap", Size = Vector3.new(40, 6, 40), Position = landmark + Vector3.new(0, 38, 0), Color = Color3.fromHex("C23BD6") })
	deco({ Name = "MushroomCap", Size = Vector3.new(28, 5, 28), Position = landmark + Vector3.new(0, 43, 0), Color = Color3.fromHex("C23BD6") })
	for _ = 1, 10 do
		deco({ Name = "CapSpot", Size = Vector3.new(4, 1, 4), Position = landmark + Vector3.new(random:NextInteger(-4, 4) * 4, 41.5, random:NextInteger(-4, 4) * 4), Color = COLORS.cream })
	end

	local function busy(point: Vector3): boolean
		return (point - landmark).Magnitude < 14 or math.abs(point.X) < 12
	end
	local margin = 10
	scatter(GLOOM_MIN.X + margin, GLOOM_MAX.X - margin, GLOOM_MIN.Z + margin, GLOOM_MAX.Z - margin, 40, function(position)
		tree(position, PALETTE.gloomLeaves, random:NextNumber(1, 1.6))
	end, busy)
	scatter(GLOOM_MIN.X + margin, GLOOM_MAX.X - margin, GLOOM_MIN.Z + margin, GLOOM_MAX.Z - margin, 60, glowMushroom, busy)
	for _ = 1, 5 do
		local position = Vector3.new(random:NextInteger(-35, 35) * 4, 0, random:NextInteger(-175, -105) * 4)
		if not busy(position) then
			hill(position, random:NextInteger(5, 8) * 4, PALETTE.gloom)
		end
	end
end

local function buildSky()
	-- Океан до горизонта: мир — остров.
	part({ Name = "Ocean", Size = Vector3.new(6000, 1, 6000), Position = Vector3.new(0, -14, -160), Color = Color3.fromHex("2F9BEA"), CanQuery = false, CastShadow = false }, world)
	part({ Name = "Seabed", Size = Vector3.new(6000, 1, 6000), Position = Vector3.new(0, -30, -160), Color = Color3.fromHex("1C6FB8"), CanCollide = false, CanQuery = false, CastShadow = false }, world)
	for _ = 1, 30 do
		cloud(Vector3.new(random:NextInteger(-150, 150) * 4, random:NextInteger(35, 45) * 4, random:NextInteger(-190, 110) * 4))
	end

	Lighting.ClockTime = 13
	Lighting.Brightness = 2.6
	Lighting.ExposureCompensation = -0.1
	Lighting.Ambient = Color3.fromHex("8C8C8C")
	Lighting.OutdoorAmbient = Color3.fromHex("C8C8C8")
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.2
	Lighting.GlobalShadows = true
	pcall(function()
		Lighting.ShadowSoftness = 0.3
	end)

	local function effect(className: string): any
		local existing = Lighting:FindFirstChildOfClass(className)
		if existing then
			return existing
		end
		local created = Instance.new(className :: any)
		created.Parent = Lighting
		return created
	end
	local atmosphere = effect("Atmosphere")
	atmosphere.Density = 0.15
	atmosphere.Offset = 0
	atmosphere.Color = Color3.fromHex("CDEBFF")
	atmosphere.Decay = Color3.fromHex("9FD2FF")
	atmosphere.Glare = 0
	atmosphere.Haze = 0.3
	local grading = effect("ColorCorrectionEffect")
	grading.Saturation = 0.2
	grading.Contrast = 0.12
	grading.Brightness = 0
	grading.TintColor = Color3.new(1, 1, 1)
	local bloom = effect("BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 20
	bloom.Threshold = 1.6
	local rays = effect("SunRaysEffect")
	rays.Intensity = 0.03
	rays.Spread = 0.5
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
	world = Instance.new("Folder")
	world.Name = "World"
	ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = world
	decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = world

	computeLayout()
	buildMeadow()
	buildHub()
	buildPlots()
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
