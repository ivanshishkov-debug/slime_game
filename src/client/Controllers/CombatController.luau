--!strict
--[[
	CombatController — бой глазами игрока (решают CombatService / BossService / HostileService на сервере).
	  • Удар по игроку (CombatEvent "hit"): отбрасывание своего персонажа, замедление, тряска камеры, красная вспышка;
	    "ko" — затемнение экрана и подсказка (сервер уже перенёс персонажа к входу арены).
	  • Полоса босса сверху: имя, титул, здоровье, отметка щита; реплики фаз — баннером.
	  • Предупреждения атак (CombatFx "tele") — локальные метки на земле: круг (slam), кольцо (ring), капли (rain),
	    полоса (charge). Метка заполняется к моменту удара — видно, когда отойти или прыгнуть.
	  • Агрессивные: перед атакой (атрибут Windup) — красная подсветка и звук; плевки Gloopert летят по дуге, лужа.
	  • Здоровье игрока (атрибуты Vigor / VigorMax) — полоса над слотами, видна после удара; «slow» — замедление.
	  • Чужие лучи высасывания (CombatFx "drain"); победа над противником — «pop».
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local Sounds = require(Shared:WaitForChild("Config"):WaitForChild("Sounds"))
local Bosses = require(Shared:WaitForChild("Config"):WaitForChild("Bosses"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local MovementController = require(script.Parent.MovementController)
local HudController = require(script.Parent.HudController)

local C = Theme.COLORS
local DRAIN_PINK = Color3.fromHex("FF5C8A")
local GOO = Color3.fromHex("9BE36A")

local CombatController = {
	Name = "CombatController",
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local gui: ScreenGui
local flash: Frame
local bar: Frame
local barFill: Frame
local barName: TextLabel
local barTitle: TextLabel
local barShield: TextLabel
local activeBoss: string? = nil
local fxFolder: Folder
local shakeUntil, shakePower = 0, 0
local bossPhase: number? = nil

-- ===== Метки атак =====

local function disc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = "Telegraph"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(0.2, radius * 2, radius * 2)
	p.CFrame = CFrame.new(center + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = fxFolder
	return p
end

-- Круг: бледный контур сразу, яркая заливка растёт к моменту удара.
local function circleTelegraph(center: Vector3, radius: number, duration: number, color: Color3)
	local outline = disc(center, radius, color, 0.75)
	local fill = disc(center + Vector3.new(0, 0.02, 0), 0.5, color, 0.35)
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = Vector3.new(0.22, radius * 2, radius * 2) }):Play()
	task.delay(duration + 0.1, function()
		outline:Destroy()
		fill:Destroy()
	end)
end

local function lineTelegraph(from: Vector3, to: Vector3, width: number, duration: number, color: Color3)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local length = flat.Magnitude
	local mid = from + flat / 2
	local strip = Instance.new("Part")
	strip.Name = "Telegraph"
	strip.Anchored = true
	strip.CanCollide = false
	strip.CanQuery = false
	strip.CanTouch = false
	strip.CastShadow = false
	strip.Material = Enum.Material.Neon
	strip.Color = color
	strip.Transparency = 0.7
	strip.Size = Vector3.new(width, 0.2, length)
	strip.CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.3, 0), mid + flat + Vector3.new(0, 0.3, 0))
	strip.Parent = fxFolder
	TweenService:Create(strip, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Transparency = 0.25 }):Play()
	task.delay(duration + 0.2, function()
		strip:Destroy()
	end)
end

-- Кольцо: после предупреждения расходится от центра; его надо перепрыгнуть.
local function ringWave(center: Vector3, speed: number, maxRadius: number, delay: number, color: Color3)
	local warn = disc(center, 4, color, 0.4)
	TweenService:Create(warn, TweenInfo.new(delay), { Transparency = 0.1 }):Play()
	task.delay(delay, function()
		warn:Destroy()
		local segments = 36
		local parts = {}
		for i = 1, segments do
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Color = color
			p.Transparency = 0.15
			p.Size = Vector3.new(1, 1.6, 3)
			p.Parent = fxFolder
			parts[i] = p
		end
		local started = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local r = (os.clock() - started) * speed
			if r > maxRadius then
				connection:Disconnect()
				for _, p in parts do
					p:Destroy()
				end
				return
			end
			for i, p in parts do
				local angle = i / segments * math.pi * 2
				local at = center + Vector3.new(math.cos(angle) * r, 0.9, math.sin(angle) * r)
				p.Size = Vector3.new(1, 1.6, math.max(r * math.pi * 2 / segments, 1))
				p.CFrame = CFrame.lookAt(at, center + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, math.rad(90), 0)
			end
		end)
	end)
end

local function puff(at: Vector3, color: Color3, count: number, size: number)
	if ClientSettings.particleScale() <= 0 then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = at
	holder.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 2.5) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	e.Speed = NumberRange.new(6, 14)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Rate = 0
	e.Parent = holder
	e:Emit(math.max(1, math.floor(count * ClientSettings.particleScale())))
	task.delay(1.5, function()
		holder:Destroy()
	end)
end

-- Вспышка света, осколки и след на земле: удар босса меняет арену хотя бы на несколько секунд.
local function impact(at: Vector3, radius: number, color: Color3)
	local low = ClientSettings.graphicsLevel() == "Low"
	local ground = at + Vector3.new(0, 0.12, 0)
	local mark = disc(at, radius * 0.92, color:Lerp(Color3.new(0, 0, 0), 0.55), 0.45)
	mark.Name = "Scorch"
	mark.Material = Enum.Material.SmoothPlastic
	mark.Size = Vector3.new(0.08, radius * 1.84, radius * 1.84)
	mark.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	TweenService:Create(mark, TweenInfo.new(3.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	local parts = { mark }
	local function bit(size: Vector3, cf: CFrame, tint: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = cf
		p.Color = tint
		p.Material = material
		p.Parent = fxFolder
		table.insert(parts, p)
		return p
	end
	-- Трещины от центра.
	for i = 1, if low then 3 else 7 do
		local a = i / 7 * math.pi * 2 + math.random() * 0.6
		local length = radius * (0.5 + math.random() * 0.45)
		local crack = bit(Vector3.new(0.28, 0.06, length), CFrame.new(ground + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -length / 2), color, Enum.Material.Neon)
		TweenService:Create(crack, TweenInfo.new(1.6), { Transparency = 1, Size = Vector3.new(0.05, 0.06, length) }):Play()
	end
	-- Ударная волна низким кольцом.
	local wave = disc(ground, radius * 0.4, color, 0.35)
	TweenService:Create(wave, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.1, radius * 2.5, radius * 2.5), Transparency = 1 }):Play()
	table.insert(parts, wave)
	-- Комья летят и падают.
	if not low and ClientSettings.particleScale() > 0 then
		for _ = 1, 7 do
			local a = math.random() * math.pi * 2
			local size = 0.5 + math.random() * 0.9
			local from = ground + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * 0.5
			local chunk = bit(Vector3.one * size, CFrame.new(from), color:Lerp(Color3.fromHex("8C8378"), 0.6), Enum.Material.SmoothPlastic)
			local reach = radius * (0.6 + math.random() * 0.7)
			local height = 4 + math.random() * 5
			local started = os.clock()
			local connection: RBXScriptConnection
			connection = RunService.Heartbeat:Connect(function()
				local k = (os.clock() - started) / 0.8
				if k >= 1 or chunk.Parent == nil then
					connection:Disconnect()
					chunk:Destroy()
					return
				end
				chunk.CFrame = CFrame.new(from + Vector3.new(math.cos(a) * reach * k, 4 * height * k * (1 - k), math.sin(a) * reach * k)) * CFrame.Angles(k * 9, k * 7, 0)
			end)
		end
	end
	local holder = bit(Vector3.one, CFrame.new(at + Vector3.new(0, 3, 0)), color, Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = math.min(radius * 2.4, 40)
	light.Brightness = 4
	light.Shadows = false
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	task.delay(3.6, function()
		for _, p in parts do
			p:Destroy()
		end
	end)
end

-- Лучи-трещины Hoarhorn: ледяные шипы вырастают от центра к краю.
local function spokes(center: Vector3, angles: { number }, length: number, width: number, color: Color3)
	AudioManager.play("ice_crack")
	for _, angle in angles do
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local count = math.floor(length / 5)
		for i = 1, count do
			task.delay(i * 0.018, function()
				local h = 3 + math.random() * 4
				local shard = Instance.new("Part")
				shard.Anchored = true
				shard.CanCollide = false
				shard.CanQuery = false
				shard.CanTouch = false
				shard.CastShadow = false
				shard.Material = Enum.Material.Glass
				shard.Transparency = 0.15
				shard.Color = color:Lerp(Color3.new(1, 1, 1), math.random() * 0.5)
				shard.Size = Vector3.new(width * 0.28, h, width * 0.28)
				local base = center + dir * (i * 5 - 1) + Vector3.new(0, -h / 2, 0)
				local tilt = CFrame.Angles((math.random() - 0.5) * 0.7, math.random() * 3, (math.random() - 0.5) * 0.7)
				shard.CFrame = CFrame.new(base) * tilt
				shard.Parent = fxFolder
				TweenService:Create(shard, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = CFrame.new(base + Vector3.new(0, h * 0.86, 0)) * tilt }):Play()
				task.delay(0.5 + math.random() * 0.25, function()
					TweenService:Create(shard, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(base) * tilt, Transparency = 1 }):Play()
					task.delay(0.4, function()
						shard:Destroy()
					end)
				end)
			end)
		end
	end
end

-- Вращающийся луч: низкая стена света, её перепрыгивают.
local function sweepBeam(center: Vector3, start: number, turns: number, seconds: number, length: number, color: Color3)
	AudioManager.play("ice_beam")
	local pieces: { Part } = {}
	for i, look in { { 1.5, 0.9, 0.1 }, { 0.6, 1.5, 0 } } do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = if i == 1 then color else Color3.new(1, 1, 1)
		p.Transparency = if i == 1 then 0.35 else 0.1
		p.Size = Vector3.new(look[1], look[2], length)
		p.Parent = fxFolder
		pieces[i] = p
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 22
	light.Brightness = 2
	light.Parent = pieces[1]
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - started) / seconds
		if k >= 1 then
			connection:Disconnect()
			for _, p in pieces do
				p:Destroy()
			end
			return
		end
		local angle = start + turns * math.pi * 2 * k
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = center + Vector3.new(0, 1.1 + math.sin(os.clock() * 30) * 0.08, 0)
		for _, p in pieces do
			p.CFrame = CFrame.lookAt(at + dir * length / 2, at + dir * length)
		end
	end)
end

local function shake(power: number, seconds: number)
	if not ClientSettings.motion() then
		return
	end
	shakePower = math.max(shakePower, power)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end

-- ===== Полоса босса =====

-- ===== Полоса босса (крупная: имя, титул, фазы, здоровье с «догоняющей» подложкой, щит) =====

local barLag: Frame
local barPhase: TextLabel
local barValue: TextLabel

-- Фраза босса: одна строка-субтитр под полосой (новая заменяет старую), а не стопка тостов.
local subtitle: TextLabel
local subtitleId = 0
local function say(text: string)
	subtitleId += 1
	local id = subtitleId
	subtitle.Text = text
	subtitle.TextTransparency = 0
	local stroke = subtitle:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	subtitle.Visible = true
	Theme.pop(subtitle, 0.8)
	task.delay(2.6, function()
		if subtitleId == id then
			TweenService:Create(subtitle, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
		end
	end)
end

local function buildBar()
	bar = Theme.panel(gui, C.panel, {
		Name = "BossBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(460, 58),
		Visible = false,
	})
	subtitle = Theme.outlinedLabel(gui, "", 22, {
		Name = "BossLine",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 76),
		Size = UDim2.fromOffset(700, 30),
		Visible = false,
	})
	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.BackgroundColor3 = C.red
	stripe.BorderSizePixel = 0
	stripe.Size = UDim2.new(1, -24, 0, 4)
	stripe.Position = UDim2.fromOffset(12, 5)
	Theme.corner(stripe, 3)
	stripe.Parent = bar
	barName = Theme.label(bar, "", 18, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(14, 12), Size = UDim2.new(0.65, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left })
	barTitle = Theme.label(bar, "", 12, { Visible = false })
	barPhase = Theme.label(bar, "", 12, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 15), Size = UDim2.new(0.35, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Right, FontFace = Theme.FONT_BODY_HEAVY, TextColor3 = Theme.deep(C.red) })
	local track = Theme.panel(bar, C.ink, { Name = "Track", Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 16) })
	barLag = Instance.new("Frame")
	barLag.Name = "Lag"
	barLag.BorderSizePixel = 0
	barLag.BackgroundColor3 = Color3.fromHex("FFE3A0")
	barLag.Position = UDim2.fromOffset(3, 3)
	barLag.Size = UDim2.new(1, -6, 1, -6)
	Theme.corner(barLag, 8)
	barLag.Parent = track
	barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.BorderSizePixel = 0
	barFill.BackgroundColor3 = C.red
	barFill.Position = UDim2.fromOffset(3, 3)
	barFill.Size = UDim2.new(1, -6, 1, -6)
	barFill.ZIndex = 2
	Theme.corner(barFill, 8)
	barFill.Parent = track
	local shine = Instance.new("Frame")
	shine.BackgroundColor3 = C.white
	shine.BackgroundTransparency = 0.65
	shine.BorderSizePixel = 0
	shine.Position = UDim2.fromOffset(4, 2)
	shine.Size = UDim2.new(1, -8, 0.35, 0)
	shine.ZIndex = 3
	Theme.corner(shine, 4)
	shine.Parent = barFill
	barValue = Theme.label(track, "", 11, { FontFace = Theme.FONT_HEAVY, ZIndex = 5, TextColor3 = C.white })
	local valueOutline = Instance.new("UIStroke")
	valueOutline.Color = C.ink
	valueOutline.Thickness = 1.5
	valueOutline.Parent = barValue
	barShield = Theme.label(track, "SHIELDED · DRAIN THE CORES", 11, { FontFace = Theme.FONT_HEAVY, ZIndex = 6, Visible = false, TextColor3 = C.white })
	local outline = Instance.new("UIStroke")
	outline.Color = C.ink
	outline.Thickness = 1.5
	outline.Parent = barShield
end

-- ===== Здоровье игрока (Vigor) =====

local vigorPanel: Frame
local vigorFill: Frame
local vigorText: TextLabel
local vigorShownUntil = 0

local function buildVigor()
	vigorPanel = Theme.panel(gui, C.panel, {
		Name = "Vigor",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -112),
		Size = UDim2.fromOffset(260, 34),
		Visible = false,
	})
	local heart = Instance.new("Frame")
	heart.Name = "Heart"
	heart.AnchorPoint = Vector2.new(0, 0.5)
	heart.Position = UDim2.new(0, 10, 0.5, 0)
	heart.Size = UDim2.fromOffset(18, 18)
	heart.Rotation = 45
	heart.BackgroundColor3 = DRAIN_PINK
	heart.BorderSizePixel = 0
	Theme.corner(heart, 5)
	Theme.stroke(heart, 2)
	heart.Parent = vigorPanel
	local track = Theme.panel(vigorPanel, C.panelDark, { Position = UDim2.fromOffset(38, 8), Size = UDim2.new(1, -86, 0, 18) })
	vigorFill = Instance.new("Frame")
	vigorFill.BorderSizePixel = 0
	vigorFill.BackgroundColor3 = C.green
	vigorFill.Size = UDim2.fromScale(1, 1)
	Theme.corner(vigorFill, 6)
	vigorFill.Parent = track
	vigorText = Theme.label(vigorPanel, "100", 14, { FontFace = Theme.FONT_HEAVY, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(40, 20), TextXAlignment = Enum.TextXAlignment.Right })
end

local function updateVigor()
	local value = player:GetAttribute("Vigor")
	local maxValue = player:GetAttribute("VigorMax")
	if type(value) ~= "number" or type(maxValue) ~= "number" then
		vigorPanel.Visible = false
		return
	end
	local fraction = math.clamp(value / maxValue, 0, 1)
	vigorPanel.Visible = value < maxValue or os.clock() < vigorShownUntil
	vigorFill.Size = UDim2.fromScale(fraction, 1)
	vigorFill.BackgroundColor3 = if fraction > 0.5 then C.green elseif fraction > 0.25 then C.yellow else C.red
	vigorText.Text = tostring(value)
end

local function onCombatEvent(kind: string, ...: any)
	local args = { ... }
	if kind == "hit" then
		local velocity, slow = args[1] :: Vector3, args[2] :: number
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = velocity
		end
		MovementController:Slow(slow, 0.5)
		shake(0.6, 0.35)
		AudioManager.play("player_hit")
		flash.BackgroundTransparency = 0.55
		TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		vigorShownUntil = os.clock() + 3
		local left, maxValue = args[4], args[5]
		if type(left) == "number" and type(maxValue) == "number" and left <= maxValue * 0.3 then
			HudController:Toast("warning", "Low vigor! Back off for a moment to recover.")
		end
	elseif kind == "slow" then
		MovementController:Slow(args[1] :: number, 0.5)
	elseif kind == "ko" then
		flash.BackgroundColor3 = C.ink
		flash.BackgroundTransparency = 0
		TweenService:Create(flash, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
		task.delay(1.3, function()
			flash.BackgroundColor3 = C.red
		end)
		HudController:Toast("warning", "Knocked out! You were carried to safety.")
	elseif kind == "boss" then
		activeBoss = args[1]
		barName.Text = args[2]
		barTitle.Text = args[3]
		barFill.Size = UDim2.new(1, -6, 1, -6)
		barLag.Size = barFill.Size
		barValue.Text = ""
		barPhase.Text = ""
		bar.Visible = true
		Theme.pop(bar, 0.85)
		bossPhase = nil
		AudioManager.setIntensity(1)
		if player:GetAttribute("InCombat") ~= true then
			AudioManager.pushMusic(if Sounds.music[`boss_{args[1]}`] then `boss_{args[1]}` else "boss")
		end
		player:SetAttribute("InCombat", true)
		AudioManager.sting("boss_intro")
		shake(0.4, 0.6)
	elseif kind == "bossHp" then
		if args[1] == activeBoss or activeBoss == nil then
			activeBoss = args[1]
			bar.Visible = true
			player:SetAttribute("InCombat", true)
			local hp, maxHp, phase, shielded = args[2] :: number, args[3] :: number, args[4], args[5] == true
			local fraction = math.clamp(hp / math.max(maxHp, 1), 0, 1)
			local size = UDim2.new(fraction, -6 * fraction, 1, -6)
			barFill.Size = size
			TweenService:Create(barLag, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.25), { Size = size }):Play()
			barFill.BackgroundColor3 = if shielded then C.blue else C.red
			barShield.Visible = shielded
			barValue.Visible = not shielded
			barValue.Text = `{math.ceil(hp)} / {math.ceil(maxHp)}`
			local def = Bosses.byId[activeBoss :: string]
			if def and type(phase) == "number" then
				if bossPhase ~= nil and phase > bossPhase then
					-- Новая фаза: акцент и более напряжённая музыка до конца боя.
					AudioManager.sting("boss_phase")
					AudioManager.setIntensity(1 + (phase - 1) * 0.06)
					Theme.pop(bar, 1.12)
				end
				bossPhase = phase
				barPhase.Text = `PHASE {phase} / {#def.phases}`
			end
		end
	elseif kind == "bossLine" then
		say(tostring(args[2]))
	elseif kind == "bossEnd" then
		if args[1] == activeBoss then
			activeBoss = nil
			bar.Visible = false
			player:SetAttribute("InCombat", false)
			AudioManager.setIntensity(1)
			AudioManager.popMusic("boss")
			AudioManager.popMusic(`boss_{args[1]}`)
			if args[2] == "left" then
				HudController:Toast("info", "You left the fight. The guardian will rest if nobody stays.")
			elseif args[2] == "reset" then
				HudController:Toast("info", "The guardian lost interest and went back to sleep.")
			end
		end
	end
end

-- ===== Эффекты врагов =====

-- Плевок Gloopert: капля жижи летит по дуге за flight секунд.
local function spitGlob(from: Vector3, to: Vector3, flight: number)
	local glob = Instance.new("Part")
	glob.Anchored = true
	glob.CanCollide = false
	glob.CanQuery = false
	glob.CanTouch = false
	glob.Shape = Enum.PartType.Ball
	glob.Material = Enum.Material.Glass
	glob.Transparency = 0.15
	glob.Color = GOO
	glob.Size = Vector3.one * 1.6
	glob.Parent = fxFolder
	AudioManager.play("goo_spit", glob)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / flight, 0, 1)
		local pos = from:Lerp(to, t) + Vector3.new(0, math.sin(t * math.pi) * 9, 0)
		glob.Position = pos
		if t >= 1 then
			connection:Disconnect()
			glob:Destroy()
		end
	end)
end

local function puddle(spot: Vector3, radius: number, seconds: number)
	local pool = disc(spot, radius, GOO, 0.35)
	pool.Material = Enum.Material.Glass
	AudioManager.play("goo_splat", pool)
	puff(spot, GOO, 10, 1.4)
	TweenService:Create(pool, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(seconds + 0.1, function()
		pool:Destroy()
	end)
end

-- Лучи других игроков (свой рисует VacuumFxController).
local otherBeams: { [number]: { beam: Beam, a0: Attachment, a1: Attachment } } = {}

local function clearBeam(userId: number)
	local entry = otherBeams[userId]
	if entry then
		entry.beam:Destroy()
		entry.a0:Destroy()
		entry.a1:Destroy()
		otherBeams[userId] = nil
	end
end

local function otherDrain(userId: number, targetId: string?)
	clearBeam(userId)
	if targetId == nil or userId == player.UserId then
		return
	end
	local other = Players:GetPlayerByUserId(userId)
	local character = other and other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local target: Instance? = nil
	for _, instance in CollectionService:GetTagged("CombatTarget") do
		if instance:GetAttribute("CombatTarget") == targetId then
			target = instance
			break
		end
	end
	local targetPart = target and (if target:IsA("Model") then target.PrimaryPart else target)
	if root == nil or targetPart == nil or not targetPart:IsA("BasePart") then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1, -2)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Parent = targetPart
	local beam = Instance.new("Beam")
	beam.Attachment0 = a1
	beam.Attachment1 = a0
	beam.Color = ColorSequence.new(DRAIN_PINK)
	beam.LightEmission = 1
	beam.Width0 = 1.2
	beam.Width1 = 0.4
	beam.FaceCamera = true
	beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	beam.TextureSpeed = 2
	beam.Transparency = NumberSequence.new(0.2, 0.5)
	beam.Parent = root
	otherBeams[userId] = { beam = beam, a0 = a0, a1 = a1 }
end

local function onFx(kind: string, ...: any)
	local args = { ... }
	if kind == "tele" then
		local shape, a, b, duration, color = args[1], args[2], args[3], args[4] :: number, args[5] :: Color3
		if shape == "circle" then
			circleTelegraph(a, b, duration, color)
		elseif shape == "rain" then
			for _, spot in a do
				circleTelegraph(spot, b, duration, color)
			end
		elseif shape == "ring" then
			ringWave(a, b.speed, b.max, duration, color)
		elseif shape == "line" then
			lineTelegraph(a, b.to, b.width, duration, color)
		end
	elseif kind == "spokes" then
		spokes(args[1], args[2], args[3], args[4], args[5])
		shake(0.45, 0.35)
	elseif kind == "sweep" then
		sweepBeam(args[1], args[2], args[3], args[4], args[5], args[6])
	elseif kind == "slam" then
		impact(args[1], args[2], args[3])
		puff(args[1], Color3.fromHex("C9BBA8"), 24, 3)
		AudioManager.play("boss_slam")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - args[1]).Magnitude < 60 then
			shake(0.5, 0.4)
		end
	elseif kind == "drop" then
		puff(args[1], args[3], 12, 2)
		impact(args[1], args[2], args[3])
	elseif kind == "shatter" then
		puff(args[1], args[2], 20, 1.5)
		AudioManager.play("chest_rare")
	elseif kind == "bossDown" then
		puff(args[1], args[2], 40, 4)
		shake(0.7, 0.8)
	elseif kind == "windup" then
		AudioManager.play("gnash_windup")
	elseif kind == "pop" then
		-- Противник побеждён: облачко его цвета, искры, хлопок.
		puff(args[1], args[2], 26, 2.2)
		puff(args[1], DRAIN_PINK, 12, 1.2)
		AudioManager.play("enemy_pop")
	elseif kind == "spit" then
		spitGlob(args[1], args[2], args[3])
	elseif kind == "puddle" then
		puddle(args[1], args[2], args[3])
	elseif kind == "drain" then
		otherDrain(args[1], args[2])
	end
end

-- ===== Замах агрессивных: красная подсветка =====

local highlights: { [Model]: Highlight } = {}

local function updateHostiles()
	for _, model in CollectionService:GetTagged(Tags.CREATURE) do
		if model:IsA("Model") and model:GetAttribute("Aggressive") == true then
			local windup = model:GetAttribute("Windup") == true
			local h = highlights[model]
			if windup and h == nil then
				h = Instance.new("Highlight")
				h.FillColor = C.red
				h.FillTransparency = 0.45
				h.OutlineColor = Color3.fromHex("FFE3E3")
				h.DepthMode = Enum.HighlightDepthMode.Occluded
				h.Adornee = model
				h.Parent = model
				highlights[model] = h
			elseif not windup and h then
				h:Destroy()
				highlights[model] = nil
			end
		end
	end
	for model, h in highlights do
		if model.Parent == nil then
			h:Destroy()
			highlights[model] = nil
		end
	end
end

function CombatController.Start(_self)
	gui = Instance.new("ScreenGui")
	gui.Name = "Combat"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	gui.IgnoreGuiInset = true
	Theme.autoScale(gui)
	flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.Position = UDim2.fromScale(0.5, 0.5)
	flash.Size = UDim2.fromScale(1.4, 1.6) -- с запасом: закрыть и полосу под кнопками Roblox, и вырез телефона
	flash.BackgroundColor3 = C.red
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 50
	flash.Parent = gui
	buildBar()
	buildVigor()
	gui.Parent = player:WaitForChild("PlayerGui")
	local existing = workspace:FindFirstChild("CombatFx")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
	else
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "CombatFx"
		fxFolder.Parent = workspace
	end

	Net.onClientEvent("CombatEvent", onCombatEvent)
	Net.onClientEvent("CombatFx", onFx)
	Players.PlayerRemoving:Connect(function(other)
		clearBeam(other.UserId)
	end)

	local accumulator = 0
	RunService.RenderStepped:Connect(function(dt)
		-- Тряска камеры.
		local now = os.clock()
		if now < shakeUntil then
			local p = shakePower * (shakeUntil - now)
			camera.CFrame = camera.CFrame * CFrame.Angles(math.rad(math.random(-10, 10) / 10 * p), math.rad(math.random(-10, 10) / 10 * p), 0)
		else
			shakePower = 0
		end
		accumulator += dt
		if accumulator >= 0.15 then
			accumulator = 0
			updateHostiles()
			updateVigor()
		end
	end)
end

return CombatController
