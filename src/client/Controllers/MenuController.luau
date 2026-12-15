--!strict
--[[
	MenuController — главное меню игры.
	При входе показывается поверх мира: камера медленно облетает хаб, фон размыт, играет тема меню.
	Слева — логотип и крупные кнопки: Play, Shop, Vacuums, Skins, Creatures, News (значок «новое»), Codes, Settings, Help.
	Справа — карточка свежей новости. Play — закрывает меню, возвращает камеру и музыку локации.
	Во время игры меню открывается кнопкой Menu в HUD или клавишей M (геймпад — кнопка Start).
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local News = require(Shared:WaitForChild("Config"):WaitForChild("News"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Menu"

local MenuController = {
	Name = "MenuController",
}

local gui: ScreenGui
local root: Frame
local newsBadge: Frame
local blur: BlurEffect
local open = false
local orbit: RBXScriptConnection? = nil
local savedCameraType: Enum.CameraType? = nil

-- Ленивые ссылки на окна (избегаем циклических require при загрузке контроллеров).
local function controller(name: string): any
	return require(script.Parent:WaitForChild(name)) :: any
end

local ENTRIES = {
	{ id = "Shop", label = "Shop", icon = "market", color = C.pink },
	{ id = "Vacuums", label = "Vacuums", icon = "vacuum", color = C.blue },
	{ id = "Skins", label = "Skins", icon = "skins", color = Color3.fromHex("FF9F5A") },
	{ id = "Creatures", label = "Creatures", icon = "slime", color = C.green },
	{ id = "News", label = "News", icon = "news", color = C.yellow },
	{ id = "Codes", label = "Codes", icon = "gift", color = C.red },
	{ id = "Settings", label = "Settings", icon = "settings", color = Color3.fromHex("8FA3C7") },
	{ id = "Help", label = "Help", icon = "help", color = C.purple },
}
local TILE = 96 -- плитка раздела
local GAP = 12
local COLUMN = TILE * 4 + GAP * 3 -- ширина центральной колонки

local function startOrbit()
	local camera = workspace.CurrentCamera
	savedCameraType = camera.CameraType
	camera.CameraType = Enum.CameraType.Scriptable
	local started = os.clock()
	orbit = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) * 0.05
		local position = Vector3.new(math.cos(t) * 120, 70, math.sin(t) * 120)
		camera.CFrame = CFrame.lookAt(position, Vector3.new(0, 8, 0))
	end)
end

local function stopOrbit()
	if orbit then
		orbit:Disconnect()
		orbit = nil
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = savedCameraType or Enum.CameraType.Custom
end

local function latestNews(): any
	return News[1]
end

local function refreshBadge()
	local data = DataController:Get()
	local latest = latestNews()
	newsBadge.Visible = data ~= nil and latest ~= nil and (data.newsSeen or 0) < latest.id
end

local function onEntry(id: string)
	if id == "Play" then
		MenuController:Close()
		return
	end
	MenuController:Close(true)
	if id == "Shop" then
		controller("ShopController"):Open()
	elseif id == "Vacuums" then
		controller("CollectionController"):Open("Vacuums")
	elseif id == "Skins" then
		controller("CollectionController"):Open("Skins")
	elseif id == "Creatures" then
		controller("MellowdexController"):Open()
	elseif id == "News" then
		controller("NewsController"):Open()
	elseif id == "Codes" then
		controller("CodesController"):Open()
	elseif id == "Settings" then
		controller("SettingsController"):Open()
	elseif id == "Help" then
		controller("NewsController"):OpenHelp()
	end
end

-- Элементы для анимации появления (по порядку).
local revealItems: { { target: GuiObject, scale: UIScale } } = {}

local function revealable(target: GuiObject): GuiObject
	local scale = target:FindFirstChild("Bounce") :: UIScale? or Instance.new("UIScale")
	scale.Parent = target
	table.insert(revealItems, { target = target, scale = scale })
	return target
end

--[[
	Композиция: всё главное — одной колонкой по центру экрана.
	  логотип (с покачиванием) → подпись → крупная Play → сетка 4×2 разделов с иллюстрациями;
	  второстепенное — по углам: свежая новость справа внизу, подсказка клавиши слева внизу.
	Колонка лежит на мягкой кремовой подложке, фон — размытый мир с затемнением к краям.
]]
local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "MainMenu"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	Theme.autoScale(gui)
	gui.ScreenInsets = Enum.ScreenInsets.None -- затемнение на весь экран, без светлой полосы под кнопками Roblox

	root = Instance.new("Frame")
	root.Name = "Shade"
	root.BackgroundColor3 = C.ink
	root.BackgroundTransparency = 0.7
	root.Size = UDim2.fromScale(1, 1)
	root.BorderSizePixel = 0
	-- Затемнение к краям: центр светлее, композиция «собирается» в середину.
	local vignette = Instance.new("UIGradient")
	vignette.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.65),
		NumberSequenceKeypoint.new(1, 0),
	})
	vignette.Parent = root
	root.Parent = gui

	local column = Instance.new("Frame")
	column.Name = "Column"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	column.Position = UDim2.fromScale(0.5, 0.5)
	column.Size = UDim2.fromOffset(COLUMN + 48, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	local columnLayout = Instance.new("UIListLayout")
	columnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	columnLayout.Padding = UDim.new(0, 14)
	columnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	columnLayout.Parent = column
	column.Parent = gui

	-- Логотип: крупная надпись в стиле «желе» (градиент мята → голубой, толстый контур, блик).
	local logo = Theme.outlinedLabel(column, "SlimeWorld", 72, {
		Name = "Logo",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(COLUMN + 48, 84),
		TextColor3 = C.white,
	})
	logo.FontFace = Theme.FONT_HEAVY
	local logoStroke = logo:FindFirstChild("Outline") :: UIStroke?
	if logoStroke then
		logoStroke.Thickness = 4
		logoStroke.Transparency = 0
	end
	local logoFill = Instance.new("UIGradient")
	logoFill.Rotation = 90
	logoFill.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("C9FFE8")),
		ColorSequenceKeypoint.new(0.5, Color3.fromHex("7FE8C8")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("5DB2FF")),
	})
	logoFill.Parent = logo
	revealable(logo)
	local tagline = Theme.outlinedLabel(column, "Catch · Ranch · Collect", 20, {
		Name = "Tagline",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(COLUMN, 24),
	})
	revealable(tagline)

	-- Подложка под кнопками.
	local card = Theme.panel(column, C.panel, {
		Name = "Card",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(COLUMN + 48, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.08,
	})
	local cardRound = card:FindFirstChildOfClass("UICorner") :: UICorner
	cardRound.CornerRadius = UDim.new(0, 28)
	local cardStroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	cardStroke.Thickness = 3.5
	Theme.padding(card, 24)
	local cardLayout = Instance.new("UIListLayout")
	cardLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cardLayout.Padding = UDim.new(0, GAP + 4)
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Parent = card

	local play = Theme.button(card, "PLAY", C.green, { Name = "Play", LayoutOrder = 1, Size = UDim2.fromOffset(COLUMN, 70) })
	local playCaption = (play:FindFirstChild("Face") :: Frame):FindFirstChild("Caption") :: TextLabel
	local playLimit = playCaption:FindFirstChildOfClass("UITextSizeConstraint")
	if playLimit then
		playLimit.MaxTextSize = 36
	end
	playCaption.FontFace = Theme.FONT_HEAVY
	play:SetAttribute("Sound", "ui_open")
	play.Activated:Connect(function()
		onEntry("Play")
	end)
	revealable(play)

	local grid = Instance.new("Frame")
	grid.Name = "Sections"
	grid.BackgroundTransparency = 1
	grid.LayoutOrder = 2
	grid.Size = UDim2.fromOffset(COLUMN, TILE * 2 + GAP)
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(TILE, TILE)
	gridLayout.CellPadding = UDim2.fromOffset(GAP, GAP)
	gridLayout.FillDirectionMaxCells = 4
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	grid.Parent = card
	for order, entry in ENTRIES do
		local b = Theme.iconButton(grid, entry.icon, entry.label, entry.color, { Name = entry.id, LayoutOrder = order })
		if entry.id == "News" then
			newsBadge = Theme.panel(b, C.red, { Name = "Badge", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -6), Size = UDim2.fromOffset(44, 20), ZIndex = 12 })
			local badgeRound = newsBadge:FindFirstChildOfClass("UICorner") :: UICorner
			badgeRound.CornerRadius = UDim.new(0.5, 0)
			Theme.outlinedLabel(newsBadge, "NEW", 12, { ZIndex = 13 })
		end
		b.Activated:Connect(function()
			onEntry(entry.id)
		end)
		revealable(b)
	end

	-- Свежая новость (справа внизу, второстепенно).
	local latest = latestNews()
	if latest then
		local newsCard = Theme.panel(gui, C.panel, {
			Name = "LatestNews",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -28, 1, -28),
			Size = UDim2.fromOffset(320, 132),
		})
		Theme.label(newsCard, `{string.upper(latest.category)} · {latest.date}`, 12, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 14), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.deep(C.pink) })
		Theme.label(newsCard, latest.title, 18, { Position = UDim2.fromOffset(14, 26), Size = UDim2.new(1, -28, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd })
		Theme.label(newsCard, latest.summary, 13, { Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -150, 0, 64), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
		local read = Theme.button(newsCard, "Read", C.yellow, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(110, 42) })
		read.Activated:Connect(function()
			onEntry("News")
		end)
		revealable(newsCard)
	end

	Theme.outlinedLabel(gui, if UserInputService.TouchEnabled then "" else "M — menu  ·  Esc — Roblox menu", 14, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 28, 1, -24),
		Size = UDim2.fromOffset(320, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- Логотип мягко покачивается, пока меню открыто (один твин с повтором, без покадрового кода).
	local sway = TweenService:Create(logo, TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 2 })
	logo.Rotation = -2
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if gui.Enabled and Theme.motion then
			sway:Play()
		else
			sway:Cancel()
		end
	end)

	-- Телефон: колонка меньше, без подписи и карточки новости (новости есть плиткой) — иначе они налезают на кнопки.
	local columnScale = Instance.new("UIScale")
	columnScale.Parent = column
	local function layout()
		local compact = Theme.isCompact()
		columnScale.Scale = if compact then 0.86 else 1
		tagline.Visible = not compact
		local newsCard = gui:FindFirstChild("LatestNews") :: GuiObject?
		if newsCard then
			newsCard.Visible = not compact
		end
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	layout()

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Появление: элементы «впрыгивают» по очереди сверху вниз.
local function reveal()
	for index, item in revealItems do
		if Theme.motion then
			item.scale.Scale = 0.01
			task.delay(0.04 + index * 0.035, function()
				TweenService:Create(item.scale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			end)
		else
			item.scale.Scale = 1
		end
	end
end

-- ===== «Чистый экран» меню: видны только карта (облёт камеры) и кнопки меню =====
-- Скрываем: свои ScreenGui (HUD, подсказки, окна), системные элементы Roblox (чат, список игроков, здоровье, эмоции),
-- подсказки взаимодействия, персонажа с пылесосом. При закрытии всё возвращается как было.
local CORE_TYPES = { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu }
local hiddenGuis: { [LayerCollector]: boolean } = {}
local coreState: { [Enum.CoreGuiType]: boolean } = {}
local hiddenParts: { [Instance]: number } = {}
local guiAddedConnection: RBXScriptConnection? = nil

local function hideGui(other: Instance)
	if other:IsA("LayerCollector") and other ~= gui and other.Enabled then
		hiddenGuis[other] = true
		other.Enabled = false
	end
end

local function hideCharacter()
	local character = Players.LocalPlayer.Character
	if character == nil then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			hiddenParts[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 1
		end
	end
end

local function enterClean()
	Players.LocalPlayer:SetAttribute("MenuOpen", true) -- метки-подсказки и прицел смотрят на этот флаг
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, other in playerGui:GetChildren() do
		hideGui(other)
	end
	-- Окна, созданные пока меню открыто (например, Daily при входе), тоже прячем до выхода.
	guiAddedConnection = playerGui.ChildAdded:Connect(hideGui)
	for _, coreType in CORE_TYPES do
		coreState[coreType] = StarterGui:GetCoreGuiEnabled(coreType)
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, false)
	end
	ProximityPromptService.Enabled = false
	hideCharacter()
end

local function leaveClean()
	Players.LocalPlayer:SetAttribute("MenuOpen", nil)
	if guiAddedConnection then
		guiAddedConnection:Disconnect()
		guiAddedConnection = nil
	end
	for other in hiddenGuis do
		if other.Parent then
			other.Enabled = true
		end
	end
	table.clear(hiddenGuis)
	for coreType, wasEnabled in coreState do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, wasEnabled)
	end
	table.clear(coreState)
	ProximityPromptService.Enabled = true
	for part, value in hiddenParts do
		if part.Parent then
			(part :: any).LocalTransparencyModifier = value
		end
	end
	table.clear(hiddenParts)
end

-- intro = true при входе в игру: облёт камеры.
function MenuController.Open(_self, _intro: boolean?)
	if open then
		return
	end
	open = true
	gui.Enabled = true
	refreshBadge()
	reveal()
	root.BackgroundTransparency = 1
	TweenService:Create(root, TweenInfo.new(0.35), { BackgroundTransparency = 0.7 }):Play()
	blur.Enabled = true
	TweenService:Create(blur, TweenInfo.new(0.35), { Size = 6 }):Play()
	AimController:PushCursorUnlock(UNLOCK_REASON)
	AudioManager.pushMusic("menu")
	AudioManager.play("ui_open")
	enterClean()
	startOrbit() -- фон меню — всегда облёт карты (и при входе, и по M)
end

-- keepBlur = true: переход в подменю (окно поверх), музыку меню не трогаем до закрытия окна.
function MenuController.Close(_self, toWindow: boolean?)
	if not open then
		return
	end
	open = false
	gui.Enabled = false
	stopOrbit()
	leaveClean()
	TweenService:Create(blur, TweenInfo.new(0.25), { Size = 0 }):Play()
	task.delay(0.26, function()
		if not open then
			blur.Enabled = false
		end
	end)
	AimController:PopCursorUnlock(UNLOCK_REASON)
	AudioManager.popMusic("menu")
	if not toWindow then
		AudioManager.play("ui_close")
	end
end

function MenuController.Toggle(_self)
	if open then
		MenuController:Close()
	else
		MenuController:Open()
	end
end

function MenuController.IsOpen(_self): boolean
	return open
end

function MenuController.Start(_self)
	blur = Instance.new("BlurEffect")
	blur.Name = "MenuBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	build()
	DataController:Observe("newsSeen", function()
		refreshBadge()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M or input.KeyCode == Enum.KeyCode.ButtonStart then
			MenuController:Toggle()
		end
	end)
	-- Меню при входе: после загрузки персонажа.
	task.spawn(function()
		local player = Players.LocalPlayer
		local character = player.Character or player.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 15)
		task.wait(1)
		MenuController:Open(true)
	end)
end

return MenuController
