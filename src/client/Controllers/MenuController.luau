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
	{ id = "Play", label = "Play", color = C.green, hint = "Back to your ranch" },
	{ id = "Shop", label = "Shop", color = C.yellow, hint = "Vacuums, skins, upgrades" },
	{ id = "Vacuums", label = "Vacuum Collection", color = C.blue, hint = "All models in 3D" },
	{ id = "Skins", label = "Skin Collection", color = C.purple, hint = "Filter, compare, equip" },
	{ id = "Creatures", label = "Creature Collection", color = C.pink, hint = "Your Mellowdex" },
	{ id = "News", label = "News", color = Color3.fromHex("FF9F5A"), hint = "What's new" },
	{ id = "Codes", label = "Redeem Code", color = Color3.fromHex("7FE0C8"), hint = "Free rewards" },
	{ id = "Settings", label = "Settings", color = C.gray, hint = "Audio, graphics, camera" },
	{ id = "Help", label = "Help", color = C.panelDark, hint = "How to play" },
}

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

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "MainMenu"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	Theme.autoScale(gui)

	root = Instance.new("Frame")
	root.BackgroundColor3 = Color3.fromHex("0B1220")
	root.BackgroundTransparency = 0.45
	root.Size = UDim2.fromScale(1, 1)
	root.BorderSizePixel = 0
	local shade = Instance.new("UIGradient")
	shade.Rotation = 0
	shade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.6), NumberSequenceKeypoint.new(1, 1) })
	shade.Parent = root
	root.Parent = gui

	-- Логотип.
	local title = Theme.outlinedLabel(root, "SlimeWorld", 64, {
		Position = UDim2.fromOffset(48, 40),
		Size = UDim2.fromOffset(420, 76),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromHex("9CF2C8"),
	})
	title.TextColor3 = Color3.fromHex("9CF2C8")
	Theme.label(root, "Catch · Ranch · Collect", 18, {
		Position = UDim2.fromOffset(52, 112),
		Size = UDim2.fromOffset(400, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.muted,
	})

	-- Кнопки.
	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.Position = UDim2.fromOffset(48, 150)
	column.Size = UDim2.new(0, 330, 1, -170)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = column
	column.Parent = root
	for order, entry in ENTRIES do
		local height = if entry.id == "Play" then 58 else 44
		local b = Theme.button(column, entry.label, entry.color, { Name = entry.id, LayoutOrder = order, Size = UDim2.new(1, 0, 0, height) })
		if entry.id == "News" then
			newsBadge = Theme.panel(b, C.red, { Name = "Badge", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -4), Size = UDim2.fromOffset(46, 20), ZIndex = 5 })
			Theme.label(newsBadge, "NEW", 12, { Size = UDim2.fromScale(1, 1), ZIndex = 6, FontFace = Theme.FONT_HEAVY })
		end
		b.Activated:Connect(function()
			onEntry(entry.id)
		end)
	end

	-- Свежая новость.
	local latest = latestNews()
	if latest then
		local card = Theme.panel(root, C.panel, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -40, 1, -40),
			Size = UDim2.fromOffset(340, 150),
		})
		Theme.label(card, `{latest.category} · {latest.date}`, 13, { Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.yellow })
		Theme.label(card, latest.title, 20, { Position = UDim2.fromOffset(16, 30), Size = UDim2.new(1, -32, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd })
		Theme.label(card, latest.summary, 14, { Position = UDim2.fromOffset(16, 58), Size = UDim2.new(1, -32, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
		local read = Theme.button(card, "Read more", C.blue, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(130, 36) })
		read.Activated:Connect(function()
			onEntry("News")
		end)
	end

	Theme.label(root, if UserInputService.TouchEnabled then "" else "M — menu", 13, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 52, 1, -16),
		Size = UDim2.fromOffset(200, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.muted,
	})

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- intro = true при входе в игру: облёт камеры.
function MenuController.Open(_self, intro: boolean?)
	if open then
		return
	end
	open = true
	gui.Enabled = true
	refreshBadge()
	root.BackgroundTransparency = 1
	TweenService:Create(root, TweenInfo.new(0.35), { BackgroundTransparency = 0.45 }):Play()
	blur.Enabled = true
	TweenService:Create(blur, TweenInfo.new(0.35), { Size = 14 }):Play()
	AimController:PushCursorUnlock(UNLOCK_REASON)
	AudioManager.pushMusic("menu")
	AudioManager.play("ui_open")
	if intro then
		startOrbit()
	end
end

-- keepBlur = true: переход в подменю (окно поверх), музыку меню не трогаем до закрытия окна.
function MenuController.Close(_self, toWindow: boolean?)
	if not open then
		return
	end
	open = false
	gui.Enabled = false
	stopOrbit()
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
