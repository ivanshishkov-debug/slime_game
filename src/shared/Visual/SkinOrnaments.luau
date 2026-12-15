--!strict
--[[
	SkinOrnaments — объёмные украшения скинов пылесоса (PROMPT 08). Раньше скин менял только цвета и материалы;
	теперь у каждого (кроме заводского Graphite) есть свои детали: корона, лампа, шипы, крылья, кораллы…

	Модель и скин остаются независимыми: украшение не знает формы пылесоса, а ставится в точки крепления стиля:
	  top     — верхняя точка (над контейнером);   spine — верх корпуса сзади;
	  back    — задний торец;                      nozzle — центр насадки (r — её радиус);
	  side    — бок корпуса (x — половина ширины, вторая сторона зеркальна).

	SkinOrnaments.apply(model, skinId, styleId) — снимает прежние детали и ставит новые (Role = "Decor").
	Детали без коллизий и теней, приварены к Rig: в руках и в превью ведут себя как остальной корпус.
]]

local SkinOrnaments = {}

local M = Enum.Material
local R = math.rad

type Mounts = { top: Vector3, spine: Vector3, back: Vector3, nozzle: Vector3, r: number, side: Vector3 }

local MOUNTS: { [string]: Mounts } = {
	compact = { top = Vector3.new(0, 1.42, 0.55), spine = Vector3.new(0, 1, 1.15), back = Vector3.new(0, 0.55, 1.75), nozzle = Vector3.new(0, 0.5, -1.62), r = 0.37, side = Vector3.new(0.48, 0.6, 0.3) },
	heavy = { top = Vector3.new(0, 1.68, 0.6), spine = Vector3.new(0, 1.44, 1.35), back = Vector3.new(0, 0.78, 1.5), nozzle = Vector3.new(0, 0.62, -1.2), r = 0.6, side = Vector3.new(0.7, 0.8, -0.05) },
	advanced = { top = Vector3.new(0, 1.15, 0.75), spine = Vector3.new(0, 0.9, 1.3), back = Vector3.new(0, 0.52, 1.75), nozzle = Vector3.new(0, 0.48, -2.1), r = 0.32, side = Vector3.new(0.38, 0.55, -0.15) },
	experimental = { top = Vector3.new(0, 1.04, 0.2), spine = Vector3.new(0, 1.06, -0.3), back = Vector3.new(0, 0.56, 1.35), nozzle = Vector3.new(0, 0.56, -1.97), r = 0.34, side = Vector3.new(0.5, 0.56, 0.45) },
	ancient = { top = Vector3.new(0, 1.6, 0.55), spine = Vector3.new(0, 1.14, 1.15), back = Vector3.new(0, 0.62, 1.33), nozzle = Vector3.new(0, 0.6, -1.55), r = 0.52, side = Vector3.new(0.55, 0.62, 0.3) },
	cosmic = { top = Vector3.new(0, 1.34, 0.55), spine = Vector3.new(0, 0.97, 1.3), back = Vector3.new(0, 0.6, 1.43), nozzle = Vector3.new(0, 0.6, -1.4), r = 0.24, side = Vector3.new(0.38, 0.62, -0.2) },
	singularity = { top = Vector3.new(0, 1.6, 0.85), spine = Vector3.new(0, 0.97, 1.45), back = Vector3.new(0, 0.62, 1.6), nozzle = Vector3.new(0, 0.62, -1.15), r = 0.62, side = Vector3.new(0.26, 0.64, -0.55) },
}

type Kit = {
	m: Mounts,
	box: (size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part,
	orb: (size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part,
	rod: (length: number, d: number, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part, -- вдоль Y
	spike: (cf: CFrame, length: number, base: number, hex: string, material: Enum.Material?, transparency: number?) -> (), -- остриё по +Y
	ring: (cf: CFrame, d: number, thickness: number, hex: string, material: Enum.Material?, segments: number?) -> (), -- вокруг Y
	sides: (fn: (side: number, at: Vector3) -> ()) -> (),
}

local function kit(model: Model, rig: BasePart, mounts: Mounts): Kit
	local function finish(part: Part, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?): Part
		part.Name = "Decor"
		part:SetAttribute("Role", "Decor")
		part.Color = Color3.fromHex(hex)
		part.Material = material or M.SmoothPlastic
		part.Transparency = transparency or 0
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		part.Anchored = rig.Anchored
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = rig.CFrame * cf
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = rig
		weld.Part1 = part
		weld.Parent = part
		part.Parent = model
		return part
	end
	local k = { m = mounts } :: any
	function k.box(size, cf, hex, material, transparency)
		local p = Instance.new("Part")
		p.Size = size
		return finish(p, cf, hex, material, transparency)
	end
	function k.orb(size, cf, hex, material, transparency)
		local p = Instance.new("Part")
		p.Size = size
		if size.X == size.Y and size.Y == size.Z then
			p.Shape = Enum.PartType.Ball
		else
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		return finish(p, cf, hex, material, transparency)
	end
	function k.rod(length, d, cf, hex, material, transparency)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(length, d, d)
		return finish(p, cf * CFrame.Angles(0, 0, R(90)), hex, material, transparency)
	end
	function k.spike(cf, length, base, hex, material, transparency)
		-- Гранёное остриё: три бруска, каждый тоньше и повёрнут.
		for i, part in { { 0, 0.5, 1 }, { 0.36, 0.42, 0.66 }, { 0.68, 0.36, 0.34 } } do
			local h = length * part[2]
			k.box(Vector3.new(base * part[3], h, base * part[3]), cf * CFrame.new(0, length * part[1] + h / 2, 0) * CFrame.Angles(0, R(i * 22), 0), hex, material, transparency)
		end
	end
	function k.ring(cf, d, thickness, hex, material, segments)
		local n = segments or 12
		local r = d / 2
		for i = 0, n - 1 do
			k.box(Vector3.new(2 * math.pi * r / n + 0.015, thickness, thickness), cf * CFrame.Angles(0, i / n * math.pi * 2, 0) * CFrame.new(0, 0, r), hex, material)
		end
	end
	function k.sides(fn)
		for _, side in { -1, 1 } do
			fn(side, Vector3.new(mounts.side.X * side, mounts.side.Y, mounts.side.Z))
		end
	end
	return k :: Kit
end

local function at(v: Vector3): CFrame
	return CFrame.new(v)
end

-- Плоскость, повёрнутая наружу вбок: локальная +Y смотрит от корпуса.
local function outward(side: number, v: Vector3): CFrame
	return CFrame.new(v) * CFrame.Angles(0, 0, R(-90 * side))
end

-- Кольцо вокруг насадки: локальная Y — вдоль ствола.
local function aroundNozzle(m: Mounts, dz: number): CFrame
	return CFrame.new(m.nozzle + Vector3.new(0, 0, dz)) * CFrame.Angles(R(90), 0, 0)
end

local function leaf(k: Kit, cf: CFrame, length: number, hex: string)
	k.orb(Vector3.new(length * 0.42, length, length * 0.12), cf * CFrame.new(0, length * 0.5, 0), hex)
end

local function flower(k: Kit, cf: CFrame, d: number, petals: string, heart: string)
	for i = 0, 4 do
		k.orb(Vector3.new(d * 0.42, d * 0.14, d * 0.5), cf * CFrame.Angles(0, R(i * 72), 0) * CFrame.new(0, 0, d * 0.33), petals)
	end
	k.orb(Vector3.new(d * 0.36, d * 0.24, d * 0.36), cf * CFrame.new(0, d * 0.06, 0), heart)
end

local function wing(k: Kit, side: number, origin: Vector3, hex: string, material: Enum.Material?, scale: number)
	for i = 0, 3 do
		local length = (0.95 - i * 0.18) * scale
		k.orb(Vector3.new(0.07, length, 0.24 * scale), CFrame.new(origin) * CFrame.Angles(R(38 + i * 20), 0, R(-34 * side)) * CFrame.new(0, length * 0.5, 0), hex, material)
	end
end

local DECOR: { [string]: (Kit) -> () } = {}

DECOR.steel = function(k)
	-- Заклёпки на насадке и бронепластины с болтами.
	for i = 0, 7 do
		local a = R(i * 45)
		k.orb(Vector3.one * 0.1, CFrame.new(k.m.nozzle + Vector3.new(math.cos(a) * k.m.r, math.sin(a) * k.m.r, 0.18)), "5C636B", M.Metal)
	end
	k.sides(function(side, v)
		k.box(Vector3.new(0.5, 0.06, 0.72), outward(side, v), "9AA3AD", M.DiamondPlate)
		for _, dz in { -0.26, 0.26 } do
			k.orb(Vector3.one * 0.12, CFrame.new(v + Vector3.new(0.05 * side, 0.16, dz)), "3E444B", M.Metal)
		end
	end)
end

DECOR.mint = function(k)
	leaf(k, at(k.m.spine) * CFrame.Angles(R(35), 0, R(24)), 0.62, "54B892")
	leaf(k, at(k.m.spine) * CFrame.Angles(R(35), 0, R(-24)), 0.62, "6FD3A8")
	leaf(k, at(k.m.spine) * CFrame.Angles(R(62), 0, 0), 0.5, "8BE8C0")
	k.orb(Vector3.one * 0.16, at(k.m.spine + Vector3.new(0, 0.1, 0)), "F4FBF8")
end

DECOR.coral = function(k)
	-- Веточки коралла и жемчужина.
	for _, branch in { { 0, 0, 0.6 }, { 32, 14, 0.46 }, { -32, -10, 0.5 }, { 10, 40, 0.38 }, { -14, -42, 0.36 } } do
		local cf = at(k.m.spine) * CFrame.Angles(R(branch[2]), 0, R(branch[1]))
		k.rod(branch[3], 0.11, cf * CFrame.new(0, branch[3] / 2, 0), "FF6F61")
		k.orb(Vector3.one * 0.17, cf * CFrame.new(0, branch[3], 0), "FFB199")
	end
	k.orb(Vector3.one * 0.2, at(k.m.spine + Vector3.new(0, 0.08, -0.2)), "FFF6EC", M.SmoothPlastic)
end

DECOR.lemon = function(k)
	-- Долька лимона на каждом боку, листок сверху.
	k.sides(function(side, v)
		local cf = outward(side, v)
		k.rod(0.07, 0.62, cf, "FFC800")
		k.rod(0.09, 0.53, cf, "FFFBE0")
		k.rod(0.11, 0.46, cf, "FFE45C")
		for i = 0, 2 do
			k.box(Vector3.new(0.46, 0.125, 0.035), cf * CFrame.Angles(0, R(i * 60), 0), "FFFBE0")
		end
	end)
	leaf(k, at(k.m.spine) * CFrame.Angles(R(40), 0, R(20)), 0.5, "5FAE3A")
	leaf(k, at(k.m.spine) * CFrame.Angles(R(40), 0, R(-24)), 0.42, "7CC84E")
end

DECOR.ranger = function(k)
	-- Скатка с ремнями, бухта верёвки на насадке.
	local roll = at(k.m.spine + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, R(90))
	k.rod(1.05, 0.36, roll, "4F6B3A", M.Fabric)
	k.rod(1.1, 0.14, roll, "D9C79A", M.Fabric)
	for _, x in { -0.3, 0.3 } do
		k.rod(0.09, 0.4, roll * CFrame.new(0, x, 0), "5E3B22", M.Fabric)
	end
	for i = 0, 2 do
		k.ring(aroundNozzle(k.m, 0.32 + i * 0.09), k.m.r * 2 + 0.06, 0.08, "C8A468", M.Fabric, 10)
	end
end

DECOR.bubblegum = function(k)
	-- Надутый пузырь жвачки сзади, конфеты-шарики сверху.
	k.orb(Vector3.one * 0.72, at(k.m.back + Vector3.new(0, 0.05, 0.28)), "FF8CC6", M.SmoothPlastic, 0.2)
	k.orb(Vector3.new(0.2, 0.12, 0.1), at(k.m.back + Vector3.new(-0.16, 0.26, 0.52)), "FFFFFF", M.SmoothPlastic, 0.25)
	for i, hex in { "8FD8FF", "FFE27A", "B7F59A", "FFFFFF" } do
		local a = R(i * 90 + 20)
		k.orb(Vector3.one * 0.22, at(k.m.spine + Vector3.new(math.cos(a) * 0.17, 0.08, math.sin(a) * 0.17)), hex)
	end
	k.orb(Vector3.one * 0.24, at(k.m.spine + Vector3.new(0, 0.24, 0)), "FF5FAE")
end

DECOR.neon_pulse = function(k)
	-- Скошенные плавники с неоновой кромкой.
	k.sides(function(side, v)
		local cf = CFrame.new(v + Vector3.new(0.04 * side, 0.05, 0.35)) * CFrame.Angles(R(-24), 0, R(-62 * side))
		k.box(Vector3.new(0.06, 0.66, 0.5), cf * CFrame.new(0, 0.3, 0), "15181E")
		k.box(Vector3.new(0.08, 0.66, 0.06), cf * CFrame.new(0, 0.3, -0.26), "33F0FF", M.Neon)
		k.box(Vector3.new(0.08, 0.06, 0.5), cf * CFrame.new(0, 0.63, 0), "33F0FF", M.Neon)
	end)
	k.box(Vector3.new(0.06, 0.4, 0.55), at(k.m.spine + Vector3.new(0, 0.16, 0)) * CFrame.Angles(R(-24), 0, 0), "15181E")
	k.box(Vector3.new(0.08, 0.06, 0.55), at(k.m.spine + Vector3.new(0, 0.38, -0.08)) * CFrame.Angles(R(-24), 0, 0), "33F0FF", M.Neon)
end

DECOR.deep_ocean = function(k)
	-- Спинной и боковые плавники, хвост.
	for i = 0, 2 do
		k.orb(Vector3.new(0.08, 0.62 - i * 0.14, 0.34), at(k.m.spine + Vector3.new(0, 0.18 - i * 0.03, i * 0.22 - 0.15)) * CFrame.Angles(R(-28), 0, 0), "2FC2B5")
	end
	k.sides(function(side, v)
		k.orb(Vector3.new(0.07, 0.72, 0.36), CFrame.new(v + Vector3.new(0.2 * side, -0.12, 0.1)) * CFrame.Angles(R(-30), 0, R(-112 * side)), "1F8FA0")
		k.orb(Vector3.new(0.07, 0.6, 0.26), CFrame.new(k.m.back + Vector3.new(0.16 * side, 0, 0.28)) * CFrame.Angles(R(70), 0, R(-36 * side)), "2FC2B5")
	end)
end

DECOR.frostbite = function(k)
	-- Снежная шапка и сосульки.
	k.orb(Vector3.new(0.7, 0.26, 0.6), at(k.m.spine + Vector3.new(0, 0.06, 0)), "FFFFFF", M.Snow)
	k.orb(Vector3.new(0.4, 0.22, 0.36), at(k.m.spine + Vector3.new(0.08, 0.18, 0.02)), "F4FBFF", M.Snow)
	for i, length in { 0.42, 0.3, 0.36 } do
		k.spike(CFrame.new(k.m.nozzle + Vector3.new((i - 2) * k.m.r * 0.8, -k.m.r * 0.75, 0.15)) * CFrame.Angles(R(180), 0, 0), length, 0.12, "BFE8FF", M.Ice, 0.15)
	end
	k.sides(function(side, v)
		k.spike(CFrame.new(v) * CFrame.Angles(0, 0, R(-70 * side)), 0.5, 0.2, "A8DCF7", M.Ice, 0.15)
	end)
end

DECOR.crystal_prism = function(k)
	for _, c in { { 0, 0, 0.78, "E9DDFF" }, { 34, 8, 0.55, "FFC9F0" }, { -34, -4, 0.6, "BFE4FF" }, { 8, 42, 0.46, "C9FFE6" } } do
		k.spike(at(k.m.spine) * CFrame.Angles(R(c[2] :: number), 0, R(c[1] :: number)), c[3] :: number, 0.2, c[4] :: string, M.Glass, 0.15)
	end
	k.sides(function(side, v)
		k.spike(CFrame.new(v) * CFrame.Angles(0, 0, R(-80 * side)), 0.4, 0.2, "D9C9FF", M.Glass, 0.15)
	end)
end

DECOR.volcanic = function(k)
	-- Маленький вулкан: камни и раскалённое жерло.
	for i = 0, 5 do
		local a = R(i * 60)
		k.box(Vector3.new(0.26, 0.34, 0.2), at(k.m.spine + Vector3.new(math.cos(a) * 0.2, 0.1, math.sin(a) * 0.2)) * CFrame.Angles(0, -a, R(20)), if i % 2 == 0 then "2B2321" else "3A2E2A", M.Basalt)
	end
	k.orb(Vector3.new(0.26, 0.18, 0.26), at(k.m.spine + Vector3.new(0, 0.26, 0)), "FF7A2A", M.Neon)
	k.sides(function(side, v)
		k.box(Vector3.new(0.5, 0.14, 0.36), outward(side, v) * CFrame.Angles(0, R(20), 0), "2B2321", M.Basalt)
		k.box(Vector3.new(0.38, 0.16, 0.05), outward(side, v) * CFrame.Angles(0, R(50), 0), "FF5A1F", M.Neon)
	end)
end

DECOR.cybernetic = function(k)
	-- Наплечные щитки и радар.
	k.sides(function(side, v)
		k.box(Vector3.new(0.62, 0.09, 0.8), outward(side, v + Vector3.new(0.03 * side, 0.05, 0)), "EEF1F4")
		k.box(Vector3.new(0.12, 0.11, 0.6), outward(side, v + Vector3.new(0.03 * side, 0.12, 0)), "FF3B3B", M.Neon)
	end)
	k.rod(0.4, 0.06, at(k.m.spine + Vector3.new(0, 0.2, 0)), "2B2E33", M.Metal)
	local dish = at(k.m.spine + Vector3.new(0, 0.46, 0)) * CFrame.Angles(R(-50), 0, 0)
	k.orb(Vector3.new(0.5, 0.12, 0.5), dish, "EEF1F4")
	k.orb(Vector3.one * 0.12, dish * CFrame.new(0, 0.12, 0), "FF3B3B", M.Neon)
end

DECOR.golden_relic = function(k)
	-- Скарабей: золотые крылья и нефритовый камень.
	k.sides(function(side, v)
		for i = 0, 2 do
			k.box(Vector3.new(0.05, 0.62 - i * 0.12, 0.16), CFrame.new(v + Vector3.new(0.02 * side, 0.1, 0.1 + i * 0.16)) * CFrame.Angles(R(22 + i * 10), 0, R(-42 * side)) * CFrame.new(0, 0.26, 0), "F2C14E", M.Metal)
		end
	end)
	k.orb(Vector3.new(0.42, 0.34, 0.5), at(k.m.spine + Vector3.new(0, 0.1, 0)), "2FA36B", M.Marble)
	k.ring(at(k.m.spine + Vector3.new(0, 0.04, 0)), 0.5, 0.07, "F2C14E", M.Metal, 10)
end

DECOR.celestial = function(k)
	-- Нимб и белые крылья.
	k.ring(at(k.m.top + Vector3.new(0, 0.28, 0)) * CFrame.Angles(R(12), 0, 0), 0.74, 0.06, "FFE39A", M.Neon, 16)
	k.sides(function(side, v)
		wing(k, side, v + Vector3.new(0, 0.1, 0.15), "FFFFFF", nil, 0.95)
	end)
end

DECOR.plasma_storm = function(k)
	-- Два разрядника и молния между ними.
	for _, side in { -1, 1 } do
		local foot = at(k.m.spine + Vector3.new(0.24 * side, 0, 0)) * CFrame.Angles(0, 0, R(-14 * side))
		k.rod(0.56, 0.09, foot * CFrame.new(0, 0.26, 0), "8A5CFF", M.Metal)
		for i = 0, 2 do
			k.rod(0.05, 0.2, foot * CFrame.new(0, 0.1 + i * 0.13, 0), "1F1033", M.Metal)
		end
		k.orb(Vector3.one * 0.18, foot * CFrame.new(0, 0.58, 0), "D9B8FF", M.Neon)
	end
	for i, seg in { { -0.2, 26 }, { 0, -34 }, { 0.2, 26 } } do
		k.box(Vector3.new(0.24, 0.04, 0.04), at(k.m.spine + Vector3.new(seg[1], 0.58 + (i % 2) * 0.03, 0)) * CFrame.Angles(0, 0, R(seg[2])), "F0DCFF", M.Neon)
	end
end

DECOR.cosmic_void = function(k)
	-- Планета с кольцом и спутник.
	local planet = at(k.m.spine + Vector3.new(0, 0.42, 0)) * CFrame.Angles(R(18), 0, R(22))
	k.orb(Vector3.one * 0.46, planet, "5B3FC4")
	k.orb(Vector3.new(0.47, 0.1, 0.47), planet, "8F76F2")
	k.ring(planet, 0.78, 0.05, "FFC2F0", M.Neon, 16)
	k.orb(Vector3.one * 0.15, at(k.m.spine + Vector3.new(0.42, 0.66, -0.12)), "E9E4FF")
	k.rod(0.24, 0.06, at(k.m.spine + Vector3.new(0, 0.1, 0)), "3B2A7A", M.Metal)
end

DECOR.aurora = function(k)
	-- Ленты сияния дугой над корпусом.
	for band, hex in { "2FD99A", "4FA8F0", "B070F0" } do
		for i = 0, 6 do
			local t = i / 6
			local x = (band - 2) * 0.2 + math.sin(t * 5 + band) * 0.1
			k.box(Vector3.new(0.05, 0.34 + math.sin(t * math.pi) * 0.2, 0.3), at(Vector3.new(x, k.m.spine.Y + 0.2 + math.sin(t * math.pi) * 0.2, k.m.spine.Z + 0.35 - t * 1.5)) * CFrame.Angles(0, R(math.cos(t * 5 + band) * 24), 0), hex, M.SmoothPlastic, 0.35)
		end
	end
end

DECOR.ancient_spirit = function(k)
	-- Мох, грибы и рунный камень.
	k.orb(Vector3.new(0.8, 0.2, 0.7), at(k.m.spine + Vector3.new(0, 0.03, 0)), "4E7A3A", M.Grass)
	for _, g in { { 0.16, 0.1, 0.34 }, { -0.18, -0.08, 0.24 } } do
		k.rod(g[3], 0.08, at(k.m.spine + Vector3.new(g[1], g[3] / 2, g[2])), "E9E2C8")
		k.orb(Vector3.new(g[3] * 0.95, g[3] * 0.55, g[3] * 0.95), at(k.m.spine + Vector3.new(g[1], g[3] + 0.02, g[2])), "8CFFB0", M.Neon)
	end
	k.sides(function(side, v)
		k.box(Vector3.new(0.4, 0.12, 0.5), outward(side, v) * CFrame.Angles(0, R(12), 0), "6E6A60", M.Slate)
		k.box(Vector3.new(0.24, 0.14, 0.05), outward(side, v), "8CFFB0", M.Neon)
		k.box(Vector3.new(0.05, 0.14, 0.24), outward(side, v) * CFrame.new(0.06, 0, 0), "8CFFB0", M.Neon)
	end)
end

DECOR.bramble_knight = function(k)
	-- Гребень игл и шипастые наплечники.
	for i = 0, 3 do
		k.spike(at(k.m.spine + Vector3.new(0, -0.04, 0.2 - i * 0.16)) * CFrame.Angles(R(30), 0, R(if i % 2 == 0 then 12 else -12)), 0.62 - math.abs(i - 1.5) * 0.08, 0.13, if i % 2 == 0 then "D9E29A" else "9C7A4E", M.Wood)
	end
	k.sides(function(side, v)
		k.orb(Vector3.new(0.3, 0.6, 0.62), CFrame.new(v), "5E4A32", M.Wood)
		for i = -1, 1 do
			k.spike(CFrame.new(v + Vector3.new(0.08 * side, 0.08, i * 0.18)) * CFrame.Angles(R(i * 24), 0, R(-72 * side)), 0.36, 0.11, "D9E29A", M.Wood)
		end
	end)
end

DECOR.lanternlight = function(k)
	-- Фонарь на крюке за корпусом.
	k.rod(0.7, 0.07, at(k.m.back + Vector3.new(0, 0.3, 0.06)), "B9925A", M.Metal)
	k.box(Vector3.new(0.07, 0.07, 0.46), at(k.m.back + Vector3.new(0, 0.64, 0.26)), "B9925A", M.Metal)
	local lamp = k.m.back + Vector3.new(0, 0.24, 0.46)
	k.rod(0.34, 0.34, at(lamp), "FFE2A0", M.Neon)
	for _, y in { -0.2, 0.2 } do
		k.rod(0.08, 0.42, at(lamp + Vector3.new(0, y, 0)), "8A6A3C", M.Metal)
	end
	for i = 0, 3 do
		local a = R(i * 90 + 45)
		k.rod(0.4, 0.04, at(lamp + Vector3.new(math.cos(a) * 0.19, 0, math.sin(a) * 0.19)), "8A6A3C", M.Metal)
	end
	k.rod(0.14, 0.05, at(lamp + Vector3.new(0, 0.32, 0)), "B9925A", M.Metal)
end

DECOR.kilnforged = function(k)
	-- Печная труба с огнём.
	k.rod(0.56, 0.36, at(k.m.spine + Vector3.new(0, 0.22, 0)), "8A4B2E", M.Brick)
	k.rod(0.12, 0.46, at(k.m.spine + Vector3.new(0, 0.5, 0)), "5E3020", M.Slate)
	k.orb(Vector3.new(0.28, 0.42, 0.28), at(k.m.spine + Vector3.new(0, 0.66, 0)), "FF8A2A", M.Neon)
	k.orb(Vector3.new(0.16, 0.26, 0.16), at(k.m.spine + Vector3.new(0, 0.64, 0)), "FFE27A", M.Neon)
	k.sides(function(side, v)
		k.box(Vector3.new(0.44, 0.09, 0.5), outward(side, v), "A8603C", M.Brick)
		k.box(Vector3.new(0.26, 0.11, 0.26), outward(side, v), "FF8A2A", M.Neon)
	end)
end

DECOR.cartographer = function(k)
	-- Компас на боку, свёрнутая карта, флажок.
	k.sides(function(side, v)
		local cf = outward(side, v)
		k.rod(0.08, 0.56, cf, "B8863B", M.Metal)
		k.rod(0.1, 0.46, cf, "FFF8E6")
		k.box(Vector3.new(0.4, 0.12, 0.06), cf * CFrame.Angles(0, R(40), 0), "D9483B")
		k.orb(Vector3.one * 0.1, cf * CFrame.new(0, 0.06, 0), "B8863B", M.Metal)
	end)
	local roll = at(k.m.spine + Vector3.new(0, 0.14, 0.05)) * CFrame.Angles(0, 0, R(90))
	k.rod(0.95, 0.24, roll, "F0DFB4", M.Fabric)
	k.rod(0.1, 0.27, roll, "D9483B", M.Fabric)
	k.rod(0.62, 0.05, at(k.m.spine + Vector3.new(0.3, 0.4, -0.1)), "8A5A33", M.Wood)
	k.box(Vector3.new(0.03, 0.22, 0.34), at(k.m.spine + Vector3.new(0.3, 0.58, 0.08)), "D9483B", M.Fabric)
end

DECOR.royal_gilt = function(k)
	-- Корона с камнями и бархатные кисти.
	local crown = at(k.m.top + Vector3.new(0, 0.12, 0))
	k.ring(crown, 0.62, 0.12, "F2C14E", M.Metal, 12)
	k.orb(Vector3.new(0.5, 0.3, 0.5), crown * CFrame.new(0, 0.04, 0), "6B2FA0", M.Fabric)
	for i = 0, 4 do
		local cf = crown * CFrame.Angles(0, R(i * 72), 0) * CFrame.new(0, 0.06, 0.31)
		k.spike(cf, 0.32, 0.14, "F2C14E", M.Metal)
		k.orb(Vector3.one * 0.11, cf * CFrame.new(0, 0.36, 0), if i % 2 == 0 then "FF5A7A" else "6FE3FF", M.Neon)
	end
	k.sides(function(side, v)
		k.rod(0.32, 0.12, CFrame.new(v + Vector3.new(0.06 * side, -0.16, 0)), "6B2FA0", M.Fabric)
		k.orb(Vector3.one * 0.16, CFrame.new(v + Vector3.new(0.06 * side, 0.04, 0)), "F2C14E", M.Metal)
	end)
end

DECOR.prism_archive = function(k)
	-- Банка с маленьким экспонатом-слаймом и бирка.
	local jar = k.m.spine + Vector3.new(0, 0.28, 0)
	k.rod(0.08, 0.5, at(jar + Vector3.new(0, -0.26, 0)), "B8863B", M.Metal)
	k.orb(Vector3.new(0.3, 0.26, 0.3), at(jar + Vector3.new(0, -0.08, 0)), "FF8FD0")
	for _, x in { -0.06, 0.06 } do
		k.orb(Vector3.one * 0.05, at(jar + Vector3.new(x, -0.05, 0.14)), "2B2140")
	end
	k.rod(0.5, 0.46, at(jar), "DDF3FF", M.Glass, 0.65)
	k.rod(0.1, 0.36, at(jar + Vector3.new(0, 0.3, 0)), "8A5A33", M.Wood)
	k.box(Vector3.new(0.26, 0.17, 0.03), at(jar + Vector3.new(0, -0.18, 0.26)), "FFF8E6")
end

DECOR.meadow_bloom = function(k)
	-- Ромашки и клевер.
	flower(k, at(k.m.spine + Vector3.new(0, 0.18, 0)) * CFrame.Angles(R(-18), 0, 0), 0.52, "FFFFFF", "FFD23D")
	flower(k, at(k.m.spine + Vector3.new(0.3, 0.06, 0.12)) * CFrame.Angles(0, 0, R(-34)), 0.36, "FFC4E1", "FFE98A")
	leaf(k, at(k.m.spine) * CFrame.Angles(R(50), 0, R(40)), 0.46, "4FAE4A")
	leaf(k, at(k.m.spine) * CFrame.Angles(R(-50), 0, R(34)), 0.4, "6CC85E")
	k.sides(function(side, v)
		flower(k, outward(side, v), 0.42, if side > 0 then "FFFFFF" else "BFE4FF", "FFD23D")
	end)
end

function SkinOrnaments.has(skinId: string): boolean
	return DECOR[skinId] ~= nil
end

function SkinOrnaments.apply(model: Model, skinId: string, styleId: string)
	for _, child in model:GetChildren() do
		if child:GetAttribute("Role") == "Decor" then
			child:Destroy()
		end
	end
	local rig = model.PrimaryPart
	local decorate = DECOR[skinId]
	if rig == nil or decorate == nil then
		return
	end
	decorate(kit(model, rig, MOUNTS[styleId] or MOUNTS.compact))
end

return SkinOrnaments
