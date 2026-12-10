--!strict
--[[
	CombatController — бой глазами игрока (решают CombatService / BossService / HostileService на сервере).
	  • Удар по игроку (CombatEvent "hit"): отбрасывание своего персонажа, замедление, тряска камеры, красная вспышка;
	    "ko" — затемнение экрана и подсказка (сервер уже перенёс персонажа к входу арены).
	  • Полоса босса сверху: имя, титул, здоровье, отметка щита; реплики фаз — баннером.
	  • Предупреждения атак (CombatFx "tele") — локальные метки на земле: круг (slam), кольцо (ring), капли (rain),
	    полоса (charge). Метка заполняется к моменту удара — видно, когда отойти или прыгнуть.
	  • Gnashling: перед броском (атрибут Windup) — красная подсветка и звук; оглушённый (Dazed) — кружатся звёздочки.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local MovementController = require(script.Parent.MovementController)
local HudController = require(script.Parent.HudController)

local C = Theme.COLORS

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

local function shake(power: number, seconds: number)
	if not ClientSettings.motion() then
		return
	end
	shakePower = math.max(shakePower, power)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end

-- ===== Полоса босса =====

local function buildBar()
	bar = Theme.panel(gui, C.panel, {
		Name = "BossBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(460, 66),
		Visible = false,
	})
	barName = Theme.label(bar, "", 18, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(14, 6), Size = UDim2.new(0.6, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Left })
	barTitle = Theme.label(bar, "", 12, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 9), Size = UDim2.new(0.4, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.muted })
	local track = Theme.panel(bar, C.panelDark, { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 20) })
	barFill = Instance.new("Frame")
	barFill.BorderSizePixel = 0
	barFill.BackgroundColor3 = C.red
	barFill.Size = UDim2.fromScale(1, 1)
	Theme.corner(barFill, 6)
	barFill.Parent = track
	barShield = Theme.label(track, "SHIELDED · HIT THE CORES", 12, { FontFace = Theme.FONT_BODY_HEAVY, ZIndex = 4, Visible = false, TextColor3 = C.white })
	local outline = Instance.new("UIStroke")
	outline.Color = C.ink
	outline.Thickness = 1.5
	outline.Parent = barShield
end

local function onCombatEvent(kind: string, ...: any)
	local args = { ... }
	if kind == "hit" then
		local velocity, daze = args[1] :: Vector3, args[2] :: number
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = velocity
		end
		MovementController:Slow(daze, 0.45)
		shake(0.6, 0.35)
		AudioManager.play("player_hit")
		flash.BackgroundTransparency = 0.55
		TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		local count, limit = args[4], args[5]
		if type(count) == "number" and type(limit) == "number" and count == limit - 1 then
			HudController:Toast("warning", "One more hit and you're out! Back off for a moment.")
		end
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
		barFill.Size = UDim2.fromScale(1, 1)
		bar.Visible = true
		Theme.pop(bar, 0.85)
		AudioManager.sting("boss_intro")
		AudioManager.pushMusic("boss")
		shake(0.4, 0.6)
	elseif kind == "bossHp" then
		if args[1] == activeBoss or activeBoss == nil then
			activeBoss = args[1]
			bar.Visible = true
			local hp, maxHp, shielded = args[2] :: number, args[3] :: number, args[5] == true
			TweenService:Create(barFill, TweenInfo.new(0.25), { Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1) }):Play()
			barFill.BackgroundColor3 = if shielded then C.blue else C.red
			barShield.Visible = shielded
		end
	elseif kind == "bossLine" then
		HudController:Toast("info", tostring(args[2]))
	elseif kind == "bossEnd" then
		if args[1] == activeBoss then
			activeBoss = nil
			bar.Visible = false
			AudioManager.popMusic("boss")
			if args[2] == "reset" then
				HudController:Toast("info", "The guardian lost interest and went back to sleep.")
			end
		end
	end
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
	elseif kind == "slam" then
		puff(args[1], Color3.fromHex("C9BBA8"), 24, 3)
		AudioManager.play("boss_slam")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - args[1]).Magnitude < 60 then
			shake(0.5, 0.4)
		end
	elseif kind == "drop" then
		puff(args[1], args[3], 12, 2)
	elseif kind == "impact" then
		puff(args[1], C.white, 8, 1.2)
		AudioManager.play("boss_hit")
	elseif kind == "shatter" then
		puff(args[1], args[2], 20, 1.5)
		AudioManager.play("chest_rare")
	elseif kind == "bossDown" then
		puff(args[1], args[2], 40, 4)
		shake(0.7, 0.8)
	elseif kind == "windup" then
		AudioManager.play("gnash_windup")
	end
end

-- ===== Gnashling =====

local highlights: { [Model]: Highlight } = {}
local stars: { [Model]: BillboardGui } = {}

local function updateHostiles()
	for _, model in CollectionService:GetTagged(Tags.CREATURE) do
		if model:IsA("Model") and model:GetAttribute("Aggressive") == true then
			local windup = model:GetAttribute("Windup") == true
			local dazed = model:GetAttribute("Dazed") == true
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
			local s = stars[model]
			if dazed and s == nil then
				s = Instance.new("BillboardGui")
				s.Size = UDim2.fromOffset(60, 22)
				s.StudsOffset = Vector3.new(0, 3, 0)
				s.LightInfluence = 0
				s.Adornee = model.PrimaryPart
				for i = 1, 3 do
					local star = Instance.new("Frame")
					star.Name = "Star"
					star.Size = UDim2.fromOffset(10, 10)
					star.Rotation = 45
					star.BackgroundColor3 = C.yellow
					star.BorderSizePixel = 0
					star:SetAttribute("Phase", i / 3)
					Theme.corner(star, 2)
					star.Parent = s
				end
				s.Parent = gui
				stars[model] = s
			elseif not dazed and s then
				s:Destroy()
				stars[model] = nil
			end
		end
	end
	for model, s in stars do
		if model.Parent == nil then
			s:Destroy()
			stars[model] = nil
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
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = C.red
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 50
	flash.Parent = gui
	buildBar()
	gui.Parent = player:WaitForChild("PlayerGui")
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "CombatFx"
	fxFolder.Parent = workspace

	Net.onClientEvent("CombatEvent", onCombatEvent)
	Net.onClientEvent("CombatFx", onFx)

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
		-- Звёздочки оглушения кружатся.
		for _, s in stars do
			for _, star in s:GetChildren() do
				if star:IsA("Frame") then
					local phase = (star:GetAttribute("Phase") :: number) + now * 1.2
					star.Position = UDim2.new(0.5 + math.cos(phase * math.pi * 2) * 0.4, -5, 0.5 + math.sin(phase * math.pi * 2) * 0.25, -5)
				end
			end
		end
		accumulator += dt
		if accumulator >= 0.15 then
			accumulator = 0
			updateHostiles()
		end
	end)
end

return CombatController
