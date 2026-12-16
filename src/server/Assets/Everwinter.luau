--!strict
--[[
	Everwinter — долина полярной ночи за первое перерождение (EVERWINTER.md). Строит MapService.

	Места (Config/Zones.everwinter.habitats, Config/WorldAreas):
	  Hush Pines — густой бор, где тихо; Starglass Lake — лёд с вмёрзшими звёздами; Giant's Rest — рёбра великана;
	  Crystal Garden — ледяные деревья и папоротники; Skywatch Terrace — террасы с телескопом;
	  Echo Cavern — пещера в восточной стене; The Winter Throne — арена Hoarhorn.

	Everwinter.surface(x, z, height, inside, path) -> (height, material)?   -- рельеф (nil — не наша земля)
	Everwinter.build(kit)                                                   -- декор; kit — инструменты MapService
	Everwinter.paths() -> { { Vector3 } }
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshLibrary = require(ReplicatedStorage.Shared.Visual.MeshLibrary)
local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)

local Everwinter = {}

local M = Enum.Material
local rad = math.rad
local hex = Color3.fromHex

local RECT = WorldAreas.byId.everwinter_vale.rect :: { number }
local LAKE = Vector3.new(-650, 0, -212)
local LAKE_R = 33
local THRONE = WorldAreas.byId.winter_throne.center
local SKYWATCH = Vector3.new(-546, 0, -346)
local GIANT = Vector3.new(-748, 0, -150)
local GARDEN = Vector3.new(-556, 0, -248)
local PINES = Vector3.new(-572, 0, -132)
local SKYWATCH_TOP = 24
-- Ложбина к Echo Cavern: склон у восточной стены поднимается до 15 studs и закапывал вход в пещеру.
local MOUTH_FROM, MOUTH_TO, MOUTH_FLOOR = -560, -506, 3

Everwinter.GATE = Vector3.new(-646, 0, -10)
Everwinter.ARRIVAL = Vector3.new(-646, 0, -92) -- камень-портал и точка прибытия

function Everwinter.paths(): { { Vector3 } }
	local function v(x: number, z: number): Vector3
		return Vector3.new(x, 0, z)
	end
	return {
		{ v(-596, 180), v(-646, 78) }, -- из Frostveil
		{ v(-646, 78), v(-646, -118) },
		{ v(-646, -118), v(-596, -150) },
		{ v(-596, -150), v(-590, -262) },
		{ v(-590, -262), v(-640, -286) },
		{ v(-640, -286), v(-690, -306) },
		{ v(-646, -118), v(-722, -152) },
		{ v(-722, -152), v(-716, -236) },
		{ v(-716, -236), v(-690, -306) },
		{ v(-590, -262), v(-574, -318) },
		{ v(-594, -192), v(-514, -190) }, -- к Echo Cavern
	}
end

local function flat(ax: number, az: number, b: Vector3): number
	return math.sqrt((ax - b.X) ^ 2 + (az - b.Z) ^ 2)
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function Everwinter.surface(x: number, z: number, height: number, inside: number, path: number): (number?, Enum.Material?)
	if x > -470 or z > 0 or z <= -400 then
		return nil, nil
	end
	if x > MOUTH_FROM - 14 and x < MOUTH_TO then
		local along = smooth((x - (MOUTH_FROM - 14)) / 24)
		local across = smooth((math.abs(z + 190) - 6) / 12)
		local open = along * (1 - across)
		if open > 0.02 then
			local base = if inside < 0 then height else height * 0.7
			return base * (1 - open) + MOUTH_FLOOR * open, if path < 4.5 then M.Rock else M.Snow
		end
	end
	if inside < 0 then
		-- Хребты: тёмный индиговый камень, снег на вершинах.
		return height, if height > 46 + math.noise(x / 18, z / 18, 3.3) * 14 then M.Snow else M.Basalt
	end
	local h = height * 0.7 + math.max(math.noise(x / 26, z / 26, 41.7), 0) * 4 -- дюны
	-- Starglass: ровный лёд.
	local dl = flat(x, z, LAKE)
	if dl < LAKE_R + 18 then
		local k = smooth((dl - LAKE_R) / 18)
		h = h * k + 0.5 * (1 - k)
		if dl < LAKE_R then
			return 0.5, M.Glacier
		end
	end
	-- Giant's Rest: пологий курган.
	local dg = flat(x, z, GIANT)
	if dg < 46 then
		h = math.max(h * smooth((dg - 10) / 30), 5 * smooth((46 - dg) / 30))
	end
	-- Crystal Garden: мягкая чаша, чтобы сад был виден с тропы.
	local dc = flat(x, z, GARDEN)
	if dc < 44 then
		h *= 0.35 + 0.65 * smooth((dc - 18) / 26)
		if dc < 36 and math.noise(x / 11, z / 11, 52.1) > 0.12 then
			return h, M.Glacier
		end
	end
	-- Skywatch: террасы по 4 studs (запрыгнуть можно), ровная площадка.
	local ds = flat(x, z, SKYWATCH)
	if ds < 46 then
		local cone = math.floor(SKYWATCH_TOP * smooth((46 - ds) / 32) / 4 + 0.01) * 4
		if cone > h then
			return cone, if ds < 15 then M.Basalt elseif cone % 8 < 4 then M.Snow else M.Rock
		end
	end
	-- Трон: ровный ледяной пол, вокруг — ступени амфитеатра, вход со стороны озера.
	local dt = flat(x, z, THRONE)
	if dt < 62 then
		local angle = math.atan2(z - THRONE.Z, x - THRONE.X)
		local entry = math.atan2(LAKE.Z - 70 - THRONE.Z, LAKE.X - THRONE.X)
		local off = math.abs((angle - entry + math.pi) % (math.pi * 2) - math.pi)
		local ring = if dt < 41 then 0 else math.floor((dt - 41) / 7 + 1) * 4
		ring *= smooth((off - 0.42) / 0.18)
		local blend = smooth((dt - 50) / 12)
		local level = 1 + ring
		h = level * (1 - blend) + math.max(h, level * 0.6) * blend
		if dt < 36 then
			return 1, if dt < 30 and (math.noise(x / 9, z / 9, 61.3) > -0.1) then M.Glacier else M.Snow
		end
		return h, if ring > 0 and blend < 0.6 then M.Basalt else M.Snow
	end
	if path < 4.5 then
		return h, M.Rock
	end
	if math.noise(x / 34, z / 34, 71.9) > 0.42 then
		return h, M.Glacier
	end
	return h, M.Snow
end

export type Kit = {
	world: Folder,
	decor: Folder,
	random: Random,
	part: (props: { [string]: any }, parent: Instance) -> Part,
	deco: (props: { [string]: any }) -> Part,
	blob: (name: string, center: Vector3, size: Vector3, color: Color3, material: Enum.Material?) -> Part,
	cylinder: (name: string, base: Vector3, height: number, diameter: number, color: Color3, material: Enum.Material, parent: Instance?) -> Part,
	light: (parent: Instance, color: Color3, range: number, brightness: number) -> (),
	onGround: (Vector3) -> Vector3,
	scatter: (number, number, number, number, number, (Vector3) -> (), ((Vector3) -> boolean)?) -> (),
	pathDistance: (Vector3) -> number,
	playableDistance: (number, number) -> number,
	roomForTree: (Vector3, number) -> boolean,
	sign: (string, Vector3, Instance) -> Part,
	caveFloor: (string) -> number,
}

function Everwinter.build(kit: Kit)
	local random = kit.random
	local onGround = kit.onGround

	-- Деталь с Blender-мешем основанием в точке base.
	local function mesh(key: string, base: Vector3, scale: number, yaw: number, color: Color3, material: Enum.Material?, transparency: number?, tilt: number?): Part
		local size = MeshLibrary.size(key, scale)
		local p = kit.deco({
			Name = `Winter_{key}`,
			Size = size,
			CFrame = CFrame.new(base) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(tilt or 0, 0, 0) * CFrame.new(0, size.Y / 2 - 0.05 * size.Y, 0),
			Color = color,
			Material = material or M.SmoothPlastic,
			Transparency = transparency or 0,
		})
		MeshLibrary.apply(p, key)
		return p
	end
	local function any(list: { Color3 }): Color3
		return list[random:NextInteger(1, #list)]
	end
	local function turn(): number
		return random:NextNumber(0, math.pi * 2)
	end

	-- ===== Ель: хвоя + снег на тех же ярусах =====
	local NEEDLES = { hex("24546A"), hex("2E6A78"), hex("35597F"), hex("1F4A5C") }
	local function pine(position: Vector3, height: number)
		if not kit.roomForTree(position, height / 20) then
			return
		end
		local base = onGround(position)
		local yaw = turn()
		local wide = height * random:NextNumber(0.78, 0.95)
		kit.cylinder("WinterTrunk", base - Vector3.new(0, 0.6, 0), height * 0.26, height * 0.07, hex("4A3A4E"), M.Wood).CanCollide = true
		local at = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
		local needles = kit.deco({ Name = "WinterPine", Size = Vector3.new(wide, height, wide), CFrame = at * CFrame.new(0, height * 0.62, 0), Color = any(NEEDLES) })
		MeshLibrary.apply(needles, "pine")
		-- Снежные шапки чуть уже и выше ярусов (пропорции обоих мешей — world_models.py).
		local snow = kit.deco({ Name = "WinterSnow", Size = Vector3.new(wide * 0.8, height * 0.9, wide * 0.8), CFrame = at * CFrame.new(0, height * 0.682, 0), Color = hex("F1F7FF"), Material = M.Snow })
		MeshLibrary.apply(snow, "pinesnow")
		snow.CastShadow = false
	end

	-- ===== Ледяное дерево со светящимися почками =====
	local BUDS = { hex("7DF3FF"), hex("B79BFF"), hex("8CFFD8"), hex("FF9FE3") }
	local function frostTree(position: Vector3, height: number)
		if not kit.roomForTree(position, height / 22) then
			return
		end
		local base = onGround(position)
		local yaw = turn()
		local trunk = mesh("frosttree", base, height, yaw, hex("CFEBFF"), M.Glass, 0.08)
		trunk.Reflectance = 0.1
		local glow = any(BUDS)
		local frame = trunk.CFrame
		for i = 1, 9 do
			local a = i / 9 * math.pi * 2 + random:NextNumber(-0.3, 0.3)
			local r = height * random:NextNumber(0.16, 0.36)
			local bud = kit.blob("FrostBud", (frame * CFrame.new(math.cos(a) * r, height * random:NextNumber(0.14, 0.44), math.sin(a) * r)).Position, Vector3.one * random:NextNumber(0.5, 1.1), glow, M.Neon)
			bud.CastShadow = false
			if i == 1 then
				kit.light(bud, glow, height * 1.1, 0.9)
			end
		end
	end

	local FERNS = { hex("6FE8E0"), hex("8DB6FF"), hex("B79BFF"), hex("A8F5FF") }
	local function fern(position: Vector3)
		local p = mesh("fern", onGround(position), random:NextNumber(2, 5.5), turn(), any(FERNS), M.Glass, 0.15)
		p.CastShadow = false
		CollectionService:AddTag(p, "Brushable") -- клиент наклоняет их при проходе игрока
	end
	local ICE = { hex("A9E4FF"), hex("8FC8FF"), hex("C7B8FF"), hex("B5FFF0") }
	local function cluster(position: Vector3, size: number)
		local base = onGround(position)
		local p = mesh("icecluster", base, size, turn(), any(ICE), M.Glass, 0.2, random:NextNumber(-0.12, 0.12))
		p.Reflectance = 0.15
		local core = kit.deco({ Name = "IceHeart", Size = Vector3.new(size * 0.16, size * 0.62, size * 0.16), CFrame = p.CFrame, Color = p.Color, Material = M.Neon, Transparency = 0.35 })
		core.CastShadow = false
	end
	local function drift(position: Vector3, size: number)
		local base = onGround(position)
		local p = mesh("drift", base - Vector3.new(0, size * 0.03, 0), size, random:NextNumber(-0.5, 0.5), hex("F4F9FF"), M.Snow)
		p.CastShadow = false
	end

	-- ===== Вход: ледяные арки над тропой =====
	for index, spot in { Vector3.new(-646, 0, -60), Vector3.new(-598, 0, -146), Vector3.new(-590, 0, -236), Vector3.new(-678, 0, -298) } do
		local yaw = ({ 0, rad(58), rad(4), rad(112) })[index]
		local arch = mesh("icearch", onGround(spot) - Vector3.new(0, 1.5, 0), if index == 1 then 46 else 34, yaw, hex("A6DCFF"), M.Glass, 0.12)
		arch.Reflectance = 0.15
	end
	kit.sign("Everwinter", Vector3.new(-628, 0, -84), kit.world)

	-- ===== Фонари с синим огнём вдоль троп =====
	for _, segment in Everwinter.paths() do
		local a, b = segment[1], segment[2]
		local length = (b - a).Magnitude
		local dir = (b - a).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for along = 14, length - 6, 30 do
			local at = a + dir * along + side * (if math.floor(along / 30) % 2 == 0 then 6 else -6)
			if at.Z < -60 then
				local base = onGround(at)
				kit.cylinder("WinterPost", base - Vector3.new(0, 0.5, 0), 7, 0.55, hex("3C3458"), M.Wood).CanCollide = false
				kit.deco({ Name = "WinterArm", Size = Vector3.new(2, 0.35, 0.35), CFrame = CFrame.lookAt(base + Vector3.new(0, 6.4, 0), base + Vector3.new(0, 6.4, 0) + dir), Color = hex("3C3458"), Material = M.Wood })
				local flame = kit.blob("ColdFlame", base + Vector3.new(0, 5.5, 0), Vector3.new(0.9, 1.3, 0.9), hex("86F2FF"), M.Neon)
				flame.CastShadow = false
				kit.light(flame, hex("86E8FF"), 17, 1.1)
				CollectionService:AddTag(flame, "ColdFlame")
			end
		end
	end

	-- ===== Starglass Lake: звёзды во льду =====
	for i = 1, 26 do
		local a = turn()
		local r = math.sqrt(random:NextNumber()) * (LAKE_R - 3)
		local at = LAKE + Vector3.new(math.cos(a) * r, 0.56, math.sin(a) * r)
		local star = kit.deco({ Name = "FrozenStar", Size = Vector3.new(1.6, 1.5, 0.4) * random:NextNumber(0.6, 1.7), CFrame = CFrame.new(at) * CFrame.Angles(rad(90), 0, turn()), Color = if i % 4 == 0 then hex("FFE9A8") else hex("BDF6FF"), Material = M.Neon, Transparency = 0.25 })
		MeshLibrary.apply(star, "star")
		star.CastShadow = false
		CollectionService:AddTag(star, "FrozenStar")
	end
	for i = 1, 16 do
		local a = i / 16 * math.pi * 2 + random:NextNumber(-0.12, 0.12)
		local at = LAKE + Vector3.new(math.cos(a), 0, math.sin(a)) * (LAKE_R + random:NextNumber(2, 7))
		if kit.pathDistance(at) > 6 then
			if i % 2 == 0 then
				cluster(at, random:NextNumber(3, 7))
			else
				fern(at)
			end
		end
	end

	-- ===== Giant's Rest: хребет, рёбра, череп под снегом =====
	do
		local bone = hex("E9E2D2")
		local shade = hex("CFC5B4")
		local frame = CFrame.new(GIANT) * CFrame.Angles(0, rad(28), 0)
		for i = 0, 6 do
			local scale = 27 - math.abs(i - 2.4) * 3.6
			local at = frame * CFrame.new(0, 0, -24 + i * 8)
			local base = onGround(at.Position)
			kit.blob("GiantSpine", base + Vector3.new(0, 1.2, 0), Vector3.new(4.5, 3.6, 5.4), shade, M.Limestone).CanCollide = true
			for _, side in { -1, 1 } do
				local size = MeshLibrary.size("rib", scale)
				-- Меш ребра растёт вверх и наружу по −X (MeshLibrary), вершина загибается внутрь.
				local rib = kit.deco({
					Name = "GiantRib",
					Size = size,
					CFrame = CFrame.new(base) * at.Rotation * CFrame.Angles(0, if side > 0 then math.pi else 0, 0) * CFrame.new(-size.X * 0.5 - 1, size.Y * 0.46 - 1.5, 0),
					Color = if i % 2 == 0 then bone else shade,
					Material = M.SmoothPlastic,
				})
				MeshLibrary.apply(rib, "rib")
				kit.cylinder("RibBase", base + (at.Rotation * Vector3.new(side * 3.4, -1, 0)), 7, 3, shade, M.Limestone).Transparency = 1
			end
		end
		local head = frame * CFrame.new(0, 0, 38)
		local base = onGround(head.Position)
		local skull = CFrame.new(base) * head.Rotation
		kit.blob("GiantSkull", (skull * CFrame.new(0, 5, 0)).Position, Vector3.new(17, 13, 17), bone, M.SmoothPlastic).CanCollide = true
		for _, side in { -1, 1 } do
			local eye = kit.blob("GiantEye", (skull * CFrame.new(side * 4.4, 5.8, 7)).Position, Vector3.new(4, 4.6, 4), hex("2A3158"), M.SmoothPlastic)
			eye.CastShadow = false
			local ember = kit.blob("GiantEmber", (skull * CFrame.new(side * 4.4, 5.6, 8.4)).Position, Vector3.new(1.3, 1.5, 1), hex("7DF3FF"), M.Neon)
			kit.light(ember, hex("7DF3FF"), 14, 1)
		end
		for i = -2, 2 do
			kit.deco({ Name = "GiantTooth", Size = Vector3.new(1.5, 2.6, 1.2), CFrame = skull * CFrame.new(i * 2, 0.6, 8 - math.abs(i) * 0.7), Color = shade })
		end
		for _ = 1, 9 do
			local at = GIANT + Vector3.new(random:NextNumber(-30, 30), 0, random:NextNumber(-30, 30))
			drift(at, random:NextNumber(8, 16))
		end
	end

	-- ===== Crystal Garden =====
	for _ = 1, 15 do
		local a, r = turn(), math.sqrt(random:NextNumber()) * 36
		local at = GARDEN + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if kit.pathDistance(at) > 6 then
			frostTree(at, random:NextNumber(13, 24))
		end
	end
	for _ = 1, 46 do
		local a, r = turn(), math.sqrt(random:NextNumber()) * 38
		local at = GARDEN + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if kit.pathDistance(at) > 4 then
			fern(at)
		end
	end

	-- ===== Skywatch Terrace: телескоп, каменное кольцо, звёздная карта =====
	do
		local top = onGround(SKYWATCH)
		local brass, dark = hex("D9A94A"), hex("4A4268")
		kit.cylinder("SkyFloor", top - Vector3.new(0, 0.6, 0), 0.9, 24, hex("565C8E"), M.Slate, kit.world)
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			local star = kit.deco({ Name = "ChartStar", Size = Vector3.new(1.6, 1.5, 0.3), CFrame = CFrame.new(top + Vector3.new(math.cos(a) * 8, 0.34, math.sin(a) * 8)) * CFrame.Angles(rad(90), 0, a), Color = hex("FFE9A8"), Material = M.Neon })
			MeshLibrary.apply(star, "star")
			local b = (i + 2) / 5 * math.pi * 2
			local from, to = Vector3.new(math.cos(a) * 8, 0.32, math.sin(a) * 8), Vector3.new(math.cos(b) * 8, 0.32, math.sin(b) * 8)
			kit.deco({ Name = "ChartLine", Size = Vector3.new(0.14, 0.08, (to - from).Magnitude), CFrame = CFrame.lookAt(top + (from + to) / 2, top + to), Color = hex("9FE6FF"), Material = M.Neon, Transparency = 0.3 })
		end
		local mount = top + Vector3.new(-3, 0, 3)
		for i = 0, 2 do
			local a = i / 3 * math.pi * 2
			kit.deco({ Name = "TripodLeg", Size = Vector3.new(0.35, 6, 0.35), CFrame = CFrame.lookAt(mount + Vector3.new(math.cos(a) * 1.5, 2.6, math.sin(a) * 1.5), mount + Vector3.new(0, 5.4, 0)) * CFrame.Angles(rad(90), 0, 0), Color = dark, Material = M.Wood })
		end
		local tube = CFrame.lookAt(mount + Vector3.new(0, 6, 0), THRONE + Vector3.new(0, 90, 0))
		for _, seg in { { 0, 5, 1.7 }, { -4, 4, 2.2 }, { 3.6, 3, 1.2 } } do
			local p = kit.part({ Name = "Telescope", Shape = Enum.PartType.Cylinder, Size = Vector3.new(seg[2], seg[3], seg[3]), CFrame = tube * CFrame.new(0, 0, seg[1]) * CFrame.Angles(0, rad(90), 0), Color = brass, Material = M.Metal }, kit.decor)
			p.CanQuery = false
		end
		local lens = kit.deco({ Name = "Lens", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.9, 1.9), CFrame = tube * CFrame.new(0, 0, -6.1) * CFrame.Angles(0, rad(90), 0), Color = hex("A8F4FF"), Material = M.Neon, Transparency = 0.2 })
		kit.light(lens, hex("A8F4FF"), 10, 1)
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2 + 0.3
			local h = if i % 3 == 0 then 3 else random:NextNumber(5, 9)
			kit.cylinder("SkyPillar", top + Vector3.new(math.cos(a) * 11, -0.4, math.sin(a) * 11), h, 1.8, hex("6D74A6"), M.Slate, kit.decor).CanCollide = true
		end
		kit.sign("Skywatch", Vector3.new(-572, 0, -312), kit.world)
	end

	-- ===== The Winter Throne: монолиты, снежинка на полу, знамёна =====
	do
		local floor = onGround(THRONE)
		for i = 1, 11 do
			local a = i / 11 * math.pi * 2 + 0.2
			local at = THRONE + Vector3.new(math.cos(a), 0, math.sin(a)) * 40
			-- Вход оставляем открытым.
			if (at - Vector3.new(LAKE.X, 0, LAKE.Z - 70)).Magnitude > 44 then
				local base = onGround(at)
				local h = random:NextNumber(13, 24)
				local p = mesh("icecluster", base - Vector3.new(0, 1.5, 0), h, turn(), hex("8FB6FF"), M.Glass, 0.15)
				p.Reflectance = 0.2
				local heart = kit.deco({ Name = "IceHeart", Size = Vector3.new(1.2, h * 0.6, 1.2), CFrame = p.CFrame, Color = hex("8FF3FF"), Material = M.Neon, Transparency = 0.3 })
				kit.light(heart, hex("8FE3FF"), 20, 0.9)
			end
		end
		for i = 0, 5 do
			local yaw = i / 6 * math.pi * 2
			local arm = CFrame.new(floor + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, yaw, 0)
			kit.deco({ Name = "SnowflakeArm", Size = Vector3.new(0.5, 0.1, 26), CFrame = arm * CFrame.new(0, 0, -14), Color = hex("9FF0FF"), Material = M.Neon, Transparency = 0.45 })
			for _, side in { -1, 1 } do
				for _, at in { -12, -19 } do
					kit.deco({ Name = "SnowflakeTwig", Size = Vector3.new(0.4, 0.1, 6), CFrame = arm * CFrame.new(0, 0, at) * CFrame.Angles(0, rad(side * 55), 0) * CFrame.new(0, 0, -3), Color = hex("9FF0FF"), Material = M.Neon, Transparency = 0.5 })
				end
			end
		end
	end

	-- ===== Echo Cavern: кристаллы, старая стоянка, рисунки слаймов на стене =====
	do
		local cave = WorldAreas.byId.echo_cavern
		local y = kit.caveFloor("echo_cavern")
		local c = Vector3.new(cave.center.X, y, cave.center.Z)
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2
			if math.cos(a) > -0.8 then
				local at = c + Vector3.new(math.cos(a) * 9, -0.3, math.sin(a) * 9)
				local p = mesh("icecluster", at, random:NextNumber(3, 6), turn(), any(ICE), M.Glass, 0.15)
				local heart = kit.deco({ Name = "IceHeart", Size = Vector3.one * 0.8, CFrame = p.CFrame, Color = p.Color, Material = M.Neon })
				kit.light(heart, p.Color, 11, 0.45) -- восемь ярких ламп выбеливали лёд пещеры
			end
		end
		kit.deco({ Name = "Bedroll", Size = Vector3.new(2.4, 0.5, 5), CFrame = CFrame.new(c + Vector3.new(2, 0.25, 4)) * CFrame.Angles(0, rad(70), 0), Color = hex("B5533F"), Material = M.Fabric })
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			kit.blob("CampStone", c + Vector3.new(-1 + math.cos(a) * 1.3, 0.2, math.sin(a) * 1.3), Vector3.one * 0.9, hex("6D74A6"), M.Slate)
		end
		local ember = kit.blob("OldEmber", c + Vector3.new(-1, 0.3, 0), Vector3.new(1.4, 0.7, 1.4), hex("7DF3FF"), M.Neon)
		kit.light(ember, hex("7DF3FF"), 16, 0.8)
		for i = 0, 3 do
			local at = c + Vector3.new(5 - i * 2.2, 4, -8.4)
			kit.deco({ Name = "WallSlime", Size = Vector3.new(1.6, 1.2, 0.1), CFrame = CFrame.new(at), Color = any(BUDS), Material = M.Neon, Transparency = 0.3 })
		end
	end
	mesh("icearch", onGround(Vector3.new(-512, 0, -190)) - Vector3.new(0, 1, 0), 26, rad(90), hex("9FD6FF"), M.Glass, 0.1)

	-- ===== Замёрзший водопад у северной стены =====
	for i = 0, 8 do
		local x = -668 + i * 4.2
		local h = 34 + math.sin(i * 1.7) * 8
		local base = onGround(Vector3.new(x, 0, -386))
		local p = kit.part({ Name = "FrozenFall", Size = Vector3.new(4.6, h, 4 + (i % 3)), CFrame = CFrame.new(base + Vector3.new(0, h / 2 - 4, 0)) * CFrame.Angles(rad(6), random:NextNumber(-0.2, 0.2), 0), Color = if i % 2 == 0 then hex("A9DDFF") else hex("CBEFFF"), Material = M.Glass, Transparency = 0.15, Reflectance = 0.15 }, kit.decor)
		p.CanQuery = false
		mesh("icecluster", base + Vector3.new(0, 0, 4), random:NextNumber(4, 9), turn(), hex("BDEBFF"), M.Glass, 0.2)
	end

	-- ===== Лес и россыпь по долине =====
	local function near(point: Vector3, center: Vector3, radius: number): boolean
		return flat(point.X, point.Z, center) < radius
	end
	local function busy(point: Vector3): boolean
		return kit.pathDistance(point) < 8
			or kit.playableDistance(point.X, point.Z) < 7
			or near(point, LAKE, LAKE_R + 6)
			or near(point, THRONE, 62)
			or near(point, SKYWATCH, 40)
			or near(point, GIANT, 40)
			or near(point, GARDEN, 34)
	end
	kit.scatter(PINES.X - 46, PINES.X + 64, PINES.Z - 44, PINES.Z + 50, 52, function(position)
		pine(position, random:NextNumber(15, 27))
	end, function(point)
		return kit.pathDistance(point) < 8 or kit.playableDistance(point.X, point.Z) < 4 or near(point, Vector3.new(-590, 0, -108), 8) or near(point, Vector3.new(-510, 0, -190), 16)
	end)
	kit.scatter(RECT[1] + 6, RECT[2] - 6, RECT[3] + 6, RECT[4] - 6, 46, function(position)
		pine(position, random:NextNumber(12, 24))
	end, busy)
	kit.scatter(RECT[1] + 8, RECT[2] - 8, RECT[3] + 8, RECT[4] - 8, 30, function(position)
		drift(position, random:NextNumber(9, 22))
	end, busy)
	kit.scatter(RECT[1] + 8, RECT[2] - 8, RECT[3] + 8, RECT[4] - 8, 26, function(position)
		cluster(position, random:NextNumber(2.5, 6))
	end, busy)
	kit.scatter(RECT[1] + 8, RECT[2] - 8, RECT[3] + 8, RECT[4] - 8, 34, fern, busy)

	-- ===== Сияние: занавеси из вертикальных лучей (низ яркий, верх тает); волнует их клиент, тег Aurora =====
	local curtains = { { "5CFFC0", "6FA8FF" }, { "7DF3FF", "A67BFF" }, { "8CFFB0", "FF8FE0" } }
	local RAYS = 30
	for i, pair in curtains do
		local anchor = kit.deco({ Name = "EverwinterAurora", Size = Vector3.one, Position = Vector3.new(-650 + (i - 2) * 74, 96 + i * 9, -235), Transparency = 1 })
		anchor:SetAttribute("Seed", i * 2.1)
		for r = 1, RAYS do
			local u = (r - 1) / (RAYS - 1)
			local low = Instance.new("Attachment")
			low.Name = `Low{r}`
			low.Parent = anchor
			local high = Instance.new("Attachment")
			high.Name = `High{r}`
			high.Parent = anchor
			-- Раскладка покоя; клиент считает то же самое со сдвигом по времени.
			local z = (u - 0.5) * 320
			local x = math.sin(u * 7 + i * 2.1) * 24 + math.sin(u * 17 + i) * 7
			low.Position = Vector3.new(x, math.sin(u * 9 + i) * 5, z)
			high.Position = low.Position + Vector3.new(math.sin(u * 5 + i) * 10, 46 + math.sin(u * 13 + i * 3) * 16, 0)
			local beam = Instance.new("Beam")
			beam.Name = `Ray{r}`
			beam.Attachment0 = low
			beam.Attachment1 = high
			beam.Width0 = 13
			beam.Width1 = 17
			beam.Segments = 8 -- прозрачность считается по сегментам: с одним луч невидим
			beam.FaceCamera = true
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Color = ColorSequence.new(hex(pair[1]), hex(pair[2]))
			local edge = math.sin(u * math.pi) ^ 0.6 -- края занавеси тают
			local dim = 1 - 0.36 * edge * (0.7 + 0.3 * math.sin(r * 2.3))
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.1, dim),
				NumberSequenceKeypoint.new(0.45, 1 - (1 - dim) * 0.55),
				NumberSequenceKeypoint.new(1, 1),
			})
			beam.Parent = anchor
		end
		CollectionService:AddTag(anchor, "Aurora")
	end
end

return Everwinter
