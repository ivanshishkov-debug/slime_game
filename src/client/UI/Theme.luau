--!strict
--[[
	Theme — UI v3 «Jelly Pop»: кремовые панели с толстым тёмно-фиолетовым контуром,
	объёмные «желейные» кнопки (цветной верх + тёмная «губа» снизу, при нажатии проседают),
	белый текст с контуром на цветном, тёмный текст на кремовом. Заголовки и цифры — FredokaOne,
	обычный текст — Nunito. Все экраны строятся через эти функции.
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))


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

-- Объём «желе»: сверху светлее, к низу — плотнее (градиент поверх цвета лица кнопки).
local function volumeGradient(face: Frame, color: Color3)
	local gradient = face:FindFirstChild("Volume") :: UIGradient? or Instance.new("UIGradient")
	gradient.Name = "Volume"
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color:Lerp(C.white, 0.28)),
		ColorSequenceKeypoint.new(0.55, color),
		ColorSequenceKeypoint.new(1, darker(color, 0.12)),
	})
	gradient.Parent = face
end
Theme.volumeGradient = volumeGradient

local HOVER_IN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

--[[
	Кнопка-«желе» (UI v3.1 — основа из ui-v3-jelly):
	  тень → тёмная губа → цветной верх с градиентом объёма, бликом и контуром → подпись.
	  Наведение: подъём на 2 px, масштаб 1.04, мягкое свечение контура и осветление, тихий звук (не на таче).
	  Нажатие: верх проседает на губу, масштаб 0.96; отпускание — пружинкой. Клик — звук (атрибут Sound меняет его).
	  Заблокированная (Theme.setEnabled(b, false)): серая, без реакции на наведение, звук «нельзя».
]]
function Theme.button(parent: Instance, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Text = ""
	b.Selectable = true
	for key, value in props or {} do
		(b :: any)[key] = value
	end
	local baseZ = b.ZIndex

	local bounce = Instance.new("UIScale")
	bounce.Name = "Bounce"
	bounce.Parent = b

	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = C.ink
	shadow.BackgroundTransparency = 0.82
	shadow.BorderSizePixel = 0
	shadow.Position = UDim2.fromOffset(0, 4)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.ZIndex = baseZ
	Theme.corner(shadow, 14)
	shadow.Parent = b

	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = darker(color, 0.3)
	lip.BorderSizePixel = 0
	lip.Size = UDim2.fromScale(1, 1)
	lip.ZIndex = baseZ
	Theme.corner(lip, 14)
	Theme.stroke(lip)
	lip.Parent = b

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	face.BorderSizePixel = 0
	face.Size = UDim2.new(1, 0, 1, -LIP)
	face.ZIndex = baseZ + 1
	Theme.corner(face, 14)
	local faceStroke = Theme.stroke(face)
	volumeGradient(face, color)
	face:SetAttribute("BaseColor", color)
	face.Parent = b

	-- Свечение при наведении: второй, светлый контур поверх основного.
	local glow = Instance.new("UIStroke")
	glow.Name = "Glow"
	glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	glow.Color = color:Lerp(C.white, 0.55)
	glow.Thickness = 0
	glow.Transparency = 1
	glow.Parent = lip

	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = C.white
	shine.BackgroundTransparency = 0.45
	shine.BorderSizePixel = 0
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.new(0.5, 0, 0, 4)
	shine.Size = UDim2.new(1, -14, 0.3, 0)
	shine.ZIndex = baseZ + 2
	Theme.corner(shine, 10)
	local shineFade = Instance.new("UIGradient")
	shineFade.Rotation = 90
	shineFade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 0.85) })
	shineFade.Parent = shine
	shine.Parent = face

	local caption = Theme.outlinedLabel(face, text, 20, { Name = "Caption", TextScaled = true, ZIndex = baseZ + 3 })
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

	local hovered = false
	local function enabled(): boolean
		return b:GetAttribute("Disabled") ~= true
	end
	local function rest()
		local motion = Theme.motion
		TweenService:Create(face, RELEASE, { Position = UDim2.fromOffset(0, if hovered and enabled() then -2 else 0) }):Play()
		TweenService:Create(bounce, if motion then RELEASE else HOVER_IN, { Scale = if hovered and enabled() and motion then 1.04 else 1 }):Play()
	end
	b.MouseEnter:Connect(function()
		hovered = true
		if not enabled() then
			return
		end
		rest()
		TweenService:Create(glow, HOVER_IN, { Thickness = 3, Transparency = 0.15 }):Play()
		TweenService:Create(faceStroke, HOVER_IN, { Transparency = 0.25 }):Play()
		if not UserInputService.TouchEnabled then
			AudioManager.play("ui_hover")
		end
	end)
	b.MouseLeave:Connect(function()
		hovered = false
		rest()
		TweenService:Create(glow, HOVER_IN, { Thickness = 0, Transparency = 1 }):Play()
		TweenService:Create(faceStroke, HOVER_IN, { Transparency = 0 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		if not enabled() then
			return
		end
		TweenService:Create(face, PRESS, { Position = UDim2.fromOffset(0, LIP - 1) }):Play()
		if Theme.motion then
			TweenService:Create(bounce, PRESS, { Scale = 0.96 }):Play()
		end
	end)
	b.MouseButton1Up:Connect(rest)
	b.Activated:Connect(function()
		if enabled() then
			AudioManager.play(b:GetAttribute("Sound") :: string? or "ui_click")
		else
			AudioManager.play("not_enough")
			Theme.shake(b)
		end
	end)
	b.Parent = parent
	return b
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?)
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	if color then
		face:SetAttribute("BaseColor", color)
		volumeGradient(face, color)
		local lip = b:FindFirstChild("Lip") :: Frame?
		if lip then
			lip.BackgroundColor3 = darker(color, 0.3)
			local glow = lip:FindFirstChild("Glow") :: UIStroke?
			if glow then
				glow.Color = color:Lerp(C.white, 0.55)
			end
		end
		captionStyle(caption, color)
	end
	if text then
		caption.Text = text
	end
end

-- Заблокированная кнопка: серая, без подсветки; клик — звук «нельзя» и лёгкое покачивание.
function Theme.setEnabled(b: TextButton, on: boolean)
	b:SetAttribute("Disabled", not on)
	local face = b:FindFirstChild("Face") :: Frame?
	if face == nil then
		return
	end
	local color = if on then (face:GetAttribute("BaseColor") :: Color3? or C.gray) else C.gray
	volumeGradient(face, color)
	local lip = b:FindFirstChild("Lip") :: Frame?
	if lip then
		lip.BackgroundColor3 = darker(color, 0.3)
	end
end

-- Покачивание «нельзя» (недоступное действие).
function Theme.shake(instance: GuiObject)
	if not Theme.motion then
		return
	end
	local rotation = instance.Rotation
	local info = TweenInfo.new(0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true)
	local tween = TweenService:Create(instance, info, { Rotation = rotation + 4 })
	tween:Play()
	tween.Completed:Once(function()
		instance.Rotation = rotation
	end)
end

-- Кнопка-плитка с иллюстрацией (UI/Icons) и подписью снизу — боковое меню HUD, главное меню.
-- icon — имя иллюстрации из Icons; неизвестное имя рисуется как текст (запасной вариант).
function Theme.iconButton(parent: Instance, icon: string, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Theme.button(parent, "", color, props)
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	caption.Visible = false
	local art = Instance.new("Frame")
	art.Name = "Icon"
	art.BackgroundTransparency = 1
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.new(0.5, 0, 0, 4)
	art.Size = UDim2.fromScale(0.78, 0.66)
	art.ZIndex = face.ZIndex + 2
	local square = Instance.new("UIAspectRatioConstraint")
	square.AspectRatio = 1
	square.Parent = art
	art.Parent = face
	local Icons = require(script.Parent:WaitForChild("Icons")) :: any
	local ImageAtlas = require(script.Parent:WaitForChild("ImageAtlas")) :: any
	local painted = ImageAtlas.has(icon)
	if painted then
		-- Нарисованная иллюстрация (PROMPT 04b): без плашки — крупная картинка и подпись с толстым контуром.
		for _, part in { b:FindFirstChild("Shadow"), face:FindFirstChild("Shine") } do
			if part then
				(part :: GuiObject).Visible = false
			end
		end
		local lip = b:FindFirstChild("Lip") :: Frame
		lip.BackgroundTransparency = 1
		for _, d in lip:GetChildren() do
			if d:IsA("UIStroke") and d.Name ~= "Glow" then
				d.Enabled = false
			end
		end
		face.BackgroundTransparency = 1
		for _, d in face:GetChildren() do
			if d:IsA("UIStroke") or d:IsA("UIGradient") then
				d.Enabled = false
			end
		end
		art.Position = UDim2.new(0.5, 0, 0, -4)
		art.Size = UDim2.fromScale(1.08, 0.86)
	end
	if not Icons.draw(art, icon) then
		Theme.label(art, icon, 30, { TextScaled = true, ZIndex = art.ZIndex })
	end
	-- «Дыхание» иллюстрации при наведении: лёгкий подъём и наклон.
	local artScale = Instance.new("UIScale")
	artScale.Parent = art
	b.MouseEnter:Connect(function()
		if b:GetAttribute("Disabled") ~= true and Theme.motion then
			TweenService:Create(artScale, RELEASE, { Scale = 1.1 }):Play()
			TweenService:Create(art, RELEASE, { Rotation = -6 }):Play()
		end
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(artScale, HOVER_IN, { Scale = 1 }):Play()
		TweenService:Create(art, HOVER_IN, { Rotation = 0 }):Play()
	end)
	local sub = Theme.outlinedLabel(face, text, 14, {
		Name = "Sub",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(1, -6, 0.26, 0),
		ZIndex = face.ZIndex + 3,
	})
	sub.TextScaled = true
	local subLimit = Instance.new("UITextSizeConstraint")
	subLimit.MaxTextSize = 16
	if painted then
		sub.Position = UDim2.new(0.5, 0, 1, 6)
		sub.Size = UDim2.fromScale(1.3, 0.3)
		subLimit.MaxTextSize = 19
		local outline = sub:FindFirstChildOfClass("UIStroke")
		if outline then
			outline.Thickness = 3
		end
	end
	subLimit.Parent = sub
	return b
end

-- Иконка предмета: нарисованная из атласа (UI/ImageAtlas), если есть; иначе «желе» в цвет предмета.
function Theme.itemIcon(parent: Instance, name: string?, color: Color3, size: number): Frame
	local ImageAtlas = require(script.Parent:WaitForChild("ImageAtlas")) :: any
	if name and ImageAtlas.has(name) then
		local holder = Instance.new("Frame")
		holder.Name = "ItemIcon"
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(size, size)
		holder.Parent = parent
		ImageAtlas.apply(holder, name)
		return holder
	end
	return Theme.cube(parent, color, size)
end

-- Картинка на кнопке Theme.button: "top" — сверху, подпись снизу (вкладки); "left" — слева от подписи.
function Theme.buttonArt(b: TextButton, art: string, size: number, layout: string?): Frame?
	local face = b:FindFirstChild("Face") :: Frame
	local caption = face:FindFirstChild("Caption") :: TextLabel
	local ImageAtlas = require(script.Parent:WaitForChild("ImageAtlas")) :: any
	if not ImageAtlas.has(art) then
		return nil
	end
	local icon = Theme.itemIcon(face, art, C.white, size)
	icon.Name = "ButtonArt"
	icon.ZIndex = caption.ZIndex
	for _, child in icon:GetChildren() do
		if child:IsA("GuiObject") then
			child.ZIndex = caption.ZIndex + 1
		end
	end
	local pad = caption:FindFirstChildOfClass("UIPadding") :: UIPadding
	if layout == "top" then
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, 3)
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.fromScale(0.5, 1)
		caption.Size = UDim2.new(1, 0, 1, -(size + 1))
		pad.PaddingTop = UDim.new(0, 0)
		pad.PaddingBottom = UDim.new(0, 4)
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
	else
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 4, 0.5, 0)
		pad.PaddingLeft = UDim.new(0, size + 6)
		pad.PaddingRight = UDim.new(0, 6)
	end
	return icon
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
	if not Theme.motion then
		return
	end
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

-- Телефон в альбомной ориентации: короткая сторона меньше COMPACT_SHORT — раскладка HUD и меню уплотняется.
local COMPACT_SHORT = 520
function Theme.isCompact(): boolean
	local viewport = workspace.CurrentCamera.ViewportSize
	return math.min(viewport.X, viewport.Y) < COMPACT_SHORT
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
		uiScale.Scale = math.clamp(short / 680, 0.7, 1.25) * Theme.userScale
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	table.insert(scalers, update)
	update()
end

-- Галочка из двух полосок: символа ✓ в шрифте интерфейса нет, вместо него видна пустота.
function Theme.tick(parent: Instance, size: number, color: Color3, props: { [string]: any }?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Tick"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(size, size)
	holder.ZIndex = 5
	for key, value in props or {} do
		(holder :: any)[key] = value
	end
	for _, bar in { { 0.28, 0.6, 0.42, 45 }, { 0.6, 0.48, 0.78, -50 } } do
		local stroke = Instance.new("Frame")
		stroke.BorderSizePixel = 0
		stroke.BackgroundColor3 = color
		stroke.AnchorPoint = Vector2.new(0.5, 0.5)
		stroke.Position = UDim2.fromScale(bar[1], bar[2])
		stroke.Size = UDim2.fromScale(bar[3], 0.18)
		stroke.Rotation = bar[4]
		stroke.ZIndex = holder.ZIndex
		Theme.corner(stroke, 3)
		stroke.Parent = holder
	end
	holder.Parent = parent
	return holder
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
		AudioManager.play(if window.Visible then "ui_open" else "ui_close")
		-- Геймпад: сразу выбрать элемент внутри окна, иначе по нему нечем перемещаться.
		if window.Visible then
			if string.find(UserInputService:GetLastInputType().Name, "Gamepad") then
				GuiService:Select(window)
			end
		elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(window) then
			GuiService.SelectedObject = nil
		end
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
