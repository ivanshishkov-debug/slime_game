--!strict
--[[
	BossVisualController — «живые» боссы из Blender-мешей (server/Assets/BossModels, атрибут Animated).
	Сервер двигает детали целиком (позиция, поворот, подскоки); клиент поверх этого анимирует только
	SpecialMesh.Scale / Offset — плавно, каждый кадр, без нагрузки на сеть.

	Состояния с сервера (атрибуты модели): State (asleep/fighting/gone), Anim + AnimAt + AnimDur, HurtAt.
	  asleep   — медленное дыхание, глаза закрыты;
	  fighting — дыхание чаще, моргает, брови нахмурены;
	  windup   — приседает, иглы встают дыбом, дрожит (сколько длится метка на земле);
	  strike   — выпрыгивает вверх и колышется, как желе;
	  charge   — вытягивается вперёд и прижимается;
	  hurt     — короткое «сплющивание» и белая вспышка;
	  down     — расплывается лужицей, глаза закрыты.
	  roar     — рык при пробуждении и при входе в ярость: встаёт во весь рост, иглы дыбом, толчок камеры;
	  Rage     — вторая фаза: тело краснеет, глаза горят, иглы торчат, из макушки валит пар;
	  volley   — залп (CombatFx "volley"): иглы, слизь, фонари, шлак или угли летят по дуге в метки ровно к удару.
	Детали по именам: Throat раздувается, Core пульсирует, Lantern/Veil парят, Flame мерцает, Plate приподнимается.
	Приземление после подскока (сервер подбрасывает босса во время погони) — желейная отдача и пыль.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))

local CameraFxController = require(script.Parent.CameraFxController)

local RAGE_TINT = Color3.fromHex("2F5A1E") -- тело темнеет, а не «ржавеет»
local RAGE_QUILL = Color3.fromHex("F0563A")
local RAGE_EYE = Color3.fromHex("FF5A3A")

local DISTANCE = 260

type PartInfo = {
	part: BasePart,
	mesh: SpecialMesh,
	offset: CFrame,
	scale: Vector3,
	role: string,
	color: Color3,
	rage: string?,
	phase: number,
}

type Entry = {
	model: Model,
	body: BasePart,
	size: number,
	parts: { PartInfo },
	highlight: Highlight,
	lastY: number,
	lastVy: number,
	wobble: number,
	wobbleT: number,
	blinkAt: number,
	seed: number,
	rage: number, -- 0..1 плавный переход в ярость
	roarSeen: number,
	dust: ParticleEmitter,
	steam: ParticleEmitter,
	chunks: ParticleEmitter, -- капли-«куски» отлетают при уроне
	lastHurt: number,
	hpScale: number, -- босс съёживается по мере потери здоровья (атрибут HpFrac)
	stars: { Part }?, -- звёздочки над головой, пока открыт (OpenUntil)
}

local BossVisualController = {
	Name = "BossVisualController",
}

local entries: { [Model]: Entry } = {}
local fxFolder: Folder
local random = Random.new()

local ROLES: { [string]: string } = {
	Quill = "quill",
	Plate = "quill", -- плиты Slagback приподнимаются, как иглы
	Eye = "eye",
	Shine = "eye",
	Pupil = "eye",
	Brow = "brow",
	Tusk = "rigid",
	Ear = "rigid",
	Horn = "rigid",
	Vent = "rigid",
	Crack = "rigid",
	Pad = "rigid",
	Chimney = "rigid",
	Rim = "rigid",
	Throat = "pouch", -- горловой мешок Mirebell раздувается перед атакой
	Core = "core", -- ядро Матриарха пульсирует
	Lantern = "float", -- парят и покачиваются
	Veil = "float",
	Crest = "float",
	Flame = "flame", -- мерцает, в ярости выше
}

local function track(model: Model)
	if entries[model] or model:GetAttribute("Animated") ~= true then
		return
	end
	local body = model.PrimaryPart
	if body == nil then
		return
	end
	local parts = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local mesh = child:FindFirstChildOfClass("SpecialMesh")
			local offset = child:GetAttribute("Offset")
			if mesh and typeof(offset) == "CFrame" then
				local scale = if mesh.MeshType == Enum.MeshType.FileMesh then mesh.Scale else Vector3.one
				table.insert(parts, {
					part = child,
					mesh = mesh,
					offset = offset,
					scale = scale,
					role = ROLES[child.Name] or "body",
					color = child.Color,
					rage = child:GetAttribute("Rage") :: string?,
					phase = #parts * 1.7,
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
	local size = (model:GetAttribute("Size") :: number?) or 8
	local feet = Instance.new("Attachment")
	feet.Name = "FeetFx"
	feet.Position = Vector3.new(0, -0.4 * size, 0)
	feet.Parent = body
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromHex("D9C9A3"))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.12), NumberSequenceKeypoint.new(1, size * 0.35) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(0.5, 0.8)
	dust.Speed = NumberRange.new(size * 0.6, size * 1.1)
	dust.SpreadAngle = Vector2.new(85, 10)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Drag = 4
	dust.Acceleration = Vector3.new(0, 2, 0)
	dust.Rate = 0
	dust.Parent = feet
	local top = Instance.new("Attachment")
	top.Name = "TopFx"
	top.Position = Vector3.new(0, 0.45 * size, 0)
	top.Parent = body
	local steam = Instance.new("ParticleEmitter")
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.fromHex("FFD0C0"))
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.08), NumberSequenceKeypoint.new(1, size * 0.3) })
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	steam.Lifetime = NumberRange.new(0.6, 1)
	steam.Speed = NumberRange.new(4, 7)
	steam.SpreadAngle = Vector2.new(25, 25)
	steam.LightEmission = 0.2
	steam.Rate = 0
	steam.Parent = top
	local center = Instance.new("Attachment")
	center.Name = "ChunkFx"
	center.Parent = body
	local chunks = Instance.new("ParticleEmitter")
	chunks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chunks.Color = ColorSequence.new(body.Color)
	chunks.LightEmission = 0.3
	chunks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.09), NumberSequenceKeypoint.new(1, 0) })
	chunks.Lifetime = NumberRange.new(0.5, 0.9)
	chunks.Speed = NumberRange.new(size * 1.2, size * 2)
	chunks.SpreadAngle = Vector2.new(70, 70)
	chunks.EmissionDirection = Enum.NormalId.Top
	chunks.Acceleration = Vector3.new(0, -60, 0)
	chunks.Rate = 0
	chunks.Parent = center
	entries[model] = {
		model = model,
		body = body,
		size = (model:GetAttribute("Size") :: number?) or 8,
		parts = parts,
		highlight = highlight,
		lastY = body.Position.Y,
		lastVy = 0,
		wobble = 0,
		wobbleT = 0,
		blinkAt = os.clock() + random:NextNumber(1.5, 3.5),
		seed = random:NextNumber(0, 100),
		rage = 0,
		roarSeen = 0,
		dust = dust,
		steam = steam,
		chunks = chunks,
		lastHurt = 0,
		hpScale = 1,
		stars = nil,
	}
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function animate(entry: Entry, dt: number, now: number, serverNow: number)
	local model = entry.model
	local s = entry.size
	local state = (model:GetAttribute("State") :: string?) or "asleep"
	local animName = (model:GetAttribute("Anim") :: string?) or ""
	local animAt = (model:GetAttribute("AnimAt") :: number?) or 0
	local animDur = math.max((model:GetAttribute("AnimDur") :: number?) or 0.7, 0.05)
	local elapsed = serverNow - animAt
	local t = now + entry.seed

	local sx, sy, sz = 1, 1, 1
	local bristle = 0
	local eyeOpen = 1
	local frown = 0
	local jitter = Vector3.zero
	local lift = 0 -- подъём всего тела (доли size)
	local pouch = 0 -- раздувание мешка (0..1)

	-- Дыхание.
	if state == "asleep" then
		local b = math.sin(t * 1.3)
		sy += 0.035 * b
		sx -= 0.018 * b
		sz -= 0.018 * b
		eyeOpen = 0.12
	else
		local b = math.sin(t * (3.2 + entry.rage * 2.5))
		sy += 0.025 * b
		sx -= 0.012 * b
		sz -= 0.012 * b
		frown = 1
		bristle = 0.15 + entry.rage * 0.35 + 0.05 * math.sin(t * 5)
		if now >= entry.blinkAt then
			local k = (now - entry.blinkAt) / 0.14
			if k >= 1 then
				entry.blinkAt = now + random:NextNumber(2.2, 4.5)
			else
				eyeOpen = math.min(eyeOpen, math.abs(k * 2 - 1))
			end
		end
	end

	-- Действие с сервера.
	if animName == "roar" and elapsed < animDur then
		if animAt ~= entry.roarSeen then
			entry.roarSeen = animAt
			if (entry.body.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < 90 then
				CameraFxController:Punch(4, 0.9)
			end
			entry.dust:Emit(18)
		end
		local e = elapsed / animDur
		local up = if e < 0.2 then smooth(e / 0.2) elseif e < 0.75 then 1 else 1 - smooth((e - 0.75) / 0.25)
		sy *= 1 + 0.3 * up
		sx *= 1 - 0.1 * up
		sz *= 1 - 0.1 * up
		lift = 0.06 * up
		bristle = math.max(bristle, up * 1.2)
		pouch = up
		frown = 2
		eyeOpen = 1
		local shake = 0.03 * s * up * (if e > 0.2 and e < 0.75 then 1 else 0)
		jitter = Vector3.new(random:NextNumber(-shake, shake), 0, random:NextNumber(-shake, shake))
	elseif animName == "windup" and elapsed < animDur + 0.1 then
		local k = smooth(elapsed / animDur)
		sy *= 1 - 0.3 * k
		sx *= 1 + 0.16 * k
		sz *= 1 + 0.16 * k
		bristle = math.max(bristle, k)
		pouch = k
		frown = 1 + k
		local shake = 0.025 * s * k
		jitter = Vector3.new(random:NextNumber(-shake, shake), 0, random:NextNumber(-shake, shake))
	elseif animName == "strike" and elapsed < 0.9 then
		if elapsed < 0.1 then
			local k = elapsed / 0.1
			sy *= 1 + 0.34 * k
			sx *= 1 - 0.14 * k
			sz *= 1 - 0.14 * k
			lift = 0.1 * k
		else
			local e = elapsed - 0.1
			local w = math.exp(-5 * e) * math.cos(e * 17)
			sy *= 1 + 0.34 * w
			sx *= 1 - 0.15 * w
			sz *= 1 - 0.15 * w
			lift = 0.1 * math.max(w, 0)
		end
		bristle = math.max(bristle, 1 - elapsed / 0.9)
		pouch = math.max(0, 1 - elapsed / 0.25)
	elseif animName == "charge" and elapsed < animDur then
		sz *= 1.2
		sy *= 0.88
		sx *= 0.95
		bristle = math.max(bristle, 0.7)
		frown = 2
	elseif animName == "roll" and elapsed < animDur then
		-- Свернулся в колючий шар (вращение даёт сервер).
		sy *= 1.18
		sx *= 0.9
		sz *= 0.95
		bristle = 1.1
		eyeOpen = 0.25
		frown = 2
	elseif animName == "dive" and elapsed < animDur then
		-- Растёкся лужей и скользит под землёй.
		local k = smooth(elapsed / 0.55)
		sy *= 1 - 0.93 * k
		sx *= 1 + 0.45 * k + 0.05 * math.sin(t * 9) * k
		sz *= 1 + 0.45 * k + 0.05 * math.cos(t * 9) * k
		eyeOpen = 1 - k
		bristle = 0
		pouch = 0
	elseif animName == "dazed" and elapsed < animDur then
		-- Оглушён: обмяк, покачивается, глаза в кучу.
		local k = smooth(elapsed / 0.3) * (1 - smooth((elapsed - animDur + 0.3) / 0.3))
		sy *= 1 - 0.14 * k
		sx *= 1 + 0.07 * k
		sz *= 1 + 0.07 * k
		jitter = Vector3.new(math.sin(t * 5) * 0.045 * s * k, 0, math.cos(t * 4) * 0.03 * s * k)
		eyeOpen = 1 - 0.65 * k
		frown = 0
		bristle = -0.5 * k
	elseif animName == "down" then
		local k = smooth(elapsed / animDur)
		sy *= 1 - 0.72 * k
		sx *= 1 + 0.35 * k
		sz *= 1 + 0.35 * k
		bristle = 0
		eyeOpen = 0.1
		frown = 0
	end

	-- Удар по боссу: сплющился и вспыхнул.
	local hurtAt = (model:GetAttribute("HurtAt") :: number?) or 0
	local hurt = math.clamp(1 - (serverNow - hurtAt) / 0.25, 0, 1)
	if hurt > 0 then
		sx *= 1 + 0.06 * hurt
		sz *= 1 + 0.06 * hurt
		sy *= 1 - 0.06 * hurt
	end
	if hurt > 0 and hurtAt ~= entry.lastHurt then
		entry.lastHurt = hurtAt
		entry.chunks:Emit(3)
	end
	-- Открыт (окно уязвимости): жёлтая пульсирующая подсветка и звёздочки над головой.
	local opened = state == "fighting" and ((model:GetAttribute("OpenUntil") :: number?) or 0) > serverNow
	local pulse = 0.5 + 0.5 * math.sin(now * 9)
	entry.highlight.FillColor = if opened and hurt < 0.3 then Color3.fromHex("FFD84A") else Color3.new(1, 1, 1)
	entry.highlight.FillTransparency = math.min(1 - 0.55 * hurt, if opened then 0.72 - 0.14 * pulse else 1)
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
		local top = entry.body.Position + Vector3.new(0, s * 0.62 * entry.hpScale, 0)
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

	-- Приземление после подскока: желейная отдача.
	local y = entry.body.Position.Y
	local vy = if dt > 0 then (y - entry.lastY) / dt else 0
	if entry.lastVy < -6 and vy > entry.lastVy + 6 then
		entry.wobble = math.clamp(-entry.lastVy / 25, 0.3, 1)
		entry.wobbleT = 0
		entry.dust:Emit(math.floor(4 + entry.wobble * 8))
	end
	entry.lastY = y
	entry.lastVy = vy
	if entry.wobble > 0.01 then
		entry.wobbleT += dt
		local w = entry.wobble * math.exp(-6 * entry.wobbleT) * math.cos(entry.wobbleT * 18)
		sy *= 1 - 0.2 * w
		sx *= 1 + 0.1 * w
		sz *= 1 + 0.1 * w
		if entry.wobbleT > 1 then
			entry.wobble = 0
		end
	end

	-- Ярость: плавный переход цвета (цвета задаёт модель: RageBody/RageAccent), глаза горят, пар из макушки.
	local rageTarget = if model:GetAttribute("Rage") == true and state == "fighting" then 1 else 0
	local rageBefore = entry.rage
	entry.rage += (rageTarget - entry.rage) * math.min(1, dt * 2.5)
	if math.abs(entry.rage - rageBefore) > 1e-4 then
		local bodyColor = (model:GetAttribute("RageBody") :: Color3?) or RAGE_TINT
		local bodyMix = (model:GetAttribute("RageBodyMix") :: number?) or 0.22
		local accentColor = (model:GetAttribute("RageAccent") :: Color3?) or RAGE_QUILL
		local accentMix = (model:GetAttribute("RageAccentMix") :: number?) or 0.7
		for _, info in entry.parts do
			if info.rage == "body" then
				info.part.Color = info.color:Lerp(bodyColor, bodyMix * entry.rage)
			elseif info.rage == "accent" then
				info.part.Color = info.color:Lerp(accentColor, accentMix * entry.rage)
			elseif info.rage == "eye" then
				info.part.Color = info.color:Lerp(RAGE_EYE, entry.rage)
			end
		end
	end
	entry.steam.Rate = if opened then 14 elseif entry.rage > 0.5 then 7 else 0

	-- Съёживается по мере потери здоровья (до 74 % размера).
	local frac = (model:GetAttribute("HpFrac") :: number?) or 1
	local targetScale = if state == "asleep" then 1 else 0.74 + 0.26 * math.clamp(frac, 0, 1)
	entry.hpScale += (targetScale - entry.hpScale) * math.min(1, dt * 3)
	local g = entry.hpScale

	-- Применить к деталям: сжатие от земли (низ тела на −0.42·size).
	local floor = -0.42 * s
	for _, info in entry.parts do
		local p = info.offset.Position
		local moved = Vector3.new(p.X * sx * g, floor + (p.Y - floor) * sy * g + lift * s, p.Z * sz * g)
		local delta = info.offset:VectorToObjectSpace(moved - p + jitter)
		local scale = info.scale
		if info.role == "body" then
			scale = scale * Vector3.new(sx, sy, sz)
		elseif info.role == "eye" then
			scale = scale * Vector3.new(1, math.max(eyeOpen, 0.05), 1)
		elseif info.role == "brow" then
			delta += Vector3.new(0, -0.025 * s * frown, 0)
		elseif info.role == "quill" then
			local grow = 0.45 * bristle
			scale = scale * Vector3.new(1, 1 + grow, 1)
			delta += Vector3.new(0, info.part.Size.Y * grow * 0.5, 0)
		elseif info.role == "pouch" then
			local puff = 1 + 0.25 * math.sin(t * 2.2 + info.phase) * 0.3 + 0.75 * pouch
			scale = scale * Vector3.new(puff, puff, puff)
			delta += info.offset:VectorToObjectSpace(Vector3.new(0, 0, -0.08 * s * pouch))
		elseif info.role == "core" then
			local beat = 1 + (0.06 + 0.06 * entry.rage) * math.sin(t * (3 + entry.rage * 3))
			scale = scale * Vector3.new(beat, beat, beat) * Vector3.new(sx, sy, sz)
		elseif info.role == "float" then
			local bob = math.sin(t * 1.8 + info.phase) * 0.035 * s * (1 + entry.rage)
			delta += info.offset:VectorToObjectSpace(Vector3.new(0, bob, 0))
		elseif info.role == "flame" then
			local flick = 1 + 0.14 * math.sin(t * 11 + info.phase) + 0.08 * math.sin(t * 17 + info.phase * 2)
			local tall = flick * (1 + 0.45 * entry.rage + 0.3 * bristle)
			scale = scale * Vector3.new(flick, tall, flick)
			delta += Vector3.new(0, info.part.Size.Y * (tall - 1) * 0.5, 0)
		end
		info.mesh.Offset = delta
		info.mesh.Scale = scale * g
	end
end

-- Залп: снаряды взлетают со спины босса и по дуге падают в метки ровно к удару.
-- Вид снаряда — из Config/Bosses (attack.projectile): иглы, слизь, фонари, шлак, угли.
local MESHES = CreatureModels.MESH_IDS
local PROJECTILES: { [string]: { mesh: string?, size: Vector3, neon: boolean, light: boolean, spin: boolean } } = {
	quill = { mesh = MESHES.spike, size = Vector3.new(0.15, 0.55, 0.15), neon = false, light = false, spin = false },
	glob = { mesh = nil, size = Vector3.new(0.26, 0.22, 0.26), neon = false, light = false, spin = false },
	lantern = { mesh = nil, size = Vector3.new(0.14, 0.17, 0.14), neon = true, light = true, spin = false },
	slag = { mesh = MESHES.crystal, size = Vector3.new(0.2, 0.24, 0.2), neon = true, light = true, spin = true },
	ember = { mesh = MESHES.flame, size = Vector3.new(0.14, 0.22, 0.14), neon = true, light = true, spin = false },
}

local function launch(kind: string, from: Vector3, to: Vector3, flight: number, size: number, color: Color3)
	local look = PROJECTILES[kind] or PROJECTILES.quill
	local shot = Instance.new("Part")
	shot.Name = "BossShot"
	shot.Anchored = true
	shot.CanCollide = false
	shot.CanQuery = false
	shot.CanTouch = false
	shot.CastShadow = not look.neon
	shot.Color = color
	shot.Material = if look.neon then Enum.Material.Neon elseif kind == "glob" then Enum.Material.Glass else Enum.Material.SmoothPlastic
	shot.Transparency = if kind == "glob" then 0.2 else 0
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
		local ahead = at(math.min(k + 0.02, 1.02))
		local dir = ahead - position
		if dir.Magnitude < 1e-3 then
			dir = Vector3.new(0, -1, 0)
		end
		if kind == "quill" or kind == "ember" then
			-- Остриём (или язычком пламени) вперёд по полёту.
			shot.CFrame = CFrame.lookAt(position, position + dir) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, -shot.Size.Y * 0.3, 0)
		elseif look.spin then
			shot.CFrame = CFrame.new(position) * CFrame.Angles(elapsed * 9, elapsed * 6, 0)
		else
			-- Капля тянется вдоль полёта.
			local stretch = 1 + 0.4 * math.sin(k * math.pi)
			mesh.Scale = if look.mesh then mesh.Scale else Vector3.new(1 / math.sqrt(stretch), stretch, 1 / math.sqrt(stretch))
			shot.CFrame = CFrame.lookAt(position, position + dir) * CFrame.Angles(math.rad(-90), 0, 0)
		end
		if k >= 1 then
			connection:Disconnect()
			if kind == "quill" then
				task.delay(1.2, function()
					TweenService:Create(shot, TweenInfo.new(0.4), { Transparency = 1 }):Play()
					task.delay(0.45, function()
						shot:Destroy()
					end)
				end)
			else
				-- Остальное разбивается/гаснет сразу (пятно и дым рисует CombatController).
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
					local from = entry.body.Position + Vector3.new(random:NextNumber(-1, 1), entry.size * 0.45, random:NextNumber(-1, 1))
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
				track(child)
			end
		end
		folder.ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				task.defer(track, child)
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
			elseif (entry.body.Position - camera.CFrame.Position).Magnitude < DISTANCE then
				animate(entry, dt, now, serverNow)
			end
		end
	end)
end

return BossVisualController
