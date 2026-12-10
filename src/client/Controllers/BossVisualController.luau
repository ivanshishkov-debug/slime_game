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
	  volley   — залп игл (CombatFx "volley"): иглы летят по дуге и втыкаются в метки ровно к удару.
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
}

local BossVisualController = {
	Name = "BossVisualController",
}

local entries: { [Model]: Entry } = {}
local random = Random.new()

local ROLES: { [string]: string } = {
	Quill = "quill",
	Eye = "eye",
	Shine = "eye",
	Brow = "brow",
	Tusk = "rigid",
	Ear = "rigid",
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
				table.insert(parts, { part = child, mesh = mesh, offset = offset, scale = scale, role = ROLES[child.Name] or "body", color = child.Color })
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
	elseif animName == "charge" and elapsed < animDur then
		sz *= 1.2
		sy *= 0.88
		sx *= 0.95
		bristle = math.max(bristle, 0.7)
		frown = 2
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
	entry.highlight.FillTransparency = 1 - 0.55 * hurt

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

	-- Ярость: плавный переход цвета, глаза горят, пар из макушки.
	local rageTarget = if model:GetAttribute("Rage") == true and state == "fighting" then 1 else 0
	local rageBefore = entry.rage
	entry.rage += (rageTarget - entry.rage) * math.min(1, dt * 2.5)
	if math.abs(entry.rage - rageBefore) > 1e-3 or (rageTarget == 1 and entry.rage < 0.999) then
		for _, info in entry.parts do
			if info.part.Name == "Shell" or info.part.Name == "Mantle" or info.part.Name == "Foot" then
				info.part.Color = info.color:Lerp(RAGE_TINT, 0.22 * entry.rage)
			elseif info.role == "quill" then
				info.part.Color = info.color:Lerp(RAGE_QUILL, 0.7 * entry.rage)
			elseif info.part.Name == "Shine" then
				info.part.Color = info.color:Lerp(RAGE_EYE, entry.rage)
			end
		end
	end
	entry.steam.Rate = if entry.rage > 0.5 then 7 else 0

	-- Применить к деталям: сжатие от земли (низ тела на −0.42·size).
	local floor = -0.42 * s
	for _, info in entry.parts do
		local p = info.offset.Position
		local moved = Vector3.new(p.X * sx, floor + (p.Y - floor) * sy + lift * s, p.Z * sz)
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
		end
		info.mesh.Offset = delta
		info.mesh.Scale = scale
	end
end

-- Залп игл: иглы взлетают со спины и по дуге втыкаются в метки ровно к удару.
local QUILL_MESH = CreatureModels.MESH_IDS.spike
local fxFolder: Folder

local function launchQuill(from: Vector3, to: Vector3, flight: number, size: number, color: Color3)
	local quill = Instance.new("Part")
	quill.Name = "FlyingQuill"
	quill.Anchored = true
	quill.CanCollide = false
	quill.CanQuery = false
	quill.CanTouch = false
	quill.CastShadow = true
	quill.Color = color
	quill.Size = Vector3.new(0.15, 0.55, 0.15) * size
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = QUILL_MESH
	mesh.Scale = quill.Size / CreatureModels.MESH_UNIT
	mesh.Parent = quill
	quill.Parent = fxFolder
	local peak = math.max(from.Y, to.Y) + size * 1.4
	local function at(k: number): Vector3
		local flat = from:Lerp(to, k)
		local height = (1 - k) * (1 - k) * from.Y + 2 * (1 - k) * k * peak + k * k * to.Y
		return Vector3.new(flat.X, height, flat.Z)
	end
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - started) / flight, 0, 1)
		local position = at(k)
		local ahead = at(math.min(k + 0.02, 1.02))
		local dir = ahead - position
		if dir.Magnitude < 1e-3 then
			dir = Vector3.new(0, -1, 0)
		end
		-- Меш иглы смотрит вдоль +Y: остриём вперёд по полёту.
		quill.CFrame = CFrame.lookAt(position, position + dir) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, -quill.Size.Y * 0.3, 0)
		if k >= 1 then
			connection:Disconnect()
			task.delay(1.2, function()
				TweenService:Create(quill, TweenInfo.new(0.4), { Transparency = 1 }):Play()
				task.delay(0.45, function()
					quill:Destroy()
				end)
			end)
		end
	end)
end

local function onVolley(bossId: string, spots: { Vector3 }, telegraph: number)
	local folder = workspace:FindFirstChild("Bosses")
	local model = folder and folder:FindFirstChild(`Boss_{bossId}`)
	local entry = model and entries[model :: Model]
	if entry == nil or type(spots) ~= "table" then
		return
	end
	local flight = math.min(0.75, telegraph * 0.6)
	local color = Color3.fromHex("F4E6BC")
	for i, spot in spots do
		if typeof(spot) == "Vector3" then
			-- Иглы вылетают по очереди, но приземляются к самому удару.
			local delay = telegraph - flight - (#spots - i) * 0.06
			task.delay(math.max(delay, 0), function()
				if entry.model.Parent then
					local from = entry.body.Position + Vector3.new(random:NextNumber(-1, 1), entry.size * 0.4, random:NextNumber(-1, 1))
					launchQuill(from, spot, flight + (#spots - i) * 0.06, entry.size, color)
				end
			end)
		end
	end
end

function BossVisualController.Start(_self)
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BossFx"
	fxFolder.Parent = workspace
	Net.onClientEvent("CombatFx", function(kind: string, bossId: any, spots: any, telegraph: any)
		if kind == "volley" and type(bossId) == "string" and type(telegraph) == "number" then
			onVolley(bossId, spots, telegraph)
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
				entries[model] = nil
			elseif (entry.body.Position - camera.CFrame.Position).Magnitude < DISTANCE then
				animate(entry, dt, now, serverNow)
			end
		end
	end)
end

return BossVisualController
