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

local MeshLibrary = require(ReplicatedStorage.Shared.Visual.MeshLibrary)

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
local function meshed(model: Model, name: string, key: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = part(model, name, size, offset, color, material, transparency)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = MESH_IDS[key]
	mesh.Scale = size / MESH_UNIT
	mesh.Parent = p
	return p
end

-- Деталь с мешем из MeshLibrary (рога, друзы…).
local function library(model: Model, name: string, key: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = part(model, name, size, offset, color, material, transparency)
	MeshLibrary.apply(p, key)
	return p
end

local function block(model: Model, name: string, size: Vector3, offset: CFrame, color: Color3): Part
	local p = part(model, name, size, offset, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Brick
	mesh.Parent = p
	return p
end

-- Роль детали в ярости (клиент): "body" — тело темнеет/меняет тон, "accent" — светящиеся детали разгораются,
-- "eye" — блики глаз краснеют.
local function rage<T>(p: T, kind: string): T
	local instance: any = p
	instance:SetAttribute("Rage", kind)
	return p
end

-- Эллипсоид тела W×H×D (доли size) с центром на высоте cy: точка поверхности по направлению и Z передней стороны.
local function shape(s: number, W: number, H: number, D: number, cy: number)
	local function surface(dir: Vector3): Vector3
		local d = dir.Unit
		local k = 1 / math.sqrt((d.X / (W / 2)) ^ 2 + (d.Y / (H / 2)) ^ 2 + (d.Z / (D / 2)) ^ 2)
		return d * k * s + Vector3.new(0, cy * s, 0)
	end
	local function frontZ(x: number, y: number): number
		local k = 1 - (x / (W / 2)) ^ 2 - ((y - cy) / (H / 2)) ^ 2
		return -(D / 2) * math.sqrt(math.max(k, 0)) * s
	end
	return surface, frontZ
end

-- Общее завершение: свет, атрибуты для клиента (анимации, ярость, цвет снарядов).
local function finish(model: Model, body: BasePart, def: any, rageLook: { body: Color3, bodyMix: number, accent: Color3, accentMix: number, projectile: Color3 }): (Model, BasePart)
	local light = Instance.new("PointLight")
	light.Color = def.colors.glow
	light.Range = def.size * 1.4
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = body
	model:SetAttribute("Animated", true)
	model:SetAttribute("Size", def.size)
	model:SetAttribute("RageBody", rageLook.body)
	model:SetAttribute("RageBodyMix", rageLook.bodyMix)
	model:SetAttribute("RageAccent", rageLook.accent)
	model:SetAttribute("RageAccentMix", rageLook.accentMix)
	model:SetAttribute("ProjectileColor", rageLook.projectile)
	-- Root — единственная деталь, которую двигает сервер; остальные ставит клиент (BossVisualController).
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Transparency = 1
	root.Size = Vector3.one * def.size * 0.8
	root.Color = body.Color
	root:SetAttribute("Offset", CFrame.identity)
	root.CFrame = CFrame.identity
	root.Parent = model
	model.PrimaryPart = root
	return model, root
end

local function newModel(def: any): Model
	local model = Instance.new("Model")
	model.Name = `Boss_{def.id}`
	return model
end

-- Old Thistlehide: старый ворчливый моховой слайм. Мшистая «шуба» на спине, веер игл, листья-уши,
-- насупленные брови, нижние клыки, цветочки во мху. Иглы при замахе встают дыбом (клиент).
local function thistlehide(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local rng = Random.new(7) -- одинаковая раскладка игл при каждом запуске

	-- Тело: ширина 1.1, высота 0.86, глубина 1.0 (доли size); низ ≈ на земле (центр на 0.42·size).
	local W, H, D = 1.1, 0.86, 1.0
	local body = meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(), c.body)
	body.Reflectance = 0.04
	rage(body, "body")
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
	rage(meshed(model, "Mantle", "body", Vector3.new(W * 0.94, H * 0.55, D * 0.86) * s, CFrame.new(0, s * 0.2, s * 0.08), c.moss, Enum.Material.Grass), "body")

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
			rage(meshed(model, "Quill", "spike", Vector3.new(s * 0.13, length, s * 0.13), look * CFrame.new(0, length * 0.35, 0), color), "accent")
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
		rage(orb(model, "Shine", Vector3.new(0.05, 0.05, 0.03) * s, eye * CFrame.new(-side * 0.025 * s, 0.045 * s, -0.04 * s), WHITE, Enum.Material.Neon), "eye")
		-- Насупленные брови: внутренний край ниже.
		local bx, by = side * 0.17, 0.15
		block(model, "Brow", Vector3.new(0.22, 0.05, 0.06) * s, CFrame.new(bx * s, by * s, frontZ(bx, by) + 0.01 * s) * CFrame.Angles(0, 0, math.rad(side * 20)), c.brow)
		-- Нижние клыки.
		local tx, ty = side * 0.12, -0.19
		meshed(model, "Tusk", "horn", Vector3.new(0.07, 0.13, 0.07) * s, CFrame.new(tx * s, ty * s, frontZ(tx, ty) - 0.01 * s) * CFrame.Angles(math.rad(-12), 0, math.rad(-side * 12)), c.quillTip)
		-- Лапы.
		for _, back in { -1, 1 } do
			rage(orb(model, "Foot", Vector3.new(0.26, 0.14, 0.28) * s, CFrame.new(side * 0.3 * s, -0.4 * s, back * 0.24 * s), c.moss), "body")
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

	return finish(model, body, def, { body = Color3.fromHex("2F5A1E"), bodyMix = 0.22, accent = Color3.fromHex("F0563A"), accentMix = 0.7, projectile = c.quillTip })
end

-- Mirebell: королева-жаба. Широкое приплюснутое тело, глаза навыкате с щелями зрачков, корона-кувшинка,
-- светлые пятна на спине. Горловой мешок (Throat) раздувается перед атакой. Плюётся слизью (glob).
local function mirebell(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local W, H, D = 1.35, 0.62, 1.1
	local cy = -0.42 + H / 2
	local surface, frontZ = shape(s, W, H, D, cy)
	local body = rage(meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(0, cy * s, 0), c.body), "body")
	body.Reflectance = 0.05
	-- Мешок под подбородком.
	local ty = cy - 0.14
	orb(model, "Throat", Vector3.new(0.5, 0.3, 0.26) * s, CFrame.new(0, ty * s, frontZ(0, ty) + 0.1 * s), Color3.fromHex("D9CCF5"))
	-- Пятна на спине.
	local rng = Random.new(11)
	for _ = 1, 7 do
		local yaw = rng:NextNumber(0, math.pi * 2)
		local pitch = rng:NextNumber(0.6, 1.3)
		local dir = Vector3.new(math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		if dir.Z > -0.3 then
			local at = surface(dir)
			rage(orb(model, "Spot", Vector3.new(0.16, 0.05, 0.16) * s, CFrame.lookAt(at, at + dir) * CFrame.Angles(math.rad(-90), 0, 0), c.accent), "accent")
		end
	end
	-- Глаза на буграх.
	for _, side in { -1, 1 } do
		local bump = CFrame.new(side * 0.3 * s, (cy + 0.27) * s, -0.2 * s)
		rage(orb(model, "EyeBump", Vector3.new(0.32, 0.3, 0.3) * s, bump, c.body), "body")
		local eye = bump * CFrame.new(0, 0.03 * s, -0.13 * s)
		orb(model, "Eye", Vector3.new(0.22, 0.22, 0.08) * s, eye, c.eye)
		orb(model, "Pupil", Vector3.new(0.05, 0.16, 0.04) * s, eye * CFrame.new(0, 0, -0.035 * s), INK)
		rage(orb(model, "Shine", Vector3.new(0.05, 0.05, 0.03) * s, eye * CFrame.new(-side * 0.05 * s, 0.05 * s, -0.045 * s), WHITE, Enum.Material.Neon), "eye")
		block(model, "Brow", Vector3.new(0.22, 0.05, 0.06) * s, bump * CFrame.new(0, 0.15 * s, -0.08 * s) * CFrame.Angles(0, 0, math.rad(side * 16)), c.body:Lerp(INK, 0.5))
		for _, back in { -1, 1 } do
			rage(orb(model, "Foot", Vector3.new(0.3, 0.12, 0.34) * s, CFrame.new(side * 0.42 * s, -0.39 * s, back * 0.26 * s), c.body:Lerp(INK, 0.15)), "body")
		end
	end
	-- Широкая ухмылка.
	for i = -2, 2 do
		local mx, my = i * 0.07, cy - 0.02 + math.abs(i) * 0.012
		orb(model, "Mouth", Vector3.new(0.08, 0.025, 0.05) * s, CFrame.new(mx * s, my * s, frontZ(mx, my) + 0.012 * s) * CFrame.Angles(0, 0, math.rad(i * -10)), INK)
	end
	-- Корона-кувшинка с цветком.
	local top = (cy + H / 2) * s
	meshed(model, "Pad", "clover", Vector3.new(0.5, 0.08, 0.5) * s, CFrame.new(0, top - 0.02 * s, 0.08 * s), Color3.fromHex("5FA55A"))
	rage(orb(model, "Bloom", Vector3.new(0.14, 0.1, 0.14) * s, CFrame.new(0, top + 0.05 * s, 0.08 * s), Color3.fromHex("FF9EC4")), "accent")
	orb(model, "Gloss", Vector3.new(0.18, 0.06, 0.05) * s, CFrame.new(-0.3 * s, (cy + 0.12) * s, frontZ(-0.3, cy + 0.12) + 0.012 * s) * CFrame.Angles(math.rad(-30), 0, math.rad(20)), WHITE, nil, 0.4)
	return finish(model, body, def, { body = Color3.fromHex("3E2F78"), bodyMix = 0.35, accent = Color3.fromHex("FF7AD9"), accentMix = 0.8, projectile = Color3.fromHex("9FFFD0") })
end

-- Lantern Matriarch: огромное полупрозрачное желе со светящимся ядром, над головой парит корона фонарей,
-- снизу — капли-«вуаль». Мягкие большие глаза. Бросает фонари (lantern).
local function matriarch(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local W, H, D = 1.0, 1.1, 1.0
	local cy = -0.42 + H / 2
	local _, frontZ = shape(s, W, H, D, cy)
	local body = rage(meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(0, cy * s, 0), c.body, Enum.Material.Glass, 0.3), "body")
	rage(orb(model, "Core", Vector3.new(0.4, 0.44, 0.4) * s, CFrame.new(0, (cy - 0.05) * s, 0), c.glow, Enum.Material.Neon, 0.15), "accent")
	-- Корона фонарей.
	for i = 0, 5 do
		local angle = math.rad(i * 60)
		local at = CFrame.new(math.cos(angle) * 0.36 * s, (cy + 0.66) * s, math.sin(angle) * 0.36 * s)
		rage(orb(model, "Lantern", Vector3.new(0.12, 0.15, 0.12) * s, at, c.accent, Enum.Material.Neon), "accent")
	end
	meshed(model, "Crest", "crystal", Vector3.new(0.14, 0.26, 0.14) * s, CFrame.new(0, (cy + 0.6) * s, 0), c.accent:Lerp(WHITE, 0.4))
	-- Капли-вуаль.
	for i = 0, 3 do
		local angle = math.rad(i * 90 + 45)
		meshed(model, "Veil", "body", Vector3.new(0.24, 0.3, 0.24) * s, CFrame.new(math.cos(angle) * 0.38 * s, -0.34 * s, math.sin(angle) * 0.38 * s), c.body, Enum.Material.Glass, 0.4)
	end
	for _, side in { -1, 1 } do
		local x, y = side * 0.16, cy + 0.1
		local eye = CFrame.new(x * s, y * s, frontZ(x, y) + 0.02 * s)
		orb(model, "Eye", Vector3.new(0.13, 0.19, 0.06) * s, eye, c.eye)
		rage(orb(model, "Shine", Vector3.new(0.05, 0.05, 0.03) * s, eye * CFrame.new(-side * 0.025 * s, 0.05 * s, -0.03 * s), WHITE, Enum.Material.Neon), "eye")
		local bx, by = side * 0.3, cy - 0.04
		orb(model, "Blush", Vector3.new(0.12, 0.05, 0.04) * s, CFrame.new(bx * s, by * s, frontZ(bx, by) + 0.01 * s), Color3.fromHex("FF9EC4"), nil, 0.3)
	end
	local my = cy - 0.08
	orb(model, "Mouth", Vector3.new(0.07, 0.05, 0.04) * s, CFrame.new(0, my * s, frontZ(0, my) + 0.01 * s), c.eye)
	return finish(model, body, def, { body = Color3.fromHex("FF8FB0"), bodyMix = 0.3, accent = Color3.fromHex("FF6A3D"), accentMix = 0.75, projectile = c.accent })
end

-- Slagback: базальтовый слизень, спина в каменных плитах, между ними раскалённые щели. Рога, горящие
-- глаза-щели, клыки. Плиты при замахе приподнимаются. Кидается шлаком (slag).
local function slagback(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local W, H, D = 1.15, 0.8, 1.1
	local cy = -0.42 + H / 2
	local surface, frontZ = shape(s, W, H, D, cy)
	local body = rage(meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(0, cy * s, 0), c.body, Enum.Material.Slate), "body")
	local rng = Random.new(23)
	local plates, vents, attempts = 0, 0, 0
	while (plates < 12 or vents < 8) and attempts < 500 do
		attempts += 1
		local yaw = rng:NextNumber(0, math.pi * 2)
		local pitch = rng:NextNumber(0.4, 1.4)
		local dir = Vector3.new(math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		if dir.Z > -0.2 or dir.Y > 0.8 then
			local at = surface(dir)
			local look = CFrame.lookAt(at, at + dir) * CFrame.Angles(math.rad(-90), 0, 0)
			if plates < 12 then
				plates += 1
				local h = rng:NextNumber(0.18, 0.28) * s
				meshed(model, "Plate", "crystal", Vector3.new(0.26 * s, h, 0.26 * s), look * CFrame.new(0, h * 0.2, 0), c.body:Lerp(INK, 0.35), Enum.Material.Slate)
			else
				vents += 1
				rage(meshed(model, "Vent", "crystal", Vector3.new(0.1, 0.16, 0.1) * s, look * CFrame.new(0, 0.04 * s, 0), c.accent, Enum.Material.Neon), "accent")
			end
		end
	end
	for _, side in { -1, 1 } do
		meshed(model, "Horn", "horn", Vector3.new(0.12, 0.26, 0.12) * s, CFrame.new(side * 0.24 * s, (cy + 0.3) * s, -0.3 * s) * CFrame.Angles(math.rad(-35), 0, math.rad(-side * 20)), Color3.fromHex("2A201E"))
		local x, y = side * 0.17, cy + 0.06
		local eye = CFrame.new(x * s, y * s, frontZ(x, y) + 0.02 * s)
		rage(orb(model, "Eye", Vector3.new(0.15, 0.08, 0.06) * s, eye * CFrame.Angles(0, 0, math.rad(side * 12)), c.eye, Enum.Material.Neon), "accent")
		local bx, by = side * 0.17, cy + 0.16
		block(model, "Brow", Vector3.new(0.24, 0.07, 0.08) * s, CFrame.new(bx * s, by * s, frontZ(bx, by) + 0.01 * s) * CFrame.Angles(0, 0, math.rad(side * 22)), c.body:Lerp(INK, 0.5))
		local tx, ty = side * 0.13, cy - 0.2
		meshed(model, "Tusk", "horn", Vector3.new(0.08, 0.14, 0.08) * s, CFrame.new(tx * s, ty * s, frontZ(tx, ty) - 0.01 * s) * CFrame.Angles(math.rad(-10), 0, math.rad(-side * 10)), Color3.fromHex("D8CFC4"))
		for _, back in { -1, 1 } do
			rage(orb(model, "Foot", Vector3.new(0.28, 0.14, 0.3) * s, CFrame.new(side * 0.34 * s, -0.4 * s, back * 0.26 * s), c.body:Lerp(INK, 0.2)), "body")
		end
	end
	-- Пасть-трещина с жаром внутри.
	local my = cy - 0.12
	rage(orb(model, "Mouth", Vector3.new(0.34, 0.06, 0.05) * s, CFrame.new(0, my * s, frontZ(0, my) + 0.012 * s), c.accent, Enum.Material.Neon), "accent")
	return finish(model, body, def, { body = Color3.fromHex("6A2A1A"), bodyMix = 0.3, accent = Color3.fromHex("FFE9B0"), accentMix = 0.85, projectile = c.accent })
end

-- Kilnmother: огромная глиняная печь-желе. Наверху горловина с пламенем и три трубы с огоньками,
-- спереди пасть-топка и горящие глаза, по бокам светящиеся трещины. Разбрасывает угли (ember).
local function kilnmother(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local W, H, D = 1.05, 0.95, 1.0
	local cy = -0.42 + H / 2
	local surface, frontZ = shape(s, W, H, D, cy)
	local body = rage(meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(0, cy * s, 0), c.body), "body")
	local clay = c.body:Lerp(INK, 0.35)
	local top = (cy + H / 2) * s
	local rim = part(model, "Rim", Vector3.new(0.12, 0.62, 0.62) * s, CFrame.new(0, top - 0.04 * s, 0) * CFrame.Angles(0, 0, math.rad(90)), clay)
	local rimMesh = Instance.new("SpecialMesh")
	rimMesh.MeshType = Enum.MeshType.Cylinder
	rimMesh.Parent = rim
	for i = 1, 3 do
		rage(meshed(model, "Flame", "flame", Vector3.new(0.22, 0.42, 0.22) * s, CFrame.new((i - 2) * 0.12 * s, top + 0.14 * s, (i % 2) * 0.06 * s), c.accent, Enum.Material.Neon), "accent")
	end
	for i = 0, 2 do
		local angle = math.rad(i * 120 + 30)
		local x, z = math.cos(angle) * 0.34 * s, math.sin(angle) * 0.34 * s
		local chimney = part(model, "Chimney", Vector3.new(0.3, 0.14, 0.14) * s, CFrame.new(x, top - 0.02 * s, z) * CFrame.Angles(0, 0, math.rad(90)), clay)
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Cylinder
		m.Parent = chimney
		rage(meshed(model, "Flame", "flame", Vector3.new(0.1, 0.18, 0.1) * s, CFrame.new(x, top + 0.2 * s, z), c.glow, Enum.Material.Neon), "accent")
	end
	-- Светящиеся трещины на боках.
	local rng = Random.new(31)
	for _ = 1, 7 do
		local yaw = rng:NextNumber(0, math.pi * 2)
		local pitch = rng:NextNumber(-0.3, 0.7)
		local dir = Vector3.new(math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		if dir.Z > -0.4 then
			local at = surface(dir)
			rage(block(model, "Crack", Vector3.new(0.03, 0.2, 0.025) * s, CFrame.lookAt(at, at + dir) * CFrame.Angles(0, 0, rng:NextNumber(-0.6, 0.6)), c.accent), "accent")
		end
	end
	for _, side in { -1, 1 } do
		local x, y = side * 0.17, cy + 0.12
		rage(orb(model, "Eye", Vector3.new(0.15, 0.08, 0.06) * s, CFrame.new(x * s, y * s, frontZ(x, y) + 0.015 * s) * CFrame.Angles(0, 0, math.rad(side * 10)), c.glow, Enum.Material.Neon), "accent")
		local bx, by = side * 0.17, cy + 0.21
		block(model, "Brow", Vector3.new(0.22, 0.06, 0.07) * s, CFrame.new(bx * s, by * s, frontZ(bx, by) + 0.01 * s) * CFrame.Angles(0, 0, math.rad(side * 18)), clay)
		for _, back in { -1, 1 } do
			rage(orb(model, "Foot", Vector3.new(0.28, 0.14, 0.3) * s, CFrame.new(side * 0.32 * s, -0.4 * s, back * 0.26 * s), clay), "body")
		end
	end
	-- Пасть-топка.
	local my = cy - 0.1
	orb(model, "MouthRim", Vector3.new(0.46, 0.22, 0.06) * s, CFrame.new(0, my * s, frontZ(0, my) + 0.012 * s), clay)
	rage(orb(model, "Mouth", Vector3.new(0.38, 0.15, 0.06) * s, CFrame.new(0, my * s, frontZ(0, my) - 0.005 * s), c.glow, Enum.Material.Neon), "accent")
	return finish(model, body, def, { body = Color3.fromHex("7A2E14"), bodyMix = 0.25, accent = Color3.fromHex("FFF1C0"), accentMix = 0.8, projectile = c.accent })
end

-- Hoarhorn: олень-слайм, Корона зимы. Хрустальные рога, белая грива из ледяных игл, борода из сосулек,
-- снежная грудь, сонные тяжёлые веки; между рогами парит осколок северного сияния. Кидается сосульками (icicle).
local function hoarhorn(def: any): (Model, BasePart)
	local model = newModel(def)
	local s = def.size
	local c = def.colors
	local W, H, D = 0.98, 0.84, 1.12
	local cy = -0.42 + H / 2 + 0.05
	local surface, frontZ = shape(s, W, H, D, cy)
	local ice = Color3.fromHex("DDF7FF")
	local night = Color3.fromHex("5C84C4")
	local body = rage(meshed(model, "Shell", "body", Vector3.new(W, H, D) * s, CFrame.new(0, cy * s, 0), c.body), "body")
	body.Reflectance = 0.06
	-- Тёмная спина и белая пушистая грудь.
	rage(meshed(model, "Mantle", "body", Vector3.new(W * 0.92, H * 0.6, D * 0.84) * s, CFrame.new(0, (cy + 0.16) * s, 0.1 * s), night), "body")
	orb(model, "Chest", Vector3.new(0.56, 0.44, 0.3) * s, CFrame.new(0, (cy - 0.17) * s, frontZ(0, cy - 0.17) + 0.07 * s), Color3.fromHex("F3F9FF"), Enum.Material.Snow)
	-- Грива: ледяные иглы вокруг шеи и по хребту.
	local rng = Random.new(41)
	for i = 1, 26 do
		local ring = i <= 15
		local yaw = if ring then math.pi * (0.04 + 0.92 * (i - 1) / 14) else 0
		local dir
		if ring then
			dir = Vector3.new(math.cos(yaw) * 0.95, math.sin(yaw) * 0.75 + 0.1, -0.28)
		else
			local k = (i - 16) / 10
			dir = Vector3.new(rng:NextNumber(-0.14, 0.14), 1 - k * 0.35, 0.1 + k * 1.1)
		end
		local at = surface(dir) - Vector3.new(0, 0, 0)
		local length = s * (if ring then rng:NextNumber(0.2, 0.3) else rng:NextNumber(0.2, 0.34))
		local out = (dir + Vector3.new(0, 0, 0.55)).Unit
		rage(meshed(model, "Quill", "spike", Vector3.new(s * 0.1, length, s * 0.1), CFrame.lookAt(at, at + out) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, length * 0.3, 0), if i % 3 == 0 then c.accent else ice, if i % 3 == 0 then Enum.Material.Neon else Enum.Material.Glass, 0.08), "accent")
	end
	-- Рога: главное в силуэте.
	local dims = MeshLibrary.size("antler", 0.86 * s)
	for _, side in { -1, 1 } do
		local at = CFrame.new(side * (0.13 * s + dims.X * 0.42), (cy + 0.34) * s + dims.Y * 0.42, -0.16 * s) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
		rage(library(model, "Antler", "antler", dims, at, ice, Enum.Material.Glass, 0.06), "accent")
		rage(library(model, "Antler", "antler", dims * 0.93, at, c.accent, Enum.Material.Neon, 0.45), "accent")
		meshed(model, "Ear", "leaf", Vector3.new(0.13, 0.3, 0.1) * s, CFrame.new(side * 0.4 * s, (cy + 0.26) * s, -0.2 * s) * CFrame.Angles(0, 0, math.rad(-side * 72)), night)
	end
	-- Осколок сияния между рогами.
	rage(meshed(model, "Core", "crystal", Vector3.new(0.12, 0.26, 0.12) * s, CFrame.new(0, (cy + 0.82) * s, -0.14 * s), Color3.fromHex("8CFFD8"), Enum.Material.Neon), "accent")
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		library(model, "Crest", "star", Vector3.new(0.07, 0.07, 0.025) * s, CFrame.new(math.cos(a) * 0.3 * s, (cy + 0.84) * s, math.sin(a) * 0.3 * s), Color3.fromHex("FFF3C2"), Enum.Material.Neon)
	end
	-- Морда.
	orb(model, "Muzzle", Vector3.new(0.36, 0.24, 0.26) * s, CFrame.new(0, (cy - 0.04) * s, frontZ(0, cy - 0.04) - 0.04 * s), Color3.fromHex("C7DDF6"))
	orb(model, "Nose", Vector3.new(0.14, 0.09, 0.08) * s, CFrame.new(0, (cy + 0.04) * s, frontZ(0, cy - 0.04) - 0.15 * s), c.eye)
	for _, side in { -1, 1 } do
		local x, y = side * 0.21, cy + 0.13
		local eye = CFrame.new(x * s, y * s, frontZ(x, y) + 0.01 * s)
		orb(model, "Eye", Vector3.new(0.13, 0.16, 0.07) * s, eye, c.eye)
		rage(orb(model, "Shine", Vector3.new(0.055, 0.06, 0.03) * s, eye * CFrame.new(-side * 0.02 * s, 0.035 * s, -0.035 * s), Color3.fromHex("BFF8FF"), Enum.Material.Neon), "eye")
		orb(model, "Lid", Vector3.new(0.16, 0.075, 0.09) * s, CFrame.new(x * s, (y + 0.075) * s, frontZ(x, y + 0.075) + 0.008 * s), night)
		block(model, "Brow", Vector3.new(0.17, 0.035, 0.05) * s, CFrame.new(x * s, (y + 0.135) * s, frontZ(x, y + 0.135) + 0.005 * s) * CFrame.Angles(0, 0, math.rad(side * 10)), ice)
		for _, back in { -1, 1 } do
			rage(orb(model, "Foot", Vector3.new(0.24, 0.16, 0.27) * s, CFrame.new(side * 0.3 * s, -0.35 * s, back * 0.3 * s), night), "body")
			orb(model, "Foot", Vector3.new(0.2, 0.09, 0.22) * s, CFrame.new(side * 0.3 * s, -0.385 * s, (back * 0.3 - 0.02) * s), Color3.fromHex("24305E"))
		end
	end
	for i = -1, 1 do
		orb(model, "Mouth", Vector3.new(0.05, 0.022, 0.04) * s, CFrame.new(i * 0.045 * s, (cy - 0.075 + math.abs(i) * 0.012) * s, frontZ(0, cy - 0.04) - 0.155 * s), c.eye)
	end
	-- Борода из сосулек и хвостик.
	for i = -2, 2 do
		local length = (0.22 - math.abs(i) * 0.05) * s
		meshed(model, "Beard", "spike", Vector3.new(0.055 * s, length, 0.055 * s), CFrame.new(i * 0.055 * s, (cy - 0.15) * s - length * 0.5, frontZ(0, cy - 0.16) - 0.07 * s) * CFrame.Angles(math.pi, 0, 0), ice, Enum.Material.Glass, 0.1)
	end
	orb(model, "Tail", Vector3.new(0.2, 0.22, 0.22) * s, CFrame.new(0, (cy + 0.1) * s, 0.58 * s), Color3.fromHex("F3F9FF"), Enum.Material.Snow)
	model:SetAttribute("DustColor", Color3.fromHex("F4F9FF"))
	model:SetAttribute("SteamColor", Color3.fromHex("DDF6FF"))
	model:SetAttribute("RageEye", Color3.fromHex("5CF6FF"))
	return finish(model, body, def, { body = Color3.fromHex("3E4FB0"), bodyMix = 0.4, accent = Color3.fromHex("7DFFF0"), accentMix = 0.7, projectile = Color3.fromHex("BDF3FF") })
end

local BUILDERS: { [string]: (any) -> (Model, BasePart) } = {
	thistlehide = thistlehide,
	mirebell = mirebell,
	matriarch = matriarch,
	slagback = slagback,
	kilnmother = kilnmother,
	hoarhorn = hoarhorn,
}

function BossModels.build(def: any): (Model?, BasePart?)
	local builder = BUILDERS[def.id]
	if builder == nil then
		return nil, nil
	end
	return builder(def)
end

return BossModels
