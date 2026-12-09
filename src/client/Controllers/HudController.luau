--!strict
--[[
	HudController — основной HUD (яркий блочный стиль, UI/Theme):
	  • сверху: Sparks с монеткой, кнопки Shop и Mellowdex, строка цели;
	  • снизу: слоты пузырей — иконки-кубики (у существ глазки), счётчик стака, активный слот приподнят;
	  • тосты: стопка до 3 сверху, цвет по типу (discovery/sale/purchase/warning/info);
	  • ПК: подсказка управления слева внизу.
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
local DataController = require(script.Parent.DataController)
local WandController = require(script.Parent.WandController)
local ShopController = require(script.Parent.ShopController)
local MellowdexController = require(script.Parent.MellowdexController)
local Vacuums = require(Config:WaitForChild("Vacuums"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))

local C = Theme.COLORS
local SLOT_SIZE = 66
local SLOT_GAP = 8
local MAX_TOASTS = 3
local TOAST_SECONDS = 3.5
local TOAST_COLORS: { [string]: Color3 } = {
	discovery = C.purple,
	sale = C.green,
	purchase = C.yellow,
	warning = C.red,
	info = C.blue,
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
	local cube = Theme.cube(content, color, 34)
	cube.AnchorPoint = Vector2.new(0.5, 0)
	cube.Position = UDim2.new(0.5, 0, 0, 4)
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
		Theme.outlinedLabel(content, `×{slot.count}`, 15, {
			Name = "Count",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -3, 0, 1),
			Size = UDim2.fromOffset(34, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = 4,
		})
	end
	Theme.label(content, name, 11, {
		Name = "Name",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(1, -4, 0, 14),
		TextScaled = true,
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
		Theme.corner(button, 12)
		Theme.stroke(button).Name = "Stroke"
		local content = Instance.new("Frame")
		content.Name = "Content"
		content.BackgroundTransparency = 1
		content.Size = UDim2.fromScale(1, 1)
		content.Parent = button
		Theme.outlinedLabel(button, tostring(index), 13, {
			Name = "Number",
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 5,
		})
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
		stroke.Color = if isActive then C.yellow else C.white
		stroke.Transparency = if isActive then 0 else 0.86
		stroke.Thickness = if isActive then 2 else 1
		button.BackgroundTransparency = if isActive then 0.1 else 0.3
		button.BackgroundColor3 = if isActive then C.slotActive else C.slot
		button.Size = if isActive then UDim2.fromOffset(SLOT_SIZE + 6, SLOT_SIZE + 6) else UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.Visible = index <= data.wandCapacity
	end
end

-- ===== Тосты =====

local function showToast(kind: string, text: string)
	toastCounter += 1
	local toast = Theme.panel(toastStack, nil, {
		Size = UDim2.fromOffset(0, 38),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = -toastCounter, -- новые сверху
	})
	-- Цветная полоска слева — тип сообщения.
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BorderSizePixel = 0
	accent.BackgroundColor3 = TOAST_COLORS[kind] or C.blue
	accent.Position = UDim2.new(0, -12, 0.5, 0)
	accent.AnchorPoint = Vector2.new(0, 0.5)
	accent.Size = UDim2.new(0, 4, 1, -12)
	Theme.corner(accent, 2)
	accent.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = toast
	Theme.outlinedLabel(toast, text, 18, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
	Theme.pop(toast, 1.2)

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
			local tween = TweenService:Create(toast, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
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

	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 6)
	top.Size = UDim2.fromOffset(440, 50)
	top.Parent = gui
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, 8)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = top

	local sparks = Theme.panel(top, C.panel, { Size = UDim2.fromOffset(160, 44), LayoutOrder = 1 })
	local coin = Instance.new("Frame")
	coin.BackgroundColor3 = C.yellow
	coin.BorderSizePixel = 0
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.Position = UDim2.new(0, 24, 0.5, 0)
	coin.Size = UDim2.fromOffset(22, 22)
	local coinRound = Instance.new("UICorner")
	coinRound.CornerRadius = UDim.new(0.5, 0)
	coinRound.Parent = coin
	local coinShade = Instance.new("UIGradient")
	coinShade.Rotation = 90
	coinShade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("D9A21E"))
	coinShade.Parent = coin
	coin.Parent = sparks
	sparksLabel = Theme.label(sparks, "0", 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -50, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local shopButton = Theme.button(top, "Market", C.green, { Size = UDim2.fromOffset(100, 46), LayoutOrder = 2 })
	shopButton.Activated:Connect(function()
		MellowdexController:Close()
		ShopController:Toggle()
	end)
	local dexButton = Theme.button(top, "Mellowdex", C.purple, { Size = UDim2.fromOffset(130, 46), LayoutOrder = 3 })
	dexButton.Activated:Connect(function()
		ShopController:Close()
		MellowdexController:Toggle()
	end)

	-- Быстрые телепорты (левый край): домой, к магазину, к станции продажи. Кулдаун — на сервере (TravelService).
	local travel = Instance.new("Frame")
	travel.Name = "Travel"
	travel.BackgroundTransparency = 1
	travel.AnchorPoint = Vector2.new(0, 0.5)
	travel.Position = UDim2.new(0, 10, 0.5, 0)
	travel.Size = UDim2.fromOffset(96, 160)
	travel.Parent = gui
	local travelLayout = Instance.new("UIListLayout")
	travelLayout.Padding = UDim.new(0, 8)
	travelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	travelLayout.Parent = travel
	for order, entry in { { "home", "Home", C.blue }, { "shop", "Shop", C.green }, { "sell", "Sell", C.yellow } } do
		local button = Theme.button(travel, entry[2], entry[3], { Name = entry[1], Size = UDim2.fromOffset(96, 44), LayoutOrder = order })
		button.Activated:Connect(function()
			ShopController:Close()
			MellowdexController:Close()
			Net.fireServer("Travel", entry[1])
		end)
	end

	local objectivePanel = Theme.panel(gui, nil, {
		Name = "Objective",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	local objectiveRound = objectivePanel:FindFirstChildOfClass("UICorner") :: UICorner
	objectiveRound.CornerRadius = UDim.new(0.5, 0)
	local objectivePad = Instance.new("UIPadding")
	objectivePad.PaddingLeft = UDim.new(0, 16)
	objectivePad.PaddingRight = UDim.new(0, 16)
	objectivePad.Parent = objectivePanel
	objectiveLabel = Theme.label(objectivePanel, "", 16, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
	})

	toastStack = Instance.new("Frame")
	toastStack.BackgroundTransparency = 1
	toastStack.AnchorPoint = Vector2.new(0.5, 0)
	toastStack.Position = UDim2.new(0.5, 0, 0, 92)
	toastStack.Size = UDim2.fromOffset(600, 140)
	local toastLayout = Instance.new("UIListLayout")
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toastLayout.Parent = toastStack
	toastStack.Parent = gui

	slotRow = Instance.new("Frame")
	slotRow.Name = "Slots"
	slotRow.AnchorPoint = Vector2.new(0.5, 1)
	slotRow.Position = UDim2.new(0.5, 0, 1, -12)
	slotRow.Size = UDim2.fromOffset((SLOT_SIZE + SLOT_GAP) * 8, SLOT_SIZE + 6)
	slotRow.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = slotRow
	slotRow.Parent = gui

	if UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled then
		local help = Theme.panel(gui, C.panel, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 10, 1, -10),
			Size = UDim2.fromOffset(230, 128),
			BackgroundTransparency = 0.3,
		})
		Theme.padding(help, 8)
		Theme.label(help, "Hold LMB — catch\nRMB — release / throw\n1–8, wheel — slot · Tab — bag\nShift — sprint · E — use\nCtrl — free cursor · M — menu\nSpace in air — glide", 13, {
			TextColor3 = C.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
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
			Theme.pop(sparksLabel.Parent :: GuiObject, if amount > lastSparks then 1.15 else 0.92)
		end
		lastSparks = amount
	end)
	DataController:Observe("bubbles", renderSlots)
	DataController:Observe("wandCapacity", renderSlots)
	for _, key in { "stats", "ranch" } do
		DataController:Observe(key, renderObjective)
	end
	WandController.ActiveSlotChanged:Connect(renderSlots)
	Net.onClientEvent("Notify", function(kind: string, text: string)
		showToast(kind, text)
	end)
end

return HudController
