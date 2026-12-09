--!strict
--[[
	Theme — UI v3 «Jelly Pop»: кремовые панели с толстым тёмно-фиолетовым контуром,
	объёмные «желейные» кнопки (цветной верх + тёмная «губа» снизу, при нажатии проседают),
	белый текст с контуром на цветном, тёмный текст на кремовом. Заголовки и цифры — FredokaOne,
	обычный текст — Nunito. Все экраны строятся через эти функции.
]]

local TweenService = game:GetService("TweenService")

local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))

local Theme = {}

Theme.FONT = Enum.Font.FredokaOne -- запасной (старые места)
Theme.FONT_FACE = Font.fromName("Nunito", Enum.FontWeight.Bold)
Theme.FONT_HEAVY = Font.fromEnum(Enum.Font.FredokaOne)
Theme.FONT_BODY_HEAVY = Font.fromName("Nunito", Enum.FontWeight.Heavy)
Theme.COLORS = table.freeze({
	ink = Color3.fromHex("3B2A4D"), -- контур, основной текст, глаза
	panel = Color3.fromHex("FFF6E5"), -- кремовый фон панелей и окон
	panelDark = Color3.fromHex("EADCC4"), -- неактивные вкладки и кнопки, «???»
	card = Color3.fromHex("FFFDF8"), -- карточки внутри окон
	muted = Color3.fromHex("7D6B8C"), -- второстепенный текст
	white = Color3.new(1, 1, 1),
	yellow = Color3.fromHex("FFC93C"),
	green = Color3.fromHex("5FD68C"),
	blue = Color3.fromHex("5DB2FF"),
	pink = Color3.fromHex("FF86BD"),
	purple = Color3.fromHex("A98BFF"),
	red = Color3.fromHex("FF6262"),
	gray = Color3.fromHex("C9BDAE"), -- недоступные кнопки, неизвестные существа
	slot = Color3.fromHex("FFF6E5"),
	slotActive = Color3.fromHex("FFE49A"),
})
Theme.STROKE = 2.5
Theme.PANEL_TRANSPARENCY = 0
local C = Theme.COLORS

local function darker(color: Color3, amount: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.05), v * (1 - amount))
end
Theme.darker = darker

-- Тёмный вариант цвета — для текста этого цвета на кремовом фоне (читаемость).
function Theme.deep(color: Color3): Color3
	return darker(color, 0.42)
end

-- Светлый оттенок цвета — для подсвеченных карточек на кремовом фоне.
function Theme.tint(color: Color3, amount: number?): Color3
	return color:Lerp(C.card, amount or 0.72)
end

-- Цвет фона, на котором текст должен быть тёмным (кремовые и серые) — в отличие от «конфетных» цветов.
local function isNeutral(color: Color3): boolean
	return color == C.panelDark or color == C.gray or color == C.panel or color == C.card
end
Theme.isNeutral = isNeutral

function Theme.corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 14)
	c.Parent = parent
end

-- Контур; по умолчанию — тёмно-фиолетовый «мультяшный».
function Theme.stroke(parent: Instance, thickness: number?, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or Theme.STROKE
	s.Color = color or C.ink
	s.Transparency = 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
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

-- Обычный текст: тёмный на кремовом.
function Theme.label(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = Theme.FONT_FACE
	l.TextColor3 = C.ink
	l.TextSize = size
	l.Text = text
	l.Size = UDim2.fromScale(1, 1)
	for key, value in props or {} do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

-- Белый текст с толстым тёмным контуром (поверх мира и на цветных кнопках).
function Theme.outlinedLabel(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Theme.label(parent, text, size, props)
	if props == nil or props.FontFace == nil then
		l.FontFace = Theme.FONT_HEAVY
	end
	if props == nil or props.TextColor3 == nil then
		l.TextColor3 = C.white
	end
	local s = Instance.new("UIStroke")
	s.Name = "Outline"
	s.Thickness = math.max(1.5, size / 9)
	s.Color = C.ink
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = l
	return l
end

-- Панель: кремовый фон (или заданный цвет), толстый контур, скругление.
function Theme.panel(parent: Instance, color: Color3?, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color or C.panel
	f.BackgroundTransparency = Theme.PANEL_TRANSPARENCY
	f.BorderSizePixel = 0
	for key, value in props or {} do
		(f :: any)[key] = value
	end
	Theme.corner(f, 16)
	Theme.stroke(f)
	f.Parent = parent
	return f
end

local LIP = 5 -- высота тёмной «губы» под кнопкой

local function captionStyle(caption: TextLabel, color: Color3)
	local outline = caption:FindFirstChild("Outline") :: UIStroke?
	if isNeutral(color) then
		caption.TextColor3 = C.muted
		if outline then
			outline.Enabled = false
		end
	else
		caption.TextColor3 = C.white
		if outline then
			outline.Enabled = true
		end
	end
end

-- Кнопка-«желе»: цветной верх с бликом, тёмная губа снизу, контур; при нажатии верх проседает на губу.
function Theme.button(parent: Instance, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Text = ""
	for key, value in props or {} do
		(b :: any)[key] = value
	end

	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = darker(color, 0.3)
	lip.BorderSizePixel = 0
	lip.Size = UDim2.fromScale(1, 1)
	local lipRound = Instance.new("UICorner")
	lipRound.CornerRadius = UDim.new(0, 14)
	lipRound.Parent = lip
	Theme.stroke(lip)
	lip.Parent = b

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = color
	face.BorderSizePixel = 0
	face.Size = UDim2.new(1, 0, 1, -LIP)
	face.ZIndex = 2
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 14)
	round.Parent = face
	Theme.stroke(face)
	face.Parent = b

	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = C.white
	shine.BackgroundTransparency = 0.6
	shine.BorderSizePixel = 0
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.new(0.5, 0, 0, 4)
	shine.Size = UDim2.new(1, -14, 0.32, 0)
	shine.ZIndex = 3
	local shineRound = Instance.new("UICorner")
	shineRound.CornerRadius = UDim.new(0, 10)
	shineRound.Parent = shine
	shine.Parent = face

	local caption = Theme.outlinedLabel(face, text, 20, { Name = "Caption", TextScaled = true, ZIndex = 4 })
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.Parent = caption
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = caption
	captionStyle(caption, color)

	local pressed = TweenInfo.new(0.06)
	local released = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(face, pressed, { Position = UDim2.fromOffset(0, LIP - 1) }):Play()
	end)
	local function release()
		TweenService:Create(face, released, { Position = UDim2.fromOffset(0, 0) }):Play()
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(release)
	b.MouseEnter:Connect(function()
		TweenService:Create(face, TweenInfo.new(0.12), { Position = UDim2.fromOffset(0, -2) }):Play()
		Sfx.play("ui_hover")
	end)
	b.Activated:Connect(function()
		Sfx.play("ui_click")
	end)
	b.Parent = parent
	return b
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?)
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	if color then
		face.BackgroundColor3 = color
		local lip = b:FindFirstChild("Lip") :: Frame?
		if lip then
			lip.BackgroundColor3 = darker(color, 0.3)
		end
		captionStyle(caption, color)
	end
	if text then
		caption.Text = text
	end
end

-- Квадратная кнопка с крупной иконкой (эмодзи) и подписью снизу — для бокового меню.
function Theme.iconButton(parent: Instance, icon: string, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Theme.button(parent, "", color, props)
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	caption.Visible = false
	Theme.label(face, icon, 30, {
		Name = "Icon",
		Position = UDim2.fromOffset(0, 3),
		Size = UDim2.fromScale(1, 0.62),
		TextScaled = true,
		FontFace = Theme.FONT_FACE,
		ZIndex = 4,
	})
	local sub = Theme.outlinedLabel(face, text, 14, {
		Name = "Sub",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(1, -4, 0, 16),
		ZIndex = 4,
	})
	sub.TextScaled = true
	return b
end

-- Иконка-«желе» (историческое имя cube): округлое тело с бликом и контуром, в цвет вида/предмета.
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
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("C8C0D0"))
	shade.Parent = body
	Theme.stroke(body, math.max(1.5, size / 22))
	body.Parent = holder
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BorderSizePixel = 0
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.3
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
	local uiScale = instance:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	uiScale.Parent = instance
	uiScale.Scale = scale or 1.15
	TweenService:Create(uiScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Всплывающая надпись («+25»): поднимается и тает.
function Theme.floatText(parent: Instance, text: string, color: Color3, position: UDim2)
	local l = Theme.outlinedLabel(parent, text, 24, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(120, 30),
		TextColor3 = color,
		ZIndex = 20,
	})
	local outline = l:FindFirstChild("Outline") :: UIStroke
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l, info, { Position = position + UDim2.fromOffset(0, -36), TextTransparency = 1 }):Play()
	TweenService:Create(outline, info, { Transparency = 1 }):Play()
	task.delay(0.95, function()
		l:Destroy()
	end)
end

-- Масштаб всего экрана: телефоны получают крупнее относительно ширины, большие мониторы — не огромный UI.
function Theme.autoScale(gui: ScreenGui)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- дети поверх родителя (иначе надпись кнопки уходит под её фон)
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- не залезать под вырез и системные кнопки
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local camera = workspace.CurrentCamera
	local function update()
		local viewport = camera.ViewportSize
		local short = math.min(viewport.X, viewport.Y)
		uiScale.Scale = math.clamp(short / 680, 0.7, 1.25)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
end

-- Открытие окна: из чуть меньшего размера с пружинкой.
function Theme.openWindow(window: GuiObject)
	window.Visible = true
	Theme.pop(window, 0.82)
end

-- Окно по центру: кремовое тело, цветная лента-заголовок с белым названием, красный круглый крестик.
-- Возвращает (окно, тело, шапка).
function Theme.window(parent: Instance, title: string, accent: Color3, onClose: () -> ()): (Frame, Frame, Frame)
	local window = Theme.panel(parent, C.panel, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.92, 0.82),
		Visible = false,
	})
	local windowRound = window:FindFirstChildOfClass("UICorner") :: UICorner
	windowRound.CornerRadius = UDim.new(0, 22)
	local windowStroke = window:FindFirstChildOfClass("UIStroke") :: UIStroke
	windowStroke.Thickness = 3.5
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(760, 540)
	limit.Parent = window
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		Sfx.play(if window.Visible then "ui_open" else "ui_close")
	end)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundColor3 = accent
	header.BorderSizePixel = 0
	header.Size = UDim2.new(1, 0, 0, 58)
	local headerRound = Instance.new("UICorner")
	headerRound.CornerRadius = UDim.new(0, 22)
	headerRound.Parent = header
	header.Parent = window
	-- Нижняя часть ленты — прямая (скругление только сверху) + тёмная линия-шов.
	local square = Instance.new("Frame")
	square.Name = "Square"
	square.BackgroundColor3 = accent
	square.BorderSizePixel = 0
	square.Position = UDim2.new(0, 0, 1, -22)
	square.Size = UDim2.new(1, 0, 0, 22)
	square.Parent = header
	local seam = Instance.new("Frame")
	seam.Name = "Seam"
	seam.BackgroundColor3 = C.ink
	seam.BorderSizePixel = 0
	seam.Position = UDim2.fromScale(0, 1)
	seam.Size = UDim2.new(1, 0, 0, 3)
	seam.ZIndex = 2
	seam.Parent = header
	local headerShine = Instance.new("UIGradient")
	headerShine.Rotation = 90
	headerShine.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("DDDDDD"))
	headerShine.Parent = header

	Theme.outlinedLabel(header, title, 30, {
		Name = "Title",
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
	})

	local close = Theme.button(header, "X", C.red, {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
		ZIndex = 3,
	})
	close.Activated:Connect(onClose)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(16, 72)
	body.Size = UDim2.new(1, -32, 1, -86)
	body.Parent = window
	return window, body, header
end

return Theme
