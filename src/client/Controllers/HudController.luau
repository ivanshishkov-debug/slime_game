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
local Gameplay = require(Config:WaitForChild("Gameplay"))
local Capacity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Capacity"))
local Goals = require(Shared:WaitForChild("Logic"):WaitForChild("Goals"))
local Net = require(Shared:WaitForChild("Net"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Icons = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Icons"))
local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))
local DataController = require(script.Parent.DataController)
local WandController = require(script.Parent.WandController)
local InputController = require(script.Parent.InputController)
local SettingsController = require(script.Parent.SettingsController)
local Vacuums = require(Config:WaitForChild("Vacuums"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))
local DailyController = require(script.Parent.DailyController)
local GoalsController = require(script.Parent.GoalsController)

local C = Theme.COLORS
local SLOT_SIZE = 70
local SLOT_GAP = 10
local DOCK_TILE = 74 -- плитка окна в левом меню (нарисованная иллюстрация + подпись, PROMPT 04b)
local DOCK_COLUMNS = 3
local DOCK_GAP = 10
local TRAVEL_TILE = 58 -- плитка телепорта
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
	-- Простые знаки шрифтом интерфейса вместо эмодзи (единый стиль, PROMPT 03 UI-аудит).
	discovery = "!",
	sale = "$",
	purchase = "+",
	warning = "!",
	info = "i",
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
	local art: string? = nil
	if slot.kind == "creature" then
		local def = Species[slot.speciesId]
		color, name = if def then def.color else C.gray, if def then def.displayName else "?"
	else
		local def = Items[slot.itemId]
		color, name = if def then def.color else C.gray, if def then def.displayName else "?"
	end
	art = if slot.kind == "item" then slot.itemId else nil
	local cube = if art then Theme.itemIcon(content, art, color, 40) else Theme.cube(content, color, 38)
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

local bagButton: TextButton? = nil
local lastBagKey = ""

-- Кнопка сумки для слаймов слева от пузырей: выбранный (или первый) слайм, счётчик n/24, клавиша Q.
local function renderBag(data: any, active: number)
	local bag = data.slimeBag or {}
	local B = Gameplay.Wand.BAG_OFFSET
	if bagButton == nil then
		local button = Instance.new("TextButton")
		button.Name = "SlimeBag"
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundColor3 = C.slot
		button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.LayoutOrder = 0
		Theme.corner(button, 18)
		Theme.stroke(button, 3).Name = "Stroke"
		local content = Instance.new("Frame")
		content.Name = "Content"
		content.BackgroundTransparency = 1
		content.Size = UDim2.fromScale(1, 1)
		content.Parent = button
		local key = Instance.new("Frame")
		key.Name = "Number"
		key.BackgroundColor3 = C.purple
		key.BorderSizePixel = 0
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.Position = UDim2.fromOffset(6, 6)
		key.Size = UDim2.fromOffset(22, 22)
		key.ZIndex = 5
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = key
		Theme.label(key, "Q", 14, { TextColor3 = C.white, FontFace = Theme.FONT_HEAVY, ZIndex = 6 })
		key.Parent = button
		local count = Theme.panel(button, C.purple, {
			Name = "BagCount",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 8, 0, -8),
			Size = UDim2.fromOffset(40, 22),
			ZIndex = 8,
		})
		local countRound = count:FindFirstChildOfClass("UICorner") :: UICorner
		countRound.CornerRadius = UDim.new(0.5, 0)
		Theme.outlinedLabel(count, "0", 13, { Name = "Text", ZIndex = 9 })
		button.Activated:Connect(function()
			local current = WandController:GetActiveSlot()
			WandController:SetActiveSlot(if current > B then current + 1 else B + 1)
		end)
		button.Parent = slotRow
		bagButton = button
	end
	local button = bagButton :: TextButton
	local isActive = active > B and #bag > 0
	local shown = if isActive then bag[active - B] else bag[1]
	local bagCap = Capacity.bag(data, workspace:GetServerTimeNow())
	local boostLeft = Capacity.tempBagLeft(data, workspace:GetServerTimeNow())
	local key = `{#bag}|{bagCap}|{if shown then slotKey(shown) else ""}`
	if key ~= lastBagKey then
		lastBagKey = key
		if shown then
			fillSlot(button, shown)
		else
			local content = button:FindFirstChild("Content") :: Frame
			content:ClearAllChildren()
			Theme.label(content, "Slime\nBag", 13, {
				Size = UDim2.fromScale(1, 1),
				TextColor3 = C.muted,
				FontFace = Theme.FONT_BODY_HEAVY,
			})
		end
		local count = button:FindFirstChild("BagCount") :: Frame
		local text = count:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
		text.Text = `{#bag}/{bagCap}`
	end
	-- Временный буст сумки (Bag Booster): плашка с оставшимися минутами над кнопкой сумки.
	local boost = button:FindFirstChild("Boost") :: TextLabel?
	if boostLeft > 0 then
		if boost == nil then
			boost = Theme.outlinedLabel(button, "", 12, {
				Name = "Boost",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 0, -2),
				Size = UDim2.new(1.4, 0, 0, 16),
				TextColor3 = C.yellow,
				ZIndex = 9,
			})
			local bolt = Theme.itemIcon(boost, "boost", C.yellow, 20)
			bolt.Name = "Bolt"
			bolt.AnchorPoint = Vector2.new(1, 0.5)
			bolt.ZIndex = 10
		end
		local label = boost :: TextLabel
		label.Text = `BOOST {math.ceil(boostLeft / 60)}m`
		local bolt = label:FindFirstChild("Bolt") :: Frame?
		if bolt then -- молния вплотную слева от текста
			bolt.Position = UDim2.new(0.5, -label.TextBounds.X / 2 - 1, 0.5, 0)
		end
	elseif boost then
		boost:Destroy()
	end
	local stroke = button:FindFirstChild("Stroke") :: UIStroke
	stroke.Thickness = if isActive then 4 else 3
	stroke.Color = if isActive then C.purple else C.ink
	button.BackgroundColor3 = if isActive then C.slotActive else C.slot
	local size = if isActive then SLOT_SIZE + 10 else SLOT_SIZE
	if button.Size.X.Offset ~= size then
		TweenService:Create(button, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(size, size) }):Play()
	end
end

local function renderSlots()
	local data = DataController:Get()
	if data == nil then
		return
	end
	renderBag(data, WandController:GetActiveSlot())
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

-- Одинаковое сообщение не чаще раза в 2.5 с (не засоряем экран повторами).
local lastToastAt: { [string]: number } = {}
local function showToast(kind: string, text: string)
	-- В бою с боссом — только предупреждения (фразы босса идут субтитром в CombatController).
	if player:GetAttribute("InCombat") == true and kind ~= "warning" then
		return
	end
	local now = os.clock()
	if now - (lastToastAt[text] or -math.huge) < 2.5 then
		return
	end
	lastToastAt[text] = now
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
	Theme.label(badge, TOAST_ICONS[kind] or "i", 20, { FontFace = Theme.FONT_HEAVY, TextColor3 = C.white })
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

-- Карточка цели — текущий шаг пути (Config/Goals): что делать, сколько сделано, чего не хватает.
local function objective(data: any): string
	local step = Goals.currentStep(data)
	if step == nil then
		return "Every goal is done. Fill your Mellowdex!"
	end
	local missing = Goals.missingSparks(data, step)
	if missing and missing > 0 then
		return `{step.text} · {missing} more Sparks`
	end
	local done, goal = Goals.stepProgress(data, step)
	return if goal > 1 then `{step.text} · {done}/{goal}` else step.text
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

	-- Иконка Sparks — из дизайн-системы Figma (Icons.spark).
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.BackgroundTransparency = 1
	coin.Size = UDim2.fromOffset(38, 38)
	coin.LayoutOrder = 1
	Icons.draw(coin, "spark")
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
	-- Мишень: белое кольцо с точкой.
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(14, 14)
	ring.BackgroundTransparency = 1
	Theme.corner(ring, 7)
	Theme.stroke(ring, 2.5, C.white)
	ring.Parent = goal
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(5, 5)
	dot.BackgroundColor3 = C.white
	dot.BorderSizePixel = 0
	Theme.corner(dot, 3)
	dot.Parent = goal
	objectiveLabel = Theme.label(objectivePanel, "", 16, {
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.FONT_BODY_HEAVY,
		LayoutOrder = 2,
	})

	-- ===== Левое меню (док): окна + телепорты. Плитки с иллюстрациями (UI/Icons), см. SlimeWorld/05_UI/BUTTONS.md =====
	local dock = Theme.panel(gui, C.panel, {
		Name = "Menu",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(DOCK_TILE * DOCK_COLUMNS + DOCK_GAP * (DOCK_COLUMNS - 1) + 20, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})
	-- Док без подложки: иллюстрации стоят прямо на сцене (как в популярных симуляторах), контур панели убран.
	local dockStroke = dock:FindFirstChildOfClass("UIStroke")
	if dockStroke then
		dockStroke.Enabled = false
	end
	local dockRound = dock:FindFirstChildOfClass("UICorner") :: UICorner
	dockRound.CornerRadius = UDim.new(0, 22)
	Theme.padding(dock, 10)
	local dockLayout = Instance.new("UIListLayout")
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dockLayout.Padding = UDim.new(0, 8)
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.Parent = dock

	local windowsGrid = Instance.new("Frame")
	windowsGrid.Name = "Windows"
	windowsGrid.BackgroundTransparency = 1
	windowsGrid.LayoutOrder = 1
	windowsGrid.Size = UDim2.fromOffset(DOCK_TILE * DOCK_COLUMNS + DOCK_GAP * (DOCK_COLUMNS - 1), 0)
	windowsGrid.AutomaticSize = Enum.AutomaticSize.Y
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(DOCK_TILE, DOCK_TILE)
	grid.CellPadding = UDim2.fromOffset(DOCK_GAP, DOCK_GAP + 16) -- место под подписи
	grid.FillDirectionMaxCells = DOCK_COLUMNS
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = windowsGrid
	windowsGrid.Parent = dock
	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingBottom = UDim.new(0, 18) -- подписи последнего ряда не налезают на TRAVEL
	gridPad.Parent = windowsGrid

	-- Разделитель «Travel»: тонкая линия с подписью.
	local divider = Instance.new("Frame")
	divider.Name = "TravelLabel"
	divider.BackgroundTransparency = 1
	divider.LayoutOrder = 2
	divider.Size = UDim2.new(1, 0, 0, 16)
	divider.Parent = dock
	for _, side in { 0, 1 } do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = C.muted
		line.BackgroundTransparency = 0.6
		line.AnchorPoint = Vector2.new(side, 0.5)
		line.Position = UDim2.fromScale(side, 0.5)
		line.Size = UDim2.new(0.24, 0, 0, 2)
		line.Parent = divider
	end
	Theme.outlinedLabel(divider, "TRAVEL", 14, { TextColor3 = C.white })

	local travelRow = Instance.new("Frame")
	travelRow.Name = "Travel"
	travelRow.BackgroundTransparency = 1
	travelRow.LayoutOrder = 3
	travelRow.Size = UDim2.fromOffset(DOCK_TILE * DOCK_COLUMNS + DOCK_GAP * (DOCK_COLUMNS - 1), TRAVEL_TILE)
	local travelLayout = Instance.new("UIListLayout")
	travelLayout.FillDirection = Enum.FillDirection.Horizontal
	travelLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	travelLayout.Padding = UDim.new(0, 14)
	travelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	travelLayout.Parent = travelRow
	travelRow.Parent = dock

	-- Окна, которые закрываются при открытии другого (одно окно за раз).
	local WINDOW_CONTROLLERS = { "ShopController", "MellowdexController", "DailyController", "SettingsController", "InventoryController", "CollectionController", "NewsController", "CodesController", "AtlasController", "GoalsController", "RanchController" }
	local function closeWindows()
		for _, name in WINDOW_CONTROLLERS do
			local target = controller(name)
			if target.IsOpen and target:IsOpen() then
				target:Close()
			end
		end
	end
	-- Карточка цели открывает путь целиком.
	local objectiveButton = Instance.new("TextButton")
	objectiveButton.Name = "Open"
	objectiveButton.BackgroundTransparency = 1
	objectiveButton.Text = ""
	objectiveButton.Size = UDim2.fromScale(1, 1)
	objectiveButton.ZIndex = 5
	objectiveButton.Activated:Connect(function()
		closeWindows()
		GoalsController:Open("Journey")
	end)
	objectiveLabel.Active = false
	objectiveButton.Parent = objectiveLabel
	-- Геймпад: B закрывает открытое окно (в бою с боссом B — рывок, окон там нет).
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB and player:GetAttribute("InCombat") ~= true then
			closeWindows()
		end
	end)

	local function travelTo(target: string)
		closeWindows()
		Net.fireServer("Travel", target)
	end
	-- isOpen — для подсветки активной плитки; open — как открыть окно.
	local function windowEntry(name: string, icon: string, text: string, color: Color3, controllerName: string, open: (any) -> ())
		return {
			name = name,
			icon = icon,
			text = text,
			color = color,
			isOpen = function(): boolean
				local target = controller(controllerName)
				return target.IsOpen ~= nil and target:IsOpen()
			end,
			action = function()
				local target = controller(controllerName)
				local wasOpen = target.IsOpen ~= nil and target:IsOpen()
				closeWindows()
				if not wasOpen then
					open(target)
				end
			end,
		}
	end
	local windowEntries = {
		windowEntry("market", "market", "Market", C.pink, "ShopController", function(t)
			t:Open()
		end),
		windowEntry("bag", "bag", "Bag", C.green, "InventoryController", function(t)
			t:Open()
		end),
		windowEntry("dex", "dex", "Dex", C.purple, "MellowdexController", function(t)
			t:Open()
		end),
		windowEntry("vacuums", "vacuum", "Vacuums", C.blue, "CollectionController", function(t)
			t:Open("Vacuums")
		end),
		-- Скины — вкладкой в окне Vacuums; место в доке занял Атлас исследования (PROMPT 03).
		windowEntry("atlas", "atlas", "Atlas", Color3.fromHex("5BB89A"), "AtlasController", function(t)
			t:Open()
		end),
		windowEntry("daily", "daily", "Daily", C.yellow, "DailyController", function(t)
			t:Open()
		end),
		windowEntry("goals", "tab_orders", "Goals", C.green, "GoalsController", function(t)
			t:Open()
		end),
		windowEntry("settings", "settings", "Settings", Color3.fromHex("8FA3C7"), "SettingsController", function(t)
			t:Open()
		end),
		{
			name = "menu",
			icon = "menu",
			text = "Menu",
			color = Color3.fromHex("7FD6E8"),
			isOpen = function(): boolean
				return controller("MenuController"):IsOpen()
			end,
			action = function()
				closeWindows()
				controller("MenuController"):Toggle()
			end,
		},
	}
	local tiles: { { button: TextButton, isOpen: () -> boolean } } = {}
	for order, entry in windowEntries do
		local button = Theme.iconButton(windowsGrid, entry.icon, entry.text, entry.color, { Name = entry.name, LayoutOrder = order })
		button.Activated:Connect(entry.action)
		table.insert(tiles, { button = button, isOpen = entry.isOpen })
		local pendingSource: any = if entry.name == "daily" then DailyController elseif entry.name == "goals" then GoalsController else nil
		if pendingSource then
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
			pendingSource.PendingChanged:Connect(showPending)
			showPending(pendingSource:PendingCount())
		end
	end
	for order, entry in {
		{ name = "home", icon = "home", text = "Home", color = C.blue },
		{ name = "shop", icon = "store", text = "Shop", color = C.green },
		{ name = "sell", icon = "sell", text = "Sell", color = C.yellow },
	} do
		local button = Theme.iconButton(travelRow, entry.icon, entry.text, entry.color, {
			Name = entry.name,
			LayoutOrder = order,
			Size = UDim2.fromOffset(TRAVEL_TILE, TRAVEL_TILE),
		})
		button:SetAttribute("Sound", "ui_tab")
		button.Activated:Connect(function()
			travelTo(entry.name)
		end)
	end

	-- Активное окно: у его плитки остаётся светящийся контур и точка-индикатор (проверка 4 раза в секунду, без покадровой работы).
	for _, tile in tiles do
		local marker = Instance.new("Frame")
		marker.Name = "ActiveDot"
		marker.BackgroundColor3 = C.white
		marker.BorderSizePixel = 0
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Position = UDim2.new(0, 2, 0.5, -2)
		marker.Size = UDim2.fromOffset(8, 22)
		marker.ZIndex = 12
		marker.Visible = false
		Theme.corner(marker, 4)
		Theme.stroke(marker, 2, C.ink)
		marker.Parent = tile.button
	end
	task.spawn(function()
		while gui.Parent do
			for _, tile in tiles do
				local ok, open = pcall(tile.isOpen)
				local active = ok and open == true
				local marker = tile.button:FindFirstChild("ActiveDot") :: Frame
				if marker.Visible ~= active then
					marker.Visible = active
					local lip = tile.button:FindFirstChild("Lip") :: Frame
					local glow = lip:FindFirstChild("Glow") :: UIStroke
					TweenService:Create(glow, TweenInfo.new(0.18), { Thickness = if active then 3 else 0, Transparency = if active then 0.1 else 1 }):Play()
				end
			end
			task.wait(0.25)
		end
	end)

	-- Появление: плитки «впрыгивают» по очереди (один раз при входе).
	if Theme.motion then
		local all = {}
		for _, tile in tiles do
			table.insert(all, tile.button)
		end
		for _, child in travelRow:GetChildren() do
			if child:IsA("TextButton") then
				table.insert(all, child)
			end
		end
		for index, button in all do
			local bounce = button:FindFirstChild("Bounce") :: UIScale
			bounce.Scale = 0.01
			task.delay(0.35 + index * 0.04, function()
				TweenService:Create(bounce, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			end)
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
	slotRow.Size = UDim2.fromOffset((SLOT_SIZE + SLOT_GAP) * 9 + 10, SLOT_SIZE + 12)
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
			Position = UDim2.new(1, -12, 1, -148),
			Size = UDim2.fromOffset(234, 166),
		})
		Theme.padding(help, 10)
		Theme.label(help, "Controls", 16, {
			FontFace = Theme.FONT_HEAVY,
			Size = UDim2.new(1, 0, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Theme.label(help, "Hold LMB — catch · F — attack\nG — release / throw · RMB — camera\n1–8 — slots · Q — bag · Wheel — zoom\nTab — inventory · Shift — sprint\nCtrl — aim camera · M — menu\nE — use · Space twice — glide", 13, {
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

	-- Справа снизу: активный пылесос, заполнение бака, мощность.
	local vacuum = Theme.panel(gui, C.panel, {
		Name = "Vacuum",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -60),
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

	-- Переключатель автопылесоса (Settings → Gameplay → Auto-Vacuum, клавиша V): дорожка с ползунком.
	vacuumName.Size = UDim2.new(1, -112, 0, 20)
	local autoButton = Instance.new("TextButton")
	autoButton.Name = "AutoVacuum"
	autoButton.AutoButtonColor = false
	autoButton.BackgroundTransparency = 1
	autoButton.Text = ""
	autoButton.AnchorPoint = Vector2.new(1, 0)
	autoButton.Position = UDim2.new(1, -10, 0, 6)
	autoButton.Size = UDim2.fromOffset(96, 26)
	autoButton.Parent = vacuum
	local autoCaption = Theme.label(autoButton, "AUTO", 12, {
		FontFace = Theme.FONT_HEAVY,
		Size = UDim2.new(0, 42, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
	})
	local trackOn = Theme.panel(autoButton, C.slot, {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(46, 24),
	})
	;(trackOn:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = C.white
	knob.BorderSizePixel = 0
	knob.ZIndex = 4
	Theme.corner(knob, 9)
	knob.Parent = trackOn
	local function renderAuto(on: boolean, animate: boolean)
		local info = TweenInfo.new(if animate then 0.18 else 0, Enum.EasingStyle.Back)
		TweenService:Create(knob, info, { Position = if on then UDim2.new(1, -21, 0.5, 0) else UDim2.new(0, 3, 0.5, 0) }):Play()
		TweenService:Create(trackOn, TweenInfo.new(if animate then 0.18 else 0), { BackgroundColor3 = if on then C.green else C.slot }):Play()
		autoCaption.Text = "AUTO" -- состояние видно по цвету и ползунку
		autoCaption.TextColor3 = if on then Theme.deep(C.green) else C.muted
		if animate then
			Theme.pop(trackOn, 1.12)
		end
	end
	renderAuto(WandController:IsAuto(), false)
	local function toggleAuto()
		local on = not WandController:IsAuto()
		SettingsController:Change("autoVacuum", on)
		Sfx.play(if on then "ui_tab" else "ui_close")
		showToast("info", if on then "Auto-Vacuum ON: nearby Mellows and items are pulled in" else "Auto-Vacuum OFF")
	end
	autoButton.Activated:Connect(toggleAuto)
	WandController.AutoChanged:Connect(function(on)
		renderAuto(on, true)
	end)
	InputController.ActionBegan:Connect(function(action)
		if action == "ToggleAuto" then
			toggleAuto()
		end
	end)
	WandController.TankFull:Connect(function()
		showToast("warning", "Tank full: sell or release to catch more")
		Theme.shake(track)
	end)

	-- ===== Телефон =====
	-- Слева снизу ходит палец-джойстик, справа снизу — кнопки действий. Поэтому меню уезжает одной строкой
	-- наверх, слоты становятся меньше, а панель пылесоса — под погоду. На больших экранах всё как раньше.
	local slotScale = Instance.new("UIScale")
	slotScale.Parent = slotRow
	local vacuumScale = Instance.new("UIScale")
	vacuumScale.Parent = vacuum
	local travelScale = Instance.new("UIScale")
	travelScale.Parent = travelRow
	local FULL_WIDTH = DOCK_TILE * DOCK_COLUMNS + DOCK_GAP * (DOCK_COLUMNS - 1)
	local function layout()
		local compact = Theme.isCompact()
		local tile = if compact then 50 else DOCK_TILE
		local gap = if compact then 5 else DOCK_GAP
		-- Плитки занимают место слева от таблички Sparks (она по центру, полуширина ~100): на узком телефоне строк две.
		local uiScale = gui:FindFirstChildOfClass("UIScale")
		local room = gui.AbsoluteSize.X / (if uiScale then uiScale.Scale else 1) / 2 - 100
		local columns = if compact then math.clamp(math.floor((room + gap) / (tile + gap)), 4, 8) else DOCK_COLUMNS
		local width = if compact then tile * columns + gap * (columns - 1) else FULL_WIDTH
		dock.AnchorPoint = Vector2.new(0, if compact then 0 else 0.5)
		dock.Position = if compact then UDim2.fromOffset(0, 0) else UDim2.new(0, 12, 0.5, 0)
		dock.Size = UDim2.fromOffset(width + 20, 0)
		windowsGrid.Size = UDim2.fromOffset(width, 0)
		grid.CellSize = UDim2.fromOffset(tile, tile)
		grid.CellPadding = UDim2.fromOffset(gap, gap + 16)
		grid.FillDirectionMaxCells = columns
		dockLayout.HorizontalAlignment = if compact then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center
		divider.Visible = not compact
		travelLayout.HorizontalAlignment = if compact then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center
		travelRow.Size = UDim2.fromOffset(if compact then 220 else width, TRAVEL_TILE)
		travelScale.Scale = if compact then 0.86 else 1
		-- Настройки на телефоне — в главном меню (плитка Menu): так строка помещается слева от Sparks.
		local settingsTile = windowsGrid:FindFirstChild("settings") :: GuiObject?
		if settingsTile then
			settingsTile.Visible = not compact
		end
		slotScale.Scale = if compact then 0.8 else 1
		vacuum.AnchorPoint = Vector2.new(1, if compact then 0 else 1)
		vacuum.Position = if compact then UDim2.new(1, -12, 0, 64) else UDim2.new(1, -12, 1, -60)
		vacuumScale.Scale = if compact then 0.8 else 1
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout) -- до вставки в PlayerGui размер нулевой
	layout()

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

-- Обучение занимает место карточки цели (TourBottom — нижний край его окна): цель прячем, тосты сдвигаем ниже.
local function applyTour()
	local bottom = player:GetAttribute("TourBottom") or 0
	local card = gui:FindFirstChild("Objective") :: GuiObject?
	if card then
		card.Visible = bottom == 0 and player:GetAttribute("InCombat") ~= true
	end
	toastStack.Position = UDim2.new(0.5, 0, 0, math.max(112, bottom + 10))
	-- На телефоне строка меню стоит там же, где окно реплик: пока гид говорит, меню уступает место.
	local dock = gui:FindFirstChild("Menu") :: GuiObject?
	if dock then
		dock.Visible = player:GetAttribute("InCombat") ~= true and not (Theme.isCompact() and player:GetAttribute("TourSpeaking") == true)
	end
end

-- Режим боя (атрибут InCombat ставит CombatController): прячем всё, что не нужно в схватке, —
-- меню, карточку цели, Sparks, подсказки, погоду, старые тосты. Остаются слоты, здоровье и полоса босса.
local COMBAT_HIDE = { "Menu", "Objective", "Sparks" }
local COMBAT_GUIS = { "Hint", "WeatherChip", "CatchToast" }
local function applyCombat()
	local on = player:GetAttribute("InCombat") == true
	for _, name in COMBAT_HIDE do
		local frame = gui:FindFirstChild(name)
		if frame and frame:IsA("GuiObject") then
			frame.Visible = not on
		end
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, name in COMBAT_GUIS do
		local other = playerGui and playerGui:FindFirstChild(name)
		if other and other:IsA("ScreenGui") then
			other.Enabled = not on
		end
	end
	applyTour()
	if on then
		for _, child in toastStack:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end
end

function HudController.Start(_self)
	build()
	player:GetAttributeChangedSignal("TourBottom"):Connect(applyTour)
	player:GetAttributeChangedSignal("TourSpeaking"):Connect(applyTour)
	player:GetAttributeChangedSignal("InCombat"):Connect(applyCombat)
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
	DataController:Observe("slimeBag", renderSlots)
	DataController:Observe("wandCapacity", renderSlots)
	-- Вместимость сумки зависит от покупок (Logic/Capacity) и истекающего буста.
	DataController:Observe("store", renderSlots)
	DataController:Observe("upgrades", renderSlots)
	task.spawn(function()
		while true do
			task.wait(15)
			local data = DataController:Get()
			if data and (data :: any).store and ((data :: any).store.tempBagUntil or 0) > workspace:GetServerTimeNow() - 20 then
				renderSlots()
			end
		end
	end)
	-- VIP: золотая обводка счётчика Sparks (только косметика).
	local function applyVip()
		local panel = gui:FindFirstChild("Sparks")
		local stroke = panel and panel:FindFirstChildOfClass("UIStroke")
		if stroke then
			local vip = player:GetAttribute("VIP") == true
			stroke.Color = if vip then Color3.fromHex("FFC83D") else C.ink
			stroke.Thickness = if vip then 4 else 3
		end
	end
	player:GetAttributeChangedSignal("VIP"):Connect(applyVip)
	applyVip()
	for _, key in { "stats", "ranch", "guideStep", "sparks", "mellowdex", "vacuums", "unlockedZones", "exploration" } do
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
