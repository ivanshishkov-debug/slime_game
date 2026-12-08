--!strict
--[[
	Theme — единый яркий «блочный» стиль UI: сочные плашки с тёмной обводкой, объёмные кнопки (нижняя тень),
	иконки-кубики, шрифт FredokaOne. Все экраны строятся через эти функции.
]]

local TweenService = game:GetService("TweenService")

local Theme = {}

Theme.FONT = Enum.Font.FredokaOne
Theme.COLORS = table.freeze({
	ink = Color3.fromHex("2B2140"), -- обводка и тёмный текст
	panel = Color3.fromHex("FFF7E6"),
	panelDark = Color3.fromHex("F1E2C2"),
	white = Color3.new(1, 1, 1),
	yellow = Color3.fromHex("FFD23F"),
	green = Color3.fromHex("5BD65B"),
	blue = Color3.fromHex("3E9BFF"),
	pink = Color3.fromHex("FF6FA8"),
	purple = Color3.fromHex("A06BFF"),
	red = Color3.fromHex("FF5A4E"),
	gray = Color3.fromHex("BDB3A3"),
	slot = Color3.fromHex("FFFDF6"),
})
Theme.STROKE = 3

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

function Theme.stroke(parent: Instance, thickness: number?, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or Theme.STROKE
	s.Color = color or Theme.COLORS.ink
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

-- Текст с тёмным контуром (читается на любом фоне).
function Theme.label(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Theme.FONT
	l.TextColor3 = Theme.COLORS.ink
	l.TextSize = size
	l.Text = text
	l.Size = UDim2.fromScale(1, 1)
	for key, value in props or {} do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

function Theme.outlinedLabel(parent: Instance, text: string, size: number, props: { [string]: any }?): TextLabel
	local l = Theme.label(parent, text, size, props)
	l.TextColor3 = Theme.COLORS.white
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = Theme.COLORS.ink
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = l
	return l
end

-- Плашка: фон + обводка + скругление.
function Theme.panel(parent: Instance, color: Color3?, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color or Theme.COLORS.panel
	f.BorderSizePixel = 0
	for key, value in props or {} do
		(f :: any)[key] = value
	end
	Theme.corner(f, 14)
	Theme.stroke(f)
	f.Parent = parent
	return f
end

-- Объёмная кнопка: верхняя плашка над тёмной «подложкой»; при нажатии проседает.
function Theme.button(parent: Instance, text: string, color: Color3, props: { [string]: any }?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundColor3 = darker(color, 0.3)
	b.BorderSizePixel = 0
	b.Text = ""
	for key, value in props or {} do
		(b :: any)[key] = value
	end
	Theme.corner(b, 12)
	Theme.stroke(b)
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = color
	face.BorderSizePixel = 0
	face.Size = UDim2.new(1, 0, 1, -5)
	Theme.corner(face, 12)
	face.Parent = b
	local caption = Theme.outlinedLabel(face, text, 18, { Name = "Caption", TextScaled = true })
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.Parent = caption
	Theme.padding(face, 4)
	b.MouseButton1Down:Connect(function()
		face.Position = UDim2.fromOffset(0, 3)
	end)
	local function release()
		face.Position = UDim2.fromOffset(0, 0)
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(release)
	b.Parent = parent
	return b
end

function Theme.setButton(b: TextButton, text: string?, color: Color3?)
	local face = b:FindFirstChild("Face") :: Frame
	if color then
		face.BackgroundColor3 = color
		b.BackgroundColor3 = darker(color, 0.3)
	end
	if text then
		(face:FindFirstChild("Caption") :: TextLabel).Text = text
	end
end

-- Иконка-кубик: изометрический «блок» из трёх граней (верх светлее, бока темнее).
function Theme.cube(parent: Instance, color: Color3, size: number): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	local front = Instance.new("Frame")
	front.BorderSizePixel = 0
	front.BackgroundColor3 = color
	front.Position = UDim2.fromScale(0.12, 0.3)
	front.Size = UDim2.fromScale(0.76, 0.62)
	Theme.corner(front, 4)
	Theme.stroke(front, 2)
	front.Parent = holder
	local top = Instance.new("Frame")
	top.BorderSizePixel = 0
	top.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35)
	top.Position = UDim2.fromScale(0.12, 0.1)
	top.Size = UDim2.fromScale(0.76, 0.26)
	Theme.corner(top, 4)
	Theme.stroke(top, 2)
	top.Parent = holder
	local shade = Instance.new("Frame")
	shade.BorderSizePixel = 0
	shade.BackgroundColor3 = darker(color, 0.25)
	shade.Position = UDim2.fromScale(0.12, 0.74)
	shade.Size = UDim2.fromScale(0.76, 0.18)
	shade.ZIndex = 2
	shade.Parent = holder
	Theme.corner(shade, 4)
	holder.Parent = parent
	return holder
end

-- «Пружинка»: короткое увеличение и возврат (покупка, новый предмет).
function Theme.pop(instance: GuiObject, scale: number?)
	local uiScale = instance:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	uiScale.Parent = instance
	uiScale.Scale = scale or 1.15
	TweenService:Create(uiScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Масштаб всего экрана: телефоны получают крупнее относительно ширины, большие мониторы — не огромный UI.
function Theme.autoScale(gui: ScreenGui)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- дети поверх родителя (иначе надпись кнопки уходит под её фон)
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

-- Окно по центру: цветная шапка с заголовком и крестиком, тело для содержимого. Возвращает (окно, тело, шапка).
function Theme.window(parent: Instance, title: string, accent: Color3, onClose: () -> ()): (Frame, Frame, Frame)
	local window = Theme.panel(parent, Theme.COLORS.panel, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.92, 0.82),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(760, 540)
	limit.Parent = window

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundColor3 = accent
	header.BorderSizePixel = 0
	header.Size = UDim2.new(1, 0, 0, 52)
	Theme.corner(header, 14)
	header.Parent = window
	-- Нижняя половина шапки без скругления — стык с телом окна ровный.
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = accent
	fill.BorderSizePixel = 0
	fill.Position = UDim2.fromScale(0, 0.5)
	fill.Size = UDim2.fromScale(1, 0.5)
	fill.Parent = header
	Theme.outlinedLabel(header, title, 30, { ZIndex = 2 })

	local close = Theme.button(header, "X", Theme.COLORS.red, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
		ZIndex = 3,
	})
	close.Activated:Connect(onClose)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(12, 62)
	body.Size = UDim2.new(1, -24, 1, -74)
	body.Parent = window
	return window, body, header
end

return Theme
