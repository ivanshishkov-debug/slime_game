--!strict
--[[
	PurchaseFx — анимации покупок (PROMPT 06b). Только визуал: можно вызывать из любого UI магазина.

	PurchaseFx.celebrate(spec)          — праздничное окно: затемнение, вращающиеся лучи (burst из Figma),
	                                      иконка с «пружинкой», заголовок, награды, конфетти, искры Sparks в счётчик.
	    spec = { art?, accent: Color3, title, name, lines: { string }, kind: "gamepass"|"product"|"donation", sparks: number? }
	PurchaseFx.shake(guiObject)         — тряска карточки при ошибке / отмене.
	PurchaseFx.worldBurst(character, color) — вспышка искр вокруг персонажа (видна только себе).
	PurchaseFx.pending(button) -> stop() — «…» бегущими точками на кнопке, пока окно Roblox открыто.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Theme = require(script.Parent:WaitForChild("Theme"))
local ImageAtlas = require(script.Parent:WaitForChild("ImageAtlas"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local PurchaseFx = {}

local BURST_IMAGE = "rbxassetid://97077084506115" -- лучи: art/store/burst.png (белый, альфа = яркость)
local C = Theme.COLORS
local CONFETTI_COLORS = { Color3.fromHex("FFC83D"), Color3.fromHex("FF7AC8"), Color3.fromHex("6BD5FF"), Color3.fromHex("7BE07A"), Color3.fromHex("B38CFF"), Color3.fromHex("FF8A5C") }

local player = Players.LocalPlayer
local overlay: ScreenGui? = nil -- окно праздника (с UIScale, как весь UI)
local layer: ScreenGui? = nil -- конфетти и летящие искры (без масштаба, в пикселях экрана)
local current: Frame? = nil

local function tween(instance: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(instance, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function guis(): (ScreenGui, ScreenGui)
	local playerGui = player:WaitForChild("PlayerGui")
	if overlay == nil or overlay.Parent == nil then
		local g = Instance.new("ScreenGui")
		g.Name = "PurchaseFx"
		g.ResetOnSpawn = false
		g.IgnoreGuiInset = true
		g.DisplayOrder = 60
		g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		Theme.autoScale(g)
		g.ScreenInsets = Enum.ScreenInsets.None -- затемнение на весь экран
		g.Parent = playerGui
		overlay = g
	end
	if layer == nil or layer.Parent == nil then
		local g = Instance.new("ScreenGui")
		g.Name = "PurchaseFxLayer"
		g.ResetOnSpawn = false
		g.IgnoreGuiInset = true
		g.DisplayOrder = 61
		g.Parent = playerGui
		layer = g
	end
	return overlay :: ScreenGui, layer :: ScreenGui
end

-- Центр GuiObject в пикселях экрана (с учётом верхней полосы Roblox, если gui её не игнорирует).
local function screenCenter(object: GuiObject): Vector2
	local gui = object:FindFirstAncestorOfClass("ScreenGui")
	local offset = if gui and not gui.IgnoreGuiInset then GuiService:GetGuiInset() else Vector2.zero
	return object.AbsolutePosition + object.AbsoluteSize / 2 + offset
end

-- Конфетти: прямоугольники летят из точки, падают, крутятся, гаснут.
local function confetti(origin: Vector2, count: number, power: number)
	local _, fx = guis()
	local pieces = {}
	for i = 1, count do
		local piece = Instance.new("Frame")
		piece.BorderSizePixel = 0
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.BackgroundColor3 = CONFETTI_COLORS[(i % #CONFETTI_COLORS) + 1]
		piece.Size = UDim2.fromOffset(math.random(8, 14), math.random(5, 8))
		piece.Position = UDim2.fromOffset(origin.X, origin.Y)
		if i % 3 == 0 then
			Theme.corner(piece, 6) -- часть конфетти — кружочки
			piece.Size = UDim2.fromOffset(9, 9)
		end
		piece.Parent = fx
		local angle = math.rad(math.random(0, 360))
		local speed = power * (0.55 + math.random() * 0.6)
		table.insert(pieces, {
			gui = piece,
			p = origin,
			v = Vector2.new(math.cos(angle) * speed, math.sin(angle) * speed - power * 0.55),
			spin = math.random(-540, 540),
			life = 1.4 + math.random() * 0.8,
		})
	end
	local age = 0
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt)
		age += dt
		local alive = false
		for _, piece in pieces do
			if age < piece.life then
				alive = true
				piece.v = Vector2.new(piece.v.X * (1 - dt * 1.2), piece.v.Y + 900 * dt)
				piece.p += piece.v * dt
				piece.gui.Position = UDim2.fromOffset(piece.p.X, piece.p.Y)
				piece.gui.Rotation += piece.spin * dt
				piece.gui.BackgroundTransparency = math.clamp((age - piece.life + 0.5) / 0.5, 0, 1)
			elseif piece.gui.Parent then
				piece.gui:Destroy()
			end
		end
		if not alive then
			connection:Disconnect()
		end
	end)
end

-- Искры Sparks летят от иконки к счётчику Sparks в HUD (счётчик сам «пружинит», когда приходит дельта).
local function flySparks(from: Vector2, count: number)
	local playerGui = player:FindFirstChild("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("Hud")
	local target = hud and hud:FindFirstChild("Sparks") :: GuiObject?
	if target == nil then
		return
	end
	local _, fx = guis()
	local to = screenCenter(target)
	for i = 1, count do
		task.delay(i * 0.06, function()
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.Size = UDim2.fromOffset(34, 34)
			local jitter = Vector2.new(math.random(-60, 60), math.random(-40, 40))
			holder.Position = UDim2.fromOffset(from.X + jitter.X, from.Y + jitter.Y)
			holder.Parent = fx
			ImageAtlas.apply(holder, "spark")
			-- Сначала «выпрыгивает» вверх, потом летит к счётчику.
			local up = tween(holder, 0.22, { Position = UDim2.fromOffset(from.X + jitter.X * 1.6, from.Y + jitter.Y - 50) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			up.Completed:Wait()
			local fly = tween(holder, 0.55, { Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(20, 20) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			fly.Completed:Wait()
			holder:Destroy()
			if i % 3 == 1 then
				AudioManager.play("coin")
			end
		end)
	end
end

-- Сердечки поднимаются и гаснут (донат).
local function floatHearts(from: Vector2, count: number)
	local _, fx = guis()
	for i = 1, count do
		task.delay(i * 0.12, function()
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			local size = math.random(30, 52)
			holder.Size = UDim2.fromOffset(size, size)
			local x = from.X + math.random(-160, 160)
			holder.Position = UDim2.fromOffset(x, from.Y + 80)
			holder.Rotation = math.random(-20, 20)
			holder.Parent = fx
			local image = ImageAtlas.apply(holder, "st_donate_small")
			tween(holder, 2.2, { Position = UDim2.fromOffset(x + math.random(-40, 40), from.Y - 260), Rotation = math.random(-25, 25) }, Enum.EasingStyle.Sine)
			if image then
				tween(image, 2.2, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
			task.delay(2.3, function()
				holder:Destroy()
			end)
		end)
	end
end

local function close(card: Frame, dim: Frame)
	if card:GetAttribute("Closing") then
		return
	end
	card:SetAttribute("Closing", true)
	AudioManager.play("ui_close")
	local scale = card:FindFirstChildOfClass("UIScale") :: UIScale
	tween(scale, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	tween(dim, 0.25, { BackgroundTransparency = 1 })
	task.delay(0.3, function()
		dim:Destroy()
		if current == card then
			current = nil
		end
	end)
end

function PurchaseFx.celebrate(spec: any)
	local gui = guis()
	if current and current.Parent then
		current.Parent:Destroy() -- новое окно заменяет старое
	end
	local accent: Color3 = spec.accent or C.yellow

	local dim = Instance.new("TextButton")
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Color3.fromHex("1B1028")
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui
	tween(dim, 0.25, { BackgroundTransparency = 0.4 })

	local card = Instance.new("Frame")
	card.Name = "Celebration"
	card.BackgroundTransparency = 1
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.46)
	card.Size = UDim2.fromOffset(460, 520)
	card.Parent = dim
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = card
	tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	current = card

	-- Лучи: два слоя крутятся навстречу, цвет товара + белый.
	local rays: { ImageLabel } = {}
	for index, info in { { size = 520, color = accent, alpha = 0.15, speed = 18 }, { size = 400, color = Color3.new(1, 1, 1), alpha = 0.35, speed = -30 } } do
		local ray = Instance.new("ImageLabel")
		ray.Name = `Rays{index}`
		ray.BackgroundTransparency = 1
		ray.Image = BURST_IMAGE
		ray.ImageColor3 = info.color
		ray.ImageTransparency = 1
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromOffset(230, 170)
		ray.Size = UDim2.fromOffset(info.size, info.size)
		ray.Parent = card
		ray:SetAttribute("Speed", info.speed)
		tween(ray, 0.5, { ImageTransparency = info.alpha })
		table.insert(rays, ray)
	end
	local spinning: RBXScriptConnection
	spinning = RunService.RenderStepped:Connect(function(dt)
		if card.Parent == nil then
			spinning:Disconnect()
			return
		end
		for _, ray in rays do
			ray.Rotation += (ray:GetAttribute("Speed") :: number) * dt
		end
	end)

	-- Иконка: прыжок из точки, потом мягко покачивается.
	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "Icon"
	iconHolder.BackgroundTransparency = 1
	iconHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	iconHolder.Position = UDim2.fromOffset(230, 170)
	iconHolder.Size = UDim2.fromOffset(0, 0)
	iconHolder.Parent = card
	if spec.art and ImageAtlas.has(spec.art) then
		local art = Theme.itemIcon(iconHolder, spec.art, accent, 220)
		art.Size = UDim2.fromScale(1, 1)
	else
		Theme.outlinedLabel(iconHolder, spec.glyph or "", 72, { Size = UDim2.fromScale(1, 1) })
	end
	task.delay(0.08, function()
		tween(iconHolder, 0.55, { Size = UDim2.fromOffset(220, 220) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end)
	task.spawn(function()
		local t = 0
		while card.Parent do
			t += RunService.RenderStepped:Wait()
			iconHolder.Position = UDim2.fromOffset(230, 170 + math.sin(t * 2.2) * 6)
			iconHolder.Rotation = math.sin(t * 1.6) * 4
		end
	end)

	-- Заголовок, название, награды — появляются по очереди.
	local title = Theme.outlinedLabel(card, spec.title, 46, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(230, 292),
		Size = UDim2.fromOffset(440, 54),
		TextColor3 = accent:Lerp(C.white, 0.15),
	})
	local titleScale = Instance.new("UIScale")
	titleScale.Scale = 0
	titleScale.Parent = title
	task.delay(0.25, function()
		tween(titleScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end)
	local name = Theme.outlinedLabel(card, spec.name or "", 24, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(230, 350),
		Size = UDim2.fromOffset(440, 28),
		TextTransparency = 1,
	})
	task.delay(0.4, function()
		tween(name, 0.3, { TextTransparency = 0 })
	end)
	for index, line in spec.lines or {} do
		local label = Theme.outlinedLabel(card, line, 20, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(230, 392 + index * 26),
			Size = UDim2.fromOffset(440, 24),
			TextColor3 = C.yellow,
			TextTransparency = 1,
		})
		task.delay(0.5 + index * 0.15, function()
			tween(label, 0.3, { TextTransparency = 0, Position = UDim2.fromOffset(230, 380 + index * 26) })
		end)
	end
	local ok = Theme.button(card, if spec.kind == "donation" then "You're welcome!" else "Awesome!", C.green, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(220, 52),
	})
	ok.Activated:Connect(function()
		close(card, dim)
	end)
	local openedAt = os.clock()
	dim.Activated:Connect(function()
		if os.clock() - openedAt > 0.8 then -- случайный клик сразу после покупки не закрывает окно
			close(card, dim)
		end
	end)
	-- Само закрывается через 6 с видимого времени (пока главное меню прячет экраны, таймер стоит).
	task.spawn(function()
		local shown = 0
		while card.Parent and shown < 6 do
			local dt = RunService.Heartbeat:Wait()
			if gui.Enabled then
				shown += dt
			end
		end
		if card.Parent then
			close(card, dim)
		end
	end)

	-- Звук, конфетти, искры / сердечки.
	AudioManager.play(if spec.kind == "gamepass" then "rarity_legendary" elseif spec.kind == "donation" then "reward" else "purchase")
	task.delay(0.35, function()
		-- Пока экран спрятан (главное меню), координаты нулевые — ждём, когда окно станет видно.
		while card.Parent and not gui.Enabled do
			task.wait(0.1)
		end
		task.wait(0.05)
		if card.Parent == nil then
			return
		end
		local center = screenCenter(iconHolder)
		confetti(center, if spec.kind == "gamepass" then 70 else 45, 620)
		if spec.sparks and spec.sparks > 0 then
			task.delay(0.5, function()
				flySparks(screenCenter(iconHolder), math.clamp(math.floor(spec.sparks / 400), 6, 18))
			end)
		end
		if spec.kind == "donation" then
			floatHearts(center, 12)
		end
	end)
	return card
end

function PurchaseFx.shake(object: GuiObject)
	local base = object.Position
	task.spawn(function()
		for _, dx in { 10, -9, 7, -5, 3, 0 } do
			tween(object, 0.045, { Position = base + UDim2.fromOffset(dx, 0) }, Enum.EasingStyle.Sine)
			task.wait(0.045)
		end
		object.Position = base
	end)
end

function PurchaseFx.pending(button: GuiButton): () -> ()
	local running = true
	local label = button:FindFirstChildWhichIsA("TextLabel", true)
	task.spawn(function()
		local dots = 0
		while running and button.Parent do
			dots = dots % 3 + 1
			local text = string.rep("•", dots) .. string.rep(" ", 3 - dots)
			if label then
				label.Text = text
			elseif button:IsA("TextButton") then
				button.Text = text
			end
			task.wait(0.28)
		end
	end)
	return function()
		running = false
	end
end

function PurchaseFx.worldBurst(character: Model?, color: Color3)
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new(0, 1)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -6, 0)
	emitter.LightEmission = 0.8
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(80)
	task.delay(2, function()
		attachment:Destroy()
	end)
end

return PurchaseFx
