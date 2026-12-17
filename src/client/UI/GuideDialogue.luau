--!strict
--[[
	GuideDialogue — окно гида вверху экрана, под счётчиком Sparks. Два вида:
	  реплики  — портрет, название шага, полоса пути, печатающийся текст, Next, X и Skip;
	  задание  — плашка: шаг, что сделать, полоса пути (нажать — повторить реплику).
	  GuideDialogue.build({ onSkip, onRepeat })
	  GuideDialogue.setStep(title, index, total) / setStep(nil) -- разговор вне обучения
	  GuideDialogue.say(lines, onDone?)     -- реплики по очереди; onDone — после последней
	  GuideDialogue.task(text | nil, progress?, ratio?) -- ratio 0..1 — доля нынешнего шага
	  GuideDialogue.advance() / .finish() / .busy() / .hide() / .step(dt)
	Окно ничего не блокирует: реплика сама сменится через время чтения, T / D-pad вниз / касание — сразу,
	X — закрыть разговор и перейти к заданию. Нижний край окна — атрибут игрока TourBottom: по нему HUD
	прячет карточку цели и сдвигает уведомления.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local GuidePuppet = require(script.Parent.GuidePuppet)
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local C = Theme.COLORS
local CHARS_PER_SECOND = 38
local GUIDE_YELLOW = Color3.fromHex("FFD34D")

export type Line = { text: string, mood: string }

local GuideDialogue = {}

local gui: ScreenGui
local box: Frame
local boxScale: UIScale
local text: TextLabel
local nextButton: TextButton
local nextKey: TextLabel
local skipButton: TextButton
local titleLabel: TextLabel
local stepLabel: TextLabel
local pathFill: Frame
local pathTrack: Frame
local puppet: GuidePuppet.Puppet
local card: TextButton
local cardText: TextLabel
local cardStep: TextLabel
local cardFill: Frame
local cardPuppet: GuidePuppet.Puppet
local handlers: { onSkip: () -> (), onRepeat: () -> () }

local queue: { Line } = {}
local index = 0
local shown = 0 -- напечатано символов
local total = 0
local holdUntil = 0
local finished: (() -> ())? = nil
local lastBlip = 0
local visible = false
local stepIndex, stepTotal = 0, 0

local TOP = 62
local TEXT_X = 132
local TASK_HEIGHT = 50

local KEYS = {
	Mouse = { move = "WASD", look = "Holding the right mouse button", run = "Shift", jump = "Space", capture = "the left mouse button", release = "G", bag = "Q", talk = "T" },
	Gamepad = { move = "Left stick", look = "The right stick", run = "L3", jump = "A", capture = "R2", release = "L2", bag = "D-pad up", talk = "D-pad down" },
	Touch = { move = "The left thumb pad", look = "A finger on the right side", run = "the sneaker button", jump = "the arrow", capture = "the green vacuum button", release = "the purple button", bag = "The round slot", talk = "Tap" },
}

local function device(): string
	local preferred = UserInputService.PreferredInput
	return if preferred == Enum.PreferredInput.Touch then "Touch" elseif preferred == Enum.PreferredInput.Gamepad then "Gamepad" else "Mouse"
end

-- Подставляет кнопки нынешнего устройства и ставит заглавную букву в начале предложения.
local function localize(raw: string): string
	local keys = (KEYS :: any)[device()]
	local result = string.gsub(raw, "{(%a+)}", function(key)
		return keys[key] or key
	end)
	result = string.gsub(result, "([%.%?!] )(%l)", function(a, b)
		return a .. string.upper(b)
	end)
	return (string.gsub(result, "^%l", string.upper))
end

local function portrait(parent: Instance, props: { [string]: any }, size: number): (ViewportFrame, GuidePuppet.Puppet)
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromHex("C9BFB0")
	viewport.LightColor = Color3.fromHex("FFF6E8")
	viewport.LightDirection = Vector3.new(-0.5, -1, 0.8)
	for key, value in props do
		(viewport :: any)[key] = value
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 28
	camera.CFrame = CFrame.lookAt(Vector3.new(0.35, 0.95, -3.5) * size, Vector3.new(0, 0.6, 0) * size)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	return viewport, GuidePuppet.new(viewport, size)
end

local function publish()
	local player = Players.LocalPlayer
	local bottom = 0
	if gui.Enabled then
		bottom = if visible then TOP + box.Size.Y.Offset elseif card.Visible then TOP + TASK_HEIGHT else 0
	end
	player:SetAttribute("TourBottom", bottom)
	player:SetAttribute("TourSpeaking", gui.Enabled and visible)
end

local function layout()
	local compact = Theme.isCompact()
	box.Size = if compact then UDim2.fromOffset(500, 126) else UDim2.fromOffset(620, 140)
	text.TextSize = if compact then 17 else 19
	publish()
end

-- Полоса пути: сколько обучения пройдено, с учётом доли нынешнего шага.
local function fillPath(ratio: number)
	local k = if stepTotal > 0 then math.clamp((stepIndex - 1 + ratio) / stepTotal, 0, 1) else 0
	for _, fill in { pathFill, cardFill } do
		if math.abs(fill.Size.X.Scale - k) > 0.001 then
			TweenService:Create(fill, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(k, 1) }):Play()
		end
	end
end

function GuideDialogue.setStep(title: string?, at: number?, count: number?)
	stepIndex, stepTotal = at or 0, count or 0
	local touring = title ~= nil
	titleLabel.Text = title or "Button"
	stepLabel.Text = if touring then `{stepIndex} / {stepTotal}` else ""
	cardStep.Text = if touring then `{title} · {stepIndex}/{stepTotal}` else ""
	pathTrack.Visible = touring
	skipButton.Visible = touring
	fillPath(0)
end

local function begin(line: Line)
	local content = localize(line.text)
	text.Text = content
	text.MaxVisibleGraphemes = 0
	shown = 0
	total = utf8.len(content) or #content
	puppet.mood = line.mood
	puppet.talking = true
	if line.mood == "joy" or line.mood == "surprised" then
		puppet:hop(0.35)
	end
	nextButton.Visible = false
end

local function setVisible(on: boolean)
	if visible == on then
		return
	end
	visible = on
	box.Visible = true
	publish()
	if on then
		layout()
		boxScale.Scale = 0.7
		TweenService:Create(boxScale, TweenInfo.new(if Theme.motion then 0.35 else 0, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		AudioManager.play("ui_open", nil, 1.3)
	else
		TweenService:Create(boxScale, TweenInfo.new(if Theme.motion then 0.18 else 0, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.2, function()
			if not visible then
				box.Visible = false
			end
		end)
	end
end

function GuideDialogue.say(lines: { Line }, onDone: (() -> ())?)
	queue = lines
	index = 1
	finished = onDone
	card.Visible = false
	setVisible(true)
	begin(lines[1])
end

function GuideDialogue.busy(): boolean
	return visible
end

function GuideDialogue.mood(): string
	return puppet.mood
end

function GuideDialogue.talking(): boolean
	return visible and puppet.talking
end

function GuideDialogue.hide()
	finished = nil
	puppet.talking = false
	setVisible(false)
	card.Visible = false
	publish()
end

-- X: разговор закрыт, задание шага остаётся.
function GuideDialogue.finish()
	if not visible then
		return
	end
	index = #queue
	shown = total
	GuideDialogue.advance()
end

-- Касание: допечатать текст, а если он уже весь — следующая реплика.
function GuideDialogue.advance()
	if not visible then
		return
	end
	if shown < total then
		shown = total
		text.MaxVisibleGraphemes = -1
		return
	end
	AudioManager.play("ui_tab", nil, 1.2)
	if index < #queue then
		index += 1
		begin(queue[index])
		return
	end
	puppet.talking = false
	setVisible(false)
	local done = finished
	finished = nil
	if done then
		done()
	end
end

function GuideDialogue.task(value: string?, progress: string?, ratio: number?)
	if value == nil or visible then
		if card.Visible then
			card.Visible = false
			publish()
		end
		return
	end
	fillPath(ratio or 0)
	local content = if progress then `{value}  {progress}` else value
	if not card.Visible then
		card.Visible = true
		Theme.pop(card, 0.8)
		publish()
	end
	if cardText.Text ~= content then
		cardText.Text = content
	end
end

function GuideDialogue.step(dt: number)
	if not gui.Enabled then
		return
	end
	if visible then
		puppet:step(CFrame.Angles(0, math.sin(os.clock() * 0.7) * 0.12, 0), dt)
		if shown < total then
			shown = math.min(shown + dt * CHARS_PER_SECOND, total)
			text.MaxVisibleGraphemes = math.floor(shown)
			-- Голосок: короткие писки в такт буквам, высота чуть гуляет.
			if os.clock() - lastBlip > 0.085 then
				lastBlip = os.clock()
				AudioManager.play("guide_talk", nil, 0.95 + math.random() * 0.25)
			end
		elseif puppet.talking then
			puppet.talking = false
			text.MaxVisibleGraphemes = -1
			nextButton.Visible = true
			nextKey.Text = (KEYS :: any)[device()].talk
			holdUntil = os.clock() + 2.2 + total * 0.045
		elseif os.clock() > holdUntil then
			GuideDialogue.advance() -- дал время прочитать и пошёл дальше сам
		end
	elseif card.Visible then
		cardPuppet:step(CFrame.identity, dt)
	end
end

function GuideDialogue.build(callbacks: { onSkip: () -> (), onRepeat: () -> () })
	handlers = callbacks
	gui = Instance.new("ScreenGui")
	gui.Name = "GuideDialogue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9 -- над HUD, под окнами
	Theme.autoScale(gui)

	box = Theme.panel(gui, C.panel, {
		Name = "Dialogue",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP),
		Visible = false,
	})
	boxScale = Instance.new("UIScale")
	boxScale.Parent = box
	local touch = Instance.new("TextButton") -- вся карточка — кнопка «дальше»
	touch.Name = "Tap"
	touch.BackgroundTransparency = 1
	touch.Text = ""
	touch.Size = UDim2.fromScale(1, 1)
	touch.Selectable = false
	touch.Activated:Connect(GuideDialogue.advance)
	touch.Parent = box

	local disc = Instance.new("Frame")
	disc.Name = "PortraitBack"
	disc.BackgroundColor3 = Color3.fromHex("BFE9FF")
	disc.BorderSizePixel = 0
	disc.AnchorPoint = Vector2.new(0, 0.5)
	disc.Position = UDim2.new(0, -14, 0.5, 2)
	disc.Size = UDim2.fromOffset(130, 130)
	disc.ZIndex = 3
	Theme.corner(disc, 65)
	Theme.stroke(disc, 4)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.fromHex("E9FAFF"), Color3.fromHex("9AD6F5"))
	shade.Parent = disc
	disc.Parent = box
	local _, live = portrait(disc, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(164, 164), ZIndex = 4 }, 2)
	puppet = live

	local tag = Instance.new("Frame")
	tag.Name = "Name"
	tag.BackgroundColor3 = GUIDE_YELLOW
	tag.BorderSizePixel = 0
	tag.AnchorPoint = Vector2.new(0.5, 0.5)
	tag.Position = UDim2.new(0.5, 0, 1, -2)
	tag.Size = UDim2.fromOffset(84, 24)
	tag.Rotation = -2
	tag.ZIndex = 6
	Theme.corner(tag, 10)
	Theme.stroke(tag, 3)
	Theme.label(tag, "Button", 15, { FontFace = Theme.FONT_HEAVY, ZIndex = 7 })
	tag.Parent = disc

	titleLabel = Theme.label(box, "", 19, {
		Name = "Title",
		Position = UDim2.fromOffset(TEXT_X, 8),
		Size = UDim2.new(1, -TEXT_X - 110, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.FONT_HEAVY,
		ZIndex = 3,
	})
	stepLabel = Theme.label(box, "", 14, {
		Name = "Step",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -48, 0, 10),
		Size = UDim2.fromOffset(60, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
		FontFace = Theme.FONT_BODY_HEAVY,
		ZIndex = 3,
	})
	local close = Theme.button(box, "X", C.red, {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(32, 30),
		ZIndex = 6,
	})
	close.Activated:Connect(GuideDialogue.finish)
	local function bar(parent: Instance, props: { [string]: any }): (Frame, Frame)
		local track = Instance.new("Frame")
		track.Name = "Path"
		track.BackgroundColor3 = C.panelDark
		track.BorderSizePixel = 0
		track.ZIndex = 3
		for key, value in props do
			(track :: any)[key] = value
		end
		Theme.corner(track, 3)
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BackgroundColor3 = C.green
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(0, 1)
		fill.ZIndex = 4
		Theme.corner(fill, 3)
		fill.Parent = track
		track.Parent = parent
		return track, fill
	end
	pathTrack, pathFill = bar(box, { Position = UDim2.fromOffset(TEXT_X, 35), Size = UDim2.new(1, -TEXT_X - 48, 0, 6) })

	text = Theme.label(box, "", 19, {
		Name = "Line",
		Position = UDim2.fromOffset(TEXT_X, 46),
		Size = UDim2.new(1, -TEXT_X - 18, 1, -82),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		FontFace = Theme.FONT_BODY_HEAVY,
		ZIndex = 3,
	})

	nextButton = Theme.button(box, "Next", C.green, {
		Name = "Next",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -7),
		Size = UDim2.fromOffset(92, 32),
		ZIndex = 5,
		Visible = false,
	})
	nextButton.Activated:Connect(GuideDialogue.advance)
	nextKey = Theme.label(box, "", 13, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -110, 1, -14),
		Size = UDim2.fromOffset(110, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
		ZIndex = 3,
	})
	skipButton = Instance.new("TextButton")
	skipButton.Name = "Skip"
	skipButton.BackgroundTransparency = 1
	skipButton.AnchorPoint = Vector2.new(0, 1)
	skipButton.Position = UDim2.new(0, TEXT_X, 1, -4)
	skipButton.Size = UDim2.fromOffset(110, 34)
	skipButton.Text = "Skip the tour"
	skipButton.TextXAlignment = Enum.TextXAlignment.Left
	skipButton.TextColor3 = C.muted
	skipButton.TextSize = 14
	skipButton.FontFace = Theme.FONT_FACE
	skipButton.ZIndex = 5
	skipButton.Activated:Connect(function()
		handlers.onSkip()
	end)
	skipButton.Parent = box

	-- Плашка задания на месте карточки цели HUD.
	card = Instance.new("TextButton")
	card.Name = "Task"
	card.Text = ""
	card.AutoButtonColor = false
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 14, 0, TOP)
	card.AutomaticSize = Enum.AutomaticSize.X
	card.Size = UDim2.fromOffset(0, TASK_HEIGHT)
	card.BackgroundColor3 = C.panel
	card.BorderSizePixel = 0
	card.Visible = false
	Theme.corner(card, 18)
	Theme.stroke(card, 3)
	local column = Instance.new("Frame")
	column.Name = "Column"
	column.BackgroundTransparency = 1
	column.AutomaticSize = Enum.AutomaticSize.X
	column.Size = UDim2.fromScale(0, 1)
	local rows = Instance.new("UIListLayout")
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = column
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 40)
	pad.PaddingRight = UDim.new(0, 18)
	pad.PaddingTop = UDim.new(0, 4)
	pad.Parent = column
	cardStep = Theme.label(column, "", 12, { LayoutOrder = 1, Size = UDim2.fromOffset(0, 14), AutomaticSize = Enum.AutomaticSize.X, TextColor3 = C.muted, FontFace = Theme.FONT_BODY_HEAVY })
	cardText = Theme.label(column, "", 17, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, FontFace = Theme.FONT_BODY_HEAVY })
	column.Parent = card
	local _, small = portrait(card, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 4, 0.5, -4), Size = UDim2.fromOffset(74, 74) }, 2)
	cardPuppet = small
	local _, cardBar = bar(card, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 40, 1, -5), Size = UDim2.new(1, -58, 0, 4) })
	cardFill = cardBar
	card.Activated:Connect(function()
		handlers.onRepeat()
	end)
	card.Parent = gui

	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	layout()
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Спрятать всё целиком (главное меню, окна, бой): реплика продолжится с того же места.
function GuideDialogue.setEnabled(on: boolean)
	if gui.Enabled ~= on then
		gui.Enabled = on
		publish()
		if on then
			holdUntil = math.max(holdUntil, os.clock() + 2)
		end
	end
end

return GuideDialogue
