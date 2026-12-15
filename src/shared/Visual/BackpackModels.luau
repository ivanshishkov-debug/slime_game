--!strict
--[[
	BackpackModels — модели рюкзаков для слаймов (Config/BackpackSkins) и маленькие слаймы внутри.

	BackpackModels.build(id) -> Model
	  PrimaryPart «Rig» — невидимая точка у спины: рюкзак растёт от неё в +Z (наружу), лицом к камере за игроком.
	  Места для слаймов — Attachment «Slot1..N» с атрибутами Size (ширина слайма) и Motion (Config.motion).
	BackpackModels.slots(model) -> { Attachment }  -- по убыванию размера: самое видное место первым
	BackpackModels.slime(speciesId, variant, width) -> Model — безопасная копия без физики, голоса и ИИ,
	  лицом в +Z. Это не существо: настоящие лежат в data.slimeBag на сервере.
	BackpackModels.demo(id) -> Model — рюкзак с примером слаймов для магазина и коллекции.

	Детали невесомы, без коллизий и лучей. Форма собрана из Blender-мешей (MeshLibrary) и эллипсоидов.
]]

local Shared = script.Parent.Parent
local BackpackSkins = require(Shared.Config.BackpackSkins)
local CreatureModels = require(script.Parent.CreatureModels)
local MeshLibrary = require(script.Parent.MeshLibrary)

local BackpackModels = {}

local M = Enum.Material
local rad = math.rad

type Kit = {
	box: (size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part,
	orb: (size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part,
	rod: (length: number, d: number, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part, -- вдоль Y
	mesh: (key: string, size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?) -> Part,
	ring: (cf: CFrame, d: number, thickness: number, hex: string, material: Enum.Material?, segments: number?) -> (), -- вокруг Y
	light: (part: Part, hex: string, range: number, brightness: number) -> (),
	slot: (at: Vector3, size: number) -> (),
	straps: (hex: string) -> (),
}

local function kit(model: Model, rig: Part, motion: string): Kit
	local slots = 0
	local function part(size: Vector3, cf: CFrame, hex: string, material: Enum.Material?, transparency: number?): Part
		local p = Instance.new("Part")
		p.Name = "Pack"
		p.Size = size
		p.Color = Color3.fromHex(hex)
		p.Material = material or M.SmoothPlastic
		p.Transparency = transparency or 0
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = rig.CFrame * cf
		local weld = Instance.new("Weld")
		weld.Part0 = rig
		weld.Part1 = p
		weld.C0 = cf
		weld.Parent = p
		p.Parent = model
		return p
	end
	local self: any = {}
	self.box = part
	self.orb = function(size, cf, hex, material, transparency)
		local p = part(size, cf, hex, material, transparency)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	self.rod = function(length, d, cf, hex, material, transparency)
		local p = part(Vector3.new(length, d, d), cf * CFrame.Angles(0, 0, rad(90)), hex, material, transparency)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	self.mesh = function(key, size, cf, hex, material, transparency)
		local p = part(size, cf, hex, material, transparency)
		MeshLibrary.apply(p, key)
		return p
	end
	self.ring = function(cf, d, thickness, hex, material, segments)
		local n = segments or 14
		local length = math.pi * d / n + thickness * 0.3
		for i = 1, n do
			part(Vector3.new(thickness, thickness, length), cf * CFrame.Angles(0, i / n * math.pi * 2, 0) * CFrame.new(d / 2, 0, 0), hex, material)
		end
	end
	self.light = function(p, hex, range, brightness)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromHex(hex)
		l.Range = range
		l.Brightness = brightness
		l.Shadows = false
		l.Parent = p
	end
	self.slot = function(at, size)
		slots += 1
		local a = Instance.new("Attachment")
		a.Name = `Slot{slots}`
		a.Position = at
		a:SetAttribute("Size", size)
		a:SetAttribute("Motion", motion)
		a.Parent = rig
	end
	self.straps = function(hex)
		for _, side in { -1, 1 } do
			part(Vector3.new(0.22, 1.7, 0.12), CFrame.new(side * 0.62, 0.15, -1.08), hex, M.Fabric)
			part(Vector3.new(0.22, 0.12, 1.15), CFrame.new(side * 0.62, 0.98, -0.52), hex, M.Fabric)
			part(Vector3.new(0.18, 0.12, 1.1), CFrame.new(side * 0.8, -0.68, -0.52), hex, M.Fabric)
		end
	end
	return self :: Kit
end

-- Прозрачность «стекла». Материал — SmoothPlastic: настоящий Glass в Roblox прячет за собой другие прозрачные детали.
local GLASS = 0.8

local BUILDERS: { [string]: (Kit) -> () } = {
	explorer = function(k)
		k.straps("7A4E2C")
		k.mesh("satchel", Vector3.new(2, 2.2, 1.15), CFrame.new(0, -0.05, 0.6), "C49A62", M.Fabric)
		k.mesh("flap", Vector3.new(1.75, 0.8, 1.2), CFrame.new(0, 0.82, 0.62), "8A5A33", M.Leather)
		-- Скатка сверху.
		k.rod(2.1, 0.5, CFrame.new(0, 1.42, 0.5) * CFrame.Angles(0, 0, rad(90)), "5E8F6A", M.Fabric)
		for _, x in { -0.6, 0.6 } do
			k.rod(0.16, 0.56, CFrame.new(x, 1.42, 0.5) * CFrame.Angles(0, 0, rad(90)), "7A4E2C", M.Leather)
		end
		-- Большой иллюминатор наружу.
		k.ring(CFrame.new(0, -0.2, 1.2) * CFrame.Angles(rad(90), 0, 0), 1.42, 0.16, "D9A94A", M.Metal, 18)
		k.orb(Vector3.new(1.34, 1.34, 0.9), CFrame.new(0, -0.2, 1.1), "D8F3FF", M.SmoothPlastic, GLASS)
		k.orb(Vector3.new(1.3, 1.3, 0.2), CFrame.new(0, -0.2, 1.08), "4A3524")
		k.slot(Vector3.new(0, -0.28, 1.32), 0.95)
		-- Баночки по бокам.
		for _, side in { -1, 1 } do
			k.rod(0.95, 0.72, CFrame.new(side * 1.22, -0.45, 0.62), "D8F3FF", M.SmoothPlastic, GLASS)
			k.rod(0.14, 0.78, CFrame.new(side * 1.22, 0.08, 0.62), "D9A94A", M.Metal)
			k.rod(0.12, 0.78, CFrame.new(side * 1.22, -0.95, 0.62), "8A5A33", M.Leather)
			k.slot(Vector3.new(side * 1.22, -0.58, 0.62), 0.56)
		end
	end,
	picnic = function(k)
		k.straps("A34A3A")
		k.mesh("basket", Vector3.new(2.3, 1.75, 1.8), CFrame.new(0, -0.25, 0.95), "D9A25A", M.Wood)
		-- Клетчатая салфетка свисает через край.
		for i = -2, 2 do
			for j = 0, 1 do
				k.box(Vector3.new(0.3, 0.3, 0.06), CFrame.new(i * 0.3, 0.42 - j * 0.3, 1.82 - j * 0.1) * CFrame.Angles(rad(-14), 0, 0), if (i + j) % 2 == 0 then "E8584A" else "FFF6EA", M.Fabric)
			end
		end
		k.orb(Vector3.new(1.9, 0.4, 1.45), CFrame.new(0, 0.32, 0.95), "FFF1DC", M.Fabric)
		for i = 0, 8 do
			local a = math.pi * i / 8
			k.box(Vector3.new(0.14, 0.42, 0.14), CFrame.new(math.cos(a) * 1.02, 0.5 + math.sin(a) * 0.95, 0.95) * CFrame.Angles(0, 0, a), "B97F3E", M.Wood)
		end
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			k.orb(Vector3.new(0.2, 0.2, 0.08), CFrame.new(0.95 + math.cos(a) * 0.15, 0.75 + math.sin(a) * 0.15, 1.5), "FFFFFF")
		end
		k.orb(Vector3.new(0.16, 0.16, 0.12), CFrame.new(0.95, 0.75, 1.54), "FFD23F")
		k.slot(Vector3.new(-0.5, 0.86, 1.1), 0.84)
		k.slot(Vector3.new(0.4, 0.94, 0.8), 0.9)
		k.slot(Vector3.new(0.14, 0.78, 1.5), 0.68)
	end,
	fishbowl = function(k)
		k.straps("2E6FA8")
		local c = CFrame.new(0, 0.05, 1.25)
		k.orb(Vector3.new(2.5, 2.3, 2.3), c, "DDF6FF", M.SmoothPlastic, GLASS + 0.04)
		k.orb(Vector3.new(2.34, 1.75, 2.14), c * CFrame.new(0, -0.22, 0), "5CC6F2", M.SmoothPlastic, 0.7)
		k.ring(c * CFrame.new(0, 1.02, 0), 1.35, 0.18, "E8B84A", M.Metal, 16)
		k.ring(c * CFrame.new(0, -0.98, 0), 1.5, 0.22, "E8B84A", M.Metal, 16)
		k.box(Vector3.new(1.3, 1.5, 0.14), CFrame.new(0, 0, 0.06), "E8B84A", M.Metal)
		local pebbles = { "F4D9B0", "FF9E8A", "9BE0C8", "FFE08A", "C9B6FF" }
		for i = 1, 10 do
			local a = i / 10 * math.pi * 2
			local r = 0.28 + (i % 3) * 0.17
			k.orb(Vector3.new(0.34, 0.22, 0.3), c * CFrame.new(math.cos(a) * r, -0.92, math.sin(a) * r), pebbles[i % 5 + 1])
		end
		k.rod(0.5, 0.3, c * CFrame.new(-0.42, -0.68, 0.2), "FFC9DC")
		k.mesh("star", Vector3.new(0.3, 0.3, 0.1), c * CFrame.new(-0.42, -0.28, 0.2), "FFE08A", M.Neon)
		for i, at in { Vector3.new(0.6, 0.2, 0.5), Vector3.new(-0.7, 0.45, 0.3), Vector3.new(0.2, 0.6, -0.2) } do
			k.orb(Vector3.one * (0.1 + i * 0.03), c * CFrame.new(at), "FFFFFF", M.Glass, 0.4)
		end
		k.slot(Vector3.new(0.42, -0.1, 1.75), 0.8)
		k.slot(Vector3.new(-0.5, 0.3, 1.55), 0.66)
		k.slot(Vector3.new(0, -0.5, 1.2), 0.6)
	end,
	toadstool = function(k)
		k.straps("6B4630")
		k.orb(Vector3.new(1.75, 2.1, 1.5), CFrame.new(0, -0.35, 0.85), "FFF1DC")
		k.mesh("shroom", Vector3.new(3, 1.45, 2.7), CFrame.new(0, 0.85, 0.95), "E8483C")
		for _, spot in { { 0.1, 1.5, 1.25, 0.6 }, { -0.85, 1.2, 1.5, 0.42 }, { 0.85, 1.15, 1.55, 0.46 }, { -0.3, 0.95, 2.1, 0.36 }, { 0.45, 1.48, 0.6, 0.4 } } do
			k.orb(Vector3.new(spot[4], spot[4] * 0.5, spot[4]), CFrame.new(spot[1], spot[2], spot[3]) * CFrame.Angles(rad(28), 0, rad(-spot[1] * 30)), "FFF8EE")
		end
		k.rod(0.6, 0.26, CFrame.new(-0.95, 1.6, 0.6), "8A5A40", M.Brick)
		k.ring(CFrame.new(0, -0.35, 1.58) * CFrame.Angles(rad(90), 0, 0), 1.06, 0.14, "8A5A33", M.Wood, 14)
		k.orb(Vector3.new(0.96, 0.96, 0.14), CFrame.new(0, -0.35, 1.52), "FFD98A", M.Neon, 0.1)
		k.orb(Vector3.new(1, 1, 0.6), CFrame.new(0, -0.35, 1.62), "E6F7FF", M.SmoothPlastic, GLASS)
		k.box(Vector3.new(1, 0.1, 0.2), CFrame.new(0, -0.95, 1.62), "8A5A33", M.Wood)
		for i = -1, 1 do
			k.orb(Vector3.one * 0.2, CFrame.new(i * 0.28, -0.84, 1.68), if i == 0 then "FFD23F" else "FF8FB1")
		end
		k.slot(Vector3.new(0, -0.42, 1.72), 0.72)
		k.slot(Vector3.new(0.5, 1.78, 1), 0.66)
		k.slot(Vector3.new(-0.38, 1.82, 1.05), 0.5)
	end,
	snail = function(k)
		k.straps("8A4A66")
		-- Спираль меша смотрит вбок (X): поворот на 90° кладёт её лицом к камере.
		k.mesh("snail", Vector3.new(1.75, 2.5, 2.9), CFrame.new(0, 0.2, 0.95) * CFrame.Angles(0, rad(90), 0), "F2A9C4")
		-- Завиток по раковине, чтобы спираль читалась издалека.
		for i = 0, 22 do
			local t = i / 22
			local a = t * math.pi * 2 * 1.5
			local reach = 0.72 + t * 0.62
			k.orb(Vector3.new(0.2 + t * 0.12, 0.2 + t * 0.12, 0.12), CFrame.new(math.cos(a) * reach * 0.98, 0.2 + math.sin(a) * reach * 0.86, 1.72 - t * 0.42), if i % 2 == 0 then "D9799F" else "FFD9E6")
		end
		k.ring(CFrame.new(0.08, 0.2, 1.72) * CFrame.Angles(rad(90), 0, 0), 1.06, 0.15, "FFE3A8", M.Metal, 14)
		k.orb(Vector3.new(1, 1, 0.12), CFrame.new(0.08, 0.2, 1.62), "7A3A58")
		k.orb(Vector3.new(1, 1, 0.75), CFrame.new(0.08, 0.2, 1.75), "FFF3F8", M.SmoothPlastic, GLASS)
		k.slot(Vector3.new(0.08, 0.14, 1.85), 0.74)
		for i, at in { Vector3.new(-1.02, 0.85, 1.35), Vector3.new(1.08, -0.5, 1.35) } do
			k.ring(CFrame.new(at) * CFrame.Angles(rad(90), 0, 0), 0.7, 0.12, "FFE3A8", M.Metal, 12)
			k.orb(Vector3.new(0.66, 0.66, 0.1), CFrame.new(at - Vector3.new(0, 0, 0.08)), "7A3A58")
			k.orb(Vector3.new(0.66, 0.66, 0.5), CFrame.new(at), "FFF3F8", M.SmoothPlastic, GLASS)
			k.slot(at + Vector3.new(0, -0.05, 0.12), 0.48)
			k.orb(Vector3.one * 0.16, CFrame.new(at + Vector3.new(if i == 1 then -0.42 else 0.42, 0.1, 0)), "FFD98A", M.Neon)
		end
	end,
	greenhouse = function(k)
		k.straps("3E6B45")
		local copper = "C9764A"
		k.box(Vector3.new(2.2, 0.4, 1.6), CFrame.new(0, -1.05, 0.95), "8A5A3C", M.Wood)
		k.box(Vector3.new(2, 0.2, 1.4), CFrame.new(0, -0.82, 0.95), "5A3A28", M.Ground)
		k.box(Vector3.new(2, 1.7, 1.4), CFrame.new(0, 0.05, 0.95), "E2FBF0", M.SmoothPlastic, GLASS + 0.04)
		for _, x in { -1, 1 } do
			for _, z in { 0.25, 1.65 } do
				k.box(Vector3.new(0.12, 1.75, 0.12), CFrame.new(x, 0.05, z), copper, M.Metal)
			end
			k.box(Vector3.new(0.12, 0.12, 1.5), CFrame.new(x, 0.9, 0.95), copper, M.Metal)
			k.box(Vector3.new(1.32, 0.07, 1.5), CFrame.new(x * 0.52, 1.26, 0.95) * CFrame.Angles(0, 0, rad(-x * 36)), "E2FBF0", M.SmoothPlastic, 0.6)
			k.box(Vector3.new(1.4, 0.12, 0.12), CFrame.new(x * 0.53, 1.28, 1.68) * CFrame.Angles(0, 0, rad(-x * 36)), copper, M.Metal)
		end
		k.box(Vector3.new(2.1, 0.12, 0.12), CFrame.new(0, 0.9, 1.65), copper, M.Metal)
		k.box(Vector3.new(0.14, 0.14, 1.6), CFrame.new(0, 1.66, 0.95), copper, M.Metal)
		k.mesh("fern", Vector3.new(0.95, 1.25, 0.95), CFrame.new(-0.62, -0.15, 0.6), "6CCB7A")
		k.mesh("fern", Vector3.new(0.8, 1, 0.8), CFrame.new(0.68, -0.28, 0.55), "4FB58A")
		for i, at in { Vector3.new(-0.8, -0.6, 1.42), Vector3.new(0.85, -0.6, 1.4) } do
			k.orb(Vector3.new(0.26, 0.2, 0.26), CFrame.new(at), if i == 1 then "FF8FB1" else "FFD23F")
		end
		k.slot(Vector3.new(-0.36, -0.4, 1.3), 0.82)
		k.slot(Vector3.new(0.5, -0.46, 1.2), 0.66)
		k.slot(Vector3.new(0.1, 0.35, 0.7), 0.5)
	end,
	cloud_nest = function(k)
		k.straps("8FB4E8")
		for _, puff in {
			{ 0, -0.5, 1, 2.5, 1.2, 1.9 }, { -1, -0.25, 1, 1.2, 1.1, 1.3 }, { 1, -0.3, 1.05, 1.25, 1.05, 1.3 }, { 0, -0.2, 1.75, 1.5, 0.9, 0.9 },
			{ -0.6, 0.05, 0.45, 1.2, 1, 0.9 }, { 0.65, 0.1, 0.45, 1.2, 1, 0.9 },
		} do
			k.orb(Vector3.new(puff[4], puff[5], puff[6]), CFrame.new(puff[1], puff[2], puff[3]), "F6FAFF", M.SmoothPlastic, 0.06)
		end
		k.orb(Vector3.new(1.9, 0.5, 1.4), CFrame.new(0, -1, 1), "C9DCF5", M.SmoothPlastic, 0.1)
		-- Радуга над гнездом.
		for index, hex in { "FF8A8A", "FFD36B", "8FE38A", "7FC4FF" } do
			local r = 1.5 - index * 0.13
			for i = 0, 10 do
				local a = math.pi * i / 10
				k.box(Vector3.new(0.13, r * 0.34, 0.16), CFrame.new(math.cos(a) * r, 0.1 + math.sin(a) * r, 0.35) * CFrame.Angles(0, 0, a), hex, M.SmoothPlastic, 0.12)
			end
		end
		k.mesh("star", Vector3.new(0.42, 0.4, 0.15), CFrame.new(0.95, 1.2, 0.75) * CFrame.Angles(0, rad(180), rad(12)), "FFE9A0", M.Neon)
		k.slot(Vector3.new(-0.62, 0.4, 1.25), 0.82)
		k.slot(Vector3.new(0.5, 0.42, 1.2), 0.86)
		k.slot(Vector3.new(0, 0.2, 1.95), 0.62)
	end,
	geode = function(k)
		k.straps("4A4458")
		-- Открытая сторона геоды смотрит наружу (+Z).
		k.mesh("geode", Vector3.new(2.7, 2.7, 1.85), CFrame.new(0, 0.1, 0.85) * CFrame.Angles(0, math.pi, 0), "5E566E", M.Slate)
		k.orb(Vector3.new(2.15, 2.15, 1), CFrame.new(0, 0.1, 0.72), "6A3FB8", M.SmoothPlastic, 0.05)
		local glow = k.orb(Vector3.new(1.5, 1.5, 0.5), CFrame.new(0, 0.1, 0.95), "C79BFF", M.Neon, 0.45)
		k.light(glow, "B98CFF", 7, 1)
		for i = 1, 9 do
			local a = i / 9 * math.pi * 2
			local h = 0.55 + (i % 3) * 0.18
			k.mesh("icecluster", Vector3.new(0.5, h, 0.5), CFrame.new(math.cos(a) * 0.95, 0.1 + math.sin(a) * 0.95, 1.2) * CFrame.Angles(0, 0, a + rad(90)) * CFrame.Angles(rad(30), 0, 0), if i % 2 == 0 then "B48CFF" else "E3CCFF", M.Glass, 0.12)
		end
		k.slot(Vector3.new(0.1, 0.3, 1.5), 0.82)
		k.slot(Vector3.new(-0.45, -0.35, 1.45), 0.6)
		k.slot(Vector3.new(0.52, -0.4, 1.42), 0.52)
	end,
	neon_tubes = function(k)
		k.straps("20242E")
		k.box(Vector3.new(2.5, 2.1, 0.45), CFrame.new(0, 0.1, 0.3), "171A22", M.SmoothPlastic)
		k.box(Vector3.new(2.2, 0.3, 1), CFrame.new(0, -1.05, 0.75), "20242E", M.Metal)
		k.box(Vector3.new(2.2, 0.3, 1), CFrame.new(0, 1.3, 0.75), "20242E", M.Metal)
		for index, hex in { "27F2FF", "FF4FD8", "B6FF3D" } do
			local x = (index - 2) * 0.78
			k.rod(2.1, 0.68, CFrame.new(x, 0.12, 0.95), "E6FBFF", M.SmoothPlastic, GLASS + 0.04)
			for _, y in { -0.85, -0.2, 0.45, 1.1 } do
				k.ring(CFrame.new(x, y, 0.95), 0.74, 0.07, hex, M.Neon, 10)
			end
			k.box(Vector3.new(0.5, 0.08, 0.06), CFrame.new(x, 1.3, 1.27), hex, M.Neon)
			k.slot(Vector3.new(x, 0.12, 0.98), 0.56)
		end
		k.box(Vector3.new(2.3, 0.07, 0.07), CFrame.new(0, -1.05, 1.27), "27F2FF", M.Neon)
	end,
	frost_lantern = function(k)
		k.straps("3E5E9C")
		local c = CFrame.new(0, 0.2, 1.2)
		k.mesh("cage", Vector3.new(2.35, 3.1, 2.2), c, "5E7FC0", M.Metal)
		k.orb(Vector3.new(1.95, 1.95, 1.85), c * CFrame.new(0, -0.22, 0), "D9FAFF", M.SmoothPlastic, GLASS)
		local heart = k.orb(Vector3.new(0.6, 0.6, 0.6), c * CFrame.new(0, 0.3, -0.5), "BFF6FF", M.Neon, 0.2)
		k.light(heart, "8FEAFF", 9, 1.2)
		k.mesh("icecluster", Vector3.new(0.9, 0.7, 0.9), c * CFrame.new(0, -1.02, 0), "BFF3FF", M.Glass, 0.2)
		for _, side in { -1, 1 } do
			k.mesh("antler", Vector3.new(0.75, 0.95, 0.5), CFrame.new(side * 0.5, 1.85, 1.1) * CFrame.Angles(0, if side > 0 then rad(180) else 0, 0), "DDF8FF", M.Glass, 0.1)
		end
		for i = 0, 5 do
			local a = i / 6 * math.pi * 2
			k.orb(Vector3.one * 0.16, c * CFrame.new(math.cos(a) * 1.1, 0.72, math.sin(a) * 1.05), "EFFFFF", M.Neon)
		end
		k.slot(Vector3.new(0.15, -0.1, 1.65), 0.78)
		k.slot(Vector3.new(-0.42, 0.35, 1.4), 0.56)
		k.slot(Vector3.new(-0.1, -0.5, 1.3), 0.5)
	end,
	orrery = function(k)
		k.straps("6B4A1E")
		k.box(Vector3.new(1.2, 1.6, 0.16), CFrame.new(0, 0, 0.06), "B8863B", M.Metal)
		k.rod(0.9, 0.16, CFrame.new(0, 0.2, 0.55) * CFrame.Angles(rad(90), 0, 0), "B8863B", M.Metal)
		local sun = k.orb(Vector3.new(0.72, 0.72, 0.72), CFrame.new(0, 0.2, 1.3), "FFD36B", M.Neon)
		k.light(sun, "FFD98A", 10, 1.3)
		for i = 1, 8 do
			k.mesh("star", Vector3.new(0.16, 0.5, 0.1), CFrame.new(0, 0.2, 1.3) * CFrame.Angles(0, 0, i / 8 * math.pi * 2) * CFrame.new(0, 0.5, 0), "FFF0B0", M.Neon, 0.25)
		end
		k.ring(CFrame.new(0, 0.2, 1.3) * CFrame.Angles(rad(68), 0, rad(14)), 2.4, 0.09, "E8C06A", M.Metal, 26)
		k.ring(CFrame.new(0, 0.2, 1.3) * CFrame.Angles(rad(100), 0, rad(-22)), 2.8, 0.06, "C99A4A", M.Metal, 26)
		k.ring(CFrame.new(0, 0.2, 1.3) * CFrame.Angles(rad(90), 0, 0), 1.5, 0.05, "FFE7A8", M.Metal, 20)
		for i = 1, 5 do
			k.slot(Vector3.new(0, 0.2, 1.3), if i == 1 then 0.6 else 0.5)
		end
	end,
}

local function build(id: string): Model
	local def = BackpackSkins.get(id)
	local model = Instance.new("Model")
	model.Name = `Backpack_{def.id}`
	local rig = Instance.new("Part")
	rig.Name = "Rig"
	rig.Size = Vector3.one * 0.2
	rig.Transparency = 1
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.Massless = true
	rig.CFrame = CFrame.identity
	rig.Parent = model
	model.PrimaryPart = rig
	model:SetAttribute("BackpackId", def.id)
	model:SetAttribute("Motion", def.motion)
	BUILDERS[def.id](kit(model, rig, def.motion))
	return model
end

function BackpackModels.slots(model: Model): { Attachment }
	local list: { Attachment } = {}
	for _, child in (model.PrimaryPart :: BasePart):GetChildren() do
		if child:IsA("Attachment") and string.match(child.Name, "^Slot%d+$") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		local sa, sb = a:GetAttribute("Size") :: number, b:GetAttribute("Size") :: number
		return if sa == sb then a.Name < b.Name else sa > sb
	end)
	return list
end

local templates: { [string]: Model } = {}
function BackpackModels.build(id: string): Model
	local key = BackpackSkins.get(id).id
	local template = templates[key]
	if template == nil then
		template = build(key)
		templates[key] = template
	end
	return template:Clone()
end

function BackpackModels.slime(speciesId: string, variant: string?, width: number): Model
	local source = CreatureModels.get(speciesId)
	if variant then
		CreatureModels.applyVariant(source, variant)
	end
	local body = source.PrimaryPart :: BasePart
	local shell = source:FindFirstChild("Shell") :: BasePart
	local k = width / math.max(shell.Size.X, 0.1)
	local result = Instance.new("Model")
	result.Name = "PackSlime"
	local root = Instance.new("Part")
	root.Name = "Rig"
	root.Size = Vector3.one * 0.1
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Massless = true
	root.CFrame = CFrame.identity
	root.Parent = result
	result.PrimaryPart = root
	-- Сначала запоминаем места, потом разбираем сварку: иначе правка одной детали тянет остальные.
	local parts: { { part: BasePart, offset: CFrame } } = {}
	for _, part in source:GetChildren() do
		if part:IsA("BasePart") and part ~= body then
			table.insert(parts, { part = part, offset = body.CFrame:ToObjectSpace(part.CFrame) })
		end
	end
	for _, entry in parts do
		local part = entry.part
		for _, d in part:GetDescendants() do
			if not d:IsA("SpecialMesh") then
				d:Destroy()
			end
		end
		local mesh = part:FindFirstChildOfClass("SpecialMesh")
		part.Size *= k
		if mesh and mesh.MeshType == Enum.MeshType.FileMesh then
			mesh.Scale *= k
		end
		if part.Material == M.Glass then
			part.Material = M.SmoothPlastic
			if part.Name == "Shell" then
				part.Transparency = 0.06 -- за стенкой рюкзака желе должно читаться цветом
			end
		end
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		-- Лицо слайма смотрит в −Z, а рюкзак — в +Z.
		local cf = CFrame.Angles(0, math.pi, 0) * CFrame.new(entry.offset.Position * k) * entry.offset.Rotation
		part.CFrame = cf
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = part
		weld.C0 = cf
		weld.Parent = part
		part.Parent = result
	end
	source:Destroy()
	return result
end

local DEMO = { "mossbun", "petalpuff", "puddlepuff", "honeyblob", "sproutling" }
function BackpackModels.demo(id: string): Model
	local model = BackpackModels.build(id)
	local rig = model.PrimaryPart :: BasePart
	for index, slot in BackpackModels.slots(model) do
		local slime = BackpackModels.slime(DEMO[(index - 1) % #DEMO + 1], nil, slot:GetAttribute("Size") :: number)
		local at = CFrame.new(slot.Position)
		if model:GetAttribute("Motion") == "orbit" then
			local a = index / 5 * math.pi * 2
			at *= CFrame.new(math.cos(a) * 1.15, math.sin(a) * 1.05, math.sin(a) * 0.3)
		end
		for _, part in slime:GetChildren() do
			if part:IsA("BasePart") and part ~= slime.PrimaryPart then
				local offset = part.CFrame
				for _, weld in part:GetChildren() do
					if weld:IsA("Weld") then
						weld:Destroy()
					end
				end
				part.CFrame = rig.CFrame * at * offset
				part.Parent = model
			end
		end
		slime:Destroy()
	end
	return model
end

return BackpackModels
