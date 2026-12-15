--!strict
--[[
	BossFightController — то, что делает бой с боссом живым (сервер решает всё: BossService / CombatService).
	  • Рывок-уворот (Q / B / кнопка Dash): короткий бросок в сторону движения, шлейф, неуязвимость на миг.
	    Удар в это окно — «PERFECT DODGE!» (CombatEvent "dodge"): вспышка, поток ×1.5 на 3 с.
	  • Патроны: снаряды залпа лежат на земле (BossAmmo в workspace.Bosses) — зажми атаку на них, втянешь.
	    E / D-pad вверх / кнопка Throw — бросить в босса (Remote BossShoot): урон и оглушение. Плашка над слотами.
	  • Окно уязвимости (CombatEvent "bossOpen"): «WEAK POINT!», звук. Цифры урона над боссом (жёлтые — по открытому).
	  • Свои атаки боссов: "bubbles" (Mirebell под землёй), "dark" (Матриарх гасит свет), "flood" (лава Kilnmother
	    и зелёные островки), "pickup" / "reflect" / "reflectHit" (подбор и бросок снаряда).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local InputController = require(script.Parent.InputController)
local CameraFxController = require(script.Parent.CameraFxController)

local C = Theme.COLORS
local DASH_SPEED = 78
local DASH_TIME = 0.17
local DASH_COOLDOWN = Combat.PLAYER.dashCooldown
local LAVA = Color3.fromHex("FF6A1F")

local BossFightController = {
	Name = "BossFightController",
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local gui: ScreenGui
local banner: TextLabel
local ammoPill: Frame
local ammoText: TextLabel
local ammoDot: Frame
local fxFolder: Folder
local random = Random.new()
local dashReadyAt = 0
local bannerId = 0

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function inCombat(): boolean
	return player:GetAttribute("InCombat") == true
end

local function bossModel(bossId: string): Model?
	local folder = workspace:FindFirstChild("Bosses")
	local model = folder and folder:FindFirstChild(`Boss_{bossId}`)
	return if model and model:IsA("Model") then model else nil
end

-- Крупная надпись по центру экрана (выше прицела).
local function shout(text: string, color: Color3, seconds: number)
	bannerId += 1
	local id = bannerId
	banner.Text = text
	banner.TextColor3 = color
	banner.TextTransparency = 0
	local stroke = banner:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	banner.Visible = true
	Theme.pop(banner, 0.6)
	task.delay(seconds, function()
		if bannerId == id then
			TweenService:Create(banner, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
	end)
end

local function ball(position: Vector3, size: number, color: Color3, transparency: number?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency or 0
	p.Size = Vector3.one * size
	p.CFrame = CFrame.new(position)
	p.Parent = fxFolder
	return p
end

local function burst(at: Vector3, color: Color3, count: number, speed: number)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.CFrame = CFrame.new(at)
	holder.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.35, 0.7)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 4
	e.Rate = 0
	e.Parent = holder
	e:Emit(count)
	task.delay(1, function()
		holder:Destroy()
	end)
end

-- ===== Рывок =====

local trail: Trail? = nil

local function ensureTrail(root: BasePart): Trail
	if trail and trail.Parent == root then
		return trail
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "DashTop"
	a0.Position = Vector3.new(0, 1.4, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "DashBottom"
	a1.Position = Vector3.new(0, -1.6, 0)
	a1.Parent = root
	local t = Instance.new("Trail")
	t.Attachment0 = a0
	t.Attachment1 = a1
	t.Color = ColorSequence.new(C.white, C.blue)
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	t.Lifetime = 0.22
	t.LightEmission = 0.6
	t.FaceCamera = true
	t.Enabled = false
	t.Parent = root
	trail = t
	return t
end

local function dash()
	local now = os.clock()
	local root = rootPart()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if now < dashReadyAt or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	dashReadyAt = now + DASH_COOLDOWN
	local dir = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.1 then
		dir = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	dir = if dir.Magnitude > 1e-3 then dir.Unit else root.CFrame.LookVector
	Net.fireServer("Dash")
	local t = ensureTrail(root)
	t.Enabled = true
	AudioManager.play("rite_step")
	CameraFxController:Punch(6, 0.15)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if os.clock() - started > DASH_TIME or root.Parent == nil then
			connection:Disconnect()
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.35, v.Y, v.Z * 0.35)
			task.delay(0.15, function()
				t.Enabled = false
			end)
			return
		end
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(dir.X * DASH_SPEED, math.max(v.Y, 2), dir.Z * DASH_SPEED)
	end)
end

local function perfectDodge(seconds: number)
	shout("PERFECT DODGE!", C.blue, 1.2)
	AudioManager.play("chest_rare")
	CameraFxController:Punch(-8, 0.3)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DodgeFx"
	cc.Saturation = -0.6
	cc.TintColor = Color3.fromHex("CFE8FF")
	cc.Parent = camera
	TweenService:Create(cc, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Saturation = 0, TintColor = C.white }):Play()
	task.delay(0.7, function()
		cc:Destroy()
	end)
	local root = rootPart()
	if root then
		burst(root.Position, C.blue, 24, 18)
	end
	player:SetAttribute("PowerUntil", os.clock() + seconds)
end

-- ===== Патроны =====

local function updateAmmo()
	local count = (player:GetAttribute("BossAmmo") :: number?) or 0
	local show = count > 0
	ammoPill.Visible = show
	InputController:SetTouchVisible("Throw", show)
	InputController:SetTouchVisible("Dash", inCombat())
	if show then
		local preferred = game:GetService("UserInputService").PreferredInput
		local key = if preferred == Enum.PreferredInput.Gamepad then "D-pad Up" elseif preferred == Enum.PreferredInput.Touch then "Throw" else "E"
		ammoText.Text = `x{count}  ·  {key} — throw it back!`
	end
end

local function decorateAmmo(piece: Instance)
	if not piece:IsA("BasePart") or piece.Name ~= "BossAmmo" then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "AmmoHint"
	board.Size = UDim2.fromOffset(120, 26)
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	board.AlwaysOnTop = true
	board.MaxDistance = 70
	board.LightInfluence = 0
	local label = Theme.outlinedLabel(board, "Suck me up!", 18)
	label.TextColor3 = piece.Color:Lerp(C.white, 0.5)
	board.Parent = piece
	-- Мягкая пульсация: заметно, что это можно взять.
	local tween = TweenService:Create(piece, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.45 })
	tween:Play()
	piece.Destroying:Connect(function()
		tween:Cancel()
	end)
end

local function flyTo(from: Vector3, getTarget: () -> Vector3?, flight: number, size: number, color: Color3, arc: number, onDone: (() -> ())?)
	local orb = ball(from, size, color)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local to = getTarget()
		local k = math.clamp((os.clock() - started) / flight, 0, 1)
		if to == nil or k >= 1 then
			connection:Disconnect()
			orb:Destroy()
			if onDone then
				onDone()
			end
			return
		end
		local flat = from:Lerp(to, k)
		orb.CFrame = CFrame.new(flat + Vector3.new(0, math.sin(k * math.pi) * arc, 0)) * CFrame.Angles(k * 12, k * 9, 0)
	end)
end

-- ===== Эффекты атак =====

local function bubbles(spot: Vector3, radius: number, seconds: number)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.new(radius * 1.6, 0.2, radius * 1.6)
	holder.CFrame = CFrame.new(spot + Vector3.new(0, 0.3, 0))
	holder.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromHex("BFFFE0"))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(5, 9)
	e.SpreadAngle = Vector2.new(15, 15)
	e.EmissionDirection = Enum.NormalId.Top
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Rate = 45
	e.Parent = holder
	task.delay(seconds, function()
		e.Enabled = false
		task.delay(1, function()
			holder:Destroy()
		end)
	end)
end

local function darkness(seconds: number, glow: Color3)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BossDarkness"
	cc.Parent = Lighting
	local into = TweenInfo.new(0.7, Enum.EasingStyle.Quad)
	TweenService:Create(cc, into, { Brightness = -0.32, Contrast = 0.25, Saturation = -0.35, TintColor = Color3.fromHex("8F86C9") }):Play()
	shout("Lights out! Watch the glowing marks!", glow:Lerp(C.white, 0.4), 2.2)
	AudioManager.play("gnash_windup")
	task.delay(math.max(seconds - 0.9, 0.2), function()
		TweenService:Create(cc, TweenInfo.new(0.9), { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = C.white }):Play()
		task.delay(1, function()
			cc:Destroy()
		end)
	end)
end

local function disc(center: Vector3, radius: number, color: Color3, transparency: number, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(0.4, radius * 2, radius * 2)
	p.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = fxFolder
	return p
end

local function flood(center: Vector3, radius: number, islands: { Vector3 }, islandRadius: number, seconds: number)
	shout("Lava! Get to a green island!", LAVA:Lerp(C.white, 0.3), 2)
	AudioManager.play("boss_slam")
	-- Лава поднимается из-под земли; островки светятся зелёным и пульсируют.
	local lava = disc(center + Vector3.new(0, -2.5, 0), radius, LAVA, 0.25, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = LAVA
	light.Range = 40
	light.Brightness = 2
	light.Parent = lava
	TweenService:Create(lava, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(center + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 0.1 }):Play()
	local rings: { Part } = {}
	for _, island in islands do
		local ring = disc(island + Vector3.new(0, 1.35, 0), islandRadius, C.green, 0.15, Enum.Material.Neon)
		local inner = disc(island + Vector3.new(0, 1.4, 0), islandRadius - 0.8, Color3.fromHex("BFF5CF"), 0.35, Enum.Material.SmoothPlastic)
		TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.6 }):Play()
		table.insert(rings, ring)
		table.insert(rings, inner)
	end
	task.delay(seconds, function()
		CameraFxController:Punch(3, 0.6)
		task.delay(1.2, function()
			TweenService:Create(lava, TweenInfo.new(0.8), { CFrame = CFrame.new(center + Vector3.new(0, -2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 1 }):Play()
			for _, ring in rings do
				TweenService:Create(ring, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			end
			task.delay(0.9, function()
				lava:Destroy()
				for _, ring in rings do
					ring:Destroy()
				end
			end)
		end)
	end)
end

-- ===== Цифры урона =====

local lastHp: { [string]: number } = {}
local pending: { [string]: number } = {}

local function popNumber(bossId: string, amount: number)
	local model = bossModel(bossId)
	local body = model and model.PrimaryPart
	if body == nil then
		return
	end
	local serverNow = workspace:GetServerTimeNow()
	local opened = ((model :: Model):GetAttribute("OpenUntil") :: number? or 0) > serverNow
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(160, 50)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.MaxDistance = 120
	local size = (model :: Model):GetAttribute("Size") :: number? or 10
	board.StudsOffsetWorldSpace = Vector3.new(random:NextNumber(-size * 0.35, size * 0.35), size * 0.45, 0)
	board.Adornee = body
	local label = Theme.outlinedLabel(board, `-{math.floor(amount + 0.5)}`, if opened then 34 else 24)
	label.TextColor3 = if opened then C.yellow else C.white
	board.Parent = gui
	Theme.pop(label, 0.5)
	TweenService:Create(board, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = board.StudsOffsetWorldSpace + Vector3.new(0, size * 0.25, 0) }):Play()
	task.delay(0.45, function()
		TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		end
	end)
	task.delay(0.85, function()
		board:Destroy()
	end)
end

-- ===== События =====

local function onCombatEvent(kind: string, ...: any)
	local args = { ... }
	if kind == "dodge" then
		perfectDodge(if type(args[1]) == "number" then args[1] else 3)
	elseif kind == "bossOpen" then
		local reason = args[3]
		local text = if reason == "hit" then "DIRECT HIT! Drain now!" else "WEAK POINT! Drain now!"
		shout(text, C.yellow, 1.6)
		AudioManager.play("unlock")
	elseif kind == "boss" then
		lastHp[args[1]] = args[4]
		pending[args[1]] = 0
	elseif kind == "bossHp" then
		local bossId, hp = args[1], args[2]
		if type(bossId) == "string" and type(hp) == "number" then
			local before = lastHp[bossId]
			if before and hp < before then
				pending[bossId] = (pending[bossId] or 0) + (before - hp)
			end
			lastHp[bossId] = hp
		end
	elseif kind == "bossEnd" then
		lastHp[args[1]] = nil
		pending[args[1]] = nil
	end
end

local function onFx(kind: string, ...: any)
	local args = { ... }
	if kind == "pickup" then
		local userId, at, color = args[1], args[2] :: Vector3, args[3] :: Color3
		local other = Players:GetPlayerByUserId(userId)
		if other == nil then
			return
		end
		flyTo(at, function()
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			return root and root.Position
		end, 0.25, 1.6, color, 1.5, nil)
		if other == player then
			AudioManager.play("suck_item")
			shout("Got it! Press E to throw it back!", color:Lerp(C.white, 0.4), 1.6)
		end
	elseif kind == "reflect" then
		local userId, from, bossId, _projectile, color, flight = args[1], args[2] :: Vector3, args[3], args[4], args[5] :: Color3, args[6] :: number
		local model = bossModel(bossId)
		flyTo(from, function()
			local body = model and model.PrimaryPart
			return body and body.Position
		end, flight, 2.2, color, 2, nil)
		if userId == player.UserId then
			AudioManager.play("shoot")
			CameraFxController:Punch(3, 0.2)
		end
	elseif kind == "reflectHit" then
		local at, color = args[1] :: Vector3, args[2] :: Color3
		burst(at, color, 30, 30)
		AudioManager.play("boss_hit")
		local root = rootPart()
		if root and (root.Position - at).Magnitude < 80 then
			CameraFxController:Punch(4, 0.5)
		end
	elseif kind == "bubbles" then
		bubbles(args[1], args[2], args[3])
	elseif kind == "dark" then
		darkness(args[1], args[2])
	elseif kind == "flood" then
		flood(args[1], args[2], args[3], args[4], args[5])
	end
end

function BossFightController.Start(_self)
	gui = Instance.new("ScreenGui")
	gui.Name = "BossFight"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 13
	gui.IgnoreGuiInset = true
	Theme.autoScale(gui)
	banner = Theme.outlinedLabel(gui, "", 40)
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.Size = UDim2.fromOffset(700, 60)
	banner.Visible = false
	ammoPill = Theme.panel(gui, C.ink, {})
	ammoPill.Name = "AmmoPill"
	ammoPill.AnchorPoint = Vector2.new(0.5, 1)
	ammoPill.Position = UDim2.new(0.5, 0, 1, -140)
	ammoPill.Size = UDim2.fromOffset(320, 40)
	ammoPill.Visible = false
	ammoDot = Instance.new("Frame")
	ammoDot.Size = UDim2.fromOffset(22, 22)
	ammoDot.Position = UDim2.fromOffset(10, 9)
	ammoDot.BorderSizePixel = 0
	ammoDot.BackgroundColor3 = C.yellow
	Theme.corner(ammoDot, 11)
	Theme.stroke(ammoDot, 2, C.white)
	ammoDot.Parent = ammoPill
	ammoText = Theme.outlinedLabel(ammoPill, "", 20)
	ammoText.Position = UDim2.fromOffset(40, 0)
	ammoText.Size = UDim2.new(1, -48, 1, 0)
	ammoText.TextXAlignment = Enum.TextXAlignment.Left
	gui.Parent = player:WaitForChild("PlayerGui")

	local existing = workspace:FindFirstChild("CombatFx")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
	else
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "CombatFx"
		fxFolder.Parent = workspace
	end

	InputController.ActionBegan:Connect(function(action: string)
		-- Q / D-pad вверх вне боя — сумка для слаймов (WandController), рывок только в схватке.
		if action == "Dash" then
			if inCombat() then
				dash()
			end
		elseif action == "Throw" then
			if ((player:GetAttribute("BossAmmo") :: number?) or 0) > 0 then
				Net.fireServer("BossShoot")
			end
		end
	end)
	Net.onClientEvent("CombatEvent", onCombatEvent)
	Net.onClientEvent("CombatFx", onFx)
	player:GetAttributeChangedSignal("BossAmmo"):Connect(updateAmmo)
	player:GetAttributeChangedSignal("InCombat"):Connect(updateAmmo)
	updateAmmo()

	task.spawn(function()
		local folder = workspace:WaitForChild("Bosses", 60)
		if folder then
			for _, child in folder:GetChildren() do
				decorateAmmo(child)
			end
			folder.ChildAdded:Connect(decorateAmmo)
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.3 then
			return
		end
		accumulator = 0
		for bossId, amount in pending do
			if amount >= 1 then
				pending[bossId] = 0
				popNumber(bossId, amount)
			end
		end
	end)
end

return BossFightController
