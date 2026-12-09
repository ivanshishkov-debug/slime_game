--!strict
--[[
	Theme — UI v2 (макет: Figma «SlimeWorld — UI v2»): тёмные полупрозрачные панели с тонкой светлой рамкой,
	кнопки-«таблетки» с тёмным текстом, круглые иконки-«желе», шрифт Nunito. Все экраны строятся через эти функции.
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local Theme = {}

Theme.FONT = Enum.Font.FredokaOne -- запасной (старые места)
Theme.FONT_FACE = Font.fromName("Nunito", Enum.FontWeight.Bold)
Theme.FONT_HEAVY = Font.fromName("Nunito", Enum.FontWeight.Heavy)
Theme.COLORS = table.freeze({
	ink = Color3.fromHex("0E1624"), -- тёмный текст на кнопках, глаза, контур
	panel = Color3.fromHex("142033"), -- фон панелей (полупрозрачный)
	panelDark = Color3.fromHex("26364F"), -- неактивные вкладки, «???»
	card = Color3.fromHex("1C2A40"), -- карточки в окнах
	muted = Color3.fromHex("B8C4D6"), -- второстепенный текст
	white = Color3.new(1, 1, 1),
	yellow = Color3.fromHex("FFC94A"),
	green = Color3.fromHex("5FDDA0"),
	blue = Color3.fromHex("6EB6FF"),
	pink = Color3.fromHex("FF8FB8"),
	purple = Color3.fromHex("B79CFF"),
	red = Color3.fromHex("FF6B6B"),
	gray = Color3.fromHex("5A6578"),
	slot = Color3.fromHex("0E1624"),
	slotActive = Color3.fromHex("2E3F5C"),
})
Theme.STROKE = 1
Theme.PANEL_TRANSPARENCY = 0.22

local function darker(color: Color3, amount: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.05), v * (1 - amount))
end
Theme.darker = darker

function Theme.corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
end

-- Тонкая рамка; по умолчанию — светлая полупрозрачная.
function Theme.stroke(parent: Instance, thickness: number?, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or Theme.STROKE
	s.Color = color or Theme.COLORS.white
	s.Transparency = if color then 0 else 0.86
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function Theme.padding(parent: Instance, px: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.Parent = parent
end

function Theme.label(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = Theme.FONT_FACE
	l.TextColor3 = Theme.COLORS.white
	l.TextSize = size
	l.Text = text
	l.Size = UDim2.fromScale(1, 1)
	for key, value in props or {} do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

-- Текст с мягким тёмным контуром (читается поверх мира).
function Theme.outlinedLabel(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Theme.label(parent, text, size, props)
	l.FontFace = Theme.FONT_HEAVY
	l.TextColor3 = Theme.COLORS.white
	local s = Instance.new("UIStroke")
	s.Thickness = 1.5
	s.Color = Theme.COLORS.ink
	s.Transparency = 0.35
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = l
	return l
end

-- Панель: тёмный полупрозрачный фон (или заданный цвет) + тонкая рамка + скругление.
function Theme.panel(parent: Instance, color: Color3?, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color or Theme.COLORS.panel
	f.BackgroundTransparency = if color == nil or color == Theme.COLORS.panel then Theme.PANEL_TRANSPARENCY else 0
	f.BorderSizePixel = 0
	for key, value in props or {} do
		(f :: any)[key] = value
	end
	Theme.corner(f, 14)
	Theme.stroke(f)
	f.Parent = parent
	return f
end

-- Кнопка-«таблетка»: цветная, тёмный жирный текст, лёгкая нижняя тень; при нажатии чуть сжимается.
function Theme.button(parent: Instance, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Text = ""
	for key, value in props or {} do
		(b :: any)[key] = value
	end
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = color
	face.BorderSizePixel = 0
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromScale(1, 1)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = face
	local edge = Theme.stroke(face)
	edge.Transparency = 0.7
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("D0D0D0"))
	shade.Parent = face
	face.Parent = b
	local caption = Theme.label(face, text, 18, { Name = "Caption", TextScaled = true, FontFace = Theme.FONT_HEAVY })
	caption.TextColor3 = if color == Theme.COLORS.panelDark or color == Theme.COLORS.gray then Theme.COLORS.muted else Theme.COLORS.ink
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 20
	limit.Parent = caption
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = face
	-- Отклик: наведение (ПК) — чуть крупнее и светлее со звуком; нажатие — сжатие; клик — звук.
	local hover = Instance.new("UIScale")
	hover.Parent = face
	local glow = Instance.new("Frame")
	glow.Name = "HoverGlow"
	glow.BackgroundColor3 = Color3.new(1, 1, 1)
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.Size = UDim2.fromScale(1, 1)
	glow.ZIndex = face.ZIndex
	local glowCorner = Instance.new("UICorner")
	glowCorner.CornerRadius = UDim.new(0.5, 0)
	glowCorner.Parent = glow
	glow.Parent = face
	b.MouseEnter:Connect(function()
		if b.Active then
			TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
			TweenService:Create(glow, TweenInfo.new(0.12), { BackgroundTransparency = 0.85 }):Play()
			if not UserInputService.TouchEnabled then
				AudioManager.play("ui_hover")
			end
		end
	end)
	b.MouseButton1Down:Connect(function()
		face.Size = UDim2.fromScale(0.95, 0.9)
	end)
	local function release()
		face.Size = UDim2.fromScale(1, 1)
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(function()
		release()
		TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1 }):Play()
		TweenService:Create(glow, TweenInfo.new(0.12), { BackgroundTransparency = 1 }):Play()
	end)
	b.Activated:Connect(function()
		AudioManager.play(b:GetAttribute("Sound") :: string? or "ui_click")
	end)
	b.Parent = parent
	return b
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?)
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	if color then
		face.BackgroundColor3 = color
		caption.TextColor3 = if color == Theme.COLORS.panelDark or color == Theme.COLORS.gray then Theme.COLORS.muted else Theme.COLORS.ink
	end
	if text then
		caption.Text = text
	end
end

-- Иконка-«желе» (историческое имя cube): округлое тело с бликом, в цвет вида/предмета.
function Theme.cube(parent: Instance, color: Color3, size: number): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BorderSizePixel = 0
	body.BackgroundColor3 = color
	body.Position = UDim2.fromScale(0.08, 0.18)
	body.Size = UDim2.fromScale(0.84, 0.74)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = body
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("B0B0B0"))
	shade.Parent = body
	body.Parent = holder
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BorderSizePixel = 0
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.45
	shine.Position = UDim2.fromScale(0.2, 0.26)
	shine.Size = UDim2.fromScale(0.22, 0.12)
	shine.ZIndex = 2
	local shineRound = Instance.new("UICorner")
	shineRound.CornerRadius = UDim.new(0.5, 0)
	shineRound.Parent = shine
	shine.Parent = holder
	holder.Parent = parent
	return holder
end

-- «Пружинка»: короткое увеличение и возврат (покупка, новый предмет).
function Theme.pop(instance: GuiObject, scale: number?)
	if not Theme.motion then
		return
	end
	local uiScale = instance:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	uiScale.Parent = instance
	uiScale.Scale = scale or 1.15
	TweenService:Create(uiScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Пользовательский масштаб (Settings → UI Scale): умножает автоматический.
Theme.userScale = 1
local scalers: { () -> () } = {}
function Theme.setUserScale(scale: number)
	Theme.userScale = scale
	for _, update in scalers do
		update()
	end
end

-- Движение интерфейса (Settings → Motion Effects): false — без «пружинок».
Theme.motion = true

-- Масштаб всего экрана: телефоны получают крупнее относительно ширины, большие мониторы — не огромный UI.
function Theme.autoScale(gui: ScreenGui)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- дети поверх родителя (иначе надпись кнопки уходит под её фон)
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local camera = workspace.CurrentCamera
	local function update()
		local viewport = camera.ViewportSize
		local short = math.min(viewport.X, viewport.Y)
		uiScale.Scale = math.clamp(short / 680, 0.7, 1.25) * Theme.userScale
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	table.insert(scalers, update)
	update()
end

-- Окно по центру: тёмная панель, заголовок слева с цветной полоской-акцентом, круглый крестик. Возвращает (окно, тело, шапка).
function Theme.window(parent: Instance, title: string, accent: Color3, onClose: () -> ()): (Frame, Frame, Frame)
	local window = Theme.panel(parent, Theme.COLORS.panel, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.92, 0.82),
		Visible = false,
	})
	window.BackgroundTransparency = 0.06
	Theme.corner(window, 20)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(760, 540)
	limit.Parent = window

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 56)
	header.Parent = window
	Theme.label(header, title, 28, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
	})
	local bar = Instance.new("Frame")
	bar.Name = "Accent"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = accent
	bar.Position = UDim2.new(0, 22, 1, -4)
	bar.Size = UDim2.fromOffset(48, 4)
	Theme.corner(bar, 2)
	bar.Parent = header

	local close = Theme.button(header, "X", Theme.COLORS.panelDark, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 2),
		Size = UDim2.fromOffset(36, 36),
		ZIndex = 3,
	})
	close.Activated:Connect(onClose)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(16, 66)
	body.Size = UDim2.new(1, -32, 1, -80)
	body.Parent = window
	return window, body, header
end

return Theme
