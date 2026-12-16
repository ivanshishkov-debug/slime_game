--!strict
--[[
	LivingWorldController — маленькие события вокруг игрока (только клиент, в сеть ничего не уходит):
	  • бабочки на лугу садятся на цветы и взлетают, если подойти; стайки птиц вспархивают с тропы;
	  • рыбки выпрыгивают из пруда, ручья и Лунного пруда;
	  • светящиеся грибы Gloomwood пружинят и звенят, когда их заденешь; лава Ember Reach лопается пузырями;
	  • ночью падают звёзды, в «Starfall» Everwinter — часто;
	  • сияние Everwinter колышется, холодные огни мерцают, звёзды во льду загораются под ногами;
	  • раз в WHALE_EVERY секунд над островом проплывает небесный кит. Его время считается от серверных часов,
	    поэтому все игроки видят его одновременно.
	Количество зависит от качества графики; на Low остаются только редкие события.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local AmbienceController = require(script.Parent.AmbienceController)

local WHALE_EVERY = 600
local WHALE_TIME = 85
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local LivingWorldController = {
	Name = "LivingWorldController",
}

local player = Players.LocalPlayer
local random = Random.new()
local folder: Folder
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local function piece(size: Vector3, color: Color3, material: Enum.Material?, sphere: boolean?, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if sphere then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent or folder
	return p
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

local function ground(at: Vector3): (Vector3?, Enum.Material?)
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -140, 0), rayParams)
	if hit then
		return hit.Position, hit.Material
	end
	return nil, nil
end

local function isNight(): boolean
	return Lighting.ClockTime >= 18.5 or Lighting.ClockTime < 6
end

local function burst(at: Vector3, color: Color3, count: number, speed: number, size: number)
	local scale = ClientSettings.particleScale()
	if scale <= 0 then
		return
	end
	local holder = piece(Vector3.one, color)
	holder.Transparency = 1
	holder.Position = at
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Size = NumberSequence.new(size, 0)
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, -8, 0)
	e.Rate = 0
	e.Parent = holder
	e:Emit(math.max(1, math.floor(count * scale)))
	task.delay(1.2, function()
		holder:Destroy()
	end)
end

-- ===== Бабочки =====

type Butterfly = { wings: { Part }, at: Vector3, heading: number, target: Vector3, rest: number, phase: number, speed: number }
local butterflies: { Butterfly } = {}
local flowers: { BasePart } = {}
local WINGS = { "FF9F5A", "7FC4FF", "FFD94A", "FF8FC8", "B79BFF", "FFFFFF" }

local function collectFlowers()
	table.clear(flowers)
	local world = workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("Decor")
	if decor then
		for _, child in decor:GetChildren() do
			if child.Name == "Flower" and child:IsA("BasePart") then
				table.insert(flowers, child)
			end
		end
	end
end

local function flowerNear(origin: Vector3): Vector3?
	-- Несколько случайных проб вместо перебора: цветов сотни.
	for _ = 1, 24 do
		local flower = flowers[random:NextInteger(1, math.max(#flowers, 1))]
		if flower and flower.Parent and (flower.Position - origin).Magnitude < 55 then
			return flower.Position + Vector3.new(0, 0.35, 0)
		end
	end
	return nil
end

local function spawnButterfly(origin: Vector3)
	local a = random:NextNumber(0, math.pi * 2)
	local at = origin + Vector3.new(math.cos(a) * 30, 5, math.sin(a) * 30)
	local color = hex(WINGS[random:NextInteger(1, #WINGS)])
	local wings = {
		piece(Vector3.new(0.5, 0.04, 0.46), color, nil, true),
		piece(Vector3.new(0.5, 0.04, 0.46), color, nil, true),
		piece(Vector3.new(0.09, 0.09, 0.42), hex("3B2A4D"), nil, true),
	}
	table.insert(butterflies, { wings = wings, at = at, heading = a, target = at, rest = 0, phase = random:NextNumber(0, 6), speed = random:NextNumber(5, 8) })
end

local function stepButterflies(dt: number, now: number, me: Vector3, wanted: number)
	if #butterflies < wanted and #flowers > 0 and random:NextNumber() < dt * 2 then
		spawnButterfly(me)
	end
	for index = #butterflies, 1, -1 do
		local b = butterflies[index]
		if (b.at - me).Magnitude > 75 or #butterflies > wanted + 2 then
			for _, wing in b.wings do
				wing:Destroy()
			end
			table.remove(butterflies, index)
			continue
		end
		local resting = now < b.rest
		if resting and (b.at - me).Magnitude < 6.5 then
			b.rest = 0 -- спугнули
			b.target = b.at + (b.at - me).Unit * 14 + Vector3.new(0, 6, 0)
			b.speed = 13
			resting = false
		end
		local to = b.target - b.at
		if not resting then
			if to.Magnitude < 0.6 then
				b.speed = random:NextNumber(5, 8)
				if random:NextNumber() < 0.6 then
					local flower = flowerNear(me)
					if flower and (flower - b.at).Magnitude < 1 then
						b.rest = now + random:NextNumber(3, 8)
					elseif flower then
						b.target = flower
					end
				else
					b.target = me + Vector3.new(random:NextNumber(-32, 32), random:NextNumber(2, 8), random:NextNumber(-32, 32))
				end
				if (b.target - b.at).Magnitude < 1 then
					b.rest = now + random:NextNumber(3, 8)
				end
			else
				local dir = to.Unit
				local wobble = if to.Magnitude > 4 then Vector3.new(math.sin(now * 3 + b.phase), math.sin(now * 5 + b.phase * 2) * 0.9, math.cos(now * 2.6 + b.phase)) * 2.4 else Vector3.zero
				b.at += (dir * b.speed + wobble) * math.min(dt, 0.1)
				b.heading = math.atan2(-dir.X, -dir.Z)
			end
		end
		local flap = if resting then 1.1 + math.sin(now * 2 + b.phase) * 0.25 else math.sin(now * 24 + b.phase) * 1.05
		local base = CFrame.new(b.at) * CFrame.Angles(0, b.heading, 0)
		b.wings[1].CFrame = base * CFrame.Angles(0, 0, flap) * CFrame.new(0.25, 0, 0)
		b.wings[2].CFrame = base * CFrame.Angles(0, 0, -flap) * CFrame.new(-0.25, 0, 0)
		b.wings[3].CFrame = base
	end
end

-- ===== Стайка птиц: сидит на земле, вспархивает, когда подходишь =====

type Bird = { body: Part, head: Part, beak: Part, wings: { Part }, at: Vector3, velocity: Vector3, delay: number, phase: number, yaw: number }
local flock: { Bird } = {}
local flockState = "none" -- "none" | "sitting" | "flying"
local flockAt = 0
local BIRD_COLORS: { [string]: { string } } = {
	meadow = { "6FB7F2", "F2C14E" },
	gloomwood = { "7B5CC9", "BFA3FF" },
	frostveil = { "EAF3FF", "9FB9D6" },
	everwinter = { "F7FBFF", "7DF3FF" },
	ember = { "5A4642", "FF8A3D" },
}

local function clearFlock()
	for _, bird in flock do
		bird.body:Destroy()
		bird.head:Destroy()
		bird.beak:Destroy()
		for _, wing in bird.wings do
			wing:Destroy()
		end
	end
	table.clear(flock)
	flockState = "none"
end

local function spawnFlock(me: Vector3, zone: string)
	local look = workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 1e-3 then look.Unit else Vector3.zAxis
	local center = me + look * random:NextNumber(45, 70) + Vector3.new(random:NextNumber(-20, 20), 0, random:NextNumber(-20, 20))
	local at, material = ground(center)
	if at == nil or material == Enum.Material.Water or math.abs(at.Y - me.Y) > 14 then
		return
	end
	local colors = BIRD_COLORS[zone] or BIRD_COLORS.meadow
	for i = 1, random:NextInteger(4, 7) do
		local spot = ground(at + Vector3.new(random:NextNumber(-6, 6), 0, random:NextNumber(-6, 6)))
		if spot then
			local main, accent = hex(colors[1]), hex(colors[2])
			table.insert(flock, {
				body = piece(Vector3.new(0.7, 0.62, 0.95), main, nil, true),
				head = piece(Vector3.new(0.48, 0.46, 0.46), main:Lerp(Color3.new(1, 1, 1), 0.15), nil, true),
				beak = piece(Vector3.new(0.12, 0.1, 0.24), hex("FFB13D"), nil, true),
				wings = { piece(Vector3.new(0.75, 0.07, 0.5), accent, nil, true), piece(Vector3.new(0.75, 0.07, 0.5), accent, nil, true) },
				at = spot + Vector3.new(0, 0.36, 0),
				velocity = Vector3.zero,
				delay = i * 0.07 + random:NextNumber(0, 0.12),
				phase = random:NextNumber(0, 6),
				yaw = random:NextNumber(0, 6),
			})
		end
	end
	flockState = "sitting"
	flockAt = os.clock()
end

local function stepFlock(dt: number, now: number, me: Vector3)
	if flockState == "sitting" then
		local nearest = math.huge
		for _, bird in flock do
			nearest = math.min(nearest, (bird.at - me).Magnitude)
		end
		if nearest < 20 then
			flockState = "flying"
			flockAt = now
			AudioManager.play("bird_flutter", flock[1].body)
			for _, bird in flock do
				local away = (bird.at - me) * Vector3.new(1, 0, 1)
				away = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
				bird.velocity = away * random:NextNumber(15, 22) + Vector3.new(random:NextNumber(-5, 5), random:NextNumber(13, 18), random:NextNumber(-5, 5))
			end
		elseif nearest > 120 then
			clearFlock()
			return
		end
	elseif now - flockAt > 6 then
		clearFlock()
		return
	end
	for _, bird in flock do
		local airborne = flockState == "flying" and now - flockAt > bird.delay
		local peck, flap = 0, 0.15
		if airborne then
			bird.at += bird.velocity * dt
			bird.velocity += Vector3.new(0, math.sin(now * 2 + bird.phase) * 4 * dt, 0)
			bird.yaw = math.atan2(-bird.velocity.X, -bird.velocity.Z)
			flap = math.sin(now * 30 + bird.phase) * 1.1
		else
			-- Клюёт и оглядывается.
			peck = math.max(0, math.sin(now * 1.3 + bird.phase)) ^ 8 * 0.9
			if random:NextNumber() < dt * 0.4 then
				bird.yaw += random:NextNumber(-1.4, 1.4)
			end
		end
		local base = CFrame.new(bird.at) * CFrame.Angles(0, bird.yaw, 0) * CFrame.Angles(-peck, 0, 0)
		bird.body.CFrame = base
		bird.head.CFrame = base * CFrame.new(0, 0.34, -0.42)
		bird.beak.CFrame = base * CFrame.new(0, 0.32, -0.7)
		bird.wings[1].CFrame = base * CFrame.new(0.2, 0.12, 0.05) * CFrame.Angles(0, 0, flap) * CFrame.new(0.32, 0, 0)
		bird.wings[2].CFrame = base * CFrame.new(-0.2, 0.12, 0.05) * CFrame.Angles(0, 0, -flap) * CFrame.new(-0.32, 0, 0)
	end
end

-- ===== Рыбки =====

local PONDS = { Vector3.new(-280, 0, 264), Vector3.new(-250, 0, 150), Vector3.new(-300, 0, 62), Vector3.new(70, 0, -520) }
local function fishJump(me: Vector3)
	for _, pond in PONDS do
		if (pond - me).Magnitude < 85 then
			local spot = pond + Vector3.new(random:NextNumber(-5, 5), -0.4, random:NextNumber(-3, 3))
			local color = if pond.Z < -400 then hex("8FF3FF") else hex("FF9F5A")
			local body = piece(Vector3.new(0.5, 0.7, 1.5), color, if pond.Z < -400 then Enum.Material.Neon else nil, true)
			local tail = piece(Vector3.new(0.12, 0.7, 0.6), color, nil, true)
			local yaw = random:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
			AudioManager.play("fish_splash", body)
			burst(spot + Vector3.new(0, 0.5, 0), hex("DFF6FF"), 10, 9, 0.4)
			local started = os.clock()
			local connection: RBXScriptConnection
			connection = RunService.RenderStepped:Connect(function()
				local k = (os.clock() - started) / 0.9
				if k >= 1 then
					connection:Disconnect()
					burst(spot + dir * 4 + Vector3.new(0, 0.5, 0), hex("DFF6FF"), 12, 8, 0.4)
					body:Destroy()
					tail:Destroy()
					return
				end
				local at = spot + dir * 4 * k + Vector3.new(0, 4 * 3.4 * k * (1 - k), 0)
				local pitch = math.cos(k * math.pi) * 1.1
				local cf = CFrame.lookAt(at, at + dir) * CFrame.Angles(pitch, 0, 0)
				body.CFrame = cf
				tail.CFrame = cf * CFrame.new(0, 0, 0.95) * CFrame.Angles(0, math.sin(k * 40) * 0.5, 0)
			end)
			return
		end
	end
end

-- ===== Отклик на шаги: грибы Gloomwood и звёзды во льду =====

local shrooms: { BasePart } = {}
local shroomBusy: { [BasePart]: boolean } = {}
local function collectShrooms()
	table.clear(shrooms)
	local world = workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("Decor")
	if decor then
		for _, child in decor:GetChildren() do
			if child.Name == "ShroomCap" and child:IsA("BasePart") then
				table.insert(shrooms, child)
			end
		end
	end
end

local function bounceShroom(cap: BasePart)
	shroomBusy[cap] = true
	local mesh = cap:FindFirstChildOfClass("SpecialMesh")
	if mesh == nil then
		return
	end
	AudioManager.play("shroom_chime", cap, 0.8 + (cap.Position.X * 0.37 % 1) * 0.7) -- у каждого гриба своя нота
	burst(cap.Position + Vector3.new(0, 0.6, 0), cap.Color, 9, 5, 0.35)
	local scale = mesh.Scale
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t > 0.9 or cap.Parent == nil then
			connection:Disconnect()
			mesh.Scale = scale
			task.delay(1.5, function()
				shroomBusy[cap] = nil
			end)
			return
		end
		local k = math.exp(-t * 5) * math.cos(t * 22) * 0.4
		mesh.Scale = scale * Vector3.new(1 + k * 0.6, 1 - k, 1 + k * 0.6)
	end)
end

-- ===== Лава лопается =====

local function lavaPop(me: Vector3)
	for _ = 1, 8 do
		local at, material = ground(me + Vector3.new(random:NextNumber(-34, 34), 0, random:NextNumber(-34, 34)))
		if at and material == Enum.Material.CrackedLava then
			local bubble = piece(Vector3.one * 0.4, hex("FF8A2E"), Enum.Material.Neon, true)
			bubble.Position = at
			local grown = random:NextNumber(1.4, 2.6)
			TweenService:Create(bubble, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(grown, grown * 0.8, grown) }):Play()
			task.delay(0.95, function()
				AudioManager.play("lava_pop", bubble)
				burst(at + Vector3.new(0, 0.6, 0), hex("FFB347"), 12, 12, 0.5)
				bubble:Destroy()
			end)
			return
		end
	end
end

-- ===== Падающая звезда =====

local function shootingStar(me: Vector3)
	local a = random:NextNumber(0, math.pi * 2)
	local from = me + Vector3.new(math.cos(a) * 240, random:NextNumber(150, 210), math.sin(a) * 240)
	local dir = Vector3.new(-math.sin(a) + random:NextNumber(-0.3, 0.3), random:NextNumber(-0.5, -0.3), math.cos(a)).Unit
	local star = piece(Vector3.one * 1.6, hex("FFF6D8"), Enum.Material.Neon, true)
	star.Position = from
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.9, 0)
	a1.Position = Vector3.new(0, -0.9, 0)
	a0.Parent = star
	a1.Parent = star
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(hex("FFF6D8"), hex("8FD8FF"))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = star
	local seconds = random:NextNumber(1.1, 1.7)
	TweenService:Create(star, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Position = from + dir * 190, Transparency = 1 }):Play()
	task.delay(seconds + 0.8, function()
		star:Destroy()
	end)
end

-- ===== Небесный кит =====

type Whale = { model: Model, parts: { { part: Part, offset: CFrame, role: string } } }
local whale: Whale? = nil

local function buildWhale(): Whale
	local model = Instance.new("Model")
	model.Name = "SkyWhale"
	local parts = {}
	local function add(role: string, size: Vector3, offset: CFrame, color: string, material: Enum.Material?, transparency: number?)
		local p = piece(size, hex(color), material, true, model)
		p.Transparency = transparency or 0
		table.insert(parts, { part = p, offset = offset, role = role })
	end
	add("body", Vector3.new(34, 26, 62), CFrame.new(), "7FB4F2")
	add("body", Vector3.new(30, 20, 56), CFrame.new(0, -5, -2), "F2F8FF")
	add("body", Vector3.new(24, 16, 30), CFrame.new(0, 2, 30), "7FB4F2")
	for _, side in { -1, 1 } do
		add("body", Vector3.new(2.6, 1.1, 1.2), CFrame.new(side * 14.6, -0.5, -18) * CFrame.Angles(0, 0, math.rad(side * -10)), "2B2140") -- закрытый глаз-улыбка
		add("body", Vector3.new(1, 2.6, 4), CFrame.new(side * 14.8, -4.5, -15), "FFB3CC", nil, 0.2)
		add(if side < 0 then "finL" else "finR", Vector3.new(24, 2.4, 11), CFrame.new(side * 22, -7, -4), "6BA2E8")
		add(if side < 0 then "flukeL" else "flukeR", Vector3.new(19, 2.6, 9), CFrame.new(side * 8, 4, 50), "6BA2E8")
	end
	-- На спине — садик и фонарики: кто-то там живёт.
	add("body", Vector3.new(18, 5, 24), CFrame.new(0, 12, -2), "7CCB6A", Enum.Material.Grass)
	for i, at in { Vector3.new(-4, 17, -6), Vector3.new(4, 16.5, 1), Vector3.new(-1, 18, 6) } do
		add("body", Vector3.new(7, 8, 7), CFrame.new(at), if i == 2 then "FF9EC4" else "5DBB43", Enum.Material.Grass)
	end
	for i = -2, 2 do
		add("body", Vector3.one * 1.3, CFrame.new(i * 3.4, 15.4 - math.abs(i) * 0.7, -13), "FFE27A", Enum.Material.Neon)
	end
	model.Parent = folder
	return { model = model, parts = parts }
end

local whaleNoticed = false
local function stepWhale(serverNow: number, me: Vector3)
	local phase = serverNow % WHALE_EVERY
	local zone = AmbienceController:GetZone()
	local visible = phase < WHALE_TIME and (zone == "meadow" or zone == "frostveil")
	if not visible then
		if whale then
			whale.model:Destroy()
			whale = nil
		end
		return
	end
	if whale == nil then
		whale = buildWhale()
		if not whaleNoticed then
			whaleNoticed = true
			AudioManager.play("whale_song")
			local Hud = require(script.Parent:WaitForChild("HudController")) :: any
			Hud:Toast("discovery", "Something enormous is humming in the sky. Look up!")
		end
	end
	local k = phase / WHALE_TIME
	-- Дуга с юга-запада на северо-восток; каждый раз чуть другая.
	local lane = math.floor(serverNow / WHALE_EVERY) % 3 - 1
	local at = Vector3.new(-520 + 1040 * k, 178 + math.sin(k * math.pi) * 26 + math.sin(serverNow * 0.5) * 5, 330 - 620 * k + lane * 70)
	local ahead = Vector3.new(1040, 0, -620).Unit
	local swim = math.sin(serverNow * 0.9)
	local base = CFrame.lookAt(at, at + ahead) * CFrame.Angles(swim * 0.05, 0, math.sin(serverNow * 0.45) * 0.06)
	local fade = math.clamp(math.min(k, 1 - k) * 12, 0, 1) -- появляется и тает в облаках
	for _, entry in (whale :: Whale).parts do
		local offset = entry.offset
		if entry.role == "finL" or entry.role == "finR" then
			local side = if entry.role == "finL" then -1 else 1
			offset = CFrame.new(side * 13, -7, -4) * CFrame.Angles(0, 0, side * swim * 0.35) * CFrame.new(side * 9, 0, 0) * CFrame.Angles(0, math.rad(side * -24), 0)
		elseif entry.role == "flukeL" or entry.role == "flukeR" then
			local side = if entry.role == "flukeL" then -1 else 1
			offset = CFrame.new(0, 3, 43) * CFrame.Angles(swim * 0.4, 0, 0) * CFrame.new(side * 7, 0, 5) * CFrame.Angles(0, math.rad(side * -32), 0)
		end
		entry.part.CFrame = base * offset
		entry.part.LocalTransparencyModifier = 1 - fade
	end
	if (me - at).Magnitude < 260 and random:NextNumber() < 0.004 then
		AudioManager.play("whale_song")
	end
end

-- ===== Сияние и огни Everwinter =====

local auroras: { { seed: number, rays: { { low: Attachment, high: Attachment, u: number } } } } = {}
local flames: { { part: BasePart, size: Vector3, phase: number } } = {}
local stars: { { part: BasePart, until_: number } } = {}

local function watchAurora(anchor: Instance)
	if not anchor:IsA("BasePart") then
		return
	end
	local rays = {}
	local count = 0
	for _, child in anchor:GetChildren() do
		if child:IsA("Beam") then
			count += 1
		end
	end
	for r = 1, count do
		local low, high = anchor:FindFirstChild(`Low{r}`), anchor:FindFirstChild(`High{r}`)
		if low and high then
			table.insert(rays, { low = low :: Attachment, high = high :: Attachment, u = (r - 1) / math.max(count - 1, 1) })
		end
	end
	table.insert(auroras, { seed = (anchor:GetAttribute("Seed") :: number?) or 0, rays = rays })
end

local function stepEverwinter(now: number, me: Vector3)
	for i, aurora in auroras do
		for _, ray in aurora.rays do
			local u = ray.u
			local t = now * 0.22
			local x = math.sin(u * 7 + aurora.seed + t) * 24 + math.sin(u * 17 + i - t * 1.9) * 7
			ray.low.Position = Vector3.new(x, math.sin(u * 9 + i + t * 1.3) * 5, (u - 0.5) * 320)
			ray.high.Position = ray.low.Position + Vector3.new(math.sin(u * 5 + i + t) * 10, 46 + math.sin(u * 13 + i * 3 + t * 2.6) * 18, 0)
		end
	end
	for _, flame in flames do
		if (flame.part.Position - me).Magnitude < 90 then
			local k = 1 + math.sin(now * 9 + flame.phase) * 0.12 + math.sin(now * 15 + flame.phase) * 0.06
			flame.part.Size = flame.size * Vector3.new(2 - k, k, 2 - k)
		end
	end
	-- Звезда во льду вспыхивает, когда на неё наступишь.
	for _, star in stars do
		local near = (star.part.Position - me) * Vector3.new(1, 0, 1)
		if near.Magnitude < 3.4 and math.abs(star.part.Position.Y - me.Y) < 7 and now > star.until_ then
			star.until_ = now + 2.5
			local part = star.part
			local base = part.Transparency
			part.Transparency = 0
			AudioManager.play("shroom_chime", part, 1.3 + (part.Position.Z * 0.21 % 1) * 0.6)
			burst(part.Position + Vector3.new(0, 0.4, 0), part.Color, 7, 6, 0.4)
			TweenService:Create(part, TweenInfo.new(1.8), { Transparency = base }):Play()
		end
	end
end

-- ===== Кадр =====

local nextFish, nextLava, nextStar, nextFlock = 0, 0, 0, 0
local slow = 0

local function update(dt: number)
	local me = rootPosition()
	if me == nil then
		return
	end
	local now = os.clock()
	local zone = AmbienceController:GetZone()
	local level = ClientSettings.graphicsLevel()
	local night = isNight()
	local cozy = player:GetAttribute("InCombat") ~= true and player:GetAttribute("MenuOpen") ~= true

	local wanted = if zone == "meadow" and not night and level ~= "Low" then (if level == "High" then 9 else 4) else 0
	stepButterflies(dt, now, me, wanted)

	if flockState ~= "none" then
		stepFlock(dt, now, me)
	elseif cozy and level ~= "Low" and not night and now > nextFlock and zone ~= "everwinter" then
		nextFlock = now + random:NextNumber(16, 34)
		spawnFlock(me, zone)
	elseif cozy and level ~= "Low" and zone == "everwinter" and now > nextFlock then
		nextFlock = now + random:NextNumber(30, 60)
		spawnFlock(me, zone)
	end
	if cozy and now > nextFish then
		nextFish = now + random:NextNumber(5, 12)
		fishJump(me)
	end
	if cozy and zone == "ember" and now > nextLava and level ~= "Low" then
		nextLava = now + random:NextNumber(0.8, 2.2)
		lavaPop(me)
	end
	if night and now > nextStar then
		local falling = zone == "everwinter" and workspace:GetAttribute("Weather_everwinter") == "starfall"
		nextStar = now + (if falling then random:NextNumber(0.4, 1.4) else random:NextNumber(14, 40))
		shootingStar(me)
	end
	stepWhale(workspace:GetServerTimeNow(), me)
	if zone == "everwinter" then
		stepEverwinter(now, me)
	end
	slow += dt
	if slow > 0.12 then
		slow = 0
		if zone == "gloomwood" and level ~= "Low" then
			for _, cap in shrooms do
				if not shroomBusy[cap] then
					local d = cap.Position - me
					if math.abs(d.X) < 3.2 and math.abs(d.Z) < 3.2 and math.abs(d.Y) < 5 then
						bounceShroom(cap)
					end
				end
			end
		end
	end
end

function LivingWorldController.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "LivingWorld"
	folder.Parent = workspace
	for _, anchor in CollectionService:GetTagged("Aurora") do
		watchAurora(anchor)
	end
	CollectionService:GetInstanceAddedSignal("Aurora"):Connect(function(anchor)
		task.delay(1, watchAurora, anchor)
	end)
	local function addFlame(part: Instance)
		if part:IsA("BasePart") then
			table.insert(flames, { part = part, size = part.Size, phase = random:NextNumber(0, 6) })
		end
	end
	for _, part in CollectionService:GetTagged("ColdFlame") do
		addFlame(part)
	end
	CollectionService:GetInstanceAddedSignal("ColdFlame"):Connect(addFlame)
	local function addStar(part: Instance)
		if part:IsA("BasePart") then
			table.insert(stars, { part = part, until_ = 0 })
		end
	end
	for _, part in CollectionService:GetTagged("FrozenStar") do
		addStar(part)
	end
	CollectionService:GetInstanceAddedSignal("FrozenStar"):Connect(addStar)
	task.spawn(function()
		-- Декор может догружаться стримингом: списки цветов и грибов обновляем изредка.
		while true do
			collectFlowers()
			collectShrooms()
			task.wait(12)
		end
	end)
	RunService.Heartbeat:Connect(update)
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("DevEvent"):Connect(function()
			local value = player:GetAttribute("DevEvent")
			LivingWorldController:Trigger(string.match(if type(value) == "string" then value else "", "^%a*") or "")
		end)
	end
end

-- Studio: вызвать событие сразу (dev-команда «event whale|star|flock|fish»).
function LivingWorldController.Trigger(_self, kind: string)
	local me = rootPosition()
	if me == nil then
		return
	end
	if kind == "star" then
		shootingStar(me)
	elseif kind == "flock" then
		clearFlock()
		spawnFlock(me, AmbienceController:GetZone())
	elseif kind == "fish" then
		fishJump(me)
	end
end

return LivingWorldController
