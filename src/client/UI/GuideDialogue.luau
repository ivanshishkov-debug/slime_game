--!strict
--[[
	GuideDialogue — окно реплик гида: живой портрет, имя, печатающийся текст, «дальше» и «пропустить».
	  GuideDialogue.build({ onSkip })
	  GuideDialogue.say(lines, onDone?)     -- реплики по очереди; onDone — после последней
	  GuideDialogue.task(text | nil, progress?) -- маленькая карточка задания с лицом гида (клик — повторить реплику)
	  GuideDialogue.advance() / .busy() / .hide() / .setSkippable(bool) / .step(dt)
	Окно ничего не блокирует: реплика сама сменится через время чтения, T / D-pad вниз / касание — сразу.
	На телефоне окно стоит между джойстиком и кнопками действий и не закрывает ни то, ни другое.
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
local puppet: GuidePuppet.Puppet
local card: TextButton
local cardText: TextLabel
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

local KEYS = {
	Mouse = { move = "WASD", run = "Shift", jump = "Space", capture = "the left mouse button", release = "the right mouse button", bag = "Q", talk = "T" },
	Gamepad = { move = "Left stick", run = "L3", jump = "A", capture = "R2", release = "L2", bag = "D-pad up", talk = "D-pad down" },
	Touch = { move = "The left thumb pad", run = "Sprint", jump = "the arrow", capture = "Catch", release = "Release", bag = "The round slot", talk = "Tap" },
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

local function layout()
	local compact = Theme.isCompact()
	box.Size = if compact then UDim2.fromOffset(470, 112) else UDim2.fromOffset(620, 128)
	box.Position = UDim2.new(0.5, 0, 1, if compact then -92 else -124)
	text.TextSize = if compact then 18 else 19
	card.Position = if compact then UDim2.new(0.5, 0, 0, 98) else UDim2.new(0.5, 0, 0, 112)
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

function GuideDialogue.task(value: string?, progress: string?)
	if value == nil or visible then
		card.Visible = false
		return
	end
	local content = if progress then `{value}  {progress}` else value
	if not card.Visible then
		card.Visible = true
		Theme.pop(card, 0.8)
	end
	if cardText.Text ~= content then
		cardText.Text = content
	end
end

function GuideDialogue.setSkippable(on: boolean)
	skipButton.Visible = on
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
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
	})
	boxScale = Instance.new("UIScale")
	boxScale.Parent = box
	local touch = Instance.new("TextButton") -- вся карточка — кнопка «дальше»
	touch.Name = "Tap"
	touch.BackgroundTransparency = 1
	touch.Text = ""
	touch.Size = UDim2.fromScale(1, 1)
	touch.Activated:Connect(GuideDialogue.advance)
	touch.Parent = box

	local disc = Instance.new("Frame")
	disc.Name = "PortraitBack"
	disc.BackgroundColor3 = Color3.fromHex("BFE9FF")
	disc.BorderSizePixel = 0
	disc.AnchorPoint = Vector2.new(0, 1)
	disc.Position = UDim2.new(0, -18, 1, 8)
	disc.Size = UDim2.fromOffset(134, 134)
	disc.ZIndex = 3
	Theme.corner(disc, 67)
	Theme.stroke(disc, 4)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.fromHex("E9FAFF"), Color3.fromHex("9AD6F5"))
	shade.Parent = disc
	disc.Parent = box
	local _, live = portrait(disc, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(170, 170), ZIndex = 4 }, 2)
	puppet = live

	local tag = Instance.new("Frame")
	tag.Name = "Name"
	tag.BackgroundColor3 = GUIDE_YELLOW
	tag.BorderSizePixel = 0
	tag.Position = UDim2.fromOffset(128, -16)
	tag.Size = UDim2.fromOffset(104, 32)
	tag.Rotation = -2
	tag.ZIndex = 3
	Theme.corner(tag, 12)
	Theme.stroke(tag, 3)
	Theme.label(tag, "Button", 19, { FontFace = Theme.FONT_HEAVY, ZIndex = 4 })
	tag.Parent = box

	text = Theme.label(box, "", 19, {
		Name = "Line",
		Position = UDim2.fromOffset(130, 20),
		Size = UDim2.new(1, -150, 1, -52),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		FontFace = Theme.FONT_BODY_HEAVY,
		ZIndex = 3,
	})

	nextButton = Theme.button(box, "Next", C.green, {
		Name = "Next",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -9),
		Size = UDim2.fromOffset(92, 32),
		ZIndex = 5,
		Visible = false,
	})
	nextButton.Activated:Connect(GuideDialogue.advance)
	nextKey = Theme.label(box, "", 13, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -112, 1, -16),
		Size = UDim2.fromOffset(110, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
		ZIndex = 3,
	})
	skipButton = Instance.new("TextButton")
	skipButton.Name = "Skip"
	skipButton.BackgroundTransparency = 1
	skipButton.AnchorPoint = Vector2.new(0, 1)
	skipButton.Position = UDim2.new(0, 126, 1, -6)
	skipButton.Size = UDim2.fromOffset(120, 34)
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

	-- Карточка задания под целью HUD.
	card = Instance.new("TextButton")
	card.Name = "Task"
	card.Text = ""
	card.AutoButtonColor = false
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.AutomaticSize = Enum.AutomaticSize.X
	card.Size = UDim2.fromOffset(0, 36)
	card.BackgroundColor3 = GUIDE_YELLOW
	card.BorderSizePixel = 0
	card.Visible = false
	Theme.corner(card, 18)
	Theme.stroke(card, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 46)
	pad.PaddingRight = UDim.new(0, 18)
	pad.Parent = card
	cardText = Theme.label(card, "", 16, { Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X, FontFace = Theme.FONT_BODY_HEAVY })
	local _, small = portrait(card, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, -23, 0.5, -4), Size = UDim2.fromOffset(58, 58) }, 2)
	cardPuppet = small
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
		if on then
			holdUntil = math.max(holdUntil, os.clock() + 2)
		end
	end
end

return GuideDialogue
