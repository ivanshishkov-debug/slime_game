--!strict
--[[
	BossVisualController — боссы как живые существа (BOSS_DESIGN.md). Сервер двигает одну невидимую точку «Root»
	и называет действие; клиент каждый кадр ставит все детали сам: позы, шаги, взгляд, привычки, отдача.
	Поэтому по сети идёт одна деталь вместо сорока, а движения плавные на любом пинге.

	Атрибуты модели с сервера: State (asleep/fighting/gone), Anim + AnimAt + AnimDur + AnimKind, HurtAt, OpenUntil, HpFrac, Rage.
	  Anim: windup (замах; AnimKind — вид атаки, у каждого свой), strike (удар, тоже по виду), charge, roll, dive, hide,
	    sweep, roar, dazed, taunt (повалил игрока), down (победа игрока).
	Детали (server/Assets/BossModels): атрибут Offset — место в позе покоя, имя — роль (ROLES).

	Характер — STYLES: ритм дыхания, походка и привычки (FIDGETS), которые босс показывает, когда не занят атакой.
	Слои позы складываются: дыхание → привычка → шаг → действие → боль → усталость. Итог — поворот и сжатие
	всего тела от земли плюс своё движение частей (уши и рога отстают, глаза следят за игроком, лапы шагают).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))

local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local CameraFxController = require(script.Parent.CameraFxController)

local RAGE_TINT = Color3.fromHex("2F5A1E")
local RAGE_QUILL = Color3.fromHex("F0563A")
local RAGE_EYE = Color3.fromHex("FF5A3A")
local DISTANCE = 260
local FLOOR = -0.42 -- пол относительно Root (доли size)

type PartInfo = {
	part: BasePart,
	mesh: SpecialMesh,
	offset: CFrame,
	scale: Vector3,
	role: string,
	color: Color3,
	rage: string?,
	phase: number,
	side: number, -- −1 левая, 1 правая, 0 середина
	front: boolean,
}

-- Поза: углы в радианах, сжатие — множители, lift и slide — доли size.
type Pose = {
	pitch: number, yaw: number, roll: number, lift: number, slide: number,
	sx: number, sy: number, sz: number,
	bristle: number, pouch: number, eye: number, frown: number, jitter: number, flame: number, paw: number,
}

type Entry = {
	model: Model,
	root: BasePart,
	size: number,
	id: string,
	parts: { PartInfo },
	bulkParts: { BasePart },
	bulkFrames: { CFrame },
	frame: CFrame,
	highlight: Highlight,
	blinkAt: number,
	seed: number,
	rage: number,
	animSeen: number,
	dust: ParticleEmitter,
	steam: ParticleEmitter,
	chunks: ParticleEmitter,
	lastHurt: number,
	hpScale: number,
	stars: { Part }?,
	velocity: Vector3,
	speed: number,
	stride: number,
	stepSide: number,
	lagPitch: number,
	lagRoll: number,
	lagYaw: number,
	lastYaw: number,
	gazeX: number,
	gazeY: number,
	fidget: string?,
	fidgetAt: number,
	fidgetNext: number,
	recoil: number,
	recoilDir: number,
	nap: BillboardGui?,
}

local BossVisualController = {
	Name = "BossVisualController",
}

local entries: { [Model]: Entry } = {}
local fxFolder: Folder
local random = Random.new()

local ROLES: { [string]: string } = {
	Quill = "quill", Plate = "quill", -- иглы и плиты встают дыбом
	Eye = "eye", Shine = "eye", Pupil = "eye", Lid = "lid",
	Brow = "brow",
	Ear = "ear", Horn = "horn", Antler = "horn", Tusk = "rigid", Nose = "rigid",
	Throat = "pouch", Core = "core", Lantern = "float", Veil = "veil", Crest = "float",
	Flame = "flame", Foot = "foot", Beard = "dangle", Tail = "dangle",
	Vent = "rigid", Crack = "rigid", Pad = "rigid", Chimney = "rigid", Rim = "rigid", Mouth = "rigid",
}

-- Характер. breath/amp — дыхание, gait — высота шага, sway — раскачка на ходу, hover — парит, fidgets — привычки.
type Style = { breath: number, amp: number, gait: number, sway: number, hover: number, heavy: number, fidgets: { string }, voice: number }
local STYLES: { [string]: Style } = {
	thistlehide = { breath = 3.0, amp = 0.03, gait = 0.09, sway = 0.1, hover = 0, heavy = 1, fidgets = { "look", "shake", "scratch", "grumble" }, voice = 0.62 },
	mirebell = { breath = 2.2, amp = 0.045, gait = 0.14, sway = 0.05, hover = 0, heavy = 0.9, fidgets = { "croak", "look", "squat", "croak" }, voice = 0.5 },
	matriarch = { breath = 1.6, amp = 0.03, gait = 0, sway = 0.07, hover = 0.07, heavy = 0.4, fidgets = { "hum", "spin", "look", "hum" }, voice = 1.15 },
	slagback = { breath = 2.6, amp = 0.02, gait = 0.06, sway = 0.13, hover = 0, heavy = 1.4, fidgets = { "rattle", "stomp", "look", "shake" }, voice = 0.42 },
	kilnmother = { breath = 2.0, amp = 0.03, gait = 0.05, sway = 0.08, hover = 0, heavy = 1.5, fidgets = { "boil", "look", "boil", "stomp" }, voice = 0.46 },
	hoarhorn = { breath = 1.9, amp = 0.025, gait = 0.12, sway = 0.06, hover = 0, heavy = 1.1, fidgets = { "toss", "paw", "look", "snort" }, voice = 0.55 },
}
local FIDGET_TIME: { [string]: number } = {
	look = 2.2, shake = 0.9, scratch = 1.8, grumble = 1.4, croak = 1.6, squat = 1.5, hum = 2.6, spin = 1.8, rattle = 1.1,
	stomp = 1.2, boil = 1.7, toss = 1.5, paw = 1.7, snort = 1.1,
}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
-- 0 → 1 → 0 с мягкими краями.
local function arc(k: number): number
	return math.sin(math.clamp(k, 0, 1) * math.pi)
end
-- Быстрый выход за 1 и затухающее возвращение.
local function spring(t: number, rate: number, freq: number): number
	return math.exp(-rate * t) * math.cos(freq * t)
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

local function attachment(parent: BasePart, name: string, position: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position
	a.Parent = parent
	return a
end

local function track(model: Model)
	if entries[model] or model:GetAttribute("Animated") ~= true then
		return
	end
	local root = model.PrimaryPart
	if root == nil then
		return
	end
	local size = (model:GetAttribute("Size") :: number?) or 8
	local parts: { PartInfo } = {}
	local bodyColor = Color3.new(1, 1, 1)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= root then
			local mesh = child:FindFirstChildOfClass("SpecialMesh")
			local offset = child:GetAttribute("Offset")
			if mesh and typeof(offset) == "CFrame" then
				if child.Name == "Shell" then
					bodyColor = child.Color
				end
				table.insert(parts, {
					part = child,
					mesh = mesh,
					offset = offset,
					scale = mesh.Scale,
					role = ROLES[child.Name] or "body",
					color = child.Color,
					rage = child:GetAttribute("Rage") :: string?,
					phase = #parts * 1.7,
					side = if math.abs(offset.X) < 0.02 * size then 0 elseif offset.X < 0 then -1 else 1,
					front = offset.Z < 0,
				})
			end
		end
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	local smoke = "rbxasset://textures/particles/smoke_main.dds"
	local dust = emitter(attachment(root, "FeetFx", Vector3.new(0, FLOOR * size, 0)), {
		Texture = smoke,
		Color = ColorSequence.new((model:GetAttribute("DustColor") :: Color3?) or Color3.fromHex("D9C9A3")),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.12), NumberSequenceKeypoint.new(1, size * 0.35) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(size * 0.6, size * 1.1),
		SpreadAngle = Vector2.new(85, 10),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 4,
		Acceleration = Vector3.new(0, 2, 0),
	})
	local steam = emitter(attachment(root, "TopFx", Vector3.new(0, 0.45 * size, 0)), {
		Texture = smoke,
		Color = ColorSequence.new((model:GetAttribute("SteamColor") :: Color3?) or Color3.fromHex("FFD0C0")),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.08), NumberSequenceKeypoint.new(1, size * 0.3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.6, 1),
		Speed = NumberRange.new(4, 7),
		SpreadAngle = Vector2.new(25, 25),
		LightEmission = 0.2,
	})
	local chunks = emitter(attachment(root, "ChunkFx", Vector3.zero), {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(bodyColor),
		LightEmission = 0.3,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.09), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(size * 1.2, size * 2),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -60, 0),
	})
	entries[model] = {
		model = model,
		root = root,
		size = size,
		id = (model:GetAttribute("BossId") :: string?) or string.gsub(model.Name, "^Boss_", ""),
		parts = parts,
		bulkParts = table.create(#parts),
		bulkFrames = table.create(#parts),
		frame = root.CFrame,
		highlight = highlight,
		blinkAt = os.clock() + random:NextNumber(1.5, 3.5),
		seed = random:NextNumber(0, 100),
		rage = 0,
		animSeen = 0,
		dust = dust,
		steam = steam,
		chunks = chunks,
		lastHurt = 0,
		hpScale = 1,
		stars = nil,
		velocity = Vector3.zero,
		speed = 0,
		stride = 0,
		stepSide = 1,
		lagPitch = 0,
		lagRoll = 0,
		lagYaw = 0,
		lastYaw = 0,
		gazeX = 0,
		gazeY = 0,
		fidget = nil,
		fidgetAt = 0,
		fidgetNext = os.clock() + random:NextNumber(2, 5),
		recoil = 0,
		recoilDir = 1,
		nap = nil,
	}
end

-- Модель приходит по сети частями: начинаем, когда на месте все детали.
local function trackWhenReady(model: Model)
	task.spawn(function()
		for _ = 1, 240 do
			local expected = model:GetAttribute("PartCount")
			local count = 0
			for _, child in model:GetChildren() do
				if child:IsA("BasePart") and (child:FindFirstChildOfClass("SpecialMesh") or child == model.PrimaryPart) then
					count += 1
				end
			end
			if model.PrimaryPart and type(expected) == "number" and count >= expected then
				track(model)
				return
			end
			task.wait(0.25)
			if model.Parent == nil then
				return
			end
		end
		warn(`[SlimeWorld][BossVisual] {model.Name} did not load completely`)
	end)
end

local function newPose(): Pose
	return { pitch = 0, yaw = 0, roll = 0, lift = 0, slide = 0, sx = 1, sy = 1, sz = 1, bristle = 0, pouch = 0, eye = 1, frown = 0, jitter = 0, flame = 0, paw = 0 }
end

-- Сжатие с сохранением объёма: k > 0 — вытянулся вверх, k < 0 — сплющился.
local function squash(pose: Pose, k: number)
	pose.sy *= 1 + k
	pose.sx *= 1 - k * 0.45
	pose.sz *= 1 - k * 0.45
end

-- ===== Привычки: коротко, узнаваемо, не мешают читать атаку =====

local FIDGETS: { [string]: (Pose, number, number) -> () } = {
	look = function(p, k) -- осматривается: налево, направо
		p.yaw += math.sin(k * math.pi * 2) * 0.42
		p.pitch += arc(k) * 0.04
		squash(p, arc(k) * 0.05)
	end,
	shake = function(p, k) -- отряхивается, иглы трещат
		local e = arc(k)
		p.yaw += math.sin(k * 42) * 0.16 * e
		p.roll += math.sin(k * 36) * 0.08 * e
		p.bristle = math.max(p.bristle, e)
	end,
	scratch = function(p, k) -- чешется задней лапой
		local e = arc(k)
		p.roll += 0.2 * e + math.sin(k * 50) * 0.03 * e
		p.paw = math.max(p.paw, e * (0.5 + 0.5 * math.sin(k * 50)))
		p.eye *= 1 - 0.6 * e
	end,
	grumble = function(p, k) -- ворчит себе под нос
		p.pitch += 0.1 * arc(k)
		p.jitter = math.max(p.jitter, 0.35 * arc(k))
		p.frown += arc(k)
	end,
	croak = function(p, k) -- раздувает горло двумя толчками
		local e = math.abs(math.sin(k * math.pi * 2))
		p.pouch = math.max(p.pouch, e)
		p.pitch -= 0.14 * e
		squash(p, 0.06 * e)
	end,
	squat = function(p, k) -- приседает, будто вот-вот прыгнет, и передумывает
		squash(p, -0.22 * arc(k))
		p.pitch += 0.08 * arc(k)
	end,
	hum = function(p, k) -- всплывает и напевает
		p.lift += 0.12 * arc(k)
		p.roll += math.sin(k * math.pi * 4) * 0.07
		p.eye *= 1 - 0.45 * arc(k)
	end,
	spin = function(p, k) -- неспешный оборот вокруг себя
		p.yaw += smooth(k) * math.pi * 2
		p.lift += 0.07 * arc(k)
	end,
	rattle = function(p, k) -- гремит плитами
		p.bristle = math.max(p.bristle, arc(k) * (0.6 + 0.4 * math.sin(k * 60)))
		p.jitter = math.max(p.jitter, 0.5 * arc(k))
	end,
	stomp = function(p, k) -- поднимает бок и топает
		if k < 0.6 then
			p.roll += 0.2 * smooth(k / 0.6)
			p.paw = math.max(p.paw, smooth(k / 0.6))
		else
			local t = (k - 0.6) * 1.2
			p.roll += 0.2 * spring(t, 9, 20)
			squash(p, -0.16 * math.exp(-t * 7))
		end
	end,
	boil = function(p, k) -- внутри булькает, пламя выше
		p.flame = math.max(p.flame, arc(k))
		squash(p, 0.07 * math.sin(k * 26) * arc(k))
		p.jitter = math.max(p.jitter, 0.3 * arc(k))
	end,
	toss = function(p, k) -- вскидывает рога
		if k < 0.4 then
			p.pitch += 0.26 * smooth(k / 0.4)
		else
			p.pitch += 0.26 - 0.6 * smooth((k - 0.4) / 0.18) + 0.34 * smooth((k - 0.62) / 0.38)
		end
		p.roll += math.sin(k * math.pi * 2) * 0.1
	end,
	paw = function(p, k) -- роет копытом снег
		p.paw = math.max(p.paw, math.max(0, math.sin(k * math.pi * 6)))
		p.pitch += 0.14 * arc(k)
		p.frown += arc(k)
	end,
	snort = function(p, k) -- фыркает паром
		p.pitch += 0.16 * arc(k * 2) - 0.1 * arc(k * 2 - 1)
		squash(p, 0.06 * arc(k))
	end,
}

-- ===== Замахи и удары по виду атаки: силуэт подсказывает, что сейчас будет =====

local WINDUPS: { [string]: (Pose, number, number) -> () } = {
	slam = function(p, k) -- встаёт на дыбы и замирает наверху
		p.pitch -= 0.42 * smooth(k * 1.3)
		p.lift += 0.1 * smooth(k)
		squash(p, 0.18 * smooth(k))
	end,
	ring = function(p, k) -- набирает воздух
		squash(p, -0.2 * smooth(k))
		p.sx *= 1 + 0.12 * k
		p.sz *= 1 + 0.12 * k
		p.pouch = k
	end,
	rain = function(p, k) -- сжимается, спина трясётся
		squash(p, -0.26 * smooth(k))
		p.pitch += 0.16 * smooth(k)
		p.bristle = math.max(p.bristle, k)
		p.jitter = math.max(p.jitter, k * 0.9)
	end,
	charge = function(p, k) -- оттягивается назад и роет землю
		p.slide += 0.16 * smooth(k)
		p.pitch += 0.2 * smooth(k)
		p.paw = math.max(p.paw, math.max(0, math.sin(k * math.pi * 7)))
		p.bristle = math.max(p.bristle, k * 0.6)
		squash(p, -0.12 * k)
	end,
	roll = function(p, k) -- подбирает лапы и раскачивается
		squash(p, 0.16 * smooth(k))
		p.roll += math.sin(k * 14) * 0.12 * k
		p.bristle = math.max(p.bristle, k)
	end,
	spokes = function(p, k) -- поднимает передние копыта
		p.pitch -= 0.5 * smooth(k * 1.2)
		p.lift += 0.08 * smooth(k)
		p.paw = math.max(p.paw, smooth(k))
	end,
	sweep = function(p, k) -- опускает рога к самой земле и отворачивает голову
		p.pitch += 0.36 * smooth(k)
		p.yaw += 0.5 * smooth(k)
		squash(p, -0.14 * k)
	end,
	hide = function(p, k) -- зарывается
		squash(p, -0.5 * smooth(k))
		p.yaw += math.sin(k * 34) * 0.14
		p.jitter = math.max(p.jitter, k)
	end,
}

local STRIKES: { [string]: (Pose, number) -> () } = {
	slam = function(p, e) -- обрушивается вперёд
		local drop = smooth(e / 0.09)
		p.pitch += (-0.42 + 0.7 * drop) * math.exp(-math.max(e - 0.09, 0) * 5)
		squash(p, -0.34 * math.exp(-math.max(e - 0.06, 0) * 6) * math.cos(math.max(e - 0.06, 0) * 16))
	end,
	ring = function(p, e) -- хлопает всем телом
		squash(p, 0.4 * spring(e, 5, 17))
		p.lift += 0.1 * math.max(spring(e, 6, 12), 0)
	end,
	rain = function(p, e) -- выстреливает спиной
		p.pitch -= 0.34 * spring(e, 6, 11)
		squash(p, 0.3 * spring(e, 5.5, 17))
		p.bristle = math.max(p.bristle, 1 - e / 0.9)
	end,
	charge = function(p, e) -- тормозит копытами
		p.pitch -= 0.32 * spring(e, 4.5, 9)
		p.slide -= 0.1 * math.exp(-e * 5)
		squash(p, -0.18 * spring(e, 5, 14))
	end,
	spokes = function(p, e)
		p.pitch += 0.5 * spring(e, 6, 13)
		squash(p, -0.3 * spring(e, 6, 18))
	end,
}

-- ===== Дрёма: «z Z» над спящим =====

local function nap(entry: Entry, asleep: boolean, t: number)
	if asleep and entry.nap == nil then
		local gui = Instance.new("BillboardGui")
		gui.Name = "BossNap"
		gui.Size = UDim2.fromScale(entry.size * 0.5, entry.size * 0.22)
		gui.MaxDistance = 130
		gui.LightInfluence = 0
		gui.Adornee = entry.root
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = "z Z z"
		label.TextColor3 = Color3.fromHex("DCE6FF")
		label.TextStrokeTransparency = 0.5
		label.Parent = gui
		gui.Parent = entry.model
		entry.nap = gui
	elseif not asleep and entry.nap then
		entry.nap:Destroy()
		entry.nap = nil
	end
	if entry.nap then
		local k = (t * 0.28) % 1
		entry.nap.StudsOffsetWorldSpace = Vector3.new(entry.size * (0.2 + k * 0.2), entry.size * (0.5 + k * 0.28), 0)
		local label = entry.nap:FindFirstChildOfClass("TextLabel") :: TextLabel
		label.TextTransparency = math.abs(k * 2 - 1) ^ 2
	end
end

local function nearestTarget(from: Vector3): Vector3?
	local best, bestDistance = nil, 130
	for _, other in Players:GetPlayers() do
		local head = other.Character and other.Character:FindFirstChild("Head") :: BasePart?
		if head then
			local d = (head.Position - from).Magnitude
			if d < bestDistance then
				best, bestDistance = head.Position, d
			end
		end
	end
	return best
end

local function voice(entry: Entry, name: string, pitch: number)
	if (entry.root.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < 150 then
		AudioManager.play(name, entry.root, pitch)
	end
end

local function animate(entry: Entry, dt: number, now: number, serverNow: number)
	local model = entry.model
	local s = entry.size
	local style = STYLES[entry.id] or STYLES.thistlehide
	local state = (model:GetAttribute("State") :: string?) or "asleep"
	local animName = (model:GetAttribute("Anim") :: string?) or ""
	local animAt = (model:GetAttribute("AnimAt") :: number?) or 0
	local animDur = math.max((model:GetAttribute("AnimDur") :: number?) or 0.7, 0.05)
	local kind = (model:GetAttribute("AnimKind") :: string?) or ""
	local elapsed = serverNow - animAt
	local t = now + entry.seed
	local frac = (model:GetAttribute("HpFrac") :: number?) or 1
	local fighting = state == "fighting"
	local opened = fighting and ((model:GetAttribute("OpenUntil") :: number?) or 0) > serverNow

	-- Точка с сервера приходит ~30 раз в секунду: сглаживаем; после телепорта встаём сразу.
	local target = entry.root.CFrame
	local previous = entry.frame.Position
	if (target.Position - previous).Magnitude > 24 then
		entry.frame = target
		entry.velocity = Vector3.zero
	else
		entry.frame = entry.frame:Lerp(target, 1 - math.exp(-dt * 20))
		entry.velocity = entry.velocity:Lerp((entry.frame.Position - previous) / math.max(dt, 1e-3), math.min(1, dt * 10))
	end
	entry.speed = (entry.velocity * Vector3.new(1, 0, 1)).Magnitude

	local p = newPose()
	-- 1. Дыхание. Раненый дышит чаще и глубже.
	local tired = if fighting then math.clamp((0.45 - frac) / 0.45, 0, 1) else 0
	if state == "asleep" then
		local b = math.sin(t * 1.2)
		squash(p, 0.05 * b - 0.1)
		p.pitch += 0.05 + 0.02 * b
		p.eye = 0
		p.pouch = math.max(b, 0) * 0.5
		-- Во сне иногда вздрагивает.
		local twitch = (t * 0.17) % 1
		if twitch > 0.95 then
			p.roll += math.sin(twitch * 260) * 0.03
		end
	else
		local b = math.sin(t * (style.breath + entry.rage * 2 + tired * 3))
		squash(p, (style.amp + tired * 0.02) * b)
		p.frown = 1
		p.bristle = 0.12 + entry.rage * 0.35 + 0.05 * math.sin(t * 5)
		p.flame = entry.rage * 0.6
		p.lift += style.hover * (1 + 0.35 * math.sin(t * 1.4))
		p.pitch += 0.09 * tired
		p.roll += math.sin(t * 1.7) * 0.035 * tired
		if now >= entry.blinkAt then
			local k = (now - entry.blinkAt) / 0.15
			if k >= 1 then
				entry.blinkAt = now + random:NextNumber(1.8, 4.2)
			else
				p.eye = math.abs(k * 2 - 1)
			end
		end
	end

	-- 2. Новое действие: разовые эффекты и голос.
	local acting = animName ~= "" and elapsed < animDur + (if animName == "strike" then 0.4 else 0.05)
	if animAt ~= entry.animSeen then
		entry.animSeen = animAt
		entry.fidget = nil
		entry.fidgetNext = now + random:NextNumber(2.2, 4.5)
		if elapsed < 1 then
			if animName == "roar" then
				entry.dust:Emit(18)
				voice(entry, "boss_roar", style.voice)
				if (entry.root.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < 90 and ClientSettings.motion() then
					CameraFxController:Punch(4, 0.9)
				end
			elseif animName == "windup" then
				voice(entry, "boss_windup", style.voice * 1.1)
			elseif animName == "strike" then
				entry.dust:Emit(math.floor(8 + 8 * style.heavy))
				voice(entry, "boss_strike", style.voice * 1.3)
			elseif animName == "taunt" then
				voice(entry, "boss_taunt", style.voice * 1.5)
			elseif animName == "dazed" then
				voice(entry, "boss_dazed", style.voice * 1.4)
			elseif animName == "down" then
				voice(entry, "boss_down", style.voice)
			end
		end
	end

	-- 3. Привычки — только когда босс в бою, стоит и ничего не делает.
	if fighting and not acting and not opened then
		if entry.fidget == nil and now > entry.fidgetNext and entry.speed < 3 then
			entry.fidget = style.fidgets[random:NextInteger(1, #style.fidgets)]
			entry.fidgetAt = now
			if entry.fidget == "croak" or entry.fidget == "snort" or entry.fidget == "grumble" then
				voice(entry, "boss_mumble", style.voice * 1.2)
			end
			if entry.fidget == "snort" or entry.fidget == "boil" then
				entry.steam:Emit(6)
			end
		end
	elseif entry.fidget then
		entry.fidget = nil
		entry.fidgetNext = now + 3
	end
	if entry.fidget then
		local k = (now - entry.fidgetAt) / (FIDGET_TIME[entry.fidget] or 1.5)
		if k >= 1 then
			if entry.fidget == "stomp" then
				entry.dust:Emit(6)
			end
			entry.fidget = nil
			entry.fidgetNext = now + random:NextNumber(2.5, 6)
		else
			FIDGETS[entry.fidget](p, k, s)
		end
	end

	-- 4. Шаг: раскачка, подскок корпуса, наклон в сторону движения.
	local walking = if fighting and animName ~= "charge" and animName ~= "roll" then math.clamp(entry.speed / 7, 0, 1) else 0
	if walking > 0.05 then
		local before = entry.stride
		entry.stride += dt * (3.2 + entry.speed * 0.45)
		p.roll += math.sin(entry.stride) * style.sway * walking
		p.lift += math.abs(math.sin(entry.stride)) * style.gait * walking
		p.pitch += 0.07 * walking
		squash(p, math.cos(entry.stride * 2) * 0.035 * walking)
		if style.gait > 0 and math.floor(before / math.pi) ~= math.floor(entry.stride / math.pi) then
			entry.dust:Emit(2)
			voice(entry, "boss_step", 1.1 - 0.25 * style.heavy)
		end
	end

	-- 5. Действие с сервера.
	if animName == "roar" and elapsed < animDur then
		local e = elapsed / animDur
		local up = if e < 0.22 then smooth(e / 0.22) elseif e < 0.75 then 1 else 1 - smooth((e - 0.75) / 0.25)
		-- Сначала вдох и присед, потом рёв во весь рост.
		squash(p, if e < 0.14 then -0.16 * arc(e / 0.14) else 0.26 * up)
		p.pitch -= 0.34 * up
		p.lift += 0.05 * up
		p.yaw += math.sin(e * 22) * 0.1 * up
		p.bristle = math.max(p.bristle, up * 1.2)
		p.pouch = up
		p.flame = math.max(p.flame, up)
		p.frown = 2
		p.eye = 1
		p.jitter = math.max(p.jitter, if e > 0.2 and e < 0.75 then 1 else 0)
	elseif animName == "windup" and elapsed < animDur + 0.12 then
		local k = math.clamp(elapsed / animDur, 0, 1);
		(WINDUPS[kind] or WINDUPS.rain)(p, k, s)
		p.frown = 1 + k
		p.flame = math.max(p.flame, k)
		p.jitter = math.max(p.jitter, if k > 0.7 then (k - 0.7) * 1.6 else 0) -- последняя треть: вот-вот
	elseif animName == "strike" and elapsed < 1.1 then
		(STRIKES[kind] or STRIKES.ring)(p, elapsed)
		-- Восстановление: выдохнул, осел.
		if elapsed > 0.45 then
			local k = arc((elapsed - 0.45) / 0.65)
			squash(p, -0.07 * k)
			p.pitch += 0.08 * k
			p.eye *= 1 - 0.35 * k
		end
	elseif animName == "charge" and elapsed < animDur then
		local gallop = elapsed * 17
		p.pitch += 0.2 + math.sin(gallop) * 0.12
		p.lift += math.abs(math.sin(gallop * 0.5)) * 0.09
		p.sz *= 1.16
		p.sy *= 0.92
		p.bristle = math.max(p.bristle, 0.7)
		p.frown = 2
		entry.stride += dt * 17
		if random:NextNumber() < dt * 26 then
			entry.dust:Emit(1)
		end
	elseif animName == "roll" and elapsed < animDur then
		-- Свернулся в колючий шар (вращение — в точке с сервера).
		p.sy *= 1.18
		p.sx *= 0.9
		p.sz *= 0.95
		p.bristle = 1.1
		p.eye = 0.2
		p.frown = 2
	elseif animName == "dive" and elapsed < animDur then
		local k = smooth(elapsed / 0.55)
		p.sy *= 1 - 0.93 * k
		p.sx *= 1 + 0.45 * k + 0.05 * math.sin(t * 9) * k
		p.sz *= 1 + 0.45 * k + 0.05 * math.cos(t * 9) * k
		p.eye = 1 - k
		p.bristle = 0
		p.pouch = 0
	elseif animName == "hide" and elapsed < animDur then
		-- Ушёл под снег целиком; вынырнет ударом.
		local k = smooth(elapsed / 0.5)
		p.lift -= 1.5 * k
		squash(p, -0.3 * k)
	elseif animName == "sweep" and elapsed < animDur then
		-- Ведёт лучом по кругу: голова у земли, корпус дрожит от усилия.
		p.pitch += 0.34
		squash(p, -0.12)
		p.jitter = math.max(p.jitter, 0.5)
		p.bristle = math.max(p.bristle, 0.6)
		p.frown = 2
	elseif animName == "taunt" and elapsed < animDur then
		-- Повалил игрока: довольно подпрыгивает.
		local e = elapsed / animDur
		p.lift += math.abs(math.sin(e * math.pi * 3)) * 0.12
		p.roll += math.sin(e * math.pi * 6) * 0.12
		p.eye *= 0.45
		p.frown = -0.5
	elseif animName == "dazed" and elapsed < animDur then
		-- Открыт: обмяк, голова идёт кругом.
		local k = smooth(elapsed / 0.3) * (1 - smooth((elapsed - animDur + 0.35) / 0.35))
		squash(p, -0.16 * k)
		p.roll += math.sin(t * 3.1) * 0.17 * k
		p.pitch += (0.12 + math.cos(t * 2.4) * 0.08) * k
		p.yaw += math.sin(t * 1.9) * 0.2 * k
		p.eye *= 1 - 0.6 * k
		p.frown = 0
		p.bristle = -0.5 * k
		if elapsed > animDur - 0.35 then
			p.yaw += math.sin(elapsed * 45) * 0.14 * (1 - k) -- встряхнул головой, пришёл в себя
		end
	elseif animName == "down" then
		-- Последний поклон: пошатнулся в обе стороны, потянулся вверх и осел лужей.
		local e = math.clamp(elapsed / animDur, 0, 1)
		if e < 0.45 then
			local w = e / 0.45
			p.roll += math.sin(w * math.pi * 2) * 0.34
			p.yaw += math.sin(w * math.pi) * 0.3
			p.eye *= 0.5
		elseif e < 0.6 then
			squash(p, 0.24 * arc((e - 0.45) / 0.15 * 0.5))
			p.eye = 0.2
		else
			local k = smooth((e - 0.6) / 0.4)
			p.sy *= 1.2 - 1.06 * k
			p.sx *= 0.9 + 0.65 * k
			p.sz *= 0.9 + 0.65 * k
			p.eye = 0.05
		end
		p.bristle = 0
		p.frown = -0.5
	end

	-- 6. Боль: толчок от удара, вспышка, капли.
	local hurtAt = (model:GetAttribute("HurtAt") :: number?) or 0
	local hurt = math.clamp(1 - (serverNow - hurtAt) / 0.25, 0, 1)
	if hurt > 0 and hurtAt ~= entry.lastHurt then
		entry.lastHurt = hurtAt
		entry.chunks:Emit(3)
		entry.recoil = math.min(entry.recoil + 0.35, 1)
		entry.recoilDir = -entry.recoilDir
	end
	entry.recoil *= math.max(0, 1 - dt * 4)
	if entry.recoil > 0.01 and not acting then
		p.pitch -= 0.07 * entry.recoil
		p.roll += 0.06 * entry.recoil * entry.recoilDir * math.sin(now * 22)
		squash(p, -0.05 * entry.recoil)
	end

	-- Взгляд: глаза и чуть-чуть корпус следят за ближайшим игроком.
	local gx, gy = 0, 0
	if fighting then
		local look = nearestTarget(entry.frame.Position)
		if look then
			local dir = entry.frame:PointToObjectSpace(look)
			local flat = math.sqrt(dir.X * dir.X + dir.Z * dir.Z)
			gx = math.clamp(math.atan2(dir.X, -dir.Z), -1, 1)
			gy = math.clamp(math.atan2(dir.Y, flat), -0.6, 0.8)
		end
	end
	entry.gazeX += (gx - entry.gazeX) * math.min(1, dt * 7)
	entry.gazeY += (gy - entry.gazeY) * math.min(1, dt * 7)
	if not acting and not opened then
		p.yaw -= entry.gazeX * 0.22
	end

	-- Отставание ушей, рогов и бороды: пружина за поворотами корпуса.
	local _, yawNow = entry.frame:ToOrientation()
	local turn = (yawNow + p.yaw - entry.lastYaw + math.pi) % (math.pi * 2) - math.pi
	entry.lastYaw = yawNow + p.yaw
	local follow = math.min(1, dt * 7)
	entry.lagYaw += (math.clamp(turn / math.max(dt, 1e-3) * 0.05, -0.5, 0.5) - entry.lagYaw) * follow
	entry.lagPitch += (p.pitch - entry.lagPitch) * follow
	entry.lagRoll += (p.roll - entry.lagRoll) * follow
	local swingPitch, swingRoll = entry.lagPitch - p.pitch, entry.lagRoll - p.roll

	-- Открыт: жёлтая пульсация и звёздочки.
	local pulse = 0.5 + 0.5 * math.sin(now * 9)
	entry.highlight.FillColor = if opened and hurt < 0.3 then Color3.fromHex("FFD84A") else Color3.new(1, 1, 1)
	entry.highlight.FillTransparency = math.min(1 - 0.5 * hurt, if opened then 0.72 - 0.14 * pulse else 1)
	entry.highlight.OutlineColor = Color3.fromHex("FFE680")
	entry.highlight.OutlineTransparency = if opened then 0.05 + 0.35 * (1 - pulse) else 1
	if opened then
		local stars = entry.stars
		if stars == nil then
			stars = {}
			for _ = 1, 3 do
				local star = Instance.new("Part")
				star.Name = "DazedStar"
				star.Shape = Enum.PartType.Ball
				star.Anchored = true
				star.CanCollide = false
				star.CanQuery = false
				star.CanTouch = false
				star.CastShadow = false
				star.Material = Enum.Material.Neon
				star.Color = Color3.fromHex("FFE680")
				star.Size = Vector3.one * math.max(s * 0.07, 0.6)
				star.Parent = fxFolder
				table.insert(stars, star)
			end
			entry.stars = stars
		end
		local top = entry.frame.Position + Vector3.new(0, s * 0.62 * entry.hpScale, 0)
		for i, star in stars :: { Part } do
			local angle = now * 4 + i * math.pi * 2 / 3
			star.CFrame = CFrame.new(top + Vector3.new(math.cos(angle) * s * 0.3, math.sin(now * 6 + i) * s * 0.03, math.sin(angle) * s * 0.3))
		end
	elseif entry.stars then
		for _, star in entry.stars do
			star:Destroy()
		end
		entry.stars = nil
	end

	-- Ярость: плавный переход цвета, глаза горят, из макушки пар.
	local rageTarget = if model:GetAttribute("Rage") == true and fighting then 1 else 0
	local rageBefore = entry.rage
	entry.rage += (rageTarget - entry.rage) * math.min(1, dt * 2.5)
	if math.abs(entry.rage - rageBefore) > 1e-4 then
		local bodyColor = (model:GetAttribute("RageBody") :: Color3?) or RAGE_TINT
		local bodyMix = (model:GetAttribute("RageBodyMix") :: number?) or 0.22
		local accentColor = (model:GetAttribute("RageAccent") :: Color3?) or RAGE_QUILL
		local accentMix = (model:GetAttribute("RageAccentMix") :: number?) or 0.7
		local eyeColor = (model:GetAttribute("RageEye") :: Color3?) or RAGE_EYE
		for _, info in entry.parts do
			if info.rage == "body" then
				info.part.Color = info.color:Lerp(bodyColor, bodyMix * entry.rage)
			elseif info.rage == "accent" then
				info.part.Color = info.color:Lerp(accentColor, accentMix * entry.rage)
			elseif info.rage == "eye" then
				info.part.Color = info.color:Lerp(eyeColor, entry.rage)
			end
		end
	end
	entry.steam.Rate = (if opened then 14 elseif entry.rage > 0.5 then 7 elseif tired > 0.5 then 3 else 0) * ClientSettings.particleScale()
	nap(entry, state == "asleep", t)

	-- Съёживается по мере потери здоровья (до 80 % размера).
	local targetScale = if state == "asleep" then 1 else 0.8 + 0.2 * math.clamp(frac, 0, 1)
	entry.hpScale += (targetScale - entry.hpScale) * math.min(1, dt * 3)
	local g = entry.hpScale

	-- ===== Сборка: поворот всего тела от земли, потом детали =====
	local floor = FLOOR * s
	local shake = p.jitter * 0.022 * s
	local jitter = if shake > 0 then Vector3.new(random:NextNumber(-shake, shake), 0, random:NextNumber(-shake, shake)) else Vector3.zero
	-- Наклон вокруг точки у земли: вперёд — с носков, назад — с пяток.
	local heel = if p.pitch > 0 then -0.22 * s else 0.22 * s
	local base = entry.frame
		* CFrame.new(jitter.X, floor + p.lift * s, jitter.Z + p.slide * s)
		* CFrame.Angles(0, p.yaw, p.roll)
		* CFrame.new(0, 0, heel)
		* CFrame.Angles(-p.pitch, 0, 0)
		* CFrame.new(0, 0, -heel)
	local parts, frames = entry.bulkParts, entry.bulkFrames
	for index, info in entry.parts do
		local o = info.offset.Position
		local position = Vector3.new(o.X * p.sx * g, (o.Y - floor) * p.sy * g, o.Z * p.sz * g)
		local rotation = info.offset.Rotation
		local scale = info.scale * g
		local role = info.role
		if role == "body" then
			scale *= Vector3.new(p.sx, p.sy, p.sz)
		elseif role == "eye" then
			-- Зрачки и блики бегают по глазу, веки закрываются.
			local reach = if info.part.Name == "Eye" then 0.012 else 0.026
			position += Vector3.new(entry.gazeX * reach * s, entry.gazeY * reach * s, 0)
			scale *= Vector3.new(1, math.max(p.eye, 0.06), 1)
		elseif role == "lid" then
			scale *= Vector3.new(1, 1 + (1 - p.eye) * 1.6, 1)
			position -= Vector3.new(0, (1 - p.eye) * 0.04 * s, 0)
		elseif role == "brow" then
			position -= Vector3.new(0, 0.025 * s * p.frown, 0)
			rotation *= CFrame.Angles(0, 0, math.rad(6 * (p.frown - 1) * info.side))
		elseif role == "quill" then
			local wave = math.sin(t * 3 + info.phase) * 0.05
			local grow = 0.45 * p.bristle
			scale *= Vector3.new(1, 1 + grow, 1)
			rotation *= CFrame.Angles(swingPitch * 0.6 + wave, 0, swingRoll * 0.6) * CFrame.new(0, info.part.Size.Y * grow * 0.5, 0)
		elseif role == "pouch" then
			local puff = 1 + 0.08 * math.sin(t * 2.2 + info.phase) + 0.8 * p.pouch
			scale *= puff
			position += Vector3.new(0, 0, -0.08 * s * p.pouch)
		elseif role == "core" then
			local beat = 1 + (0.06 + 0.08 * entry.rage) * math.sin(t * (3 + entry.rage * 3 + tired * 3))
			scale *= beat * Vector3.new(p.sx, p.sy, p.sz)
		elseif role == "float" then
			-- Корона медленно вращается вокруг головы и отстаёт на поворотах.
			local spin = CFrame.Angles(0, t * (0.35 + entry.rage * 0.7) + entry.lagYaw, 0)
			position = spin * position + Vector3.new(0, math.sin(t * 1.8 + info.phase) * 0.035 * s * (1 + entry.rage), 0)
		elseif role == "veil" then
			position += Vector3.new(math.sin(t * 1.5 + info.phase) * 0.03 * s + swingRoll * 0.3 * s, math.sin(t * 2 + info.phase) * 0.02 * s, swingPitch * 0.3 * s)
			scale *= Vector3.new(p.sx, p.sy * (1 + 0.1 * math.sin(t * 2.3 + info.phase)), p.sz)
		elseif role == "ear" then
			local flick = math.max(0, math.sin(t * 0.9 + info.phase) - 0.94) * 6
			rotation = CFrame.Angles(swingPitch * 1.4, entry.lagYaw * 0.5, swingRoll * 1.4 + info.side * (math.sin(t * 22) * flick * 0.4 - 0.3 * tired)) * rotation
		elseif role == "horn" then
			rotation = CFrame.Angles(swingPitch * 0.25, 0, swingRoll * 0.25) * rotation
		elseif role == "dangle" then
			rotation = CFrame.Angles(swingPitch * 1.8 + math.sin(t * 2.2 + info.phase) * 0.07, entry.lagYaw, swingRoll * 1.8 + math.cos(t * 1.9 + info.phase) * 0.05) * rotation
		elseif role == "flame" then
			local flick = 1 + 0.14 * math.sin(t * 11 + info.phase) + 0.08 * math.sin(t * 17 + info.phase * 2)
			local tall = flick * (1 + 0.45 * entry.rage + 0.6 * p.flame)
			scale *= Vector3.new(flick, tall, flick)
			rotation = CFrame.Angles(swingPitch, 0, swingRoll) * rotation * CFrame.new(0, info.part.Size.Y * (tall - 1) * 0.5, 0)
		elseif role == "foot" then
			-- Диагональная пара лап идёт вместе: левая передняя с правой задней.
			local pair = if (info.side < 0) == info.front then 0 else math.pi
			local swing = math.sin(entry.stride + pair)
			local gait = if animName == "charge" and elapsed < animDur then 1.6 else walking
			local raise = math.max(0, swing) * 0.1 * s * gait * (if style.gait > 0 then 1 else 0)
			position += Vector3.new(0, raise, -math.cos(entry.stride + pair) * 0.09 * s * gait)
			if info.front and info.side > 0 and p.paw > 0 then
				position += Vector3.new(0, 0.1 * s * p.paw, -0.07 * s * p.paw)
			end
			-- Опорные лапы остаются на земле, когда корпус приподнят.
			position -= Vector3.new(0, math.min(p.lift, 0.12) * s * 0.7, 0)
		end
		info.mesh.Scale = scale
		parts[index] = info.part
		frames[index] = base * CFrame.new(position) * rotation
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Залп: снаряды взлетают со спины босса и по дуге падают в метки ровно к удару.
-- Вид снаряда — из Config/Bosses (attack.projectile): иглы, слизь, фонари, шлак, угли, сосульки.
local MESHES = CreatureModels.MESH_IDS
local PROJECTILES: { [string]: { mesh: string?, size: Vector3, neon: boolean, light: boolean, spin: boolean } } = {
	quill = { mesh = MESHES.spike, size = Vector3.new(0.15, 0.55, 0.15), neon = false, light = false, spin = false },
	glob = { mesh = nil, size = Vector3.new(0.26, 0.22, 0.26), neon = false, light = false, spin = false },
	lantern = { mesh = nil, size = Vector3.new(0.14, 0.17, 0.14), neon = true, light = true, spin = false },
	slag = { mesh = MESHES.crystal, size = Vector3.new(0.2, 0.24, 0.2), neon = true, light = true, spin = true },
	ember = { mesh = MESHES.flame, size = Vector3.new(0.14, 0.22, 0.14), neon = true, light = true, spin = false },
	icicle = { mesh = MESHES.crystal, size = Vector3.new(0.12, 0.42, 0.12), neon = false, light = true, spin = false },
}

local function launch(kind: string, from: Vector3, to: Vector3, flight: number, size: number, color: Color3)
	local look = PROJECTILES[kind] or PROJECTILES.quill
	local pointed = kind == "quill" or kind == "ember" or kind == "icicle"
	local shot = Instance.new("Part")
	shot.Name = "BossShot"
	shot.Anchored = true
	shot.CanCollide = false
	shot.CanQuery = false
	shot.CanTouch = false
	shot.CastShadow = not look.neon
	shot.Color = color
	shot.Material = if look.neon then Enum.Material.Neon elseif kind == "glob" or kind == "icicle" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	shot.Transparency = if kind == "glob" or kind == "icicle" then 0.15 else 0
	shot.Size = look.size * size
	local mesh = Instance.new("SpecialMesh")
	if look.mesh then
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = look.mesh
		mesh.Scale = shot.Size / CreatureModels.MESH_UNIT
	else
		mesh.MeshType = Enum.MeshType.Sphere
	end
	mesh.Parent = shot
	if look.light then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 2
		light.Shadows = false
		light.Parent = shot
	end
	-- След за снарядом.
	if ClientSettings.particleScale() > 0 then
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(shot.Size.X * 0.4, 0, 0)
		a1.Position = Vector3.new(-shot.Size.X * 0.4, 0, 0)
		a0.Parent = shot
		a1.Parent = shot
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.3), color)
		trail.Transparency = NumberSequence.new(0.35, 1)
		trail.Lifetime = 0.22
		trail.LightEmission = 0.5
		trail.FaceCamera = true
		trail.Parent = shot
	end
	shot.Parent = fxFolder
	local peak = math.max(from.Y, to.Y) + size * 1.4
	local function at(k: number): Vector3
		local flat = from:Lerp(to, k)
		local height = (1 - k) * (1 - k) * from.Y + 2 * (1 - k) * k * peak + k * k * to.Y
		return Vector3.new(flat.X, height, flat.Z)
	end
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		local k = math.clamp(elapsed / flight, 0, 1)
		local position = at(k)
		local dir = at(math.min(k + 0.02, 1.02)) - position
		if dir.Magnitude < 1e-3 then
			dir = Vector3.new(0, -1, 0)
		end
		if pointed then
			-- Остриём вперёд по полёту.
			shot.CFrame = CFrame.lookAt(position, position + dir) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, -shot.Size.Y * 0.3, 0)
		elseif look.spin then
			shot.CFrame = CFrame.new(position) * CFrame.Angles(elapsed * 9, elapsed * 6, 0)
		else
			local stretch = 1 + 0.4 * math.sin(k * math.pi)
			mesh.Scale = if look.mesh then mesh.Scale else Vector3.new(1 / math.sqrt(stretch), stretch, 1 / math.sqrt(stretch))
			shot.CFrame = CFrame.lookAt(position, position + dir) * CFrame.Angles(math.rad(-90), 0, 0)
		end
		if k >= 1 then
			connection:Disconnect()
			if kind == "quill" or kind == "icicle" then
				-- Торчат в земле, потом тают.
				task.delay(1.2, function()
					TweenService:Create(shot, TweenInfo.new(0.4), { Transparency = 1 }):Play()
					task.delay(0.45, function()
						shot:Destroy()
					end)
				end)
			else
				TweenService:Create(shot, TweenInfo.new(0.2), { Transparency = 1, Size = shot.Size * 1.6 }):Play()
				task.delay(0.25, function()
					shot:Destroy()
				end)
			end
		end
	end)
end

local function onVolley(bossId: string, spots: { Vector3 }, telegraph: number, kind: string)
	local folder = workspace:FindFirstChild("Bosses")
	local model = folder and folder:FindFirstChild(`Boss_{bossId}`)
	local entry = model and entries[model :: Model]
	if entry == nil or type(spots) ~= "table" then
		return
	end
	local flight = math.min(0.75, telegraph * 0.6)
	local color = (entry.model:GetAttribute("ProjectileColor") :: Color3?) or Color3.fromHex("F4E6BC")
	if entry.rage > 0.5 then
		color = color:Lerp((entry.model:GetAttribute("RageAccent") :: Color3?) or RAGE_QUILL, 0.5)
	end
	for i, spot in spots do
		if typeof(spot) == "Vector3" then
			-- Снаряды вылетают по очереди, но приземляются к самому удару.
			local delay = telegraph - flight - (#spots - i) * 0.06
			task.delay(math.max(delay, 0), function()
				if entry.model.Parent then
					local from = entry.frame.Position + Vector3.new(random:NextNumber(-1, 1), entry.size * 0.45, random:NextNumber(-1, 1))
					launch(kind, from, spot, flight + (#spots - i) * 0.06, entry.size * (if kind == "quill" then 1 else 0.8), color)
				end
			end)
		end
	end
end

function BossVisualController.Start(_self)
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BossFx"
	fxFolder.Parent = workspace
	Net.onClientEvent("CombatFx", function(kind: string, bossId: any, spots: any, telegraph: any, projectile: any)
		if kind == "volley" and type(bossId) == "string" and type(telegraph) == "number" then
			onVolley(bossId, spots, telegraph, if type(projectile) == "string" then projectile else "quill")
		end
	end)
	local function watchFolder(folder: Instance)
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				trackWhenReady(child)
			end
		end
		folder.ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				trackWhenReady(child)
			end
		end)
	end
	local folder = workspace:FindFirstChild("Bosses")
	if folder then
		watchFolder(folder)
	else
		workspace.ChildAdded:Connect(function(child)
			if child.Name == "Bosses" then
				task.defer(watchFolder, child)
			end
		end)
	end

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local now = os.clock()
		local serverNow = workspace:GetServerTimeNow()
		for model, entry in entries do
			if model.Parent == nil then
				for _, star in entry.stars or {} do
					star:Destroy()
				end
				entries[model] = nil
			elseif (entry.root.Position - camera.CFrame.Position).Magnitude < DISTANCE then
				animate(entry, dt, now, serverNow)
			end
		end
	end)
end

return BossVisualController
