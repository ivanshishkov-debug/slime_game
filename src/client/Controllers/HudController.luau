--!strict
--[[
	HudController — основной HUD (UI v3 «Jelly Pop», UI/Theme):
	  • сверху по центру: Sparks с монеткой (при изменении — пружинка и всплывающее «+N»), под ним карточка цели;
	  • слева: колонка квадратных кнопок с иконками — Home / Shop / Sell (телепорты), Market и Mellowdex (окна);
	  • снизу: слоты пузырей — кремовые «желе»-ячейки, номер в кружке, счётчик стака, активный слот жёлтый и приподнят;
	  • тосты: стопка до 3 по центру под целью, цветной кружок-иконка по типу (discovery/sale/purchase/warning/info);
	  • ПК: подсказка управления (справа внизу) — видна первые секунды, потом сворачивается в кнопку «? Controls» (клавиша H).
	Слоты кликабельны (тач/мышь при свободном курсоре) — выбирают активный слот.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Variants = require(Config:WaitForChild("Variants"))
local Net = require(Shared:WaitForChild("Net"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))
local DataController = require(script.Parent.DataController)
local WandController = require(script.Parent.WandController)
local ShopController = require(script.Parent.ShopController)
local MellowdexController = require(script.Parent.MellowdexController)
local Vacuums = require(Config:WaitForChild("Vacuums"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))
local DailyController = require(script.Parent.DailyController)
local SettingsController = require(script.Parent.SettingsController)

local C = Theme.COLORS
local SLOT_SIZE = 70
local SLOT_GAP = 10
local MAX_TOASTS = 3
local TOAST_SECONDS = 3.5
local HELP_SECONDS = 25
local TOAST_COLORS: { [string]: Color3 } = {
	discovery = C.purple,
	sale = C.green,
	purchase = C.yellow,
	warning = C.red,
	info = C.blue,
}
local TOAST_ICONS: { [string]: string } = {
	discovery = "✨",
	sale = "💰",
	purchase = "🛍️",
	warning = "⚠️",
	info = "💬",
}

local HudController = {
	Name = "HudController",
}

local player = Players.LocalPlayer
local gui: ScreenGui
local slotRow: Frame
local sparksLabel: TextLabel
local objectiveLabel: TextLabel
local toastStack: Frame
local slotButtons: { TextButton } = {}
local lastSlotKey: { [number]: string } = {}
local lastSparks: number? = nil
local toastCounter = 0
local vacuumName: TextLabel
local vacuumMeta: TextLabel
local tankFill: Frame
local tankText: TextLabel

-- Ленивая ссылка на окна (меню и инвентарь подгружаются после HUD).
local function controller(name: string): any
	return require(script.Parent:WaitForChild(name)) :: any
end

-- ===== Слоты =====

local function slotKey(slot: any): string
	if slot.kind == "creature" then
		return `c:{slot.speciesId}:{slot.variant or ""}`
	elseif slot.kind == "item" then
		return `i:{slot.itemId}:{slot.count}`
	end
	return ""
end

local function fillSlot(button: TextButton, slot: any)
	local content = button:FindFirstChild("Content") :: Frame
	content:ClearAllChildren()
	if slot.kind == "empty" then
		return
	end
	local color: Color3, name: string
	if slot.kind == "creature" then
		local def = Species[slot.speciesId]
		color, name = if def then def.color else C.gray, if def then def.displayName else "?"
	else
		local def = Items[slot.itemId]
		color, name = if def then def.color else C.gray, if def then def.displayName else "?"
	end
	local cube = Theme.cube(content, color, 38)
	cube.AnchorPoint = Vector2.new(0.5, 0)
	cube.Position = UDim2.new(0.5, 0, 0, 5)
	if slot.kind == "creature" then
		for _, x in { 0.32, 0.6 } do
			local eye = Instance.new("Frame")
			eye.BorderSizePixel = 0
			eye.BackgroundColor3 = C.ink
			eye.Position = UDim2.fromScale(x, 0.46)
			eye.Size = UDim2.fromScale(0.1, 0.16)
			eye.ZIndex = 3
			eye.Parent = cube
		end
		local rare = Variants.get(slot.variant)
		if rare then
			-- Золотой ромбик-отметка (символ ✦ отсутствует в шрифте).
			local gem = Instance.new("Frame")
			gem.Name = "Shimmer"
			gem.BorderSizePixel = 0
			gem.BackgroundColor3 = rare.color
			gem.AnchorPoint = Vector2.new(0.5, 0.5)
			gem.Position = UDim2.new(1, -9, 0, 9)
			gem.Size = UDim2.fromOffset(9, 9)
			gem.Rotation = 45
			gem.ZIndex = 4
			Theme.stroke(gem, 1, C.ink)
			gem.Parent = content
		end
	else
		-- Бейдж-счётчик в правом верхнем углу.
		local badge = Theme.panel(content, C.pink, {
			Name = "Count",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 6, 0, -6),
			Size = UDim2.fromOffset(30, 22),
			ZIndex = 6,
		})
		local badgeRound = badge:FindFirstChildOfClass("UICorner") :: UICorner
		badgeRound.CornerRadius = UDim.new(0.5, 0)
		Theme.outlinedLabel(badge, `×{slot.count}`, 14, { ZIndex = 7 })
	end
	Theme.label(content, name, 12, {
		Name = "Name",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(1, -6, 0, 14),
		TextScaled = true,
		FontFace = Theme.FONT_BODY_HEAVY,
	})
end

local function renderSlots()
	local data = DataController:Get()
	if data == nil then
		return
	end
	for index = #slotButtons + 1, data.wandCapacity do
		local button = Instance.new("TextButton")
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = C.slot
		button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.LayoutOrder = index
		Theme.corner(button, 18)
		Theme.stroke(button, 3).Name = "Stroke"
		local content = Instance.new("Frame")
		content.Name = "Content"
		content.BackgroundTransparency = 1
		content.Size = UDim2.fromScale(1, 1)
		content.Parent = button
		-- Номер клавиши — тёмный кружок в левом верхнем углу.
		local number = Instance.new("Frame")
		number.Name = "Number"
		number.BackgroundColor3 = C.ink
		number.BorderSizePixel = 0
		number.AnchorPoint = Vector2.new(0.5, 0.5)
		number.Position = UDim2.fromOffset(6, 6)
		number.Size = UDim2.fromOffset(22, 22)
		number.ZIndex = 5
		local numberRound = Instance.new("UICorner")
		numberRound.CornerRadius = UDim.new(0.5, 0)
		numberRound.Parent = number
		Theme.label(number, tostring(index), 14, { TextColor3 = C.white, FontFace = Theme.FONT_HEAVY, ZIndex = 6 })
		number.Parent = button
		button.Activated:Connect(function()
			WandController:SetActiveSlot(index)
		end)
		button.Parent = slotRow
		slotButtons[index] = button
	end

	local active = WandController:GetActiveSlot()
	for index, button in slotButtons do
		local slot = data.bubbles[index] or { kind = "empty" }
		local key = slotKey(slot)
		if lastSlotKey[index] ~= key then
			lastSlotKey[index] = key
			fillSlot(button, slot)
			if key ~= "" then
				Theme.pop(button, 1.15)
			end
		end
		local isActive = index == active
		local stroke = button:FindFirstChild("Stroke") :: UIStroke
		stroke.Thickness = if isActive then 4 else 3
		button.BackgroundTransparency = if isActive then 0 else 0.08
		button.BackgroundColor3 = if isActive then C.slotActive else C.slot
		local size = if isActive then SLOT_SIZE + 10 else SLOT_SIZE
		if button.Size.X.Offset ~= size then
			TweenService:Create(
				button,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = UDim2.fromOffset(size, size) }
			):Play()
		end
		button.Visible = index <= data.wandCapacity
	end
end

-- ===== Тосты =====

local function showToast(kind: string, text: string)
	toastCounter += 1
	if kind == "warning" then
		Sfx.play("warning")
	elseif kind ~= "sale" then -- у продажи свой звон монет (счётчик Sparks)
		Sfx.play("notify")
	end
	local accentColor = TOAST_COLORS[kind] or C.blue
	local toast = Theme.panel(toastStack, nil, {
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = -toastCounter, -- новые сверху
	})
	local toastRound = toast:FindFirstChildOfClass("UICorner") :: UICorner
	toastRound.CornerRadius = UDim.new(0.5, 0)
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 10)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = toast
	-- Цветной кружок с иконкой — тип сообщения.
	local badge = Theme.panel(toast, accentColor, { Size = UDim2.fromOffset(34, 34), LayoutOrder = 1 })
	local badgeRound = badge:FindFirstChildOfClass("UICorner") :: UICorner
	badgeRound.CornerRadius = UDim.new(0.5, 0)
	Theme.label(badge, TOAST_ICONS[kind] or "💬", 18)
	Theme.label(toast, text, 18, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.FONT_BODY_HEAVY,
		LayoutOrder = 2,
	})
	Theme.pop(toast, 0.7)

	local toasts = {}
	for _, child in toastStack:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	table.sort(toasts, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = MAX_TOASTS + 1, #toasts do
		toasts[i]:Destroy()
	end

	task.delay(TOAST_SECONDS, function()
		if toast.Parent then
			local uiScale = toast:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
			uiScale.Parent = toast
			local tween = TweenService:Create(uiScale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
			tween:Play()
			tween.Completed:Wait()
			toast:Destroy()
		end
	end)
end

-- ===== Цель =====

local function objective(data: any): string
	if data.stats.caught == 0 then
		return "Catch your first Mellow in the forest — aim and hold Bubble"
	end
	local penned = 0
	for _, corral in data.ranch.corrals do
		penned += #corral.creatures
	end
	if penned == 0 then
		return "Bring it home and release it into your corral"
	end
	if data.stats.sold == 0 then
		return "Feed your Mellows, catch the drops, sell them at the Sell Station"
	end
	return "Earn Sparks, buy upgrades, fill your Mellowdex"
end

local function renderObjective()
	local data = DataController:Get()
	if data then
		objectiveLabel.Text = objective(data)
	end
end

-- ===== Построение =====

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	Theme.autoScale(gui)

	-- ===== Верх: Sparks =====
	local sparks = Theme.panel(gui, C.panel, {
		Name = "Sparks",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	local sparksRound = sparks:FindFirstChildOfClass("UICorner") :: UICorner
	sparksRound.CornerRadius = UDim.new(0.5, 0)
	local sparksStroke = sparks:FindFirstChildOfClass("UIStroke") :: UIStroke
	sparksStroke.Thickness = 3
	local sparksRow = Instance.new("UIListLayout")
	sparksRow.FillDirection = Enum.FillDirection.Horizontal
	sparksRow.VerticalAlignment = Enum.VerticalAlignment.Center
	sparksRow.Padding = UDim.new(0, 8)
	sparksRow.SortOrder = Enum.SortOrder.LayoutOrder
	sparksRow.Parent = sparks
	local sparksPad = Instance.new("UIPadding")
	sparksPad.PaddingLeft = UDim.new(0, 6)
	sparksPad.PaddingRight = UDim.new(0, 22)
	sparksPad.Parent = sparks

	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.BackgroundColor3 = C.yellow
	coin.BorderSizePixel = 0
	coin.Size = UDim2.fromOffset(36, 36)
	coin.LayoutOrder = 1
	local coinRound = Instance.new("UICorner")
	coinRound.CornerRadius = UDim.new(0.5, 0)
	coinRound.Parent = coin
	local coinShade = Instance.new("UIGradient")
	coinShade.Rotation = 90
	coinShade.Color = ColorSequence.new(Color3.fromHex("FFF1B8"), Color3.fromHex("F2A91A"))
	coinShade.Parent = coin
	Theme.stroke(coin, 3)
	Theme.outlinedLabel(coin, "S", 20, { TextColor3 = Color3.fromHex("FFF6D6") })
	coin.Parent = sparks
	sparksLabel = Theme.label(sparks, "0", 28, {
		FontFace = Theme.FONT_HEAVY,
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
	})
	local min = Instance.new("UISizeConstraint")
	min.MinSize = Vector2.new(24, 0)
	min.Parent = sparksLabel

	-- ===== Цель: карточка под Sparks =====
	local objectivePanel = Theme.panel(gui, C.panel, {
		Name = "Objective",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 66),
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	local objectiveRound = objectivePanel:FindFirstChildOfClass("UICorner") :: UICorner
	objectiveRound.CornerRadius = UDim.new(0.5, 0)
	local objectiveRow = Instance.new("UIListLayout")
	objectiveRow.FillDirection = Enum.FillDirection.Horizontal
	objectiveRow.VerticalAlignment = Enum.VerticalAlignment.Center
	objectiveRow.Padding = UDim.new(0, 8)
	objectiveRow.SortOrder = Enum.SortOrder.LayoutOrder
	objectiveRow.Parent = objectivePanel
	local objectivePad = Instance.new("UIPadding")
	objectivePad.PaddingLeft = UDim.new(0, 4)
	objectivePad.PaddingRight = UDim.new(0, 16)
	objectivePad.Parent = objectivePanel
	local goal = Theme.panel(objectivePanel, C.pink, { Size = UDim2.fromOffset(28, 28), LayoutOrder = 1 })
	local goalRound = goal:FindFirstChildOfClass("UICorner") :: UICorner
	goalRound.CornerRadius = UDim.new(0.5, 0)
	Theme.label(goal, "🎯", 15)
	objectiveLabel = Theme.label(objectivePanel, "", 16, {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.FONT_BODY_HEAVY,
		LayoutOrder = 2,
	})

	-- ===== Левое меню: телепорты + окна =====
	local menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.BackgroundTransparency = 1
	menu.AnchorPoint = Vector2.new(0, 0.5)
	menu.Position = UDim2.new(0, 12, 0.5, 10)
	menu.Size = UDim2.fromOffset(150, 312)
	menu.Parent = gui
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(70, 70)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.FillDirectionMaxCells = 2
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = menu

	local function closeWindows()
		ShopController:Close()
		MellowdexController:Close()
		DailyController:Close()
		SettingsController:Close()
	end
	local function travelTo(target: string)
		closeWindows()
		Net.fireServer("Travel", target)
	end
	local entries = {
		{ name = "home", icon = "🏠", text = "Home", color = C.blue, action = function()
			travelTo("home")
		end },
		{ name = "shop", icon = "🛒", text = "Shop", color = C.green, action = function()
			travelTo("shop")
		end },
		{ name = "sell", icon = "💰", text = "Sell", color = C.yellow, action = function()
			travelTo("sell")
		end },
		{ name = "market", icon = "🧺", text = "Market", color = C.pink, action = function()
			local open = ShopController:IsOpen()
			closeWindows()
			if not open then
				ShopController:Open()
			end
		end },
		{ name = "dex", icon = "📖", text = "Dex", color = C.purple, action = function()
			local open = MellowdexController:IsOpen()
			closeWindows()
			if not open then
				MellowdexController:Open()
			end
		end },
		{ name = "daily", icon = "📅", text = "Daily", color = C.yellow, action = function()
			local open = DailyController:IsOpen()
			closeWindows()
			if not open then
				DailyController:Open()
			end
		end },
		{ name = "settings", icon = "⚙️", text = "Settings", color = C.panelDark, action = function()
			local open = SettingsController:IsOpen()
			closeWindows()
			if not open then
				SettingsController:Open()
			end
		end },
	}
	for order, entry in entries do
		local button = Theme.iconButton(menu, entry.icon, entry.text, entry.color, { Name = entry.name, LayoutOrder = order })
		button.Activated:Connect(entry.action)
		if entry.name == "daily" then
			-- Красная метка с числом наград, которые можно забрать.
			local dot = Theme.panel(button, C.red, {
				Name = "Badge",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -4, 0, 4),
				Size = UDim2.fromOffset(24, 24),
				ZIndex = 10,
				Visible = false,
			})
			local dotRound = dot:FindFirstChildOfClass("UICorner") :: UICorner
			dotRound.CornerRadius = UDim.new(0.5, 0)
			local count = Theme.outlinedLabel(dot, "", 14, { ZIndex = 11 })
			local function showPending(n: number)
				dot.Visible = n > 0
				count.Text = tostring(n)
				if n > 0 then
					Theme.pop(dot, 1.4)
				end
			end
			DailyController.PendingChanged:Connect(showPending)
			showPending(DailyController:PendingCount())
		end
	end

	-- ===== Тосты: по центру под карточкой цели =====
	toastStack = Instance.new("Frame")
	toastStack.Name = "Toasts"
	toastStack.BackgroundTransparency = 1
	toastStack.AnchorPoint = Vector2.new(0.5, 0)
	toastStack.Position = UDim2.new(0.5, 0, 0, 112)
	toastStack.Size = UDim2.fromOffset(640, 170)
	local toastLayout = Instance.new("UIListLayout")
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	toastLayout.Padding = UDim.new(0, 8)
	toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toastLayout.Parent = toastStack
	toastStack.Parent = gui

	-- ===== Слоты =====
	slotRow = Instance.new("Frame")
	slotRow.Name = "Slots"
	slotRow.AnchorPoint = Vector2.new(0.5, 1)
	slotRow.Position = UDim2.new(0.5, 0, 1, -14)
	slotRow.Size = UDim2.fromOffset((SLOT_SIZE + SLOT_GAP) * 8 + 10, SLOT_SIZE + 12)
	slotRow.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = slotRow
	slotRow.Parent = gui

	-- ===== Подсказка управления (ПК, справа внизу — слева меню): видна первые секунды, потом — кнопка «? Controls» / клавиша H =====
	if UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled then
		local help = Theme.panel(gui, C.panel, {
			Name = "Help",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -12),
			Size = UDim2.fromOffset(214, 150),
		})
		Theme.padding(help, 10)
		Theme.label(help, "Controls", 16, {
			FontFace = Theme.FONT_HEAVY,
			Size = UDim2.new(1, 0, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Theme.label(help, "Hold LMB — catch\nRMB — release / throw\n1–8, wheel — slot · Tab — bag\nShift — sprint · E — use\nCtrl — free cursor · M — menu\nSpace in air — glide", 13, {
			Position = UDim2.fromOffset(0, 22),
			Size = UDim2.new(1, 0, 1, -22),
			TextColor3 = C.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local toggle = Theme.button(gui, "? Controls (H)", C.panelDark, {
			Name = "HelpToggle",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -12),
			Size = UDim2.fromOffset(150, 40),
			Visible = false,
		})
		local function setHelp(open: boolean)
			help.Visible = open
			toggle.Visible = not open
			if open then
				Theme.pop(help, 0.85)
			end
		end
		toggle.Activated:Connect(function()
			setHelp(true)
		end)
		UserInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == Enum.KeyCode.H then
				setHelp(not help.Visible)
			end
		end)
		task.delay(HELP_SECONDS, function()
			setHelp(false)
		end)
	end

	-- Справа сверху: меню, сумка, настройки (крупные цели для тача).
	local corner = Instance.new("Frame")
	corner.BackgroundTransparency = 1
	corner.AnchorPoint = Vector2.new(1, 0)
	corner.Position = UDim2.new(1, -10, 0, 6)
	corner.Size = UDim2.fromOffset(300, 46)
	local cornerLayout = Instance.new("UIListLayout")
	cornerLayout.FillDirection = Enum.FillDirection.Horizontal
	cornerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	cornerLayout.Padding = UDim.new(0, 8)
	cornerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cornerLayout.Parent = corner
	corner.Parent = gui
	for order, entry in { { "Bag", C.yellow, "InventoryController", "Toggle" }, { "Menu", C.blue, "MenuController", "Toggle" } } do
		local b = Theme.button(corner, entry[1], entry[2], { Name = entry[1], LayoutOrder = order, Size = UDim2.fromOffset(90, 46) })
		b.Activated:Connect(function()
			local target = controller(entry[3])
			target[entry[4]](target)
		end)
	end

	-- Справа снизу: активный пылесос, заполнение бака, мощность.
	local vacuum = Theme.panel(gui, C.panel, {
		Name = "Vacuum",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -10),
		Size = UDim2.fromOffset(220, 78),
	})
	vacuumName = Theme.label(vacuum, "", 16, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	vacuumMeta = Theme.label(vacuum, "", 12, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -24, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.muted })
	local track = Theme.panel(vacuum, C.slot, { Position = UDim2.fromOffset(12, 48), Size = UDim2.new(1, -24, 0, 18) })
	tankFill = Instance.new("Frame")
	tankFill.BorderSizePixel = 0
	tankFill.BackgroundColor3 = C.green
	tankFill.Size = UDim2.fromScale(0, 1)
	Theme.corner(tankFill, 6)
	tankFill.Parent = track
	tankText = Theme.label(track, "", 12, { ZIndex = 3, FontFace = Theme.FONT_HEAVY })

	gui.Parent = player:WaitForChild("PlayerGui")
end

-- Уведомление из клиентского кода (например, «редкий Mellow рядом»).
function HudController.Toast(_self, kind: string, text: string)
	showToast(kind, text)
end

local function renderVacuum()
	local data = DataController:Get()
	if data == nil then
		return
	end
	local def = Vacuums.get(data.vacuums.equipped)
	vacuumName.Text = def.displayName
	vacuumMeta.Text = `Power {def.power} · {VacuumSkins.get(data.skins.equipped).displayName}`
	local used = 0
	for _, slot in data.bubbles do
		if slot.kind ~= "empty" then
			used += 1
		end
	end
	local ratio = used / math.max(#data.bubbles, 1)
	TweenService:Create(tankFill, TweenInfo.new(0.25), { Size = UDim2.fromScale(ratio, 1) }):Play()
	tankFill.BackgroundColor3 = if ratio >= 1 then C.red elseif ratio >= 0.75 then C.yellow else C.green
	tankText.Text = if ratio >= 1 then "TANK FULL" else `Tank {used} / {#data.bubbles}`
end

function HudController.Start(_self)
	build()
	for _, key in { "vacuums", "skins", "bubbles" } do
		DataController:Observe(key, renderVacuum)
	end
	DataController:Observe("sparks", function(value)
		local amount = value or 0
		sparksLabel.Text = tostring(amount)
		if lastSparks and amount ~= lastSparks then
			local sparksPanel = sparksLabel.Parent :: GuiObject
			Theme.pop(sparksPanel, if amount > lastSparks then 1.15 else 0.92)
			local delta = amount - lastSparks
			if delta > 0 then
				Sfx.play("coin")
			end
			Theme.floatText(
				gui,
				if delta > 0 then `+{delta}` else tostring(delta),
				if delta > 0 then C.yellow else C.red,
				UDim2.new(0.5, 0, 0, 72)
			)
		end
		lastSparks = amount
	end)
	DataController:Observe("bubbles", renderSlots)
	DataController:Observe("wandCapacity", renderSlots)
	for _, key in { "stats", "ranch" } do
		DataController:Observe(key, renderObjective)
	end
	-- Самый первый улов — праздничный звук (сервер же начисляет бонус и шлёт тост).
	local lastCaught: number? = nil
	DataController:Observe("stats", function(stats)
		local caught = type(stats) == "table" and (stats :: any).caught or 0
		if lastCaught == 0 and caught == 1 then
			Sfx.play("first_catch")
		end
		lastCaught = caught
	end)
	WandController.ActiveSlotChanged:Connect(renderSlots)
	Net.onClientEvent("Notify", function(kind: string, text: string)
		showToast(kind, text)
	end)
end

return HudController
