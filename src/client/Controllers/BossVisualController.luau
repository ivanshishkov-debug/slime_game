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
	Приземление после подскока (сервер подбрасывает босса во время погони) — желейная отдача.
]]

local RunService = game:GetService("RunService")

local DISTANCE = 260

type PartInfo = {
	part: BasePart,
	mesh: SpecialMesh,
	offset: CFrame,
	scale: Vector3,
	role: string,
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
				table.insert(parts, { part = child, mesh = mesh, offset = offset, scale = scale, role = ROLES[child.Name] or "body" })
			end
		end
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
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
		local b = math.sin(t * 3.2)
		sy += 0.025 * b
		sx -= 0.012 * b
		sz -= 0.012 * b
		frown = 1
		bristle = 0.15 + 0.05 * math.sin(t * 5)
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
	if animName == "windup" and elapsed < animDur + 0.1 then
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

function BossVisualController.Start(_self)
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
