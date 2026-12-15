--!strict
--[[
	Widgets — общие элементы интерфейса поверх Theme (единый стиль, отклик, звук):
	  openWindow(window) / closeWindow(window, onDone?) — появление/исчезновение со «вспышкой» и звуком;
	  tabs(parent, names, onSelect, colors?) -> { select(name), buttons }
	  slider(parent, label, def, value, onChange)    — перетаскивание/клик/тач, шаг, подпись значения;
	  toggle(parent, label, value, onChange)
	  choice(parent, label, options, value, onChange) — кнопки-варианты;
	  chip(parent, text, color, selected, onClick) -> TextButton — фильтр;
	  rarityTag(parent, rarity, props) -> Frame
	  empty(parent, text) — понятное пустое состояние; loading(parent) -> Frame (крутится, пока не уничтожат);
	  row(parent, height, order) -> Frame — строка формы.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Rarity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarity"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local C = Theme.COLORS
local Widgets = {}

function Widgets.openWindow(window: GuiObject)
	window.Visible = true -- звук открытия — в Theme.window (по Visible)
	if Theme.motion then
		local scale = window:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scale.Parent = window
		scale.Scale = 0.92
		TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

function Widgets.closeWindow(window: GuiObject, onDone: (() -> ())?)
	local scale = window:FindFirstChildOfClass("UIScale")
	if Theme.motion and scale then
		local tween = TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.94 })
		tween:Play()
		tween.Completed:Once(function()
			window.Visible = false
			scale.Scale = 1
			if onDone then
				onDone()
			end
		end)
	else
		window.Visible = false
		if onDone then
			onDone()
		end
	end
end

function Widgets.tabs(parent: Instance, names: { string }, onSelect: (string) -> (), colors: { [string]: Color3 }?)
	local row = Instance.new("Frame")
	row.Name = "Tabs"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 40)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	row.Parent = parent
	local buttons: { [string]: TextButton } = {}
	local current = ""
	local api = { buttons = buttons, row = row }
	function api.select(name: string)
		current = name
		for key, b in buttons do
			Theme.setButton(b, nil, if key == current then (colors and colors[key] or C.blue) else C.panelDark)
		end
		local chosen = buttons[name]
		if chosen then
			Theme.pop(chosen, 1.06)
		end
	end
	for order, name in names do
		local b = Theme.button(row, name, C.panelDark, { Name = name, LayoutOrder = order, Size = UDim2.new(1 / #names, -6, 1, 0) })
		b:SetAttribute("Sound", "ui_tab")
		b.Activated:Connect(function()
			if current ~= name then
				api.select(name)
				onSelect(name)
			end
		end)
		buttons[name] = b
	end
	return api
end

function Widgets.row(parent: Instance, height: number, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, height)
	f.LayoutOrder = order
	f.Parent = parent
	return f
end

local function label(parent: Instance, text: string, hint: string?)
	Theme.label(parent, text, 17, {
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(0.42, -6, 0, if hint then 24 else 40),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if hint then
		Theme.label(parent, hint, 12, {
			Position = UDim2.fromOffset(6, 22),
			Size = UDim2.new(0.42, -6, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.muted,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end
end

function Widgets.slider(parent: Instance, text: string, def: any, value: number, onChange: (number) -> (), order: number?)
	local row = Widgets.row(parent, 42, order or 0)
	label(row, text, def.hint)
	local track = Theme.panel(row, C.slot, { Position = UDim2.new(0.44, 0, 0.5, -6), Size = UDim2.new(0.42, 0, 0, 12) })
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = C.blue
	Theme.corner(fill, 6)
	fill.Parent = track
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(22, 22)
	knob.BackgroundColor3 = C.white
	knob.BorderSizePixel = 0
	Theme.corner(knob, 11)
	Theme.stroke(knob, 2, C.blue)
	knob.ZIndex = 3
	knob.Parent = track
	local valueLabel = Theme.label(row, "", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 0),
		Size = UDim2.fromScale(0.12, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local min, max, step = def.min, def.max, def.step or 0.01
	local function format(v: number): string
		if max <= 1 and min >= 0 then
			return `{math.floor(v * 100 + 0.5)}%`
		elseif step >= 1 then
			return tostring(math.floor(v + 0.5))
		end
		return string.format("%.2f", v)
	end
	local function show(v: number)
		local t = (v - min) / (max - min)
		fill.Size = UDim2.fromScale(t, 1)
		knob.Position = UDim2.fromScale(t, 0.5)
		valueLabel.Text = format(v)
	end
	show(value)
	local dragging = false
	local function setFrom(x: number)
		local t = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local v = min + t * (max - min)
		v = math.floor(v / step + 0.5) * step
		v = math.clamp(v, min, max)
		if v ~= value then
			value = v
			show(v)
			onChange(v)
		end
	end
	local hit = Instance.new("TextButton")
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Position = UDim2.fromOffset(-10, -12)
	hit.Size = UDim2.new(1, 20, 1, 24)
	hit.ZIndex = 4
	hit.Parent = track
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFrom(input.Position.X)
		end
	end)
	-- Слушатели ввода живут, пока жив ползунок: окно настроек пересоздаёт строки при каждой смене вкладки.
	local moved = UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFrom(input.Position.X)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			AudioManager.play("ui_tab")
		end
	end)
	row.Destroying:Connect(function()
		moved:Disconnect()
		ended:Disconnect()
	end)
	return row
end

function Widgets.toggle(parent: Instance, text: string, hint: string?, value: boolean, onChange: (boolean) -> (), order: number?)
	local row = Widgets.row(parent, 42, order or 0)
	label(row, text, hint)
	local b = Theme.button(row, if value then "On" else "Off", if value then C.green else C.panelDark, {
		Position = UDim2.new(0.44, 0, 0.5, -18),
		Size = UDim2.fromOffset(110, 36),
	})
	b.Activated:Connect(function()
		value = not value
		Theme.setButton(b, if value then "On" else "Off", if value then C.green else C.panelDark)
		onChange(value)
	end)
	return row
end

function Widgets.choice(parent: Instance, text: string, hint: string?, options: { string }, value: string, onChange: (string) -> (), order: number?)
	local row = Widgets.row(parent, 42, order or 0)
	label(row, text, hint)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.new(0.44, 0, 0.5, -18)
	holder.Size = UDim2.new(0.56, -4, 0, 36)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder
	holder.Parent = row
	local buttons: { [string]: TextButton } = {}
	for i, option in options do
		local b = Theme.button(holder, option, if option == value then C.blue else C.panelDark, {
			LayoutOrder = i,
			Size = UDim2.new(1 / #options, -6, 1, 0),
		})
		b.Activated:Connect(function()
			value = option
			for key, other in buttons do
				Theme.setButton(other, nil, if key == value then C.blue else C.panelDark)
			end
			onChange(option)
		end)
		buttons[option] = b
	end
	return row
end

function Widgets.chip(parent: Instance, text: string, color: Color3, selected: boolean, onClick: () -> ()): TextButton
	local b = Theme.button(parent, text, if selected then color else C.panelDark, { Size = UDim2.fromOffset(math.max(70, #text * 9 + 24), 32) })
	b:SetAttribute("Sound", "ui_tab")
	b.Activated:Connect(onClick)
	return b
end

function Widgets.rarityTag(parent: Instance, rarity: string, props: { [string]: any }?): Frame
	local def = Rarity.get(rarity)
	local tag = Theme.panel(parent, def.color, props)
	tag.Name = "RarityTag"
	Theme.label(tag, string.upper(def.displayName), 13, { Size = UDim2.fromScale(1, 1), TextColor3 = C.ink, FontFace = Theme.FONT_HEAVY })
	-- Legendary / Mythic: бегущий блик по плашке.
	if def.order >= 5 then
		local shine = Instance.new("UIGradient")
		shine.Color = ColorSequence.new(def.color, def.glow)
		shine.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0) })
		shine.Parent = tag
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function()
			if tag.Parent == nil then
				connection:Disconnect()
				return
			end
			shine.Offset = Vector2.new(math.sin(os.clock() * 2) * 0.5, 0)
		end)
	end
	return tag
end

function Widgets.empty(parent: Instance, text: string)
	Theme.label(parent, text, 18, {
		Name = "Empty",
		Size = UDim2.new(1, 0, 0, 80),
		TextColor3 = C.muted,
		TextWrapped = true,
	})
end

function Widgets.loading(parent: Instance): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Loading"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(44, 44)
	holder.ZIndex = 10
	local ring = Instance.new("Frame")
	ring.BackgroundTransparency = 1
	ring.Size = UDim2.fromScale(1, 1)
	ring.ZIndex = 10
	Theme.corner(ring, 22)
	local stroke = Theme.stroke(ring, 4, C.blue)
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 1), NumberSequenceKeypoint.new(1, 1) })
	gradient.Parent = stroke
	ring.Parent = holder
	holder.Parent = parent
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		if holder.Parent == nil then
			connection:Disconnect()
			return
		end
		gradient.Rotation = (gradient.Rotation + dt * 360) % 360
	end)
	return holder
end

return Widgets
