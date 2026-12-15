--!strict
--[[
	Showcase — окно-витрина для получения: пойманное существо, открытый скин.
	Showcase.show({
		title: string,        -- "CREATURE CAUGHT" / "SKIN UNLOCKED"
		name: string,         -- имя
		note: string?,        -- подпись снизу ("Successfully captured", "Duplicate: +250 Sparks")
		rarity: string,       -- Config/Rarity
		model: Model,         -- копия модели для 3D-просмотра (окно само уничтожит)
		badge: string?,       -- доп. плашка ("NEW!", "SWIFT")
	})
	Появляется с пружинкой, модель вращается; лучи и конфетти — по редкости (выше — больше и дольше).
	Закрывается кликом или сама (duration по редкости). Очередь: несколько получений подряд показываются по одному.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Rarity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarity"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local ClientSettings = require(script.Parent:WaitForChild("ClientSettings"))

local C = Theme.COLORS

local Showcase = {}

export type Spec = { title: string, name: string, note: string?, rarity: string, model: Model, badge: string? }

local queue: { Spec } = {}
local showing = false
local gui: ScreenGui? = nil
local random = Random.new()

local function ensureGui(): ScreenGui
	if gui then
		return gui
	end
	local created = Instance.new("ScreenGui")
	created.Name = "Showcase"
	created.ResetOnSpawn = false
	created.DisplayOrder = 30
	created.IgnoreGuiInset = true
	Theme.autoScale(created)
	created.ScreenInsets = Enum.ScreenInsets.None -- затемнение на весь экран
	created.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = created
	return created
end

local function fitCamera(viewport: ViewportFrame, model: Model, zoom: number?): Camera
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local _, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * (zoom or 1.15)
	camera.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.35, distance), Vector3.zero)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return camera
end

local function present(spec: Spec)
	showing = true
	local root = ensureGui()
	local rarity = Rarity.get(spec.rarity)
	local tier = rarity.order -- 1..6

	local shade = Instance.new("TextButton")
	shade.Name = "Shade"
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 1
	shade.Size = UDim2.fromScale(1, 1)
	shade.Parent = root
	TweenService:Create(shade, TweenInfo.new(0.25), { BackgroundTransparency = if tier >= 4 then 0.45 else 0.65 }):Play()

	local card = Theme.panel(shade, C.panel, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 460),
	})
	Theme.stroke(card, 4, rarity.color)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = card
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	-- Лучи за моделью (вращаются), их больше у высоких редкостей.
	local rays = Instance.new("Frame")
	rays.Name = "Rays"
	rays.BackgroundTransparency = 1
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.new(0.5, 0, 0, 200)
	rays.Size = UDim2.fromOffset(10, 10)
	rays.Parent = card
	local rayCount = 4 + tier * 2
	for i = 1, rayCount do
		local ray = Instance.new("Frame")
		ray.BorderSizePixel = 0
		ray.BackgroundColor3 = rarity.glow
		ray.BackgroundTransparency = 0.72 - tier * 0.04
		ray.AnchorPoint = Vector2.new(0.5, 1)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.fromOffset(18 + tier * 3, 170)
		ray.Rotation = i / rayCount * 360
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = ray
		ray.Parent = rays
	end

	Theme.outlinedLabel(card, spec.title, 26, {
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 32),
	})
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Position = UDim2.fromOffset(40, 60)
	viewport.Size = UDim2.new(1, -80, 0, 250)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.Ambient = Color3.fromHex("9AA6B8")
	viewport.LightDirection = Vector3.new(-1, -1.4, -1)
	viewport.Parent = card
	local model = spec.model
	model:PivotTo(CFrame.new(0, 0, 0) * model:GetPivot().Rotation)
	local box = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() - box.Position)
	model.Parent = viewport
	fitCamera(viewport, model)
	local basePivot = model:GetPivot()
	local turn = 0

	Theme.outlinedLabel(card, spec.name, 30, {
		Position = UDim2.fromOffset(0, 312),
		Size = UDim2.new(1, 0, 0, 36),
	})
	local tag = Theme.panel(card, rarity.color, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 352),
		Size = UDim2.fromOffset(170, 34),
	})
	Theme.label(tag, string.upper(rarity.displayName), 20, { Size = UDim2.fromScale(1, 1), TextColor3 = C.ink })
	if spec.badge then
		local badge = Theme.panel(card, C.yellow, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 56),
			Size = UDim2.fromOffset(110, 30),
			Rotation = 8,
		})
		Theme.label(badge, spec.badge, 17, { Size = UDim2.fromScale(1, 1), TextColor3 = C.ink })
	end
	Theme.label(card, spec.note or "", 16, {
		Position = UDim2.fromOffset(0, 396),
		Size = UDim2.new(1, 0, 0, 24),
		TextColor3 = C.muted,
	})
	Theme.label(card, "click to close", 12, {
		Position = UDim2.fromOffset(0, 428),
		Size = UDim2.new(1, 0, 0, 18),
		TextColor3 = C.muted,
	})

	-- Конфетти цвета редкости.
	local function confetti(count: number)
		for _ = 1, count do
			local bit = Instance.new("Frame")
			bit.BorderSizePixel = 0
			bit.BackgroundColor3 = if random:NextNumber() < 0.5 then rarity.color else rarity.glow
			bit.AnchorPoint = Vector2.new(0.5, 0.5)
			bit.Position = UDim2.new(0.5, 0, 0, 200)
			bit.Size = UDim2.fromOffset(random:NextInteger(6, 12), random:NextInteger(6, 12))
			bit.Rotation = random:NextNumber(0, 360)
			bit.ZIndex = 5
			bit.Parent = card
			local angle = random:NextNumber(0, math.pi * 2)
			local distance = random:NextNumber(120, 260)
			local tween = TweenService:Create(bit, TweenInfo.new(random:NextNumber(0.7, 1.2), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.5, math.cos(angle) * distance, 0, 200 + math.sin(angle) * distance),
				Rotation = bit.Rotation + random:NextNumber(-360, 360),
				BackgroundTransparency = 1,
			})
			tween:Play()
			tween.Completed:Once(function()
				bit:Destroy()
			end)
		end
	end
	local particles = ClientSettings.particleScale()
	confetti(math.floor((10 + tier * 8) * particles))
	AudioManager.sting("rarity_" .. string.lower(rarity.id))

	-- Ступени эффектов: Epic+ — светящаяся рамка; Legendary+ — вспышка экрана; Mythic — переливающаяся аура и пульс.
	local aura: UIStroke? = nil
	if tier >= 4 then
		aura = Instance.new("UIStroke")
		local stroke = aura :: UIStroke
		stroke.Thickness = if tier >= 6 then 6 else 4
		stroke.Color = rarity.glow
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = card
		if tier >= 6 then
			local rainbow = Instance.new("UIGradient")
			rainbow.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rarity.color),
				ColorSequenceKeypoint.new(0.33, Color3.fromHex("8FE8FF")),
				ColorSequenceKeypoint.new(0.66, Color3.fromHex("FFE38F")),
				ColorSequenceKeypoint.new(1, rarity.color),
			})
			rainbow.Parent = stroke
		end
	end
	if tier >= 5 and ClientSettings.get("screenEffects") ~= false then
		local flash = Instance.new("Frame")
		flash.BackgroundColor3 = rarity.glow
		flash.BackgroundTransparency = 0.35
		flash.BorderSizePixel = 0
		flash.Size = UDim2.fromScale(1, 1)
		flash.ZIndex = 20
		flash.Parent = shade
		local fadeFlash = TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
		fadeFlash:Play()
		fadeFlash.Completed:Once(function()
			flash:Destroy()
		end)
	end

	local started = os.clock()
	local connection = RunService.RenderStepped:Connect(function(dt)
		rays.Rotation += dt * (10 + tier * 4)
		turn += dt * 1.2
		model:PivotTo(CFrame.Angles(0, turn, 0) * basePivot)
		local bounce = math.sin((os.clock() - started) * 3) * 0.04
		viewport.Position = UDim2.fromOffset(40, 60 + bounce * 60)
		if aura then
			local pulse = (math.sin((os.clock() - started) * 4) + 1) / 2
			aura.Transparency = 0.1 + pulse * 0.4
			local rainbow = aura:FindFirstChildOfClass("UIGradient")
			if rainbow then
				rainbow.Rotation = (rainbow.Rotation + dt * 90) % 360
			end
		end
	end)
	local duration = 2.2 + tier * 0.5
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		connection:Disconnect()
		TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.6 }):Play()
		local fade = TweenService:Create(shade, TweenInfo.new(0.2), { BackgroundTransparency = 1 })
		fade:Play()
		task.delay(0.2, function()
			shade:Destroy()
			showing = false
			local nextSpec = table.remove(queue, 1)
			if nextSpec then
				present(nextSpec)
			end
		end)
	end
	shade.Activated:Connect(close)
	task.delay(duration, close)
	if tier >= 5 then
		task.delay(0.5, function()
			if not closed then
				confetti(math.floor(20 * particles))
			end
		end)
	end
end

function Showcase.show(spec: Spec)
	if showing then
		table.insert(queue, spec)
		return
	end
	present(spec)
end

-- Вращающееся 3D-превью для карточек UI (магазин, коллекция). Возвращает ViewportFrame.
local spinning: { [ViewportFrame]: { model: Model, base: CFrame, angle: number } } = {}
local spinConnection: RBXScriptConnection? = nil

-- Видно ли превью на самом деле: окно открыто и карточка не прокручена за край списка.
-- Раньше десятки моделей крутились и после закрытия магазина.
local function onScreen(frame: GuiObject): boolean
	local top, bottom = frame.AbsolutePosition.Y, frame.AbsolutePosition.Y + frame.AbsoluteSize.Y
	local node: Instance? = frame
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
			if node:IsA("ScrollingFrame") and (bottom < node.AbsolutePosition.Y or top > node.AbsolutePosition.Y + node.AbsoluteSize.Y) then
				return false
			end
		elseif node:IsA("ScreenGui") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

function Showcase.preview(parent: Instance, model: Model, props: { [string]: any }?): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.Ambient = Color3.fromHex("9AA6B8")
	viewport.LightDirection = Vector3.new(-1, -1.4, -1)
	for key, value in props or {} do
		(viewport :: any)[key] = value
	end
	local box = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() - box.Position)
	model.Parent = viewport
	fitCamera(viewport, model, 0.84)
	viewport.Parent = parent
	-- Начинаем сбоку: так сразу виден силуэт и детали скина.
	spinning[viewport] = { model = model, base = model:GetPivot(), angle = 1.2 }
	model:PivotTo(CFrame.Angles(0, 1.2, 0) * model:GetPivot())
	if spinConnection == nil then
		local pending = 0
		spinConnection = RunService.RenderStepped:Connect(function(dt)
			-- 30 раз в секунду достаточно; каждое движение заставляет ViewportFrame перерисоваться.
			pending += dt
			if pending < 1 / 30 then
				return
			end
			dt, pending = pending, 0
			for frame, spun in spinning do
				if frame.Parent == nil then
					spinning[frame] = nil
				elseif onScreen(frame) then
					-- Вращение вокруг центра рамки (он в начале координат), а не вокруг pivot модели.
					spun.angle += dt * 0.8
					spun.model:PivotTo(CFrame.Angles(0, spun.angle, 0) * spun.base)
				end
			end
		end)
	end
	return viewport
end

return Showcase
