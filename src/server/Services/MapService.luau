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
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage.Shared.Tags)
local Zones = require(ReplicatedStorage.Shared.Config.Zones)
local Bosses = require(ReplicatedStorage.Shared.Config.Bosses)
local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)
local Everwinter = require(script.Parent.Parent.Assets.Everwinter)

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
-- Frostveil (PROMPT 05): снежная долина за западным перевалом, x ∈ [-784, -464], z ∈ [40, 360].
local FROST_MIN = Vector3.new(-784, 0, 40)
local FROST_MAX = Vector3.new(-464, 0, 360)
local FROST_GATE_X = -416
local FROST_GATE_Z = 180 -- на продолжении дикой тропы луга (150°)
local FROST_LAKE = Vector3.new(-635, 0, 225) -- Glassmere (Zones.frostveil.habitats.ice_lake)
local FROST_LAKE_R = 30
local FROST_SPRINGS = { Vector3.new(-542, 6.5, 292), Vector3.new(-524, 5, 312), Vector3.new(-552, 4.5, 318) } -- x, радиус, z
local FROST_AURORA = Vector3.new(-735, 0, 300)
local FROST_PEAK = Vector3.new(-745, 0, 62)
local FROST_SPIRES = Vector3.new(-625, 0, 330)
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
local REGION_MIN = Vector3.new(-896, -16, -944) -- PROMPT 05: на западе — Frostveil -- расширено под новые участки (Config/WorldAreas)
local REGION_MAX = Vector3.new(864, 176, 576)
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
	{ FROST_MIN.X, FROST_MAX.X, FROST_MIN.Z, FROST_MAX.Z },
	{ -480, -380, FROST_GATE_Z - GATE_HALF, FROST_GATE_Z + GATE_HALF }, -- западный перевал к Frostveil
	{ -660, -632, -22, 52 }, -- северное ущелье из Frostveil к вратам Everwinter (дальше — WorldAreas.corridor)
}
-- Новые участки (PROMPT 03): свой прямоугольник и узкий проход к нему.
for _, area in WorldAreas.list do
	if area.rect then
		table.insert(PLAYABLE, area.rect)
	end
	if area.corridor then
		table.insert(PLAYABLE, area.corridor)
	end
end
local AREAS = WorldAreas.byId
-- Сухие островки в болоте (x, радиус, z): сундук, святилище, камни эха, арена Mirebell.
local BOG_DRY = {
	Vector3.new(-292, 9, -644),
	Vector3.new(-300, 11, -664),
	Vector3.new(-306, 8, -506),
	Vector3.new(-226, 8, -506),
	Vector3.new(-312, 8, -560),
	Vector3.new(-236, 8, -650),
	Vector3.new(-282, 8, -610),
	Vector3.new(-256, 30, -580),
	Vector3.new(-174, 10, -548),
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
	[M.Glacier] = Color3.fromHex("9ADFEF"), -- лёд: замёрзшее озеро Frostveil, берег Лунного пруда
	[M.Concrete] = Color3.fromHex("5F5552"), -- Ember Reach: пепел
	[M.Ice] = Color3.fromHex("2B2433"), -- Obsidian Shelf: чёрное вулканическое стекло (Ice — блестящий)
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
	table.insert(paths, { Vector3.new(-312, 0, 180), Vector3.new(FROST_GATE_X - 20, 0, FROST_GATE_Z) }) -- к перевалу Frostveil
	table.insert(paths, { Vector3.new(FROST_GATE_X, 0, FROST_GATE_Z), Vector3.new(-596, 0, FROST_GATE_Z) })
	table.insert(paths, { Vector3.new(-596, 0, FROST_GATE_Z), Vector3.new(-560, 0, 110) })
	table.insert(paths, { Vector3.new(-596, 0, FROST_GATE_Z), Vector3.new(-690, 0, 130) })
	table.insert(paths, { Vector3.new(-560, 0, 190), Vector3.new(-538, 0, 280) })
	for _, segment in Everwinter.paths() do
		table.insert(paths, segment)
	end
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
	local ever = x < -470 and z <= 0 and not gloom -- Everwinter (PROMPT 09)
	local frost = x < -404 and z > 0 and z < 430
	local inside = playableDistance(x, z)
	local path = pathDistance(point)
	local pathFade = smooth((path - 5) / 18)
	local height: number

	if inside >= 0 then
		local radius = math.sqrt(x * x + z * z)
		local wild = if gloom or ember or frost or ever then 1 else smooth((radius - FLAT_RADIUS) / 70)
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

	if ever then
		local h, material = Everwinter.surface(x, z, height, inside, path)
		if h and material then
			return h, material, false
		end
	end

	-- ===== Новые участки (Config/WorldAreas) =====
	local function inRectList(rect: { number }?): boolean
		return rect ~= nil and x >= rect[1] and x <= rect[2] and z >= rect[3] and z <= rect[4]
	end
	-- Sunset Cove: пляж полого уходит в море на юге; в проходе — песчаная тропа.
	local cove = AREAS.sunset_cove
	if inRectList(cove.rect) then
		local t = math.clamp((z - 440) / 70, 0, 1)
		local beach = 5 * (1 - t) - 7 * t + noise(x, z, 18, 12.1) * 0.8
		-- Приливные лужицы у кромки.
		if t > 0.3 and t < 0.55 and noise(x, z, 9, 13.7) > 0.32 then
			return beach - 1.6, M.Sand, true
		end
		-- Сшивка с коридором: от его высоты (height × 0.4) к пляжу — без ступени на границе (PROMPT 04: был обрыв ~10 studs).
		local blend = smooth((z - (cove.rect :: { number })[3]) / 24)
		local h = height * 0.4 * (1 - blend) + beach * blend
		return h, M.Sand, h < 0
	end
	if inRectList(cove.corridor) then
		return height * 0.4, M.Sand, false
	end
	-- Windy Bluffs: столовая гора, юго-западный склон — уступы по 4 studs (запрыгнуть можно).
	local bluffs = AREAS.windy_bluffs
	do
		local dx, dz = x - bluffs.center.X, z - bluffs.center.Z
		local d = math.sqrt(dx * dx + dz * dz)
		local southWest = (-dx + dz) / math.max(d, 1e-3) / math.sqrt(2) -- 1 = точно на юго-запад
		local terraced = southWest > 0.8
		local spread = if terraced then 52 else 9
		if d < bluffs.radius + spread then
			local top = 46
			local k = smooth((bluffs.radius + spread - d) / spread)
			local mesa = top * k
			if terraced then
				mesa = math.floor(mesa / 4) * 4
			end
			if mesa > height then
				height = mesa
				if d < bluffs.radius - 2 then
					return height, if noise(x, z, 14, 15.2) > -0.4 then M.LeafyGrass else M.Ground, false
				end
				return height, if terraced then M.Ground else M.Rock, false
			end
		end
	end
	-- Bramble Hollow: чаша поляны для мини-босса.
	local hollow = AREAS.bramble_hollow
	do
		local d = math.sqrt((x - hollow.center.X) ^ 2 + (z - hollow.center.Z) ^ 2)
		if d < hollow.radius + 12 then
			local k = smooth((hollow.radius + 12 - d) / 12)
			height = height * (1 - k) - 2.5 * k
			if d < hollow.radius then
				return height, if noise(x, z, 10, 16.4) > 0.35 then M.Ground else M.LeafyGrass, false
			end
		end
	end
	-- Whisperbog: плоское болото, лужи воды между кочками.
	local bog = AREAS.whisperbog
	if inRectList(bog.rect) or inRectList(bog.corridor) then
		local flat = 0.8 + noise(x, z, 30, 17.3) * 1.5
		local hb = height * 0.25 + flat
		hb += smooth(1 - inside / 30) ^ 2 * 14 -- края поднимаются к скалам
		local dry = false
		for _, spot in BOG_DRY do
			if (x - spot.X) ^ 2 + (z - spot.Z) ^ 2 < spot.Y ^ 2 then
				dry = true
				break
			end
		end
		if inRectList(bog.rect) and inside > 8 and not dry and noise(x, z, 22, 18.9) > 0.18 then
			return -1.8, M.Mud, true
		end
		return hb, if noise(x, z, 12, 19.5) > 0.2 then M.Limestone else M.Mud, false
	end
	-- Входы в арены (PROMPT 04): коридор плавно спускается к полу арены, в кольце холмов — проём.
	for _, id in { "matriarch_hollow", "kiln_crown" } do
		local area = AREAS[id]
		local corr = area.corridor
		if corr and inRectList(corr) then
			local c = corr :: { number }
			local nearZ = if math.abs(c[3] - area.center.Z) < math.abs(c[4] - area.center.Z) then c[3] else c[4]
			local farZ = if nearZ == c[3] then c[4] else c[3]
			local s = smooth((z - farZ) / (nearZ - farZ))
			return height * (1 - s) + ((area.floor or 2) + 0.5) * s, if id == "kiln_crown" then M.Slate else M.Limestone, false
		end
	end
	-- Арены с ровным полом (Lantern Hollow, Kiln Crown): ровно, по краю — кольцо холмов.
	for _, id in { "matriarch_hollow", "kiln_crown" } do
		local area = AREAS[id]
		if inRectList(area.rect) then
			local floor = area.floor or 2
			local rim = smooth(1 - inside / 22) ^ 2 * 20
			local corr = area.corridor
			if corr then
				local c = corr :: { number }
				local cx = (c[1] + c[2]) / 2
				local halfWidth = (c[2] - c[1]) / 2
				local mouthZ = if math.abs(c[3] - area.center.Z) < math.abs(c[4] - area.center.Z) then c[3] else c[4]
				local fromMouth = math.abs(z - mouthZ)
				if fromMouth < 30 then
					local gap = smooth((math.abs(x - cx) - halfWidth - 3) / 10)
					rim *= gap + (1 - gap) * smooth((fromMouth - 22) / 8)
				end
			end
			local h = floor + rim
			if id == "kiln_crown" then
				local d = math.sqrt((x - area.center.X) ^ 2 + (z - area.center.Z) ^ 2)
				if d > 30 and d < 40 then
					return floor - 2, M.CrackedLava, false -- огненное кольцо вокруг круга
				end
				return h, if d < 30 then M.Slate else M.Concrete, false
			end
			local d = math.sqrt((x - area.center.X) ^ 2 + (z - area.center.Z) ^ 2)
			return h, if d < 26 then M.Salt elseif noise(x, z, 14, 20.1) > 0.2 then M.Limestone else M.Mud, false
		end
	end
	-- Obsidian Shelf: чёрное стекло пятнами по тёмному камню.
	local shelf = AREAS.obsidian_shelf
	if inRectList(shelf.rect) or inRectList(shelf.corridor) then
		local hs = height * 0.6
		if hs > 26 then
			return hs, M.Sandstone, false
		end
		return hs, if noise(x, z, 20, 21.7) > 0.15 then M.Ice else M.Slate, false
	end

	-- ===== Frostveil (PROMPT 05): сугробы, замёрзшее озеро, горячие источники, гребень сияния, пик =====
	if frost and inside >= 0 then
		local function dist(c: Vector3): number
			return math.sqrt((x - c.X) ^ 2 + (z - c.Z) ^ 2)
		end
		local h = height * 0.75 + math.max(noise(x, z, 24, 31.7), 0) * 3 -- мягкие дюны
		-- Glassmere: ровный лёд, берег плавно опускается к нему.
		local dl = dist(FROST_LAKE)
		if dl < FROST_LAKE_R + 16 then
			local k = smooth((dl - FROST_LAKE_R) / 16)
			h = h * k + 0.4 * (1 - k)
			if dl < FROST_LAKE_R then
				return 0.4, M.Glacier, false
			end
		end
		-- Steamwell Springs: три тёплые чаши с каменным бортиком.
		for _, pool in FROST_SPRINGS do
			local dp = dist(pool)
			if dp < pool.Y + 10 then
				local k = smooth((dp - pool.Y) / 10)
				h = h * k + 1.2 * (1 - k)
				if dp < pool.Y then
					local t = dp / pool.Y
					return -3 * (1 - t * t) - 0.3, M.Rock, true
				end
				if dp < pool.Y + 2.5 then
					return h, M.Rock, false
				end
			end
		end
		-- Aurora Ridge: плато с пологими склонами, лёд пятнами.
		local dr = dist(FROST_AURORA)
		if dr < 48 then
			h = math.max(h, 14 * smooth((48 - dr) / 18))
			if dr < 30 then
				return h, if noise(x, z, 10, 33.3) > 0.25 then M.Glacier else M.Snow, false
			end
		end
		-- Polar Peak: конус уступами по 4 studs (запрыгнуть можно), плоская макушка.
		local dk = dist(FROST_PEAK)
		if dk < 49 then
			local cone = math.floor(34 * smooth((49 - dk) / 40) / 4) * 4
			if cone > h then
				return cone, M.Snow, false
			end
		end
		if path < 5 then
			return h, M.Ground, false
		end
		local pine = dist(Vector3.new(-705, 0, 115)) < 60
		if pine and noise(x, z, 14, 34.9) > 0.35 then
			return h, M.LeafyGrass, false -- трава проглядывает под соснами
		end
		return h, if noise(x, z, 40, 35.5) > 0.5 then M.Glacier else M.Snow, false
	end

	-- Ручей и полянки (только на лугу): земля вокруг выравнивается к уровню воды / ровной площадке.
	if not gloom and not ember and not frost and inside > -12 then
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
	if not gloom and not ember and not frost then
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
		if frost then
			return height, if height > 52 then M.Snow else M.Rock, false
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
	[M.Snow] = { M.Snow, M.Rock },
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

-- Подмена базовых материалов на свои MaterialVariant (SW_*). Rojo свойства <Material>Name не всегда
-- применяет, поэтому дублируем вызовом; если движок запретит его в игре — останется то, что сохранено в месте.
local function applyMaterialOverrides()
	local applied, failed = 0, 0
	for _, variant in MaterialService:GetChildren() do
		if variant:IsA("MaterialVariant") and string.sub(variant.Name, 1, 3) == "SW_" then
			local ok = pcall(function()
				MaterialService:SetBaseMaterialOverride(variant.BaseMaterial, variant.Name)
			end)
			if ok then
				applied += 1
			else
				failed += 1
			end
		end
	end
	if failed > 0 then
		warn(`[SlimeWorld][Map] material overrides: {applied} applied, {failed} not allowed at runtime`)
	end
end

local function buildTerrain()
	local terrain = workspace.Terrain
	terrain:Clear()
	applyMaterialOverrides()
	-- Свои мультяшные текстуры (MaterialService, assets/textures/materials.json) уже окрашены, а Roblox умножает
	-- их на цвет материала — у таких материалов цвет белый, иначе зелёное на зелёном выходит «кислотным».
	for material, color in TERRAIN_COLORS do
		-- Без подмены GetBaseMaterialOverride возвращает имя самого материала ("Grass"), а не "" —
		-- поэтому «своя» только если подмена указывает на существующий MaterialVariant.
		local override = MaterialService:GetBaseMaterialOverride(material)
		local custom = override ~= "" and override ~= material.Name and MaterialService:FindFirstChild(override, true) ~= nil
		terrain:SetMaterialColor(material, if custom then Color3.new(1, 1, 1) else color)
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

-- Пещеры (Config/WorldAreas.cave): туннель шарами по точкам, зал, ровный пол. Стены — камень своего биома.
local CAVE_FLOOR: { [string]: Enum.Material } = { mossmeadow = M.Ground, gloomwood = M.Mud, ember = M.Slate, everwinter = M.Glacier }
local function carveCaves()
	local terrain = workspace.Terrain
	for _, area in WorldAreas.list do
		local cave = area.cave
		if cave then
			local floorMaterial = CAVE_FLOOR[area.zone] or M.Ground
			local points = table.clone(cave.path)
			table.insert(points, cave.hall)
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				local steps = math.max(1, math.ceil((b - a).Magnitude / 3))
				for s = 0, steps do
					local p = a:Lerp(b, s / steps)
					terrain:FillBall(p + Vector3.new(0, cave.tunnelRadius * 0.35, 0), cave.tunnelRadius, M.Air)
				end
			end
			terrain:FillBall(cave.hall + Vector3.new(0, cave.hallRadius * 0.3, 0), cave.hallRadius, M.Air)
			-- Пол: плита под туннелем и залом, чтобы не скатываться в «дно шара».
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				local mid = (a + b) / 2
				local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				local length = math.max(flat.Magnitude, 1)
				local look = if flat.Magnitude > 1e-3 then CFrame.lookAt(mid, mid + flat) else CFrame.new(mid)
				terrain:FillBlock(look * CFrame.new(0, -cave.tunnelRadius * 0.45 - 1, 0) * CFrame.Angles(math.atan2(b.Y - a.Y, length), 0, 0), Vector3.new(cave.tunnelRadius * 1.6, 2, length + 4), floorMaterial)
			end
			terrain:FillBlock(CFrame.new(cave.hall - Vector3.new(0, cave.hallRadius * 0.45 + 1, 0)), Vector3.new(cave.hallRadius * 1.8, 2, cave.hallRadius * 1.8), floorMaterial)
		end
	end
end

local function wall(position: Vector3, size: Vector3)
	part({ Name = "BoundaryWall", Size = size, Position = position, Transparency = 1, CanQuery = false }, world)
end

-- Стена вдоль X на линии z от x1 до x2 с проёмами под коридоры участков (PROMPT 04: стены закрывали
-- проходы в Sunset Cove и Kiln Crown — до Kilnmother нельзя было дойти пешком).
local function wallAlongX(z: number, x1: number, x2: number, gaps: { { number } })
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local from = x1
	for _, gap in gaps do
		if gap[1] > from then
			wall(Vector3.new((from + gap[1]) / 2, 100, z), Vector3.new(gap[1] - from, 200, 2))
		end
		from = math.max(from, gap[2])
	end
	if x2 > from then
		wall(Vector3.new((from + x2) / 2, 100, z), Vector3.new(x2 - from, 200, 2))
	end
end

-- То же вдоль Z (стена на линии x от z1 до z2).
local function wallAlongZ(x: number, z1: number, z2: number, gaps: { { number } })
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local from = z1
	for _, gap in gaps do
		if gap[1] > from then
			wall(Vector3.new(x, 100, (from + gap[1]) / 2), Vector3.new(2, 200, gap[1] - from))
		end
		from = math.max(from, gap[2])
	end
	if z2 > from then
		wall(Vector3.new(x, 100, (from + z2) / 2), Vector3.new(2, 200, z2 - from))
	end
end

-- Проёмы для коридоров участков (WorldAreas.corridor), которые пересекают линию стены.
-- Раньше стены Gloomwood и Ember ставились сплошными и закрывали Lantern Hollow, Whisperbog и Obsidian Shelf.
local function corridorGaps(axis: string, line: number): { { number } }
	local gaps = {}
	for _, area in WorldAreas.list do
		local c = area.corridor
		if c then
			local minX, maxX, minZ, maxZ = c[1], c[2], math.min(c[3], c[4]), math.max(c[3], c[4])
			if axis == "x" and line >= minZ - 2 and line <= maxZ + 2 then
				table.insert(gaps, { minX - 1, maxX + 1 })
			elseif axis == "z" and line >= minX - 2 and line <= maxX + 2 then
				table.insert(gaps, { minZ - 1, maxZ + 1 })
			end
		end
		-- Входы в пещеры: туннель уходит за край зоны, и сплошная стена закрывала его (так был недоступен Mossy Grotto).
		local cave = area.cave
		if cave then
			local points = table.clone(cave.path)
			table.insert(points, cave.hall)
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				local from, to = if axis == "x" then a.Z else a.X, if axis == "x" then b.Z else b.X
				if (line - from) * (line - to) <= 0 and from ~= to then
					local at = a:Lerp(b, (line - from) / (to - from))
					local mid = if axis == "x" then at.X else at.Z
					table.insert(gaps, { mid - cave.tunnelRadius - 1, mid + cave.tunnelRadius + 1 })
				end
			end
		end
	end
	return gaps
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
local inBossArena: (Vector3) -> boolean
local function roomForTree(position: Vector3, scale: number): boolean
	if inBossArena(position) then
		return false
	end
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

-- Арены боссов (PROMPT 05c): без деревьев, кустов и брёвен — босс прятался в кроне.
local BOSS_ARENAS: { { center: Vector3, radius: number } } = {}
for _, def in Bosses.list do
	local area = WorldAreas.byId[def.area]
	if area then
		table.insert(BOSS_ARENAS, { center = Vector3.new(area.center.X, 0, area.center.Z), radius = def.arenaRadius + 8 })
	end
end
function inBossArena(point: Vector3): boolean
	for _, arena in BOSS_ARENAS do
		if (Vector3.new(point.X, 0, point.Z) - arena.center).Magnitude < arena.radius then
			return true
		end
	end
	return false
end

-- Случайные точки в прямоугольнике; skip(point) → true, чтобы пропустить.
local function scatter(minX: number, maxX: number, minZ: number, maxZ: number, count: number, fn: (Vector3) -> (), skip: ((Vector3) -> boolean)?)
	local placed, attempts = 0, 0
	while placed < count and attempts < count * 6 do
		attempts += 1
		local point = Vector3.new(random:NextNumber(minX, maxX), 0, random:NextNumber(minZ, maxZ))
		if (skip == nil or not skip(point)) and not inBossArena(point) then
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
	local cove = AREAS.sunset_cove.corridor :: { number }
	wallAlongX(WORLD_HALF + 1, -WORLD_HALF, WORLD_HALF, { { cove[1] - 1, cove[2] + 1 } })
	-- Западная стена — с проходом к перевалу Frostveil (PROMPT 05).
	wallAlongZ(-WORLD_HALF - 1, -WORLD_HALF, FROST_GATE_Z - GATE_HALF, corridorGaps("z", -WORLD_HALF - 1))
	local northLen = WORLD_HALF - FROST_GATE_Z - GATE_HALF
	wall(Vector3.new(-WORLD_HALF - 1, 100, WORLD_HALF - northLen / 2), Vector3.new(2, 200, northLen))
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
			elseif theme == "frost" then
				-- Ледяные друзы вместо жерл с огнём.
				local ground = onGround(spot.Position)
				for _ = 1, 3 do
					local h = random:NextNumber(1.6, 4)
					deco({ Name = "GateIce", Size = Vector3.new(h * 0.3, h, h * 0.3), CFrame = CFrame.new(ground + Vector3.new(random:NextNumber(-1, 1), h * 0.35, random:NextNumber(-1, 1))) * CFrame.Angles(random:NextNumber(-0.35, 0.35), random:NextNumber(0, 3), random:NextNumber(-0.35, 0.35)), Color = glow, Material = M.Glass, Transparency = 0.2 }).CastShadow = false
				end
			else
				emberVent(spot.Position)
			end
		end
		local bushAt = frame * CFrame.new(side * (R - 7), 0, random:NextNumber(14, 22))
		if theme == "gloom" then
			placeAsset("Bush", bushAt.Position, 1.3, "none", GLOOM_HUE)
		elseif theme ~= "frost" then
			placeAsset("DryBush", bushAt.Position, 1.6, "none")
		end
	end
end

local function buildGloomwood()
	local center = (GLOOM_MIN + GLOOM_MAX) / 2
	-- Юг: проход к Lantern Hollow; запад: к Whisperbog.
	wallAlongX(GLOOM_MIN.Z - 1, GLOOM_MIN.X, GLOOM_MAX.X, corridorGaps("x", GLOOM_MIN.Z - 1))
	wallAlongZ(GLOOM_MIN.X - 1, GLOOM_MIN.Z, GLOOM_MAX.Z, corridorGaps("z", GLOOM_MIN.X - 1))
	wallAlongZ(GLOOM_MAX.X + 1, GLOOM_MIN.Z, GLOOM_MAX.Z, corridorGaps("z", GLOOM_MAX.X + 1))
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
	-- Юг: проход к Obsidian Shelf; север: к Kiln Crown.
	wallAlongX(EMBER_MIN.Z - 1, EMBER_MIN.X, EMBER_MAX.X, corridorGaps("x", EMBER_MIN.Z - 1))
	wallAlongX(EMBER_MAX.Z + 1, EMBER_MIN.X, EMBER_MAX.X, corridorGaps("x", EMBER_MAX.Z + 1))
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

-- ===== Frostveil (PROMPT 05) =====

-- Заснеженная сосна: модель пака (хвоя приглушённо-сизая) и снежные шапки по ярусам; без пака — ярусы из эллипсоидов.
local SNOW_WHITE = Color3.fromHex("F4F8FF")
local function snowPine(position: Vector3, scale: number)
	if not roomForTree(position, scale * 0.8) then
		return
	end
	local model = placeAsset("TallPine", position, scale * random:NextNumber(0.9, 1.25), "trunk", { 0.42, 0.42, 0.5 })
	if model then
		local box, size = model:GetBoundingBox()
		local top = box.Position.Y + size.Y / 2
		local width = math.min(size.X, size.Z)
		for i, k in { 0.2, 0.45, 0.7 } do
			local cap = blob("SnowCap", Vector3.new(box.Position.X, top - size.Y * k * 0.8, box.Position.Z), Vector3.new(width * (0.25 + k * 0.45), size.Y * 0.07, width * (0.25 + k * 0.45)), SNOW_WHITE, M.Snow)
			cap.CastShadow = i == 3
		end
		return
	end
	local base = onGround(position)
	cylinder("Trunk", base - Vector3.new(0, 0.5, 0), 4 * scale, 1.2 * scale, PALETTE.trunk[2], M.Wood).CanCollide = true
	for i = 0, 3 do
		local w = (9 - i * 2) * scale
		local y = (4 + i * 4) * scale
		blob("Needles", base + Vector3.new(0, y, 0), Vector3.new(w, 4 * scale, w), Color3.fromHex("2F6B57"), M.LeafyGrass)
		blob("SnowCap", base + Vector3.new(0, y + 1.6 * scale, 0), Vector3.new(w * 0.8, 1.6 * scale, w * 0.8), SNOW_WHITE, M.Snow).CastShadow = false
	end
end

-- Ледяной шпиль: стеклянный кристалл со светящейся сердцевиной.
local function iceSpire(base: Vector3, height: number, width: number, tilt: number)
	local rotation = CFrame.Angles(random:NextNumber(-tilt, tilt), random:NextNumber(0, math.pi), random:NextNumber(-tilt, tilt))
	local cf = CFrame.new(base + Vector3.new(0, height * 0.42, 0)) * rotation
	local outer = part({ Name = "IceSpire", Size = Vector3.new(width, height, width), CFrame = cf, Color = Color3.fromHex("BDEBFF"), Material = M.Glass, Transparency = 0.3, Reflectance = 0.2 }, decor)
	outer.CanQuery = false
	local core = deco({ Name = "IceCore", Size = Vector3.new(width * 0.35, height * 0.85, width * 0.35), CFrame = cf, Color = Color3.fromHex("8FE3FF"), Material = M.Neon, Transparency = 0.35 })
	core.CastShadow = false
	local tip = deco({ Name = "IceTip", Size = Vector3.new(width * 0.7, width * 0.7, width * 0.7), CFrame = cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color = Color3.fromHex("E6F8FF"), Material = M.Glass, Transparency = 0.25 })
	tip.CastShadow = false
end

-- Снеговик: три снежных шара, нос-морковка, глаза-угольки, шарф.
local function snowman(position: Vector3, yaw: number)
	local base = onGround(position)
	local frame = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local radii = { 2.6, 1.9, 1.35 }
	local y = 0
	for i, r in radii do
		y += r * (if i == 1 then 0.8 else 1.55)
		local ball = blob("Snowball", (frame * CFrame.new(0, y, 0)).Position, Vector3.one * r * 2, SNOW_WHITE, M.Snow)
		ball.CanCollide = i == 1
	end
	local head = frame * CFrame.new(0, y, 0)
	part({ Name = "Carrot", Size = Vector3.new(0.4, 0.4, 1.6), CFrame = head * CFrame.new(0, 0, -1.9), Color = Color3.fromHex("FF8A2A"), CanCollide = false }, decor)
	for _, side in { -1, 1 } do
		blob("Coal", (head * CFrame.new(side * 0.5, 0.45, -1.2)).Position, Vector3.one * 0.38, Color3.fromHex("2A2430"))
	end
	part({ Name = "Scarf", Size = Vector3.new(3.4, 0.6, 3.4), CFrame = frame * CFrame.new(0, y - 1.3, 0), Color = Color3.fromHex("E8584A"), Material = M.Fabric, CanCollide = false }, decor).Shape = Enum.PartType.Cylinder
end

local function buildFrostveil()
	local center = (FROST_MIN + FROST_MAX) / 2
	local width = FROST_MAX.X - FROST_MIN.X
	local depth = FROST_MAX.Z - FROST_MIN.Z
	wallAlongX(FROST_MIN.Z - 1, FROST_MIN.X, FROST_MAX.X, { { -661, -631 } }) -- проём к Everwinter
	wall(Vector3.new(center.X, 100, FROST_MAX.Z + 1), Vector3.new(width, 200, 2))
	wall(Vector3.new(FROST_MIN.X - 1, 100, center.Z), Vector3.new(2, 200, depth))
	-- Восточная стенка долины — с проходом перевала.
	local southLen = FROST_GATE_Z - GATE_HALF - FROST_MIN.Z
	wall(Vector3.new(FROST_MAX.X + 1, 100, FROST_MIN.Z + southLen / 2), Vector3.new(2, 200, southLen))
	local northLen = FROST_MAX.Z - FROST_GATE_Z - GATE_HALF
	wall(Vector3.new(FROST_MAX.X + 1, 100, FROST_MAX.Z - northLen / 2), Vector3.new(2, 200, northLen))
	for _, dz in { -GATE_HALF - 1, GATE_HALF + 1 } do
		wall(Vector3.new(-430, 100, FROST_GATE_Z + dz), Vector3.new(100, 200, 2)) -- стенки перевала
	end
	zoneVolume("frostveil", center, width - 20, depth - 20)

	local frostBlue = Color3.fromHex("8FE3FF")
	local gate = part({
		Name = "FrostveilGate",
		Size = Vector3.new(2, 20, GATE_HALF * 2),
		Position = Vector3.new(FROST_GATE_X, 10, FROST_GATE_Z),
		Color = frostBlue,
		Material = M.ForceField,
		Transparency = 0.2,
	}, world)
	gate:SetAttribute("RequiresUpgrade", "gate_frostveil")
	CollectionService:AddTag(gate, Tags.GATE)
	gateway(Vector3.new(FROST_GATE_X, 0, FROST_GATE_Z), math.pi / 2, frostBlue, "frost")
	sign("Frostveil Pass — buy in Shop", Vector3.new(FROST_GATE_X + 30, 0, FROST_GATE_Z - GATE_HALF - 10), world)
	sign("To Frostveil", Vector3.new(-300, 0, 166), world)

	-- Glassmere: трещинки и вмёрзшие камешки на льду, камыш по берегу.
	for _ = 1, 10 do
		local a = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(4, FROST_LAKE_R - 4)
		local at = FROST_LAKE + Vector3.new(math.cos(a) * r, 0.42, math.sin(a) * r)
		local crack = deco({ Name = "IceCrack", Size = Vector3.new(random:NextNumber(4, 9), 0.05, 0.25), CFrame = CFrame.new(at) * CFrame.Angles(0, random:NextNumber(0, math.pi), 0), Color = Color3.fromHex("E8F9FF"), Material = M.Neon, Transparency = 0.5 })
		crack.CastShadow = false
	end
	for i = 1, 18 do
		local a = i / 18 * math.pi * 2 + random:NextNumber(-0.1, 0.1)
		local at = onGround(FROST_LAKE + Vector3.new(math.cos(a), 0, math.sin(a)) * (FROST_LAKE_R + random:NextNumber(2, 6)))
		for _ = 1, 3 do
			local h = random:NextNumber(2, 4)
			deco({ Name = "FrozenReed", Size = Vector3.new(0.25, h, 0.25), CFrame = CFrame.new(at + Vector3.new(random:NextNumber(-1, 1), h / 2, random:NextNumber(-1, 1))) * CFrame.Angles(random:NextNumber(-0.2, 0.2), 0, random:NextNumber(-0.2, 0.2)), Color = Color3.fromHex("B8A77A") }).CastShadow = false
		end
	end

	-- Steamwell Springs: пар, тёплый свет, камни.
	for _, pool in FROST_SPRINGS do
		local water = Vector3.new(pool.X, 0.4, pool.Z)
		local steam = deco({ Name = "Steam", Size = Vector3.new(1, 1, 1), Position = water, Transparency = 1 })
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromHex("F4F8FF")
		smoke.Opacity = 0.18
		smoke.RiseVelocity = 3
		smoke.Size = pool.Y * 1.4
		smoke.Parent = steam
		light(steam, Color3.fromHex("FFC9A8"), pool.Y * 3, 0.6)
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2 + random:NextNumber(-0.3, 0.3)
			boulder(Vector3.new(pool.X + math.cos(a) * (pool.Y + 2.5), 0, pool.Z + math.sin(a) * (pool.Y + 2.5)), M.Rock)
		end
	end

	-- Aurora Ridge: сияние — волнистые ленты-Beam с градиентом (низ мятный, верх сиреневый, края тают).
	local skyAnchor = deco({ Name = "AuroraAnchor", Size = Vector3.one, Position = FROST_AURORA + Vector3.new(0, 80, 0), Transparency = 1 })
	for i = 0, 4 do
		-- Прямые ленты с севера на юг, слоями по высоте и чуть веером: без изгибов (изогнутый Beam давал складку-линию).
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(i * 12 - 24, i * 7, -100)
		a0.Parent = skyAnchor
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(-(i * 9) + 18, i * 7 + 10, 100)
		a1.Parent = skyAnchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Width0 = 16 + i * 3
		beam.Width1 = 24 + i * 2
		beam.Segments = 20
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("7DFFC4")),
			ColorSequenceKeypoint.new(0.5, if i % 2 == 0 then Color3.fromHex("9AF7FF") else Color3.fromHex("B48CFF")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("7DFFC4")),
		})
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.68),
			NumberSequenceKeypoint.new(0.7, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = skyAnchor
	end
	for _ = 1, 6 do
		local a = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(6, 24)
		iceSpire(onGround(FROST_AURORA + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)), random:NextNumber(3, 6), random:NextNumber(1, 1.8), 0.35)
	end

	-- Icicle Spires: роща высоких ледяных шпилей.
	for _ = 1, 16 do
		local a = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(3, 22)
		iceSpire(onGround(FROST_SPIRES + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)), random:NextNumber(7, 18), random:NextNumber(1.8, 3.4), 0.25)
	end

	-- Polar Peak: маяк-звезда и каменная пирамидка на макушке.
	local summit = onGround(FROST_PEAK)
	local star = blob("PolarStar", summit + Vector3.new(0, 7, 0), Vector3.one * 2.6, Color3.fromHex("CFF1FF"), M.Neon)
	star.CastShadow = false
	light(star, Color3.fromHex("BFE8FF"), 40, 2)
	for i = 1, 4 do
		blob("Cairn", summit + Vector3.new(3, i * 0.9 - 0.3, 3), Vector3.new(2.6 - i * 0.45, 1, 2.2 - i * 0.35), Color3.fromHex("9AA3B0"), M.Slate).CanCollide = true
	end

	-- Снеговики у тропы.
	snowman(Vector3.new(-490, 0, 196), math.rad(-90))
	snowman(Vector3.new(-600, 0, 164), math.rad(-60))
	snowman(Vector3.new(-548, 0, 128), math.rad(150))

	local function busy(point: Vector3): boolean
		if pathDistance(point) < 8 or playableDistance(point.X, point.Z) < 8 then
			return true
		end
		for _, c in { FROST_LAKE, FROST_AURORA, FROST_PEAK, FROST_SPIRES } do
			if (point - c).Magnitude < 40 then
				return true
			end
		end
		return (point - Vector3.new(-538, 0, 304)).Magnitude < 30
	end
	local margin = 8
	-- Бор на западе гуще, по долине — одиночные сосны.
	scatter(-784 + margin, -640, FROST_MIN.Z + margin, 200, 46, function(position)
		snowPine(position, random:NextNumber(0.9, 1.5))
	end, busy)
	scatter(FROST_MIN.X + margin, FROST_MAX.X - margin, FROST_MIN.Z + margin, FROST_MAX.Z - margin, 34, function(position)
		snowPine(position, random:NextNumber(0.8, 1.3))
	end, busy)
	scatter(FROST_MIN.X + margin, FROST_MAX.X - margin, FROST_MIN.Z + margin, FROST_MAX.Z - margin, 24, function(position)
		boulder(position, M.Snow) -- сугробы-холмики
	end, busy)
	scatter(FROST_MIN.X + margin, FROST_MAX.X - margin, FROST_MIN.Z + margin, FROST_MAX.Z - margin, 16, function(position)
		boulder(position, M.Rock)
	end, busy)
	scatter(FROST_MIN.X + margin, FROST_MAX.X - margin, FROST_MIN.Z + margin, FROST_MAX.Z - margin, 18, function(position)
		iceSpire(onGround(position), random:NextNumber(2, 4), random:NextNumber(0.8, 1.4), 0.5)
	end, busy)
end

-- Everwinter (PROMPT 09): стены, врата за перерождение, камни-порталы, декор (Assets/Everwinter).
local waystones: { [string]: Vector3 } = {}
local function waystone(id: string, position: Vector3, yaw: number)
	local base = onGround(position)
	local frame = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local glow = Color3.fromHex("8FF3FF")
	cylinder("WaystoneStep", base - Vector3.new(0, 0.4, 0), 0.9, 11, Color3.fromHex("6D74A6"), M.Slate, world)
	local stone = part({ Name = `Waystone_{id}`, Size = Vector3.new(4.4, 9, 1.8), CFrame = frame * CFrame.new(0, 4.6, 0) * CFrame.Angles(math.rad(-3), 0, math.rad(2)), Color = Color3.fromHex("4A4E7E"), Material = M.Slate }, world)
	for i, row in { 6.6, 5.2, 3.8, 2.4 } do
		deco({ Name = "WaystoneRune", Size = Vector3.new(if i % 2 == 0 then 1.1 else 2.2, 0.28, 0.2), CFrame = frame * CFrame.new((i % 3 - 1) * 0.5, row, 0.98) * CFrame.Angles(0, 0, math.rad(i * 37)), Color = glow, Material = M.Neon })
	end
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local ice = deco({ Name = "GateIce", Size = Vector3.new(0.8, 2.6, 0.8), CFrame = CFrame.new(base + Vector3.new(math.cos(a) * 4.6, 0.9, math.sin(a) * 4.6)) * CFrame.Angles(math.sin(a) * 0.4, 0, -math.cos(a) * 0.4), Color = glow, Material = M.Glass, Transparency = 0.2 })
		ice.CastShadow = false
	end
	local l = Instance.new("PointLight")
	l.Color = glow
	l.Range = 20
	l.Brightness = 1.2
	l.Parent = stone
	stone:SetAttribute("Waystone", id)
	waystones[id] = (frame * CFrame.new(0, 0, 8)).Position
end

local function buildEverwinter()
	local rect = AREAS.everwinter_vale.rect :: { number }
	local corridor = AREAS.everwinter_vale.corridor :: { number }
	local glow = Color3.fromHex("8FF3FF")
	wallAlongX(rect[4] + 1, rect[1], rect[2], corridorGaps("x", rect[4] + 1))
	wallAlongX(rect[3] - 1, rect[1], rect[2], {})
	wallAlongZ(rect[1] - 1, rect[3], rect[4], {})
	wallAlongZ(rect[2] + 1, rect[3], rect[4], corridorGaps("z", rect[2] + 1))
	for _, x in { corridor[1] - 1, corridor[2] + 1 } do
		wall(Vector3.new(x, 100, -14), Vector3.new(2, 200, 112)) -- стенки ущелья
	end
	zoneVolume("everwinter", Vector3.new((rect[1] + rect[2]) / 2, 0, (rect[3] + rect[4]) / 2), rect[2] - rect[1] - 16, rect[4] - rect[3] - 16)

	local at = Everwinter.GATE
	local gate = part({ Name = "EverwinterGate", Size = Vector3.new(GATE_HALF * 2, 24, 2), Position = at + Vector3.new(0, 10, 0), Color = glow, Material = M.ForceField, Transparency = 0.2 }, world)
	gate:SetAttribute("RequiresZone", "everwinter")
	CollectionService:AddTag(gate, Tags.GATE)
	gateway(at, 0, glow, "frost")
	sign("Everwinter — opens after a Rebirth", at + Vector3.new(24, 0, 34), world)
	sign("To Everwinter", Vector3.new(-622, 0, 112), world)

	waystone("hub", Vector3.new(34, 0, 30), math.rad(-132))
	waystone("everwinter", Everwinter.ARRIVAL + Vector3.new(20, 0, -14), math.rad(-60))

	Everwinter.build({
		world = world, decor = decor, random = random, part = part, deco = deco, blob = blob, cylinder = cylinder, light = light,
		onGround = onGround, scatter = scatter, pathDistance = pathDistance, playableDistance = playableDistance,
		roomForTree = roomForTree, sign = sign,
		caveFloor = function(id: string): number
			return MapService:CaveFloor(id) or 0
		end,
	})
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
		workspace.Terrain:FillCylinder(CFrame.new(base - Vector3.new(0, 1, 0)), 2, radius + 2, M.CrackedLava) -- берег: остывшая корка с трещинами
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

-- ===== Новые участки (PROMPT 03, Config/WorldAreas, WORLD_EXPANSION.md) =====

local function plank(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): Part
	local p = deco({ Name = name, Size = size, CFrame = cframe, Color = color, Material = material or M.WoodPlanks })
	if collide then
		p.CanCollide = true
		p.CanQuery = true
	end
	return p
end

local function curtain(name: string, center: Vector3, width: number, height: number, alongX: boolean, color: Color3)
	-- Завеса лиан/листвы над проходом: проходима, но прячет его от случайного взгляда.
	for i = 0, math.floor(width / 1.4) do
		local offset = -width / 2 + i * 1.4 + random:NextNumber(-0.3, 0.3)
		local length = height * random:NextNumber(0.65, 1)
		local top = center + Vector3.new(0, height, 0)
		local at = top + (if alongX then Vector3.new(offset, -length / 2, random:NextNumber(-0.6, 0.6)) else Vector3.new(random:NextNumber(-0.6, 0.6), -length / 2, offset))
		local vine = deco({ Name = name, Size = Vector3.new(0.35, length, 0.35), CFrame = CFrame.new(at) * CFrame.Angles(0, random:NextNumber(0, math.pi), random:NextNumber(-0.06, 0.06)), Color = color:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.25)), Material = M.LeafyGrass })
		vine.CastShadow = false
		if random:NextNumber() < 0.5 then
			blob("Leaf", at + Vector3.new(0, random:NextNumber(-length / 3, length / 3), 0), Vector3.new(1.1, 0.5, 1.1), color, M.LeafyGrass)
		end
	end
end

local function deadTree(position: Vector3, color: Color3, scale: number)
	local base = onGround(position)
	local height = random:NextNumber(9, 14) * scale
	local trunk = cylinder("DeadTrunk", base - Vector3.new(0, 0.5, 0), height, 1.3 * scale, color, M.Wood)
	trunk.CanCollide = true
	for _ = 1, random:NextInteger(2, 4) do
		local y = random:NextNumber(0.45, 0.9) * height
		local yaw = random:NextNumber(0, math.pi * 2)
		local length = random:NextNumber(3, 5) * scale
		local dir = Vector3.new(math.cos(yaw), 0.55, math.sin(yaw)).Unit
		local mid = base + Vector3.new(0, y, 0) + dir * length / 2
		deco({ Name = "Branch", Size = Vector3.new(0.45 * scale, length, 0.45 * scale), CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(math.rad(90), 0, 0), Color = color, Material = M.Wood })
	end
end

local function bogLight(position: Vector3, color: Color3)
	local orb = blob("BogLight", position, Vector3.one * 0.9, color, M.Neon)
	orb.CastShadow = false
	light(orb, color, 12, 1.2)
end

local function buildMeadowExpansion()
	-- Sunset Cove: завеса кустов у щели в скалах, обломки лодки, коряги, ракушки, руины смотровой.
	local cove = AREAS.sunset_cove
	for i = 0, 5 do
		bush(Vector3.new(-62 + i * 2.8, 0, 394 + random:NextNumber(-1.5, 1.5)), PALETTE.leaves)
	end
	sign("Sunset Cove", Vector3.new(-40, 0, 438), world)
	do
		local at = onGround(Vector3.new(-84, 0, 476)) + Vector3.new(0, 0.6, 0)
		local frame = CFrame.new(at) * CFrame.Angles(0, math.rad(-20), math.rad(12))
		local wood = Color3.fromHex("8A6A4A")
		plank("Keel", Vector3.new(14, 0.8, 1.2), frame, wood:Lerp(Color3.new(0, 0, 0), 0.2), M.Wood, true)
		for _, side in { -1, 1 } do
			plank("Hull", Vector3.new(13, 2.6, 0.5), frame * CFrame.new(0, 1.1, side * 2.2) * CFrame.Angles(side * math.rad(18), 0, 0), wood, M.WoodPlanks, true)
		end
		plank("Stern", Vector3.new(0.5, 2.4, 4.4), frame * CFrame.new(6.5, 1.1, 0), wood, M.WoodPlanks, true)
		plank("Mast", Vector3.new(0.6, 9, 0.6), frame * CFrame.new(-1, 4.5, 0) * CFrame.Angles(0, 0, math.rad(-28)), wood, M.Wood)
		local sail = plank("TornSail", Vector3.new(4.5, 5, 0.1), frame * CFrame.new(-3.2, 5.5, 0.4) * CFrame.Angles(0, 0, math.rad(-28)), Color3.fromHex("E8DCC4"), M.Fabric)
		sail.Transparency = 0.05
	end
	for _ = 1, 9 do
		local x, z = random:NextNumber(-140, 50), random:NextNumber(440, 470)
		local base = onGround(Vector3.new(x, 0, z))
		if base.Y > 0.2 then
			if random:NextNumber() < 0.5 then
				local yaw = random:NextNumber(0, math.pi)
				plank("Driftwood", Vector3.new(random:NextNumber(4, 7), 0.8, 0.8), CFrame.new(base + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, yaw, math.rad(6)), Color3.fromHex("B9A68C"), M.Wood)
			else
				blob("Shell", base + Vector3.new(0, 0.2, 0), Vector3.new(0.9, 0.4, 0.8), pick({ Color3.fromHex("FFC1CC"), Color3.fromHex("FFE6B8"), Color3.fromHex("F7F2E8") }), M.SmoothPlastic)
			end
		end
	end
	-- Каменная арка у Starlit Coffer и обломок смотровой башни.
	do
		local base = onGround(Vector3.new(-126, 0, 448))
		for _, side in { -1, 1 } do
			cylinder("ArchPillar", base + Vector3.new(side * 5, -0.5, -3), 9, 2.2, Color3.fromHex("B9B0A0"), M.Cobblestone).CanCollide = true
		end
		part({ Name = "ArchTop", Size = Vector3.new(13, 1.8, 2.6), CFrame = CFrame.new(base + Vector3.new(0, 8.8, -3)), Color = Color3.fromHex("B9B0A0"), Material = M.Cobblestone }, decor)
		local tower = onGround(Vector3.new(30, 0, 446))
		cylinder("LookoutRuin", tower - Vector3.new(0, 0.5, 0), 11, 6, Color3.fromHex("C9BFAE"), M.Cobblestone).CanCollide = true
	end
	-- Море за пляжем: невидимые стенки, чтобы не уплыть за край мира.
	wall(Vector3.new(-45, 10, 550), Vector3.new(240, 60, 4))
	wall(Vector3.new(-152, 10, 515), Vector3.new(4, 60, 80))
	wall(Vector3.new(62, 10, 515), Vector3.new(4, 60, 80))
	zoneVolume("mossmeadow", Vector3.new(cove.center.X, 0, 450), 190, 40)

	-- Mossy Grotto: водопад-завеса у входа, светящийся мох и кристаллы в зале.
	local grotto = AREAS.mossy_grotto
	local cave = grotto.cave :: WorldAreas.Cave
	do
		local mouth = cave.path[1] + Vector3.new(4, 0, 0)
		local fall = deco({ Name = "Waterfall", Size = Vector3.new(1.2, 16, 14), CFrame = CFrame.new(mouth + Vector3.new(0, 6, 0)), Color = Color3.fromHex("9FD8FF"), Material = M.Glass, Transparency = 0.45 })
		fall.CastShadow = false
		local mist = Instance.new("ParticleEmitter")
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.Rate = 12
		mist.Lifetime = NumberRange.new(1.5, 2.5)
		mist.Speed = NumberRange.new(1, 3)
		mist.Size = NumberSequence.new(4)
		mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.75), NumberSequenceKeypoint.new(1, 1) })
		mist.Color = ColorSequence.new(Color3.fromHex("EAF7FF"))
		mist.EmissionDirection = Enum.NormalId.Bottom
		mist.Parent = fall
		local hall = cave.hall
		local floorY = hall.Y - cave.hallRadius * 0.45
		for i = 1, 9 do
			local angle = i / 9 * math.pi * 2
			local r = cave.hallRadius * random:NextNumber(0.55, 0.85)
			local spot = Vector3.new(hall.X + math.cos(angle) * r, floorY, hall.Z + math.sin(angle) * r)
			if i % 3 == 0 then
				crystal(spot, random:NextNumber(2, 4), 0.9, Color3.fromHex("8FE8FF"), 0.3)
			else
				local moss = blob("GlowMoss", spot + Vector3.new(0, 0.2, 0), Vector3.new(3, 0.6, 3), Color3.fromHex("9CFF7A"), M.Neon)
				moss.Transparency = 0.35
				moss.CastShadow = false
			end
		end
		local lamp = deco({ Name = "GrottoGlow", Size = Vector3.one, Position = hall + Vector3.new(0, 2, 0), Transparency = 1 })
		light(lamp, Color3.fromHex("A8FFD8"), 26, 1.6)
	end

	-- Windy Bluffs: каменная пирамида-маяк, флажок, деревца на вершине.
	local bluffs = AREAS.windy_bluffs
	do
		local top = onGround(bluffs.center)
		for i = 0, 3 do
			local size = 4 - i * 0.8
			blob("Cairn", top + Vector3.new(0, 1 + i * size * 0.75, 0), Vector3.new(size * 1.3, size * 0.9, size * 1.2), Color3.fromHex("A9A39A"), M.Slate)
		end
		local pole = onGround(bluffs.center + Vector3.new(8, 0, 6))
		cylinder("FlagPole", pole, 12, 0.4, COLORS.woodDark, M.Wood)
		deco({ Name = "Flag", Size = Vector3.new(4, 2.4, 0.1), Position = pole + Vector3.new(2.2, 10.6, 0), Color = Color3.fromHex("E8584A"), Material = M.Fabric })
		for _ = 1, 4 do
			local angle = random:NextNumber(0, math.pi * 2)
			tree(bluffs.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(18, 32), PALETTE.leaves, 0.8)
		end
		placeAsset("StoneBench", bluffs.center + Vector3.new(-10, 0, 12), 1, "all", nil, math.rad(225))
	end

	-- Bramble Hollow: кольцо колючих кустов с проходом на восток, поваленное бревно.
	local hollow = AREAS.bramble_hollow
	for i = 0, 17 do
		local angle = i / 18 * math.pi * 2
		if math.abs(math.cos(angle) - 1) > 0.15 then -- проход на восток
			local at = hollow.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (hollow.radius + 4)
			if not placeAsset("DryBush", at, random:NextNumber(1.4, 2), "none") then
				bush(at, { Color3.fromHex("5E6B3A"), Color3.fromHex("4E5A30") })
			end
		end
	end
	do
		local base = onGround(hollow.center + Vector3.new(-14, 0, 18))
		cylinder("FallenLog", base + Vector3.new(0, 1.2, 0), 14, 2.4, Color3.fromHex("6B4A33"), M.Wood).CFrame = CFrame.new(base + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, math.rad(30), 0)
	end
	sign("Bramble Hollow", hollow.center + Vector3.new(hollow.radius + 10, 0, 0), world)

	-- Fairy Ring и полое бревно с сундуком в восточном лесу.
	do
		local center = Vector3.new(378, 0, -118)
		for i = 0, 9 do
			local angle = i / 10 * math.pi * 2
			local base = onGround(center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 6)
			cylinder("RingStem", base, 0.9, 0.45, COLORS.cream, M.SmoothPlastic).CanCollide = false
			blob("RingCap", base + Vector3.new(0, 0.95, 0), Vector3.new(1.5, 0.7, 1.5), Color3.fromHex("E8584A"), M.SmoothPlastic)
		end
		local logBase = onGround(Vector3.new(362, 0, 58))
		local log = cylinder("HollowLog", logBase, 10, 4.6, Color3.fromHex("7A5236"), M.Wood)
		log.CFrame = CFrame.new(logBase + Vector3.new(0, 2.3, 0)) * CFrame.Angles(0, math.rad(20), 0)
		log.Transparency = 0.0
		log.CanCollide = false
	end
end

local function buildGloomExpansion()
	local purpleWood = Color3.fromHex("3E2F52")
	-- Завеса лиан на входе в Whisperbog.
	curtain("BogVine", onGround(Vector3.new(-160, 0, -560)), 15, 11, false, Color3.fromHex("4A6B3A"))
	local bog = AREAS.whisperbog
	local rect = bog.rect :: { number }
	for _ = 1, 26 do
		local x, z = random:NextNumber(rect[1] + 10, rect[2] - 6), random:NextNumber(rect[3] + 10, rect[4] - 10)
		local roll = random:NextNumber()
		if roll < 0.3 then
			deadTree(Vector3.new(x, 0, z), purpleWood, random:NextNumber(0.8, 1.3))
		elseif roll < 0.65 then
			for _ = 1, 5 do
				local base = onGround(Vector3.new(x + random:NextNumber(-2, 2), 0, z + random:NextNumber(-2, 2)))
				cylinder("Reed", base - Vector3.new(0, 0.3, 0), random:NextNumber(2.5, 4.5), 0.25, Color3.fromHex("6E8F5A"), M.Grass).CanCollide = false
			end
		else
			bogLight(onGround(Vector3.new(x, 0, z)) + Vector3.new(0, random:NextNumber(2.5, 5), 0), pick({ Color3.fromHex("9FFFD0"), Color3.fromHex("C9A4FF") }))
		end
	end
	-- Sunken Shrine: наклонённые колонны и светящаяся плита.
	do
		local base = onGround(Vector3.new(-300, 0, -664))
		for i = 0, 3 do
			local angle = i / 4 * math.pi * 2 + 0.4
			local pillar = cylinder("ShrinePillar", base + Vector3.new(math.cos(angle) * 6, -1, math.sin(angle) * 6), random:NextNumber(5, 8), 1.6, Color3.fromHex("6E6A8C"), M.Slate)
			pillar.CFrame = pillar.CFrame * CFrame.Angles(random:NextNumber(-0.18, 0.18), 0, random:NextNumber(-0.18, 0.18))
			pillar.CanCollide = true
		end
		local slab = deco({ Name = "ShrineSlab", Size = Vector3.new(5, 0.6, 5), CFrame = CFrame.new(base + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0.3, 0.06), Color = Color3.fromHex("9FFFD0"), Material = M.Neon, Transparency = 0.2 })
		light(slab, Color3.fromHex("9FFFD0"), 16, 1.5)
	end
	zoneVolume("gloomwood", bog.center, rect[2] - rect[1] - 16, rect[4] - rect[3] - 16)

	-- Lantern Hollow: кольцо стоячих камней с фонарями, табличка у прохода.
	local hollow = AREAS.matriarch_hollow
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		local at = hollow.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 46
		local base = onGround(at)
		local stone = part({ Name = "OldStone", Size = Vector3.new(3, random:NextNumber(7, 10), 2), CFrame = CFrame.lookAt(base + Vector3.new(0, 3.5, 0), hollow.center + Vector3.new(0, base.Y + 3.5, 0)), Color = Color3.fromHex("5A5478"), Material = M.Slate }, decor)
		stone.CanCollide = true
		if i % 2 == 0 then
			local lamp = blob("StoneLantern", base + Vector3.new(0, stone.Size.Y + 0.6, 0), Vector3.new(1.4, 1.8, 1.4), Color3.fromHex("FFD58A"), M.Neon)
			lamp.CastShadow = false
			light(lamp, Color3.fromHex("FFD58A"), 14, 1.2)
		end
	end
	sign("Lantern Hollow", Vector3.new(0, 0, -726), world)
	zoneVolume("gloomwood", hollow.center, 120, 64)

	-- Root Den: светящиеся корни и грибы в норе.
	local den = AREAS.root_den
	local denCave = den.cave :: WorldAreas.Cave
	do
		local floorY = denCave.hall.Y - denCave.hallRadius * 0.45
		for i = 1, 7 do
			local angle = i / 7 * math.pi * 2
			local spot = Vector3.new(denCave.hall.X + math.cos(angle) * 7, floorY, denCave.hall.Z + math.sin(angle) * 7)
			local root = deco({ Name = "GlowRoot", Size = Vector3.new(0.8, 0.8, 7), CFrame = CFrame.lookAt(spot + Vector3.new(0, 2, 0), denCave.hall + Vector3.new(0, 5, 0)), Color = Color3.fromHex("C9A4FF"), Material = M.Neon, Transparency = 0.3 })
			root.CastShadow = false
		end
		local lamp = deco({ Name = "DenGlow", Size = Vector3.one, Position = denCave.hall, Transparency = 1 })
		light(lamp, Color3.fromHex("C9A4FF"), 20, 1.4)
	end
end

local function buildEmberExpansion()
	-- Обсидиановая арка над проходом на Obsidian Shelf.
	local shelf = AREAS.obsidian_shelf
	do
		local base = onGround(Vector3.new(608, 0, -178))
		for _, side in { -1, 1 } do
			part({ Name = "ArchLeg", Size = Vector3.new(3, 16, 3), CFrame = CFrame.new(base + Vector3.new(side * 9.5, 7, 0)) * CFrame.Angles(0, 0, math.rad(-side * 6)), Color = Color3.fromHex("221C26"), Material = M.Glass, Reflectance = 0.15 }, decor)
		end
		part({ Name = "ArchTop", Size = Vector3.new(24, 3, 3.4), CFrame = CFrame.new(base + Vector3.new(0, 15, 0)), Color = Color3.fromHex("221C26"), Material = M.Glass, Reflectance = 0.15 }, decor)
		sign("Obsidian Shelf", Vector3.new(624, 0, -190), world)
	end
	local rect = shelf.rect :: { number }
	-- Обсидиановые шпили и стеклянные осколки.
	for _ = 1, 22 do
		local x, z = random:NextNumber(rect[1] + 8, rect[2] - 8), random:NextNumber(rect[3] + 8, rect[4] - 8)
		if Vector3.new(x - shelf.center.X, 0, z - shelf.center.Z).Magnitude > 36 then
			local base = onGround(Vector3.new(x, 0, z))
			local height = random:NextNumber(4, 12)
			local spike = part({ Name = "ObsidianSpike", Size = Vector3.new(random:NextNumber(1.5, 3), height, random:NextNumber(1.5, 3)), CFrame = CFrame.new(base + Vector3.new(0, height * 0.42, 0)) * CFrame.Angles(random:NextNumber(-0.25, 0.25), random:NextNumber(0, math.pi), random:NextNumber(-0.25, 0.25)), Color = Color3.fromHex("2A2232"), Material = M.Glass, Reflectance = 0.2 }, decor)
			spike.CanCollide = true
		end
	end
	-- Гейзеры: пар; некоторые подбрасывают игрока (атрибут Launch — клиент TraversalController/ExplorationController).
	local function geyser(at: Vector3, launch: Vector3?)
		local base = onGround(at)
		local ring = cylinder("GeyserRim", base - Vector3.new(0, 0.3, 0), 0.8, 5, Color3.fromHex("4A3E3A"), M.Slate)
		ring.CanCollide = false
		local pad = deco({ Name = "Geyser", Size = Vector3.new(4, 0.4, 4), Position = base + Vector3.new(0, 0.3, 0), Color = Color3.fromHex("F2EEE8"), Material = M.Neon, Transparency = 0.5 })
		pad.CanTouch = true
		if launch then
			pad:SetAttribute("Launch", launch)
			CollectionService:AddTag(pad, "Geyser")
		end
		local steam = Instance.new("ParticleEmitter")
		steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		steam.Rate = if launch then 18 else 8
		steam.Lifetime = NumberRange.new(1.5, 2.5)
		steam.Speed = NumberRange.new(if launch then 22 else 10, if launch then 30 else 14)
		steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
		steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		steam.Color = ColorSequence.new(Color3.fromHex("F7F4F0"))
		steam.EmissionDirection = Enum.NormalId.Top
		steam.SpreadAngle = Vector2.new(8, 8)
		steam.Parent = pad
	end
	geyser(Vector3.new(686, 0, -258), nil)
	geyser(Vector3.new(700, 0, -280), nil)
	geyser(Vector3.new(560, 0, -270), nil)
	-- Ember Spire: колонна, верх ровно на y = 40; гейзер рядом подбрасывает к вершине.
	do
		local spireAt = Vector3.new(652, 0, -246)
		local ground = groundHeight(spireAt.X, spireAt.Z)
		local height = 40 - ground + 2
		part({ Name = "EmberSpire", Size = Vector3.new(11, height, 11), CFrame = CFrame.new(spireAt.X, ground - 2 + height / 2, spireAt.Z) * CFrame.Angles(0, 0.4, 0), Color = Color3.fromHex("3A2E2C"), Material = M.Basalt }, decor).CanCollide = true
		part({ Name = "SpireCap", Size = Vector3.new(12, 1, 12), CFrame = CFrame.new(spireAt.X, 39.5, spireAt.Z) * CFrame.Angles(0, 0.4, 0), Color = Color3.fromHex("4E3A33"), Material = M.Slate }, decor).CanCollide = true
		local toward = (Vector3.new(spireAt.X, 0, spireAt.Z) - Vector3.new(636, 0, -234)).Unit
		geyser(Vector3.new(636, 0, -234), Vector3.new(0, 128, 0) + toward * 16)
	end
	-- Старая кузница: стены-руины, наковальня, труба.
	do
		local base = onGround(Vector3.new(516, 0, -238))
		local stone = Color3.fromHex("5A4A44")
		part({ Name = "ForgeWall", Size = Vector3.new(14, 6, 1.5), CFrame = CFrame.new(base + Vector3.new(0, 2.5, -7)), Color = stone, Material = M.Brick }, decor)
		part({ Name = "ForgeWall", Size = Vector3.new(1.5, 4, 10), CFrame = CFrame.new(base + Vector3.new(-7, 1.5, -2)), Color = stone, Material = M.Brick }, decor)
		cylinder("Chimney", base + Vector3.new(5, -0.5, -6), 13, 3, stone, M.Brick).CanCollide = true
		part({ Name = "Anvil", Size = Vector3.new(2.6, 1.6, 1.4), CFrame = CFrame.new(base + Vector3.new(1, 1.2, -1)), Color = Color3.fromHex("3A3A40"), Material = M.Metal }, decor).CanCollide = true
		local coals = blob("ForgeCoals", base + Vector3.new(4.5, 0.4, -4.5), Vector3.new(3, 0.8, 3), Color3.fromHex("FF7A2E"), M.Neon)
		light(coals, Color3.fromHex("FF8A3D"), 14, 1.3)
	end
	zoneVolume("ember", shelf.center, rect[2] - rect[1] - 16, rect[4] - rect[3] - 16)

	-- Kiln Crown: ворота-печать в проходе (открываются локально после ритуала), глиняные печи по краю.
	local crown = AREAS.kiln_crown
	do
		local corridor = crown.corridor :: { number }
		local gateZ = 182
		local base = onGround(Vector3.new((corridor[1] + corridor[2]) / 2, 0, gateZ))
		local gate = part({ Name = "KilnGate", Size = Vector3.new(corridor[2] - corridor[1] + 6, 22, 2.4), CFrame = CFrame.new(base + Vector3.new(0, 9, 0)), Color = Color3.fromHex("6A3A26"), Material = M.Slate }, world)
		gate:SetAttribute("RiteGate", "kiln_seals")
		CollectionService:AddTag(gate, "RiteGate")
		local rune = part({ Name = "GateRune", Size = Vector3.new(4, 4, 0.2), CFrame = gate.CFrame * CFrame.new(0, 1, -1.3) * CFrame.Angles(0, 0, math.rad(45)), Color = Color3.fromHex("FF8A3D"), Material = M.Neon, CanCollide = false }, gate)
		rune:SetAttribute("RiteGate", "kiln_seals")
		sign("Kiln Crown", Vector3.new(612, 0, 168), world)
		for i = 0, 5 do
			local angle = i / 6 * math.pi * 2 + 0.3
			local at = crown.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 48
			local kiln = onGround(at)
			blob("Kiln", kiln + Vector3.new(0, 3, 0), Vector3.new(6, 7, 6), Color3.fromHex("A8552E"), M.Slate)
			local mouth = blob("KilnMouth", kiln + Vector3.new(0, 2.5, 0) + (crown.center - at).Unit * 2.8, Vector3.new(2, 1.6, 1), Color3.fromHex("FFB347"), M.Neon)
			light(mouth, Color3.fromHex("FF9A4A"), 12, 1.2)
		end
	end
	zoneVolume("ember", crown.center, 180, 80)

	-- Lava Tube: солнечные кристаллы в зале.
	local tube = AREAS.lava_tube
	local tubeCave = tube.cave :: WorldAreas.Cave
	do
		local floorY = tubeCave.hall.Y - tubeCave.hallRadius * 0.45
		for i = 1, 8 do
			local angle = i / 8 * math.pi * 2
			crystal(Vector3.new(tubeCave.hall.X + math.cos(angle) * 9, floorY, tubeCave.hall.Z + math.sin(angle) * 9), random:NextNumber(2.5, 5), 1.1, Color3.fromHex("FFE873"), 0.35)
		end
		local lamp = deco({ Name = "TubeGlow", Size = Vector3.one, Position = tubeCave.hall, Transparency = 1 })
		light(lamp, Color3.fromHex("FFD36B"), 24, 1.5)
	end
end

local function buildExpansion()
	buildMeadowExpansion()
	buildGloomExpansion()
	buildEmberExpansion()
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
	-- Небо: крупное мультяшное солнце и луна, звёзды (их число по времени суток меняет клиент).
	local sky = effect("Sky")
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 16
	sky.MoonAngularSize = 10
	sky.StarCount = 0
	-- Динамические облака Roblox поверх наших «пухлых» облаков-шаров (цвет и плотность — TimeOfDayController).
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.5
	clouds.Density = 0.45
	clouds.Color = Color3.fromHex("FFFFFF")
	clouds.Parent = workspace.Terrain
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
	carveCaves()
	buildMeadow()
	buildHub()
	buildPlots()
	buildGloomwood()
	buildEmber()
	buildFrostveil()
	buildEverwinter()
	buildGloomHabitats()
	buildEmberHabitats()
	buildExpansion()
	buildSky()
	-- Арены боссов — NoSpawn: дикие слаймы не забредают в бой (PROMPT 05c).
	for _, arena in BOSS_ARENAS do
		local block = part({ Name = "NoSpawnArena", Size = Vector3.new(arena.radius * 2, 120, arena.radius * 2), Position = arena.center + Vector3.new(0, 40, 0), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false }, world)
		CollectionService:AddTag(block, Tags.NO_SPAWN)
	end
	world.Parent = workspace
	pcall(function()
		workspace.FallenPartsDestroyHeight = FALL_HEIGHT
	end)
	print(`[SlimeWorld][MapService] built in {string.format("%.2f", os.clock() - started)} s, decor {#decor:GetChildren()}`)
end

function MapService.GetPlot(_self, index: number): PlotLayout
	return plots[index]
end

-- Высота земли по карте высот (без декора). Для пещер — Config/WorldAreas + CaveFloor.
function MapService.GroundAt(_self, x: number, z: number): number
	return groundHeight(x, z)
end

-- Верх пола зала пещеры (carveCaves кладёт плиту толщиной 2 под залом).
function MapService.CaveFloor(_self, areaId: string): number?
	local area = WorldAreas.byId[areaId]
	if area == nil or area.cave == nil then
		return nil
	end
	local cave = area.cave :: WorldAreas.Cave
	return cave.hall.Y - cave.hallRadius * 0.45
end

-- Камни-порталы: где встаёт прибывший ("hub" | "everwinter"). Сам камень — деталь World.Waystone_<id>.
function MapService.GetWaystone(_self, id: string): Vector3?
	return waystones[id]
end

function MapService.GetHub(_self): Hub
	return hub
end

function MapService.GetDecor(_self): Folder
	return decor
end

return MapService
