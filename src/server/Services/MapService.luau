--!strict
--[[
	MapService — процедурная карта (MAP_DESIGN.md v3), строится в Init, чтобы зоны были готовы к Start других сервисов.

	Стиль v3 — «яркий стилизованный реализм»: земля — Terrain (WriteVoxels, плавная карта высот на шуме),
	текстуры материалов с яркими MaterialColors; деревья, кусты, облака — скругленные формы (шары и эллипсоиды
	с текстурой листвы), камни — шары Terrain. Материк-остров: края закрыты горами (+ невидимые стены), за ними — море.
	  • Mossmeadow — большой лес-луг WORLD_HALF×2; в центре ровный круг: хаб (рынок: магазин + продажа), вокруг 6 участков,
	    дальше — холмистая дикая зона (ZoneVolume с ExcludeRadius: дикие не появляются у ранчо).
	  • Gloomwood — фиолетовая долина за северным хребтом, проход через ущелье с вратами (тег Gate, RequiresUpgrade).
	Хаб, участки и тропы — ровно на Y = 0. Высоту земли в точке даёт groundHeight(x, z).
	Декор (кроны, цветы, облака) — в World.Decor: без коллизий и лучей.

	API:
		MapService:GetPlot(index) -> PlotLayout     -- index 1..PLOT_COUNT
		MapService.PLOT_COUNT
		MapService:GetHub() -> { shop, sellBin, sellSensor, shopStand, sellStand }
		MapService:GetDecor() -> Folder
]]

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage.Shared.Tags)
local Zones = require(ReplicatedStorage.Shared.Config.Zones)

export type PlotLayout = {
	index: number,
	center: Vector3, -- точка на земле
	corralCenters: { Vector3 },
	binPosition: Vector3,
	signPosition: Vector3,
	spawnPosition: Vector3,
	folder: Folder, -- сюда RanchService строит загоны
}

local WORLD_HALF = 400 -- Mossmeadow: x, z ∈ [-400, 400]
local HUB_RADIUS = 60
local FLAT_RADIUS = 275 -- ровный круг с хабом и участками
local PLOT_COUNT = 6
local PLOT_RADIUS = 195 -- участки дальше друг от друга: между соседями ~90 studs луга
local PLOT_HALF = 50
local CORRAL_OFFSETS = { Vector3.new(-26, 0, -24), Vector3.new(14, 0, -24), Vector3.new(-26, 0, 16) } -- между загонами проходы по 15 studs
local PLOT_WALK_X, PLOT_WALK_Z = -6, -4 -- дорожки между загонами (локально от центра участка)
local WILD_EXCLUDE_RADIUS = 290
local GLOOM_MIN = Vector3.new(-160, 0, -720) -- Gloomwood: x ∈ [-160, 160], z ∈ [-720, -400]
local GLOOM_MAX = Vector3.new(160, 0, -400)
local GATE_HALF = 14
local GATE_Z = -400
local EMBER_MIN = Vector3.new(432, 0, -160) -- Ember Reach: x ∈ [432, 752], z ∈ [-160, 160]
local EMBER_MAX = Vector3.new(752, 0, 160)
local EMBER_GATE_X = 416
local POND_CENTER = Vector3.new(-280, 0, 264)
local POND_RADII = Vector2.new(44, 34)
-- Ручей: с западных гор вниз к пруду (ломаная по точкам), вода на уровне 0.
local STREAM = { Vector3.new(-404, 0, -40), Vector3.new(-340, 0, 20), Vector3.new(-280, 0, 90), Vector3.new(-250, 0, 160), Vector3.new(-262, 0, 236) }
local STREAM_WIDTH = 7
-- Полянки в дикой части луга: ровная земля, без деревьев, свой реквизит.
local GLADES = {
	{ kind = "flowers", at = Vector3.new(250, 0, 250), radius = 26 },
	{ kind = "picnic", at = Vector3.new(-230, 0, -260), radius = 22 },
	{ kind = "garden", at = Vector3.new(270, 0, -230), radius = 24 },
}
local FALL_HEIGHT = -100

-- Terrain
local VOXEL = 4
local CHUNK = 64 -- studs на чанк WriteVoxels
local REGION_MIN = Vector3.new(-480, -16, -864)
local REGION_MAX = Vector3.new(864, 176, 480)
local MAX_HEIGHT = 168
-- Поверхность Terrain встаёт на ~2 studs выше записанной высоты (замер лучом) — пишем ниже.
local TERRAIN_LIFT = 2

-- Игровые прямоугольники (внутри — равнина/холмы, снаружи — горы). Между лугом и долиной — хребет с ущельем.
local PLAYABLE = {
	{ -WORLD_HALF, WORLD_HALF, -384, WORLD_HALF }, -- minX, maxX, minZ, maxZ
	{ GLOOM_MIN.X, GLOOM_MAX.X, GLOOM_MIN.Z, -416 },
	{ -GATE_HALF, GATE_HALF, -420, -380 }, -- ущелье с вратами
	{ EMBER_MIN.X, EMBER_MAX.X, EMBER_MIN.Z, EMBER_MAX.Z },
	{ 380, 444, -GATE_HALF, GATE_HALF }, -- восточное ущелье к Ember Reach
}

local M = Enum.Material

local TERRAIN_COLORS: { [Enum.Material]: Color3 } = {
	[M.LeafyGrass] = Color3.fromHex("6DBA45"), -- участки: короткая трава без травинок, слаймов хорошо видно
	[M.Grass] = Color3.fromHex("62AE3C"), -- луг: Grass даёт объёмные травинки (Terrain.Decoration)
	[M.Ground] = Color3.fromHex("B58A55"),
	[M.Cobblestone] = Color3.fromHex("C7B08E"),
	[M.Sand] = Color3.fromHex("EBD59C"),
	[M.Rock] = Color3.fromHex("8C97A6"),
	[M.Snow] = Color3.fromHex("F2F6FC"),
	[M.Mud] = Color3.fromHex("6D4BA6"),
	[M.Salt] = Color3.fromHex("8A6CC0"),
	[M.Basalt] = Color3.fromHex("4B3B6E"),
	[M.Slate] = Color3.fromHex("4E413D"),
	[M.CrackedLava] = Color3.fromHex("FF6A2B"),
	[M.Sandstone] = Color3.fromHex("6A3A2C"),
	[M.Limestone] = Color3.fromHex("7A68C9"), -- Gloomwood: светлый сиреневый мох пятнами
	[M.Glacier] = Color3.fromHex("63D6C6"), -- берег Лунного пруда: светящийся бирюзовый мох
	[M.Concrete] = Color3.fromHex("5F5552"), -- Ember Reach: пепел
	[M.Asphalt] = Color3.fromHex("3E312C"), -- тропы Ember Reach
	[M.Asphalt] = Color3.fromHex("2F2828"),
}

local PALETTE = {
	leaves = { Color3.fromHex("4FAE3A"), Color3.fromHex("5DBB43"), Color3.fromHex("6CC64C"), Color3.fromHex("479F34") },
	autumn = { Color3.fromHex("E8A33A"), Color3.fromHex("F0C04A"), Color3.fromHex("D9822F") },
	ashLeaves = { Color3.fromHex("7A3B22"), Color3.fromHex("A24A22"), Color3.fromHex("5A3A30") },
	gloomLeaves = { Color3.fromHex("8E3FC0"), Color3.fromHex("7433A8"), Color3.fromHex("A851D4") },
	trunk = { Color3.fromHex("7A5236"), Color3.fromHex("6B4630") },
	flowers = { Color3.fromHex("FF6B8E"), Color3.fromHex("FFD54A"), Color3.fromHex("FFFFFF"), Color3.fromHex("B08CFF"), Color3.fromHex("FF9248") },
	glow = { Color3.fromHex("7DF9FF"), Color3.fromHex("FF7DE9"), Color3.fromHex("B8FF7D") },
}

local COLORS = {
	wood = Color3.fromHex("B8834F"),
	woodDark = Color3.fromHex("7A5236"),
	stone = Color3.fromHex("BFB3A0"),
	lantern = Color3.fromHex("FFD95A"),
	red = Color3.fromHex("E8584A"),
	cream = Color3.fromHex("FFF4DE"),
	bin = Color3.fromHex("3E8BFF"),
	binDark = Color3.fromHex("2B63C4"),
	cloud = Color3.fromHex("FFFFFF"),
	gate = Color3.fromHex("B36BFF"),
	gloomCap = Color3.fromHex("C23BD6"),
}

local MapService = {
	Name = "MapService",
	PLOT_COUNT = PLOT_COUNT,
}

local world: Folder
local decor: Folder
local plots: { PlotLayout } = {}
local plotCenters: { Vector3 } = {}
type Hub = { shop: BasePart, sellBin: BasePart, sellSensor: BasePart, shopStand: Vector3, sellStand: Vector3 }
local hub: Hub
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

-- Эллипсоид: шар-деталь со SpecialMesh Sphere, масштаб = размер детали.
local function blob(name: string, center: Vector3, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = deco({ Name = name, Size = size, Position = center, Color = color, Material = material or M.SmoothPlastic })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- Вертикальный цилиндр.
local function cylinder(name: string, base: Vector3, height: number, diameter: number, color: Color3, material: Enum.Material, parent: Instance?): Part
	local p = part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
	}, parent or decor)
	if parent == nil then
		p.CanQuery = false
	end
	return p
end

local function pick<T>(list: { T }): T
	return list[random:NextInteger(1, #list)]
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

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- ===== Раскладка =====

local paths: { { Vector3 } } = {}

local function computeLayout()
	for index = 1, PLOT_COUNT do
		local angle = math.rad((index - 1) * 60)
		local raw = Vector3.new(math.cos(angle), 0, math.sin(angle)) * PLOT_RADIUS
		plotCenters[index] = Vector3.new(math.floor(raw.X / 4 + 0.5) * 4, 0, math.floor(raw.Z / 4 + 0.5) * 4)
		table.insert(paths, { Vector3.zero, plotCenters[index] })
		-- Дорожки внутри участка: крест между загонами.
		local c = plotCenters[index]
		table.insert(paths, { c + Vector3.new(PLOT_WALK_X, 0, -PLOT_HALF + 2), c + Vector3.new(PLOT_WALK_X, 0, PLOT_HALF - 2) })
		table.insert(paths, { c + Vector3.new(-PLOT_HALF + 2, 0, PLOT_WALK_Z), c + Vector3.new(PLOT_HALF - 2, 0, PLOT_WALK_Z) })
		-- Тропы в дикую зону — между участками.
		local between = math.rad((index - 1) * 60 + 30)
		table.insert(paths, { Vector3.zero, Vector3.new(math.cos(between), 0, math.sin(between)) * 360 })
	end
	table.insert(paths, { Vector3.zero, Vector3.new(0, 0, GATE_Z - 20) }) -- к вратам Gloomwood
	table.insert(paths, { Vector3.new(0, 0, GATE_Z), Vector3.new(0, 0, -640) }) -- тропа через долину
	table.insert(paths, { Vector3.new(PLOT_RADIUS + PLOT_HALF, 0, 0), Vector3.new(EMBER_GATE_X + 20, 0, 0) }) -- к вратам Ember Reach
	table.insert(paths, { Vector3.new(EMBER_GATE_X, 0, 0), Vector3.new(700, 0, 0) })
end

local function pathDistance(point: Vector3): number
	local best = math.huge
	for _, segment in paths do
		best = math.min(best, distanceToSegment(point, segment[1], segment[2]))
	end
	return best
end

local function nearPlot(point: Vector3, margin: number): boolean
	for _, center in plotCenters do
		if inRect(point, center, PLOT_HALF + margin, PLOT_HALF + margin) then
			return true
		end
	end
	return false
end

-- Расстояние «внутрь» объединения игровых прямоугольников (>0 внутри, <0 снаружи).
local function playableDistance(x: number, z: number): number
	local best = -math.huge
	for _, rect in PLAYABLE do
		local dx = math.max(rect[1] - x, x - rect[2])
		local dz = math.max(rect[3] - z, z - rect[4])
		local d
		if dx <= 0 and dz <= 0 then
			d = -math.max(dx, dz)
		else
			d = -math.sqrt(math.max(dx, 0) ^ 2 + math.max(dz, 0) ^ 2)
		end
		best = math.max(best, d)
	end
	return best
end

local function pondShape(x: number, z: number): number
	local dx = (x - POND_CENTER.X) / POND_RADII.X
	local dz = (z - POND_CENTER.Z) / POND_RADII.Y
	return math.sqrt(dx * dx + dz * dz)
end

local function streamDistance(x: number, z: number): number
	local point = Vector3.new(x, 0, z)
	local best = math.huge
	for i = 1, #STREAM - 1 do
		best = math.min(best, distanceToSegment(point, STREAM[i], STREAM[i + 1]))
	end
	return best
end

-- Расстояние до ближайшей полянки за её краем (<0 — внутри) и сама полянка.
local function gladeAt(x: number, z: number): (number, any)
	local best, found = math.huge, nil
	for _, glade in GLADES do
		local d = math.sqrt((x - glade.at.X) ^ 2 + (z - glade.at.Z) ^ 2) - glade.radius
		if d < best then
			best, found = d, glade
		end
	end
	return best, found
end

local function noise(x: number, z: number, scale: number, seed: number): number
	return math.noise(x / scale, z / scale, seed)
end

-- Высота поверхности и материал колонки; water = true — над дном пруда стоит вода (до Y = 0).
-- Лунный пруд в Gloomwood (место обитания Inkpuddle и Veilshade, Zones.habitats.moonpool).
local MOONPOOL = Vector3.new(70, 0, -520)
local MOONPOOL_RADIUS = 17

local function surface(x: number, z: number): (number, Enum.Material, boolean)
	local point = Vector3.new(x, 0, z)
	local gloom = z < -400
	local ember = x > 404 and math.abs(z) < 300
	local inside = playableDistance(x, z)
	local path = pathDistance(point)
	local pathFade = smooth((path - 5) / 18)
	local height: number

	if inside >= 0 then
		local radius = math.sqrt(x * x + z * z)
		local wild = if gloom or ember then 1 else smooth((radius - FLAT_RADIUS) / 70)
		local rolling = math.clamp(noise(x, z, 150, 1.7) + 0.45, 0, 1) ^ 1.5 * 18 + noise(x, z, 45, 3.1) * 2.5
		height = math.max(rolling, 0) * wild * pathFade
		-- Предгорья у краёв (кроме троп).
		height += smooth(1 - inside / 45) ^ 2 * 16 * pathFade
		if ember then
			-- Террасы: ровные ступени с короткими склонами.
			local step = 5
			local t = height / step
			height = (math.floor(t) + smooth((t - math.floor(t) - 0.7) / 0.3)) * step
		end
	else
		local out = -inside
		height = 18 + 100 * (1 - math.exp(-out / 45)) + noise(x, z, 60, 5.3) * 26 + noise(x, z, 22, 7.9) * 7
	end
	-- К краю региона горы спускаются к морю.
	local edge = math.min(x - REGION_MIN.X, REGION_MAX.X - x, z - REGION_MIN.Z, REGION_MAX.Z - z)
	if edge < 70 then
		height = -14 + (height + 14) * smooth(edge / 70)
	end
	height = math.min(height, MAX_HEIGHT)

	-- Ручей и полянки (только на лугу): земля вокруг выравнивается к уровню воды / ровной площадке.
	if not gloom and not ember and inside > -12 then
		local gladeDistance, glade = gladeAt(x, z)
		if gladeDistance < 20 then
			height *= smooth(gladeDistance / 20)
			if glade.kind == "garden" and math.abs(x - glade.at.X) < 11 and math.abs(z - glade.at.Z + 4) < 7 then
				return height, M.Ground, false -- вскопанные грядки
			end
		end
		local stream = streamDistance(x, z)
		if stream < STREAM_WIDTH + 24 then
			height *= smooth((stream - STREAM_WIDTH) / 24)
			if stream < STREAM_WIDTH then
				local t = stream / STREAM_WIDTH
				return -4.5 * (1 - t * t) - 1, M.Sand, true
			end
			if stream < STREAM_WIDTH + 2.5 then
				return height, M.Sand, false
			end
		end
	end
	-- Материал.
	if not gloom and not ember then
		local pond = pondShape(x, z)
		if pond < 1.35 then
			if pond < 1 then
				return -8 * (1 - pond * pond) - 0.6, M.Sand, true
			end
			return 0, M.Sand, false
		end
	end
	if gloom and inside > 0 then
		local d = math.sqrt((x - MOONPOOL.X) ^ 2 + (z - MOONPOOL.Z) ^ 2)
		if d < MOONPOOL_RADIUS + 12 then
			height *= smooth((d - MOONPOOL_RADIUS) / 12)
			if d < MOONPOOL_RADIUS then
				local t = d / MOONPOOL_RADIUS
				return -5 * (1 - t * t) - 0.6, M.Mud, true
			end
			if d < MOONPOOL_RADIUS + 3.5 then
				return height, M.Glacier, false
			end
		end
	end
	local rocky = inside < 0 or height > (if ember then 30 else 22)
	if rocky then
		if ember then
			return height, M.Sandstone, false
		end
		if gloom or (z < -390 and math.abs(x) <= GLOOM_MAX.X + 40) then
			return height, if height > 95 then M.Snow else M.Basalt, false
		end
		return height, if height > 88 then M.Snow else M.Rock, false
	end
	if gloom then
		if path < 6 then
			return height, M.Salt, false
		end
		-- Пятна светлого мха на тёмной почве.
		return height, if noise(x, z, 26, 4.4) > 0.3 then M.Limestone else M.Mud, false
	end
	if ember then
		if path < 6 then
			return height, M.Asphalt, false
		end
		-- Остывающая лава — пятна по шуму (не на тропе).
		if noise(x, z, 38, 9.4) > 0.28 then
			return height, M.CrackedLava, false
		end
		-- Пепел: гуще в пепельном лесу (северо-запад долины).
		local ashBias = if z > 40 and x < 590 then 0.25 else 0
		return height, if noise(x, z, 30, 6.1) + ashBias > 0.22 then M.Concrete else M.Slate, false
	end
	if math.sqrt(x * x + z * z) < HUB_RADIUS then
		return height, M.Cobblestone, false
	end
	if path < 4.5 then
		return height, M.Ground, false
	end
	-- У базы (хаб, участки, луг между ними) — короткая трава: дикие слаймы хорошо видны. Объёмная трава — дальше, в дикой части.
	if nearPlot(point, 1) or math.sqrt(x * x + z * z) < FLAT_RADIUS + noise(x, z, 40, 2.2) * 25 then
		return height, M.LeafyGrass, false
	end
	return height, M.Grass, false
end

local function groundHeight(x: number, z: number): number
	local height = surface(x, z)
	return height
end

local function onGround(point: Vector3): Vector3
	return Vector3.new(point.X, groundHeight(point.X, point.Z), point.Z)
end

-- ===== Terrain =====

-- Крутизна → материал: крутые склоны — камень своего биома, средние — земля (на лугу). Вода и тропы не трогаются.
local STEEP: { [Enum.Material]: { Enum.Material } } = {
	[M.Grass] = { M.Ground, M.Rock },
	[M.LeafyGrass] = { M.Ground, M.Rock },
	[M.Mud] = { M.Mud, M.Basalt },
	[M.Limestone] = { M.Mud, M.Basalt },
	[M.Slate] = { M.Slate, M.Sandstone },
	[M.Concrete] = { M.Slate, M.Sandstone },
}
-- Подслой: открытые бока холмов и обрывов показывают землю и камень, а не траву.
local SUBSOIL: { [Enum.Material]: { Enum.Material } } = {
	[M.Grass] = { M.Ground, M.Rock },
	[M.LeafyGrass] = { M.Ground, M.Rock },
	[M.Ground] = { M.Ground, M.Rock },
	[M.Snow] = { M.Rock, M.Rock },
	[M.Mud] = { M.Mud, M.Basalt },
	[M.Limestone] = { M.Mud, M.Basalt },
	[M.Salt] = { M.Mud, M.Basalt },
	[M.Glacier] = { M.Mud, M.Basalt },
	[M.Slate] = { M.Slate, M.Sandstone },
	[M.Concrete] = { M.Slate, M.Sandstone },
	[M.CrackedLava] = { M.Slate, M.Sandstone },
	[M.Asphalt] = { M.Slate, M.Sandstone },
}
local SUBSOIL_DEPTH = 5
local ROCK_DEPTH = 16

local function buildTerrain()
	local terrain = workspace.Terrain
	terrain:Clear()
	for material, color in TERRAIN_COLORS do
		terrain:SetMaterialColor(material, color)
	end
	terrain.WaterColor = Color3.fromHex("3BA6DC")
	terrain.WaterTransparency = 0.55
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 6

	local cells = CHUNK / VOXEL
	for chunkX = REGION_MIN.X, REGION_MAX.X - 1, CHUNK do
		for chunkZ = REGION_MIN.Z, REGION_MAX.Z - 1, CHUNK do
			-- Колонки чанка.
			local heights, materials, waters = {}, {}, {}
			local top = 0
			for i = 1, cells do
				heights[i], materials[i], waters[i] = {}, {}, {}
				for k = 1, cells do
					local x = chunkX + (i - 0.5) * VOXEL
					local z = chunkZ + (k - 0.5) * VOXEL
					local h, material, water = surface(x, z)
					heights[i][k], materials[i][k], waters[i][k] = h, material, water
					top = math.max(top, h)
				end
			end
			-- Уклон по соседним колонкам чанка.
			for i = 1, cells do
				for k = 1, cells do
					local steep = STEEP[materials[i][k]]
					if steep and not waters[i][k] then
						local hx = heights[math.min(i + 1, cells)][k] - heights[math.max(i - 1, 1)][k]
						local hz = heights[i][math.min(k + 1, cells)] - heights[i][math.max(k - 1, 1)]
						local slope = math.max(math.abs(hx), math.abs(hz)) / (2 * VOXEL)
						if slope > 1.15 then
							materials[i][k] = steep[2]
						elseif slope > 0.7 then
							materials[i][k] = steep[1]
						end
					end
				end
			end
			local layers = math.ceil((top - REGION_MIN.Y) / VOXEL) + 1
			local materialGrid, occupancyGrid = {}, {}
			for i = 1, cells do
				materialGrid[i], occupancyGrid[i] = {}, {}
				for j = 1, layers do
					local bottom = REGION_MIN.Y + (j - 1) * VOXEL
					local materialRow, occupancyRow = {}, {}
					for k = 1, cells do
						local h = heights[i][k] - TERRAIN_LIFT
						local fill = math.clamp((h - bottom) / VOXEL, 0, 1)
						if fill > 0 then
							local material = materials[i][k]
							local sub = SUBSOIL[material]
							if sub and bottom < h - ROCK_DEPTH then
								material = sub[2]
							elseif sub and bottom < h - SUBSOIL_DEPTH then
								material = sub[1]
							end
							materialRow[k] = material
							occupancyRow[k] = fill
						elseif waters[i][k] and bottom + VOXEL <= 0 then
							materialRow[k] = M.Water
							occupancyRow[k] = 1
						else
							materialRow[k] = M.Air
							occupancyRow[k] = 0
						end
					end
					materialGrid[i][j], occupancyGrid[i][j] = materialRow, occupancyRow
				end
			end
			local region = Region3.new(
				Vector3.new(chunkX, REGION_MIN.Y, chunkZ),
				Vector3.new(chunkX + CHUNK, REGION_MIN.Y + layers * VOXEL, chunkZ + CHUNK)
			)
			terrain:WriteVoxels(region, VOXEL, materialGrid, occupancyGrid)
		end
	end
end

local function wall(position: Vector3, size: Vector3)
	part({ Name = "BoundaryWall", Size = size, Position = position, Transparency = 1, CanQuery = false }, world)
end

-- ===== Модели природы (Creator Store, пак «Nature stylized Pack», SlimeWorld/04_ASSETS/ASSET_REGISTRY.md) =====
-- Лежат в ServerStorage.NatureAssets (сохранены в месте, не в Rojo). Если папки нет — работает старый декор из эллипсоидов.
local NATURE = ServerStorage:FindFirstChild("NatureAssets")
local PROPS = ServerStorage:FindFirstChild("PropAssets") -- постройки и реквизит (фермерские паки), там же

-- Перекраска листвы в оттенок hue (Gloomwood). Листва — MeshPart «Foliage»/«Canopy» с текстурой:
-- Color не красит текстуру, поэтому текстура снимается и листве даётся ровный цвет.
-- tone: число (оттенок, насыщенность/яркость как у Gloomwood) или { h, s, v }.
local function tintLeaves(model: Model, tone: any)
	local h, s, v = tone, 0.58, 0.66
	if type(tone) == "table" then
		h, s, v = tone[1], tone[2], tone[3]
	end
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") and (d.Name == "Foliage" or d.Name == "Canopy") then
			d.TextureID = ""
			d.Color = Color3.fromHSV((h + random:NextNumber(-0.03, 0.02)) % 1, s, math.clamp(v + random:NextNumber(-0.08, 0.08), 0, 1))
		end
	end
end

-- Ставит модель name основанием на землю в position. collide: "none" | "trunk" | "all".
-- Модели, которые ставим на землю по самой широкой детали (основанию), а не по самой нижней:
-- у фонтана центральная тумба уходит на 2 стада ниже чаши — по ней фонтан «парил».
local GROUND_BY_BASE: { [string]: boolean } = { Fountain = true }

local function placeAsset(name: string, position: Vector3, scale: number, collide: string, hue: any, yaw: number?): Model?
	local source = (NATURE and NATURE:FindFirstChild(name)) or (PROPS and PROPS:FindFirstChild(name))
	if source == nil or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	if scale ~= 1 then
		model:ScaleTo(model:GetScale() * scale)
	end
	local base = onGround(position)
	-- Если модель в паке «лежит» (ось вверх у pivot не Y), сохраняем её исходный поворот.
	local sourceRotation = source:GetPivot().Rotation
	local keep = if sourceRotation.UpVector.Y < 0.9 then sourceRotation else CFrame.identity
	model:PivotTo(CFrame.new(base) * CFrame.Angles(0, yaw or random:NextNumber(0, math.pi * 2), 0) * keep)
	-- Ставим на землю по самой нижней видимой части (рамка модели у повёрнутых частей врёт).
	local widest, widestBottom = 0, math.huge
	local lowest = math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			local r, s = d.CFrame, d.Size
			local halfY = (math.abs(r.XVector.Y) * s.X + math.abs(r.YVector.Y) * s.Y + math.abs(r.ZVector.Y) * s.Z) / 2
			lowest = math.min(lowest, d.Position.Y - halfY)
			local footprint = (math.abs(r.XVector.X) * s.X + math.abs(r.YVector.X) * s.Y + math.abs(r.ZVector.X) * s.Z)
				* (math.abs(r.XVector.Z) * s.X + math.abs(r.YVector.Z) * s.Y + math.abs(r.ZVector.Z) * s.Z)
			if footprint > widest then
				widest, widestBottom = footprint, d.Position.Y - halfY
			end
		end
	end
	if GROUND_BY_BASE[name] and widestBottom < math.huge then
		lowest = widestBottom
	end
	if lowest == math.huge then
		local box, size = model:GetBoundingBox()
		lowest = box.Position.Y - size.Y / 2
	end
	model:PivotTo(model:GetPivot() + Vector3.new(0, base.Y - lowest - 0.3, 0))
	local _, size = model:GetBoundingBox()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = collide == "all"
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	if hue then
		tintLeaves(model, hue)
	end
	if collide == "trunk" then
		local trunk = Instance.new("Part")
		trunk.Name = "TrunkCollider"
		trunk.Shape = Enum.PartType.Cylinder
		trunk.Size = Vector3.new(size.Y * 0.45, math.max(size.X * 0.12, 1.2), math.max(size.X * 0.12, 1.2))
		trunk.CFrame = CFrame.new(base + Vector3.new(0, size.Y * 0.22, 0)) * CFrame.Angles(0, 0, math.rad(90))
		trunk.Anchored = true
		trunk.Transparency = 1
		trunk.CanQuery = false
		trunk.Parent = model
	end
	model.Parent = decor
	return model
end

local GLOOM_HUE = 0.75

-- ===== Декор =====

-- Лиственное дерево: ствол-цилиндр, крона из 3–5 эллипсоидов с текстурой листвы.
-- Деревья не кучкуются: между стволами не меньше ~11 studs (с поправкой на размер).
local treeSpots: { Vector3 } = {}
local function roomForTree(position: Vector3, scale: number): boolean
	local minDistance = 11 * scale
	for _, spot in treeSpots do
		if (Vector3.new(spot.X - position.X, 0, spot.Z - position.Z)).Magnitude < minDistance then
			return false
		end
	end
	table.insert(treeSpots, position)
	return true
end

local function tree(position: Vector3, palette: { Color3 }, scale: number)
	if not roomForTree(position, scale) then
		return
	end
	local gloom = palette == PALETTE.gloomLeaves
	local name = if palette == PALETTE.autumn then "AutumnTree" elseif not gloom and random:NextNumber() < 0.2 then "BirchTree" else "OakTree"
	if placeAsset(name, position, scale * random:NextNumber(0.85, 1.1), "trunk", if gloom then GLOOM_HUE else nil) then
		return
	end
	local base = onGround(position)
	local trunkHeight = 7 * scale
	cylinder("Trunk", base - Vector3.new(0, 0.5, 0), trunkHeight + 0.5, 1.6 * scale, pick(PALETTE.trunk), M.Wood).CanCollide = true
	local crown = base + Vector3.new(0, trunkHeight + 2.5 * scale, 0)
	local color = pick(palette)
	blob("Leaves", crown, Vector3.new(10, 8, 10) * scale, color, M.LeafyGrass)
	for _ = 1, random:NextInteger(2, 4) do
		local offset = Vector3.new(random:NextNumber(-3.5, 3.5), random:NextNumber(-1, 3), random:NextNumber(-3.5, 3.5)) * scale
		local size = random:NextNumber(5, 7.5) * scale
		blob("Leaves", crown + offset, Vector3.new(size, size * 0.85, size), pick(palette), M.LeafyGrass)
	end
end

-- Высокое дерево-«свеча» (тополь): узкий вытянутый эллипсоид.
local function poplar(position: Vector3, palette: { Color3 }, scale: number)
	if not roomForTree(position, scale * 0.7) then
		return
	end
	if placeAsset("TallPine", position, scale * random:NextNumber(0.85, 1.1), "trunk", if palette == PALETTE.gloomLeaves then GLOOM_HUE else nil) then
		return
	end
	local base = onGround(position)
	cylinder("Trunk", base - Vector3.new(0, 0.5, 0), 4 * scale, 1.2 * scale, pick(PALETTE.trunk), M.Wood).CanCollide = true
	blob("Leaves", base + Vector3.new(0, 10 * scale, 0), Vector3.new(6, 16, 6) * scale, pick(palette), M.LeafyGrass)
end

local function bush(position: Vector3, palette: { Color3 })
	local kinds = { "Bush", "Bush", "BerryBush", "FloweringBush" }
	if placeAsset(pick(kinds), position, random:NextNumber(0.8, 1.2), "none", if palette == PALETTE.gloomLeaves then GLOOM_HUE else nil) then
		return
	end
	local base = onGround(position)
	local size = random:NextNumber(2.6, 4.2)
	local color = pick(palette)
	blob("Bush", base + Vector3.new(0, size * 0.3, 0), Vector3.new(size * 1.3, size, size * 1.1), color, M.LeafyGrass).CastShadow = false
	blob("Bush", base + Vector3.new(size * 0.5, size * 0.2, size * 0.3), Vector3.new(size, size * 0.8, size), color, M.LeafyGrass).CastShadow = false
end

local function flowers(position: Vector3)
	local color = pick(PALETTE.flowers)
	for _ = 1, random:NextInteger(4, 7) do
		local spot = onGround(position + Vector3.new(random:NextNumber(-2.5, 2.5), 0, random:NextNumber(-2.5, 2.5)))
		deco({ Name = "Stem", Size = Vector3.new(0.15, 0.9, 0.15), Position = spot + Vector3.new(0, 0.45, 0), Color = PALETTE.leaves[1], CastShadow = false })
		blob("Flower", spot + Vector3.new(0, 1, 0), Vector3.new(0.7, 0.35, 0.7), color).CastShadow = false
		blob("FlowerCore", spot + Vector3.new(0, 1.12, 0), Vector3.one * 0.25, COLORS.lantern).CastShadow = false
	end
end

-- Валун: шар Terrain, наполовину в земле.
local function boulder(position: Vector3, material: Enum.Material?)
	if material == nil and placeAsset(pick({ "MossyBoulder", "MediumRock", "SmallRocks" }), position, random:NextNumber(1, 2.2), "all") then
		return
	end
	local base = onGround(position)
	local radius = random:NextNumber(2.5, 6)
	workspace.Terrain:FillBall(base + Vector3.new(0, radius * 0.25, 0), radius, material or M.Rock)
end

local function glowMushroom(position: Vector3)
	local base = onGround(position)
	local height = random:NextNumber(1.2, 2.8)
	cylinder("ShroomStem", base, height, 0.5, COLORS.cream, M.SmoothPlastic).CanCollide = false
	local cap = blob("ShroomCap", base + Vector3.new(0, height, 0), Vector3.new(2.4, 1.1, 2.4) * (height / 1.8), pick(PALETTE.glow), M.Neon)
	cap.CastShadow = false
end

local function cloud(position: Vector3)
	for _ = 1, random:NextInteger(3, 6) do
		local size = random:NextNumber(18, 36)
		local offset = Vector3.new(random:NextNumber(-24, 24), random:NextNumber(-3, 4), random:NextNumber(-12, 12))
		local p = blob("Cloud", position + offset, Vector3.new(size * 1.5, size * 0.6, size), COLORS.cloud)
		p.Transparency = 0.12
		p.CastShadow = false
	end
end

-- Случайные точки в прямоугольнике; skip(point) → true, чтобы пропустить.
local function scatter(minX: number, maxX: number, minZ: number, maxZ: number, count: number, fn: (Vector3) -> (), skip: ((Vector3) -> boolean)?)
	local placed, attempts = 0, 0
	while placed < count and attempts < count * 6 do
		attempts += 1
		local point = Vector3.new(random:NextNumber(minX, maxX), 0, random:NextNumber(minZ, maxZ))
		if skip == nil or not skip(point) then
			fn(point)
			placed += 1
		end
	end
end

local function sign(text: string, position: Vector3, parent: Instance): Part
	local base = onGround(position)
	local board = part({ Name = "Sign", Size = Vector3.new(8, 3, 0.6), Position = base + Vector3.new(0, 4.5, 0), Color = COLORS.wood, Material = M.WoodPlanks }, parent)
	cylinder("SignPost", base, 4, 0.7, COLORS.woodDark, M.Wood).CanCollide = false
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(10, 2) -- в studs: вдали надпись уменьшается и не перекрывает соседние
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.MaxDistance = 150
	billboard.LightInfluence = 0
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
		Size = Vector3.new(sizeX, 80, sizeZ),
		Position = center + Vector3.new(0, 40, 0),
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
	spawn.Transparency = 1 -- запасная точка появления (игрок появляется у себя на участке)
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	for _, child in spawn:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy() -- значок спавна виден даже у прозрачной части
		end
	end
	spawn.Parent = world

	-- Центр хаба: фонтан, клумбы вокруг, скамейки.
	if not placeAsset("Fountain", Vector3.zero, 1.15, "all", nil, 0) then
		for i = 1, 8 do
			local angle = i / 8 * math.pi * 2
			flowers(Vector3.new(math.cos(angle) * 10, 0, math.sin(angle) * 10))
		end
	end
	for i = 1, 10 do
		local angle = (i + 0.5) / 10 * math.pi * 2
		flowers(Vector3.new(math.cos(angle) * 17, 0, math.sin(angle) * 17))
	end
	for _, degrees in { 30, 150 } do
		local a = math.rad(degrees)
		placeAsset("StoneBench", Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22), 2.6, "all", nil, -a + math.pi / 2)
	end
	-- Гирлянды фонариков по краю площади (между тропами).
	for index = 1, PLOT_COUNT do
		local mid = math.rad((index - 1) * 60 + 30)
		if index ~= 5 and index ~= 6 then -- север (рынок и тропа к Gloomwood) — без гирлянд
			placeAsset("StringLights", Vector3.new(math.cos(mid), 0, math.sin(mid)) * (HUB_RADIUS - 8), 1.8, "none", nil, -mid + math.pi / 2)
		end
	end
	placeAsset("Well", Vector3.new(42, 0, 12), 1.4, "all", nil, math.rad(-20))

	-- Рынок разделён: слева — ларёк магазина (Market), справа — станция продажи (Sell Station).
	local function stall(center: Vector3, halfWidth: number, colorA: Color3, colorB: Color3)
		for _, x in { -halfWidth, halfWidth } do
			for _, z in { -3, 3 } do
				cylinder("MarketPost", center + Vector3.new(x, 0, z), 11, 1, COLORS.woodDark, M.Wood, world)
			end
		end
		local strips = math.floor(halfWidth)
		for i = 0, strips - 1 do
			deco({ Name = "Awning", Size = Vector3.new(2, 0.4, 9), CFrame = CFrame.new(center + Vector3.new(-halfWidth + 1 + i * 2, 11.3, 0.8)) * CFrame.Angles(math.rad(-8), 0, 0), Color = if i % 2 == 0 then colorA else colorB, Material = M.Fabric })
		end
	end

	local market = Vector3.new(-26, 0, -34)
	local shop: Part
	if placeAsset("FarmStand", market, 1.5, "all", nil, 0) then
		-- Невидимый прилавок: к нему привязан промпт магазина и метка гида (имя MarketCounter).
		shop = part({ Name = "MarketCounter", Size = Vector3.new(14, 4, 6), Position = market + Vector3.new(0, 2, 2), Transparency = 1, CanCollide = false }, world)
		placeAsset("PumpkinDisplay", market + Vector3.new(-12, 0, 4), 1.2, "all", nil, math.rad(15))
		placeAsset("AppleCrate", market + Vector3.new(11, 0, 5), 1.5, "all", nil, math.rad(-10))
		placeAsset("Crate", market + Vector3.new(12, 0, 1), 1.4, "all", nil, math.rad(20))
	else
		shop = part({ Name = "MarketCounter", Size = Vector3.new(16, 4, 6), Position = market + Vector3.new(0, 2, 0), Color = COLORS.wood, Material = M.WoodPlanks }, world)
		deco({ Name = "CounterTop", Size = Vector3.new(17, 0.8, 7), Position = market + Vector3.new(0, 4.4, 0), Color = COLORS.woodDark, Material = M.Wood })
		stall(market, 10, COLORS.red, COLORS.cream)
	end
	sign("Market — Upgrades", market + Vector3.new(0, 7.5, 9), world).Size = Vector3.new(12, 2.4, 0.6)

	local sellAt = Vector3.new(26, 0, -34)
	local sellBin = part({ Name = "SellStation", Size = Vector3.new(12, 4, 7), Position = sellAt + Vector3.new(0, 2, 0), Color = COLORS.bin, Material = M.Metal }, world)
	deco({ Name = "BinRim", Size = Vector3.new(12.8, 0.8, 7.8), Position = sellAt + Vector3.new(0, 4.4, 0), Color = COLORS.binDark, Material = M.Metal })
	deco({ Name = "BinMouth", Size = Vector3.new(11, 0.1, 6), Position = sellAt + Vector3.new(0, 4.82, 0), Color = Color3.fromHex("1B2433"), Material = M.SmoothPlastic })
	local coin = deco({ Name = "SellCoin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 3, 3), CFrame = CFrame.new(sellAt + Vector3.new(0, 2.2, 3.6)) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromHex("FFC94A"), Material = M.Neon })
	coin.CastShadow = false
	stall(sellAt, 8, Color3.fromHex("FFC94A"), COLORS.cream)
	placeAsset("Barrels", sellAt + Vector3.new(-11, 0, 2), 1.3, "all", nil, math.rad(10))
	placeAsset("CratePile", sellAt + Vector3.new(11, 0, 2), 1.4, "all", nil, math.rad(-15))
	placeAsset("MilkChurns", sellAt + Vector3.new(-10, 0, 6), 1.3, "all", nil, 0)
	sign("Sell Station", sellAt + Vector3.new(0, 7.5, 3.4), world).Size = Vector3.new(12, 2.4, 0.6)
	-- Сенсор над баком: брошенные ресурсы продаются ближайшему игроку (ShopService).
	local sellSensor = part({ Name = "SellSensor", Size = Vector3.new(12, 5, 7), Position = sellAt + Vector3.new(0, 7, 0), Transparency = 1, CanCollide = false, CanQuery = false }, world)
	hub = {
		shop = shop,
		sellBin = sellBin,
		sellSensor = sellSensor,
		shopStand = market + Vector3.new(0, 3, 9),
		sellStand = sellAt + Vector3.new(0, 3, 9),
	}

	for _, corner in { Vector3.new(-50, 0, -50), Vector3.new(50, 0, -50), Vector3.new(-50, 0, 50), Vector3.new(50, 0, 50) } do
		tree(corner, PALETTE.leaves, 1.5)
	end
	sign("To Gloomwood", Vector3.new(8, 0, -64), world)
end

-- Амбар в мягком стиле: красные стены с белой обвязкой, тёмная двускатная крыша, двери с белым крестом, окно.
-- center — середина основания, yaw — поворот (фасад смотрит в локальную -Z).
local function barn(center: Vector3, yaw: number)
	local base = onGround(center)
	local root = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local W, D, H = 14, 11, 8
	local red, trim, roof = Color3.fromHex("D9594C"), Color3.fromHex("FFF4E6"), Color3.fromHex("5A6B8C")
	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): Part
		local p = part({ Name = name, Size = size, CFrame = root * offset, Color = color, Material = material or M.SmoothPlastic }, decor)
		p.CanCollide = collide == true
		p.CanQuery = false
		return p
	end
	piece("BarnWalls", Vector3.new(W, H, D), CFrame.new(0, H / 2 - 0.2, 0), red, M.WoodPlanks, true)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			piece("BarnTrim", Vector3.new(0.8, H, 0.8), CFrame.new(x * W / 2, H / 2 - 0.2, z * D / 2), trim)
		end
	end
	piece("BarnTrim", Vector3.new(W + 0.6, 0.6, D + 0.6), CFrame.new(0, H - 0.2, 0), trim)
	-- Крыша: два ската из клиньев + конёк.
	local rise, half = 5, D / 2 + 1
	local slope = math.sqrt(rise * rise + half * half)
	local angle = math.atan2(rise, half)
	for _, s in { -1, 1 } do
		piece("BarnRoof", Vector3.new(W + 2, 0.8, slope), CFrame.new(0, H + rise / 2, s * half / 2) * CFrame.Angles(s * angle, 0, 0), roof, M.Slate)
	end
	-- Фронтоны: по два клина на торец (высокая сторона клина — к коньку).
	for _, x in { -W / 2 + 0.2, W / 2 - 0.2 } do
		for _, s in { -1, 1 } do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "BarnGable"
			wedge.Anchored = true
			wedge.CanCollide = false
			wedge.CanQuery = false
			wedge.Size = Vector3.new(0.4, rise, D / 2)
			wedge.CFrame = root * CFrame.new(x, H + rise / 2 - 0.2, s * D / 4) * (if s > 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
			wedge.Color = red
			wedge.Material = M.WoodPlanks
			wedge.Parent = decor
		end
	end
	-- Фасад: двери, белый крест, окно с тёплым светом.
	local front = -D / 2 - 0.15
	piece("BarnDoor", Vector3.new(5.6, 5.6, 0.3), CFrame.new(0, 2.6, front), Color3.fromHex("B8463C"), M.WoodPlanks)
	piece("BarnDoorFrame", Vector3.new(6.2, 0.5, 0.35), CFrame.new(0, 5.5, front - 0.02), trim)
	for _, s in { -1, 1 } do
		piece("BarnDoorCross", Vector3.new(0.45, 7.4, 0.35), CFrame.new(0, 2.6, front - 0.05) * CFrame.Angles(0, 0, s * math.rad(45)), trim)
		piece("BarnDoorFrame", Vector3.new(0.5, 5.6, 0.35), CFrame.new(s * 3, 2.6, front - 0.02), trim)
	end
	local window = piece("BarnWindow", Vector3.new(2.4, 2.4, 0.3), CFrame.new(0, H + 1.6, -half + 1.4), Color3.fromHex("FFD98A"), M.Neon)
	window.CastShadow = false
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
			binPosition = center + Vector3.new(32, 0, 26),
			signPosition = center + Vector3.new(30, 0, 4),
			spawnPosition = center + Vector3.new(16, 3, 34),
			folder = folder,
		}
		plots[index] = layout

		-- Деревянный забор по периметру (модель FarmFence, без коллизии), с проходами посередине сторон.
		local function fenceLine(from: Vector3, to: Vector3)
			local delta = to - from
			local length = delta.Magnitude
			local count = math.max(1, math.ceil(length / 7.6))
			local step = length / count
			local yaw = math.atan2(-delta.Z, delta.X)
			for i = 0, count - 1 do
				local at = from + delta.Unit * (step * (i + 0.5))
				if not placeAsset("FarmFence", at, step / 7.6, "none", nil, yaw) then
					return false
				end
			end
			return true
		end
		local fenced = true
		for _, side in { -1, 1 } do
			for _, half in { -1, 1 } do
				local a, b = half * 8, half * PLOT_HALF
				fenced = fenceLine(center + Vector3.new(a, 0, side * PLOT_HALF), center + Vector3.new(b, 0, side * PLOT_HALF)) and fenced
				fenced = fenceLine(center + Vector3.new(side * PLOT_HALF, 0, a), center + Vector3.new(side * PLOT_HALF, 0, b)) and fenced
			end
		end
		if not fenced then
			-- Запасной вариант без PropAssets: низкая живая изгородь.
			for _, side in { -1, 1 } do
				for _, half in { -1, 1 } do
					local along = half * (PLOT_HALF / 2 + 4)
					local length = PLOT_HALF - 8
					blob("Hedge", center + Vector3.new(along, 0.8, side * PLOT_HALF), Vector3.new(length, 2, 2), PALETTE.leaves[2], M.LeafyGrass)
					blob("Hedge", center + Vector3.new(side * PLOT_HALF, 0.8, along), Vector3.new(2, 2, length), PALETTE.leaves[2], M.LeafyGrass)
				end
			end
		end
		-- Амбар и фермерский реквизит в свободном углу участка (x > 0, z > 0).
		barn(center + Vector3.new(36, 0, 32), math.rad(90))
		placeAsset("HayBale", center + Vector3.new(24, 0, 44), 0.8, "all", nil, math.rad(random:NextInteger(0, 359)))
		placeAsset("HayBale", center + Vector3.new(44, 0, 16), 0.7, "all", nil, math.rad(random:NextInteger(0, 359)))
		placeAsset("Trough", center + Vector3.new(-26, 0, 44), 1, "all", nil, 0)
		placeAsset("CratePile", center + Vector3.new(44, 0, -20), 1.3, "all", nil, math.rad(90))
		placeAsset("Sunflowers", center + Vector3.new(-45, 0, 45), 1, "none", nil, 0)
		placeAsset("Sunflowers", center + Vector3.new(45, 0, -45), 1, "none", nil, 0)
		placeAsset("MilkChurns", center + Vector3.new(26, 0, 20), 1.1, "all", nil, 0)
		for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
			local position = center + corner * PLOT_HALF
			cylinder("LampPost", position, 6, 0.6, COLORS.woodDark, M.Wood, world)
			local lamp = blob("Lamp", position + Vector3.new(0, 6.6, 0), Vector3.one * 1.6, COLORS.lantern, M.Neon)
			lamp.CastShadow = false
		end
		local function occupied(point: Vector3): boolean
			for _, corral in corralCenters do
				if inRect(point, corral, 17, 17) then
					return true
				end
			end
			return pathDistance(point) < 5 or (point - Vector3.new(center.X + 36, 0, center.Z + 32)).Magnitude < 12 or (point - layout.binPosition).Magnitude < 10 or (point - layout.spawnPosition).Magnitude < 6 or (point - layout.signPosition).Magnitude < 6
		end
		scatter(center.X - 46, center.X + 46, center.Z - 46, center.Z + 46, 10, flowers, occupied)
	end
end

local function wildSkip(point: Vector3): boolean
	return point.Magnitude < WILD_EXCLUDE_RADIUS - 20 or pathDistance(point) < 7 or pondShape(point.X, point.Z) < 1.5 or streamDistance(point.X, point.Z) < STREAM_WIDTH + 5 or gladeAt(point.X, point.Z) < 4 or playableDistance(point.X, point.Z) < 12
end

-- Горбатый деревянный мостик: доски по дуге, перила на столбиках. direction — вдоль моста.
local function bridge(at: Vector3, direction: Vector3)
	local span, width, rise = STREAM_WIDTH * 2 + 10, 7, 2.6
	local yaw = math.atan2(direction.X, direction.Z)
	local frame = CFrame.new(at.X, 0.3, at.Z) * CFrame.Angles(0, yaw, 0)
	local planks = 14
	local function arc(s: number): (number, number)
		return (s - 0.5) * span, rise * math.sin(math.pi * s)
	end
	for i = 0, planks - 1 do
		local s0, s1 = i / planks, (i + 1) / planks
		local z0, y0 = arc(s0)
		local z1, y1 = arc(s1)
		local length = math.sqrt((z1 - z0) ^ 2 + (y1 - y0) ^ 2) + 0.15
		local tilt = math.atan2(y1 - y0, z1 - z0)
		local offset = CFrame.new(0, (y0 + y1) / 2, (z0 + z1) / 2) * CFrame.Angles(-tilt, 0, 0)
		local plank = part({ Name = "BridgePlank", Size = Vector3.new(width, 0.6, length), CFrame = frame * offset, Color = if i % 2 == 0 then COLORS.wood else Color3.fromHex("B98A5A"), Material = M.WoodPlanks }, decor)
		plank.CanQuery = false
		for _, side in { -1, 1 } do
			local rail = part({ Name = "BridgeRail", Size = Vector3.new(0.5, 0.5, length), CFrame = frame * offset * CFrame.new(side * (width / 2 - 0.3), 2.6, 0), Color = COLORS.woodDark, Material = M.Wood }, decor)
			rail.CanCollide = false
			rail.CanQuery = false
			if i % 3 == 0 then
				local post = part({ Name = "BridgePost", Size = Vector3.new(0.6, 2.8, 0.6), CFrame = frame * CFrame.new(side * (width / 2 - 0.3), y0 + 1.3, z0), Color = COLORS.woodDark, Material = M.Wood }, decor)
				post.CanQuery = false
			end
		end
	end
	for _, side in { -1, 1 } do
		local z, y = arc(1)
		local post = part({ Name = "BridgePost", Size = Vector3.new(0.6, 2.8, 0.6), CFrame = frame * CFrame.new(side * (width / 2 - 0.3), y + 1.3, z), Color = COLORS.woodDark, Material = M.Wood }, decor)
		post.CanQuery = false
	end
end

-- Костёр: кольцо камней, брёвна, огонь и тёплый свет.
local function campfire(position: Vector3)
	local base = onGround(position)
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2
		blob("FireStone", base + Vector3.new(math.cos(a) * 2.2, 0.3, math.sin(a) * 2.2), Vector3.new(1.3, 0.9, 1.1), Color3.fromHex("8A8580"), M.Slate)
	end
	for i = 1, 3 do
		local log = deco({ Name = "FireLog", Size = Vector3.new(0.7, 0.7, 3), CFrame = CFrame.new(base + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, i * math.pi / 3, math.rad(12)), Color = COLORS.woodDark, Material = M.Wood })
		local fire = if i == 1 then Instance.new("Fire") else nil
		if fire then
			fire.Size = 4
			fire.Heat = 7
			fire.Parent = log
			local light = Instance.new("PointLight")
			light.Color = Color3.fromHex("FF9A4A")
			light.Range = 18
			light.Brightness = 1.5
			light.Parent = log
		end
	end
end

local function buildGlades()
	for _, glade in GLADES do
		local c = glade.at
		local function around(radius: number, count: number, fn: (Vector3, number) -> ())
			for i = 1, count do
				local a = i / count * math.pi * 2 + random:NextNumber(-0.2, 0.2)
				fn(c + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * random:NextNumber(0.85, 1.1), a)
			end
		end
		if glade.kind == "flowers" then
			-- Цветочная поляна с пасекой.
			for _ = 1, 34 do
				local a, r = random:NextNumber(0, math.pi * 2), math.sqrt(random:NextNumber()) * glade.radius
				flowers(c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			end
			around(glade.radius * 0.8, 6, function(p)
				placeAsset("Sunflowers", p, random:NextNumber(1, 1.3), "none")
			end)
			placeAsset("Beehives", c + Vector3.new(-5, 0, 3), 1.6, "all", nil, math.rad(20))
			placeAsset("Beehives", c + Vector3.new(4, 0, 6), 1.6, "all", nil, math.rad(-30))
			placeAsset("HoneyStand", c + Vector3.new(0, 0, -6), 1.6, "all", nil, math.rad(180))
		elseif glade.kind == "picnic" then
			-- Стоянка: костёр, скамейки, повозка, гирлянда.
			campfire(c)
			placeAsset("StoneBench", c + Vector3.new(0, 0, 7), 2.2, "all", nil, 0)
			placeAsset("StoneBench", c + Vector3.new(-7, 0, -1), 2.2, "all", nil, math.rad(90))
			placeAsset("Cart", c + Vector3.new(9, 0, -6), 1.6, "all", nil, math.rad(35))
			placeAsset("Barrels", c + Vector3.new(10, 0, 4), 1.2, "all", nil, math.rad(-20))
			placeAsset("StringLights", c + Vector3.new(0, 0, -9), 1.8, "none", nil, 0)
			placeAsset("Bucket", c + Vector3.new(5, 0, 6), 1.6, "all", nil, 0)
		else
			-- Заброшенный огород: грядки с тыквами, верстак, тележка.
			for row = -1, 1 do
				for col = -2, 2 do
					placeAsset("Pumpkin", c + Vector3.new(col * 4 + random:NextNumber(-0.6, 0.6), 0, -4 + row * 4.5), random:NextNumber(1, 1.4), "none")
				end
			end
			placeAsset("PottingBench", c + Vector3.new(-14, 0, 6), 1.4, "all", nil, math.rad(90))
			placeAsset("ProduceCart", c + Vector3.new(14, 0, 6), 1.4, "all", nil, math.rad(-60))
			placeAsset("WateringCan", c + Vector3.new(-10, 0, -10), 1.2, "none", nil, math.rad(40))
			placeAsset("Crate", c + Vector3.new(12, 0, -10), 1.4, "all", nil, math.rad(15))
			placeAsset("Doghouse", c + Vector3.new(0, 0, 12), 1.3, "all", nil, math.rad(180))
			around(glade.radius * 0.95, 5, function(p)
				placeAsset("Sunflowers", p, 1, "none")
			end)
		end
	end
end

local function buildMeadow()
	-- Невидимые стены по краю; на севере — проём к ущелью.
	local span = WORLD_HALF * 2
	wall(Vector3.new(0, 100, WORLD_HALF + 1), Vector3.new(span, 200, 2))
	wall(Vector3.new(-WORLD_HALF - 1, 100, 0), Vector3.new(2, 200, span))
	local side = (WORLD_HALF - GATE_HALF) / 2
	-- Восточная стена — с проходом к ущелью Ember Reach.
	for _, sign_ in { -1, 1 } do
		wall(Vector3.new(WORLD_HALF + 1, 100, sign_ * (GATE_HALF + side)), Vector3.new(2, 200, WORLD_HALF - GATE_HALF))
	end
	for _, sign_ in { -1, 1 } do
		wall(Vector3.new(sign_ * (GATE_HALF + side), 100, -385), Vector3.new(WORLD_HALF - GATE_HALF, 200, 2))
	end
	-- Дикие слаймы живут по всему лугу: от края площади хаба до гор, вокруг участков (сами участки — NoSpawn).
	zoneVolume("mossmeadow", Vector3.zero, WORLD_HALF * 2 - 24, WORLD_HALF * 2 - 24, HUB_RADIUS + 12)
	local meadowVolume = world:FindFirstChild("Zone_mossmeadow")
	if meadowVolume then
		meadowVolume:SetAttribute("NearRadius", FLAT_RADIUS)
	end
	for _, plotCenter in plotCenters do
		local block = part({ Name = "NoSpawnPlot", Size = Vector3.new((PLOT_HALF + 10) * 2, 80, (PLOT_HALF + 10) * 2), Position = plotCenter + Vector3.new(0, 40, 0), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false }, world)
		CollectionService:AddTag(block, Tags.NO_SPAWN)
	end

	-- Лес плотнее к краям, тополя и осенние деревья для разнообразия.
	scatter(-WORLD_HALF + 12, WORLD_HALF - 12, -WORLD_HALF + 12, WORLD_HALF - 12, 280, function(position)
		local roll = random:NextNumber()
		if roll < 0.2 then
			poplar(position, PALETTE.leaves, random:NextNumber(1.1, 1.5))
		elseif roll < 0.3 then
			tree(position, PALETTE.autumn, random:NextNumber(1.1, 1.5))
		else
			tree(position, PALETTE.leaves, random:NextNumber(1.1, 1.7))
		end
	end, function(point)
		return wildSkip(point) or nearPlot(point, 16) or (point.Magnitude < 300 and random:NextNumber() < 0.6)
	end)
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 90, function(position)
		bush(position, PALETTE.leaves)
	end, wildSkip)
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 110, flowers, wildSkip)
	scatter(-WORLD_HALF + 8, WORLD_HALF - 8, -WORLD_HALF + 8, WORLD_HALF - 8, 40, boulder, wildSkip)
	-- Деревья между участками.
	scatter(-FLAT_RADIUS, FLAT_RADIUS, -FLAT_RADIUS, FLAT_RADIUS, 60, function(position)
		tree(position, PALETTE.leaves, random:NextNumber(1.3, 1.8))
	end, function(point)
		return point.Magnitude < 90 or nearPlot(point, 16) or pathDistance(point) < 10 or point.Magnitude > FLAT_RADIUS or playableDistance(point.X, point.Z) < 12
	end)
	-- Ручей: мостик на тропе и мостик у излучины, камыши и камни по берегам.
	bridge(Vector3.new(-255.4, 0, 147.4), Vector3.new(-0.866, 0, 0.5))
	bridge(Vector3.new(-310, 0, 55), Vector3.new(-70, 0, 60).Unit)
	for i = 1, #STREAM - 1 do
		local a, b = STREAM[i], STREAM[i + 1]
		local across = Vector3.new(b.Z - a.Z, 0, a.X - b.X).Unit
		for _ = 1, 5 do
			local along = a:Lerp(b, random:NextNumber(0.1, 0.9))
			local bank = along + across * (STREAM_WIDTH + random:NextNumber(1.5, 3.5)) * (if random:NextNumber() < 0.5 then -1 else 1)
			if pathDistance(bank) > 10 and pondShape(bank.X, bank.Z) > 1.3 then
				if random:NextNumber() < 0.6 then
					for _ = 1, 3 do
						cylinder("Reed", bank + Vector3.new(random:NextNumber(-1.5, 1.5), 0, random:NextNumber(-1.5, 1.5)), random:NextNumber(2.5, 4), 0.25, Color3.fromHex("5E9E3A"), M.SmoothPlastic).CanCollide = false
					end
				else
					placeAsset("SmallRocks", bank, random:NextNumber(1, 1.6), "none")
				end
			end
		end
	end
	buildGlades()
	-- Камыши у пруда.
	for i = 1, 14 do
		local angle = i / 14 * math.pi * 2 + random:NextNumber(-0.1, 0.1)
		local spot = POND_CENTER + Vector3.new(math.cos(angle) * POND_RADII.X * 1.05, 0, math.sin(angle) * POND_RADII.Y * 1.05)
		for _ = 1, 3 do
			local reed = spot + Vector3.new(random:NextNumber(-1.5, 1.5), 0, random:NextNumber(-1.5, 1.5))
			cylinder("Reed", reed, random:NextNumber(2.5, 4), 0.25, Color3.fromHex("5E9E3A"), M.SmoothPlastic).CanCollide = false
		end
	end
end

-- Тлеющий выход жара: светящаяся «капля» в каменном кольце, тёплый свет.
local function emberVent(position: Vector3)
	local base = onGround(position)
	for i = 1, 5 do
		local angle = i / 5 * math.pi * 2
		blob("VentStone", base + Vector3.new(math.cos(angle) * 1.6, 0.3, math.sin(angle) * 1.6), Vector3.new(1.4, 0.9, 1.2), Color3.fromHex("3A2F2C"), M.Slate)
	end
	local glow = blob("VentGlow", base + Vector3.new(0, 0.2, 0), Vector3.new(2.4, 0.8, 2.4), Color3.fromHex("FF7A2E"), M.Neon)
	glow.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FF8A3D")
	light.Range = 14
	light.Brightness = 1.4
	light.Parent = glow
end

-- Каменная арка над проходом в зону + фонари на подходе + тематический декор.
-- at — центр прохода на земле; yaw — поворот: локальная X поперёк прохода, локальная +Z смотрит в сторону хаба.
local function gateway(at: Vector3, yaw: number, glow: Color3, theme: string)
	local base = onGround(at)
	local frame = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local stone, stoneDark = Color3.fromHex("A99F94"), Color3.fromHex("7D746C")
	local function block(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = part({ Name = name, Size = size, CFrame = frame * offset, Color = color, Material = material or M.Slate }, decor)
		p.CanQuery = false
		return p
	end
	local function column(localPos: Vector3, height: number, diameter: number, color: Color3, material: Enum.Material?): Part
		local p = block("ArchColumn", Vector3.new(height, diameter, diameter), CFrame.new(localPos + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, material)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	local R = GATE_HALF + 4.5
	local springY = 18
	for _, side in { -1, 1 } do
		local x = side * R
		column(Vector3.new(x, -1, 0), 5, 9, stoneDark)
		column(Vector3.new(x, 4, 0), 13, 7, stone)
		column(Vector3.new(x, 17, 0), 2, 8.5, stoneDark)
		-- Полотнище в цвет зоны на колонне.
		local banner = block("ArchBanner", Vector3.new(3.2, 9, 0.3), CFrame.new(x - side * 3.7, 11, -0.2) * CFrame.Angles(0, math.rad(side * 90), 0), glow, M.Fabric)
		banner.CanCollide = false
	end
	-- Свод: полукруг из камней, в замке — светящийся камень.
	local segments = 11
	for i = 0, segments - 1 do
		local a = math.pi * (i + 0.5) / segments
		local offset = CFrame.new(math.cos(a) * R, springY + math.sin(a) * R * 0.8, 0) * CFrame.Angles(0, 0, a - math.pi / 2)
		block("ArchStone", Vector3.new(R * math.pi / segments + 0.6, 4, 6), offset, if i % 2 == 0 then stone else stoneDark).CanCollide = false
	end
	local key = block("ArchKeystone", Vector3.new(4.5, 4.5, 4.5), CFrame.new(0, springY + R * 0.8 + 1.5, 0) * CFrame.Angles(0, math.rad(45), 0), glow, M.Neon)
	key.CanCollide = false
	key.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 30
	light.Brightness = 1.2
	light.Parent = key

	-- Фонари вдоль подхода со стороны хаба (и пара за аркой).
	for _, along in { -14, 14, 32, 52 } do
		for _, side in { -1, 1 } do
			local post = frame * CFrame.new(side * (GATE_HALF - 2), 0, along)
			local ground = onGround(post.Position)
			cylinder("LanternPost", ground - Vector3.new(0, 0.5, 0), 8, 0.8, COLORS.woodDark, M.Wood, decor).CanCollide = false
			local lamp = part({ Name = "Lantern", Size = Vector3.new(1.6, 2, 1.6), CFrame = CFrame.new(ground + Vector3.new(0, 8.6, 0)), Color = glow, Material = M.Neon }, decor)
			lamp.CanCollide = false
			lamp.CanQuery = false
			lamp.CastShadow = false
			deco({ Name = "LanternCap", Size = Vector3.new(2.4, 0.5, 2.4), Position = ground + Vector3.new(0, 9.8, 0), Color = COLORS.woodDark, Material = M.Wood })
			if theme == "ember" then
				local fire = Instance.new("Fire")
				fire.Size = 3
				fire.Heat = 6
				fire.Color = Color3.fromHex("FF8A3D")
				fire.SecondaryColor = Color3.fromHex("FFD15A")
				fire.Parent = lamp
			else
				local glowLight = Instance.new("PointLight")
				glowLight.Color = glow
				glowLight.Range = 14
				glowLight.Brightness = 0.9
				glowLight.Parent = lamp
			end
		end
	end

	-- Тема у подножия колонн.
	for _, side in { -1, 1 } do
		for _ = 1, 4 do
			local spot = frame * CFrame.new(side * (R - random:NextNumber(5, 8)), 0, random:NextNumber(-6, 10))
			if theme == "gloom" then
				glowMushroom(spot.Position)
			else
				emberVent(spot.Position)
			end
		end
		local bushAt = frame * CFrame.new(side * (R - 7), 0, random:NextNumber(14, 22))
		if theme == "gloom" then
			placeAsset("Bush", bushAt.Position, 1.3, "none", GLOOM_HUE)
		else
			placeAsset("DryBush", bushAt.Position, 1.6, "none")
		end
	end
end

local function buildGloomwood()
	local center = (GLOOM_MIN + GLOOM_MAX) / 2
	local depth = GLOOM_MAX.Z - GLOOM_MIN.Z
	wall(Vector3.new(0, 100, GLOOM_MIN.Z - 1), Vector3.new(GLOOM_MAX.X - GLOOM_MIN.X, 200, 2))
	wall(Vector3.new(GLOOM_MIN.X - 1, 100, center.Z), Vector3.new(2, 200, depth))
	wall(Vector3.new(GLOOM_MAX.X + 1, 100, center.Z), Vector3.new(2, 200, depth))
	-- Стенки ущелья.
	for _, x in { -GATE_HALF - 1, GATE_HALF + 1 } do
		wall(Vector3.new(x, 100, -400), Vector3.new(2, 200, 40))
	end
	zoneVolume("gloomwood", center, GLOOM_MAX.X - GLOOM_MIN.X - 20, GLOOM_MAX.Z - GLOOM_MIN.Z - 20)

	local gate = part({
		Name = "GloomwoodGate",
		Size = Vector3.new(GATE_HALF * 2, 20, 2),
		Position = Vector3.new(0, 10, GATE_Z),
		Color = COLORS.gate,
		Material = M.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_gloomwood")
	CollectionService:AddTag(gate, Tags.GATE)
	gateway(Vector3.new(0, 0, GATE_Z), 0, COLORS.gate, "gloom")
	sign("Gloomwood Gate — buy in Shop", Vector3.new(GATE_HALF + 10, 0, -372), world)

	-- Гигантский гриб — ориентир.
	local landmark = onGround(center + Vector3.new(-50, 0, -40))
	cylinder("GiantStem", landmark - Vector3.new(0, 1, 0), 38, 9, COLORS.cream, M.SmoothPlastic, world)
	blob("GiantCap", landmark + Vector3.new(0, 40, 0), Vector3.new(46, 16, 46), COLORS.gloomCap)
	for _ = 1, 9 do
		local angle = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(4, 16)
		blob("CapSpot", landmark + Vector3.new(math.cos(angle) * r, 46.5, math.sin(angle) * r), Vector3.new(5, 1.5, 5), COLORS.cream)
	end

	local function busy(point: Vector3): boolean
		return (point - landmark).Magnitude < 16 or math.abs(point.X) < 12 or playableDistance(point.X, point.Z) < 10
	end
	local margin = 10
	scatter(GLOOM_MIN.X + margin, GLOOM_MAX.X - margin, GLOOM_MIN.Z + margin, GLOOM_MAX.Z - margin, 45, function(position)
		if random:NextNumber() < 0.3 then
			poplar(position, PALETTE.gloomLeaves, random:NextNumber(1, 1.4))
		else
			tree(position, PALETTE.gloomLeaves, random:NextNumber(1, 1.6))
		end
	end, busy)
	scatter(GLOOM_MIN.X + margin, GLOOM_MAX.X - margin, GLOOM_MIN.Z + margin, GLOOM_MAX.Z - margin, 70, glowMushroom, busy)
	scatter(GLOOM_MIN.X + margin, GLOOM_MAX.X - margin, GLOOM_MIN.Z + margin, GLOOM_MAX.Z - margin, 14, function(position)
		boulder(position, M.Basalt)
	end, busy)
end

-- ===== Ember Reach =====

-- Обугленное дерево: тёмный ствол, редкая пепельно-рыжая крона.
local function ashTree(position: Vector3, scale: number)
	-- Модели пака A: рыжие осенние деревья, багровые дубы, обугленные ели.
	local roll = random:NextNumber()
	local placed = if roll < 0.45 then placeAsset("AutumnTree", position, scale, "trunk", { 0.055, 0.85, 0.92 })
		elseif roll < 0.72 then placeAsset("OakTree", position, scale, "trunk", { 0.01, 0.78, 0.62 })
		else placeAsset("TallPine", position, scale, "trunk", { 0.04, 0.5, 0.42 })
	if placed then
		return
	end
	local base = onGround(position)
	local trunkHeight = 8 * scale
	cylinder("Trunk", base - Vector3.new(0, 0.5, 0), trunkHeight + 0.5, 1.3 * scale, Color3.fromHex("2B2220"), M.Wood).CanCollide = true
	local crown = base + Vector3.new(0, trunkHeight + 1.5 * scale, 0)
	for _ = 1, random:NextInteger(2, 3) do
		local offset = Vector3.new(random:NextNumber(-2.5, 2.5), random:NextNumber(-1, 2), random:NextNumber(-2.5, 2.5)) * scale
		local size = random:NextNumber(4, 6) * scale
		blob("Leaves", crown + offset, Vector3.new(size, size * 0.7, size), pick(PALETTE.ashLeaves), M.LeafyGrass)
	end
end

local function buildEmber()
	local center = (EMBER_MIN + EMBER_MAX) / 2
	local width = EMBER_MAX.X - EMBER_MIN.X
	local depth = EMBER_MAX.Z - EMBER_MIN.Z
	wall(Vector3.new(center.X, 100, EMBER_MIN.Z - 1), Vector3.new(width, 200, 2))
	wall(Vector3.new(center.X, 100, EMBER_MAX.Z + 1), Vector3.new(width, 200, 2))
	wall(Vector3.new(EMBER_MAX.X + 1, 100, 0), Vector3.new(2, 200, depth))
	for _, z in { -GATE_HALF - 1, GATE_HALF + 1 } do
		wall(Vector3.new(EMBER_GATE_X, 100, z), Vector3.new(40, 200, 2)) -- стенки ущелья
	end
	-- Стенка долины слева от ущелья (между хребтом и долиной), кроме прохода.
	local sideLength = (depth / 2) - GATE_HALF
	for _, sign_ in { -1, 1 } do
		wall(Vector3.new(EMBER_MIN.X - 1, 100, sign_ * (GATE_HALF + sideLength / 2)), Vector3.new(2, 200, sideLength))
	end
	zoneVolume("ember", center, width - 20, depth - 20)

	local gate = part({
		Name = "EmberGate",
		Size = Vector3.new(2, 20, GATE_HALF * 2),
		Position = Vector3.new(EMBER_GATE_X, 10, 0),
		Color = Color3.fromHex("FF8A3D"),
		Material = M.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_ember")
	CollectionService:AddTag(gate, Tags.GATE)
	gateway(Vector3.new(EMBER_GATE_X, 0, 0), -math.pi / 2, Color3.fromHex("FF8A3D"), "ember")
	sign("Ember Reach Gate — buy in Shop", Vector3.new(EMBER_GATE_X - 30, 0, GATE_HALF + 10), world)
	sign("To Ember Reach", Vector3.new(PLOT_RADIUS + PLOT_HALF + 20, 0, 10), world)

	-- Ориентир: спящий вулкан у дальнего края — конус из цилиндров Terrain, светящийся кратер.
	local volcano = Vector3.new(EMBER_MAX.X - 70, 0, -95)
	for layer = 0, 9 do
		local radius = 52 - layer * 4.8
		local y = layer * 8
		workspace.Terrain:FillCylinder(CFrame.new(volcano + Vector3.new(0, y + 4, 0)), 8, radius, M.Sandstone)
	end
	workspace.Terrain:FillCylinder(CFrame.new(volcano + Vector3.new(0, 80, 0)), 6, 9, M.CrackedLava)
	local crater = blob("CraterGlow", volcano + Vector3.new(0, 84, 0), Vector3.new(16, 3, 16), Color3.fromHex("FF7A2E"), M.Neon)
	crater.CastShadow = false
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromHex("6B5F5A")
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 6
	smoke.Size = 12
	smoke.Parent = crater

	local function busy(point: Vector3): boolean
		return math.abs(point.Z) < 10 or playableDistance(point.X, point.Z) < 10
	end
	local margin = 10
	scatter(EMBER_MIN.X + margin, EMBER_MAX.X - margin, EMBER_MIN.Z + margin, EMBER_MAX.Z - margin, 38, function(position)
		ashTree(position, random:NextNumber(0.9, 1.4))
	end, busy)
	scatter(EMBER_MIN.X + margin, EMBER_MAX.X - margin, EMBER_MIN.Z + margin, EMBER_MAX.Z - margin, 22, emberVent, busy)
	-- Сухие кусты, пни и брёвна.
	scatter(EMBER_MIN.X + margin, EMBER_MAX.X - margin, EMBER_MIN.Z + margin, EMBER_MAX.Z - margin, 45, function(position)
		placeAsset("DryBush", position, random:NextNumber(1, 1.7), "none")
	end, busy)
	scatter(EMBER_MIN.X + margin, EMBER_MAX.X - margin, EMBER_MIN.Z + margin, EMBER_MAX.Z - margin, 14, function(position)
		placeAsset(pick({ "Stump", "Log" }), position, random:NextNumber(1.2, 1.8), "all")
	end, busy)
	scatter(EMBER_MIN.X + margin, EMBER_MAX.X - margin, EMBER_MIN.Z + margin, EMBER_MAX.Z - margin, 26, function(position)
		boulder(position, M.Sandstone)
	end, busy)
end

-- ===== Места обитания (Zones.habitats): у каждого вида своё узнаваемое место =====

local function light(parent: Instance, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function crystal(base: Vector3, height: number, width: number, color: Color3, tilt: number)
	local p = deco({
		Name = "Crystal",
		Size = Vector3.new(width, height, width),
		CFrame = CFrame.new(base + Vector3.new(0, height * 0.4, 0)) * CFrame.Angles(random:NextNumber(-tilt, tilt), random:NextNumber(0, math.pi), random:NextNumber(-tilt, tilt)),
		Color = color,
		Material = M.Neon,
		Transparency = 0.1,
	})
	p.CastShadow = false
	return p
end

local function buildGloomHabitats()
	local zone = Zones.gloomwood.habitats :: any

	-- Lantern Glade: фонари на кривых столбах, мягкий тёплый свет — сюда слетаются Mothmallow.
	local glade = zone.lantern_glade
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local base = onGround(glade.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(10, 22))
		local pole = cylinder("LanternPole", base, 7, 0.45, Color3.fromHex("3B2A3F"), M.Wood)
		pole.CanCollide = true
		local lamp = blob("Lantern", base + Vector3.new(0, 7.4, 0), Vector3.new(1.6, 2, 1.6), Color3.fromHex("FFD58A"), M.Neon)
		lamp.CastShadow = false
		light(lamp, Color3.fromHex("FFC872"), 18, 1.3)
		blob("LanternCap", base + Vector3.new(0, 8.5, 0), Vector3.new(2, 0.6, 2), Color3.fromHex("2C2235"))
	end
	sign("Lantern Glade", onGround(glade.center + Vector3.new(0, 0, 24)), world)

	-- Moonpool: бирюзовые светящиеся кувшинки и камни вокруг пруда.
	local pool = zone.moonpool
	for _ = 1, 9 do
		local a = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(3, MOONPOOL_RADIUS - 3)
		local pad = blob("MoonLily", Vector3.new(pool.center.X + math.cos(a) * r, 0.05, pool.center.Z + math.sin(a) * r), Vector3.new(2.6, 0.2, 2.6), Color3.fromHex("3FA88F"))
		local bloom = blob("MoonBloom", pad.Position + Vector3.new(0, 0.35, 0), Vector3.new(0.9, 0.6, 0.9), Color3.fromHex("C9F7FF"), M.Neon)
		bloom.CastShadow = false
	end
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local stone = onGround(pool.center + Vector3.new(math.cos(a), 0, math.sin(a)) * (MOONPOOL_RADIUS + 5))
		blob("PoolStone", stone + Vector3.new(0, 0.6, 0), Vector3.new(3, 1.8, 2.6), Color3.fromHex("4A3F6B"), M.Basalt)
	end
	local moonGlow = blob("MoonpoolGlow", Vector3.new(pool.center.X, -1.5, pool.center.Z), Vector3.new(14, 1, 14), Color3.fromHex("7FF0E0"), M.Neon)
	moonGlow.Transparency = 0.55
	moonGlow.CastShadow = false
	light(moonGlow, Color3.fromHex("7FF0E0"), 30, 1.2)

	-- Bramble Thicket: колючие тёмно-фиолетовые заросли — дом ворчливого Thornback.
	local bramble = zone.bramble
	for _ = 1, 16 do
		local a = random:NextNumber(0, math.pi * 2)
		local base = onGround(bramble.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(6, bramble.radius))
		local clump = blob("Bramble", base + Vector3.new(0, 1.4, 0), Vector3.new(5, 3, 5) * random:NextNumber(0.8, 1.3), Color3.fromHex("3E2459"), M.LeafyGrass)
		for k = 1, 5 do
			local spike = deco({
				Name = "Thorn",
				Size = Vector3.new(0.3, 1.6, 0.3),
				CFrame = CFrame.new(clump.Position + Vector3.new(random:NextNumber(-2, 2), random:NextNumber(0.6, 1.6), random:NextNumber(-2, 2))) * CFrame.Angles(random:NextNumber(-0.8, 0.8), 0, random:NextNumber(-0.8, 0.8)),
				Color = if k % 2 == 0 then Color3.fromHex("D4B0FF") else Color3.fromHex("8E5BD0"),
				Material = M.Glass,
			})
			spike.CastShadow = false
		end
	end

	-- Elder Roots: огромные корни-арки, под ними прячется Hollowhorn.
	local roots = zone.elder_roots
	local trunk = onGround(roots.center)
	cylinder("ElderTrunk", trunk - Vector3.new(0, 2, 0), 34, 11, Color3.fromHex("4A3326"), M.Wood).CanCollide = true
	blob("ElderCrown", trunk + Vector3.new(0, 38, 0), Vector3.new(40, 18, 40), Color3.fromHex("6B3FA0"), M.LeafyGrass)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local mid = onGround(trunk + dir * 11) + Vector3.new(0, 3, 0)
		local root = deco({
			Name = "Root",
			Size = Vector3.new(2.4, 2.4, 16),
			CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(math.rad(-14), 0, 0),
			Color = Color3.fromHex("4A3326"),
			Material = M.Wood,
		})
		root.CanCollide = true
	end
	for _ = 1, 10 do
		local a = random:NextNumber(0, math.pi * 2)
		glowMushroom(roots.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(8, roots.radius))
	end

	-- Glowcap Grove: вокруг гигантского гриба — средние светящиеся грибы.
	local grove = zone.glowcap_grove
	for _ = 1, 14 do
		local a = random:NextNumber(0, math.pi * 2)
		local base = onGround(grove.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(18, grove.radius))
		local height = random:NextNumber(4, 8)
		cylinder("GroveStem", base, height, 1.2, COLORS.cream, M.SmoothPlastic).CanCollide = true
		local cap = blob("GroveCap", base + Vector3.new(0, height, 0), Vector3.new(6, 2.4, 6) * (height / 6), pick(PALETTE.glow), M.Neon)
		cap.CastShadow = false
	end

	-- Crystal Hollow: скрытый угол за стеной кристаллов с узким проходом — дом мифического Aurelith.
	local hollow = zone.crystal_hollow
	for i = 1, 22 do
		local a = i / 22 * math.pi * 2
		if math.abs(math.cos(a - math.rad(200))) < 0.97 then -- проход с юго-запада
			local base = onGround(hollow.center + Vector3.new(math.cos(a), 0, math.sin(a)) * (hollow.radius + 5))
			local c = crystal(base, random:NextNumber(9, 15), random:NextNumber(2, 3.2), if i % 3 == 0 then Color3.fromHex("FF8BEA") else Color3.fromHex("9FE7FF"), 0.25)
			c.CanCollide = true
			c.CanQuery = true
		end
	end
	local heart = crystal(onGround(hollow.center), 6, 2.4, Color3.fromHex("FFF3B0"), 0)
	light(heart, Color3.fromHex("FFB8F2"), 28, 1.6)
end

local function buildEmberHabitats()
	local zone = Zones.ember.habitats :: any

	-- Lava Fields: светящиеся лавовые озерца — Magmallow и Emberkin греются рядом.
	local fields = zone.lava_fields
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2 + random:NextNumber(-0.3, 0.3)
		local center = fields.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(8, fields.radius - 8)
		local base = onGround(center)
		local radius = random:NextNumber(4, 7)
		workspace.Terrain:FillCylinder(CFrame.new(base - Vector3.new(0, 1, 0)), 2, radius + 2, M.Basalt)
		local lava = deco({
			Name = "LavaPool",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, radius * 2, radius * 2),
			CFrame = CFrame.new(base + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromHex("FF5A1F"),
			Material = M.Neon,
		})
		lava.CastShadow = false
		light(lava, Color3.fromHex("FF6A2B"), radius * 3, 1.5)
	end

	-- Basalt Terraces: шестигранные базальтовые столбы — тропы Boulderbub.
	local terraces = zone.terraces
	for _ = 1, 24 do
		local a = random:NextNumber(0, math.pi * 2)
		local base = onGround(terraces.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(4, terraces.radius))
		local height = random:NextNumber(2, 9)
		local column = cylinder("BasaltColumn", base - Vector3.new(0, 1, 0), height + 1, random:NextNumber(2.5, 4), Color3.fromHex("2E2629"), M.Basalt)
		column.CanCollide = true
	end

	-- Cinder Flats: тлеющие трещины-жерла.
	local flats = zone.cinder_flats
	for _ = 1, 6 do
		local a = random:NextNumber(0, math.pi * 2)
		emberVent(flats.center + Vector3.new(math.cos(a), 0, math.sin(a)) * random:NextNumber(8, flats.radius))
	end

	-- Caldera Ledge: скрытый уступ за вулканом с «солнечными» камнями — Solflare.
	local ledge = zone.caldera_ledge
	local top = onGround(ledge.center)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local c = crystal(top + Vector3.new(math.cos(a), 0, math.sin(a)) * (ledge.radius + 1), random:NextNumber(3, 6), 1.4, Color3.fromHex("FFD86B"), 0.35)
		c.CanCollide = false
	end
	local altar = blob("SunStone", top + Vector3.new(0, 1, 0), Vector3.new(3, 2, 3), Color3.fromHex("FFE873"), M.Neon)
	light(altar, Color3.fromHex("FFD86B"), 26, 1.8)
end

local function buildSky()
	-- Море до горизонта: мир — остров.
	part({ Name = "Ocean", Size = Vector3.new(6000, 1, 6000), Position = Vector3.new(0, -10, -160), Color = Color3.fromHex("2E8FD6"), Material = M.Glass, Transparency = 0.15, CanQuery = false, CastShadow = false }, world)
	part({ Name = "Seabed", Size = Vector3.new(6000, 1, 6000), Position = Vector3.new(0, -30, -160), Color = Color3.fromHex("1C5E99"), CanCollide = false, CanQuery = false, CastShadow = false }, world)
	for _ = 1, 26 do
		cloud(Vector3.new(random:NextInteger(-650, 650), random:NextInteger(150, 200), random:NextInteger(-850, 500)))
	end

	Lighting.ClockTime = 14.2
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.4
	Lighting.ExposureCompensation = 0
	Lighting.Ambient = Color3.fromHex("6E7480")
	Lighting.OutdoorAmbient = Color3.fromHex("A7ADB8")
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.GlobalShadows = true
	pcall(function()
		Lighting.ShadowSoftness = 0.25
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
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromHex("C9E6FF")
	atmosphere.Decay = Color3.fromHex("8CC4F0")
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.2
	local grading = effect("ColorCorrectionEffect")
	grading.Saturation = 0.12
	grading.Contrast = 0.08
	grading.Brightness = 0.02
	grading.TintColor = Color3.fromHex("FFFBF2")
	local bloom = effect("BloomEffect")
	bloom.Intensity = 0.4
	bloom.Size = 24
	bloom.Threshold = 1.4
	local rays = effect("SunRaysEffect")
	rays.Intensity = 0.05
	rays.Spread = 0.6
	local depth = effect("DepthOfFieldEffect")
	depth.FarIntensity = 0.12
	depth.FocusDistance = 120
	depth.InFocusRadius = 120
	depth.NearIntensity = 0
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
	decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = world

	local started = os.clock()
	computeLayout()
	buildTerrain()
	buildMeadow()
	buildHub()
	buildPlots()
	buildGloomwood()
	buildEmber()
	buildGloomHabitats()
	buildEmberHabitats()
	buildSky()
	world.Parent = workspace
	pcall(function()
		workspace.FallenPartsDestroyHeight = FALL_HEIGHT
	end)
	print(`[SlimeWorld][MapService] built in {string.format("%.2f", os.clock() - started)} s, decor {#decor:GetChildren()}`)
end

function MapService.GetPlot(_self, index: number): PlotLayout
	return plots[index]
end

function MapService.GetHub(_self): Hub
	return hub
end

function MapService.GetDecor(_self): Folder
	return decor
end

return MapService
