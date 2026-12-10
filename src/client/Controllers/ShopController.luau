--!strict
--[[
	ShopController — окно рынка (UI/Theme): вкладки Vacuums / Skins / Ranch / Gear / Zone / Prices.
	Улучшения — карточки (иконка, название, описание, цена, кнопка Buy / Owned / причина). Для улучшений загона —
	выбор загона. Prices — текущие цены продажи ресурсов (продают на Sell Station в хабе).
	Открывается кнопкой Shop в HUD или промптом рынка в хабе (ShopPrompt). Пока открыто — курсор свободен.
	Доступность считается Logic/Shop, окончательно решает сервер (ShopPurchase).
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Upgrades = require(Config:WaitForChild("Upgrades"))
local Items = require(Config:WaitForChild("Items"))
local Net = require(Shared:WaitForChild("Net"))
local Requests = require(Shared:WaitForChild("Logic"):WaitForChild("Requests"))
local Rebirth = require(Shared:WaitForChild("Logic"):WaitForChild("Rebirth"))
local Shop = require(Shared:WaitForChild("Logic"):WaitForChild("Shop"))
local Capsule = require(Shared:WaitForChild("Logic"):WaitForChild("Capsule"))
local Vacuums = require(Config:WaitForChild("Vacuums"))
local Materials = require(Config:WaitForChild("Materials"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))
local Rarity = require(Config:WaitForChild("Rarity"))
local VacuumModels = require(Shared:WaitForChild("Visual"):WaitForChild("VacuumModels"))
local Showcase = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Showcase"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)
local Widgets = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Widgets"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local C = Theme.COLORS
-- Разделы: модели пылесосов, скины, улучшения (ранч, снаряжение, земли), особое (капсулы, перерождение), заказы, цены.
local TABS = { "Vacuums", "Skins", "Upgrades", "Special", "Orders", "Prices" }
local TAB_LABELS: { [string]: string } = { Vacuums = "Vacuum Models", Skins = "Vacuum Skins", Upgrades = "Upgrades", Special = "Special Items", Orders = "Orders", Prices = "Prices" }
local UPGRADE_ORDER: { [string]: number } = { Ranch = 1, Gear = 2, Zone = 3 }
local TAB_COLORS: { [string]: Color3 } = {
	Vacuums = C.blue,
	Skins = C.purple,
	Upgrades = C.green,
	Special = C.yellow,
	Orders = C.pink,
	Prices = C.yellow,
}
local UNLOCK_REASON = "Shop"

local ShopController = {
	Name = "ShopController",
}

local player = Players.LocalPlayer
local window: Frame
local tabRow: Frame
local corralRow: Frame
local list: ScrollingFrame
local grid: UIGridLayout
local activeTab = "Vacuums"
local selectedCorral = 1
local prices: { [string]: number } = {}
local busy = false
local render: () -> ()

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function buy(def: any)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("ShopPurchase", def.id, if def.perCorral then selectedCorral else 0)
	busy = false
	local ok = result == true or (type(result) == "table" and result.ok == true)
	AudioManager.play(if ok then "purchase" else "not_enough")
	render()
end

local function upgradeCard(def: any, data: any, order: number)
	local card = Theme.panel(list, C.card, { LayoutOrder = order })
	local corralIndex = if def.perCorral then selectedCorral else 0
	local ok, reason = Shop.check(data, def.id, corralIndex)
	local owned = reason == "Already owned"

	local icon = Theme.cube(card, TAB_COLORS[def.category] or C.gray, 44)
	icon.Position = UDim2.fromOffset(8, 8)
	Theme.label(card, def.displayName, 18, {
		Position = UDim2.fromOffset(60, 6),
		Size = UDim2.new(1, -68, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(card, def.description or "", 13, {
		Position = UDim2.fromOffset(60, 30),
		Size = UDim2.new(1, -68, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	-- Цена: Sparks и, если нужно, материалы исследования (Config/Materials).
	local materialText = {}
	for materialId, count in def.materials or {} do
		local material = Materials.byId[materialId]
		local have = (data.materials or {})[materialId] or 0
		table.insert(materialText, `{have}/{count} {if material then material.displayName else materialId}`)
	end
	Theme.label(card, `{def.cost}`, 18, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 34, 1, if #materialText > 0 then -24 else -10),
		Size = UDim2.fromOffset(80, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if #materialText > 0 then
		Theme.label(card, table.concat(materialText, " · "), 11, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -6),
			Size = UDim2.new(0.45, -12, 0, 16),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.deep(C.blue),
			FontFace = Theme.FONT_BODY_HEAVY,
		})
	end
	local coin = Instance.new("Frame")
	coin.BackgroundColor3 = C.yellow
	coin.BorderSizePixel = 0
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.Position = UDim2.new(0, 20, 1, if #materialText > 0 then -37 else -23)
	coin.Size = UDim2.fromOffset(14, 14)
	coin.Rotation = 45
	Theme.stroke(coin, 2)
	coin.Parent = card

	local caption = if ok then "Buy" elseif owned then "Owned" else (reason or "—")
	local color = if ok then C.green elseif owned then C.panelDark else C.gray
	local button = Theme.button(card, caption, color, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -8),
		Size = UDim2.new(0.55, 0, 0, 38),
	})
	if ok then
		button.Activated:Connect(function()
			buy(def)
		end)
	end
end

-- Заказ рынка: «привези N штук» → награда; кнопка активна, когда в пузырях хватает ресурса.
local function orderCard(request: any, index: number, data: any)
	local def = Items[request.itemId]
	local have = Requests.countIn(data.bubbles, request.itemId)
	local ready = have >= request.count
	local card = Theme.panel(list, C.card, { LayoutOrder = index })
	local icon = Theme.cube(card, def.color, 44)
	icon.Position = UDim2.fromOffset(10, 10)
	Theme.label(card, `Deliver {request.count} × {def.displayName}`, 17, {
		Position = UDim2.fromOffset(64, 8),
		Size = UDim2.new(1, -72, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = true,
	})
	Theme.label(card, `In bubbles: {have} / {request.count}`, 13, {
		Position = UDim2.fromOffset(64, 34),
		Size = UDim2.new(1, -72, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = if ready then Theme.deep(C.green) else C.muted,
	})
	Theme.label(card, `+{request.reward}`, 20, {
		FontFace = Theme.FONT_HEAVY,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -10),
		Size = UDim2.fromOffset(90, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.deep(C.yellow),
	})
	local button = Theme.button(card, if ready then "Deliver" else "Need more", if ready then C.green else C.gray, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -10),
		Size = UDim2.fromOffset(130, 36),
	})
	if ready then
		button.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			Net.invokeServer("RequestDeliver", index)
			busy = false
			render()
		end)
	end
end

-- Вкладка Rebirth: что даёт и что сбрасывает перерождение; кнопка с подтверждением (второй клик).
local rebirthArmed = false
local function rebirthCard(data: any)
	local n = data.rebirths or 0
	local cost = Rebirth.cost(n)
	local ok, reason = Rebirth.check(data)
	local card = Theme.panel(list, C.card, { LayoutOrder = 1 })
	Theme.label(card, `Rebirth {n} → {n + 1}`, 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -32, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lines = {
		`Sparks bonus now: x{Rebirth.multiplier(n)}   after: x{Rebirth.multiplier(n + 1)} (selling and orders)`,
		`Cost: {cost} Sparks. Needs Gloomwood open.`,
		"Resets: Sparks, upgrades, corrals and their Mellows, zone gates, bubbles, orders.",
		"Keeps: Mellowdex, lanterns, stats.",
	}
	Theme.label(card, table.concat(lines, "\n"), 15, {
		Position = UDim2.fromOffset(16, 46),
		Size = UDim2.new(1, -32, 0, 96),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local text = if not ok then (reason or "Locked") elseif rebirthArmed then "Sure? Click again" else "Rebirth"
	local button = Theme.button(card, text, if not ok then C.gray elseif rebirthArmed then C.pink else C.yellow, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -12),
		Size = UDim2.fromOffset(220, 44),
	})
	if ok then
		button.Activated:Connect(function()
			if busy then
				return
			end
			if not rebirthArmed then
				rebirthArmed = true
				render()
				return
			end
			busy = true
			rebirthArmed = false
			Net.invokeServer("RebirthRequest")
			busy = false
			render()
		end)
	end
end

local function priceRow(itemId: string, price: number, order: number)
	local def = Items[itemId]
	local row = Theme.panel(list, C.card, { LayoutOrder = order })
	local icon = Theme.cube(row, def.color, 44)
	icon.Position = UDim2.fromOffset(8, 8)
	Theme.label(row, def.displayName, 18, {
		Position = UDim2.fromOffset(60, 8),
		Size = UDim2.new(1, -68, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Theme.label(row, if def.kind == "ChordGem" then "Rare Chord Gem" else "Mellow drop", 13, {
		Position = UDim2.fromOffset(60, 32),
		Size = UDim2.new(1, -68, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.muted,
	})
	Theme.label(row, `{price} each`, 20, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -10),
		Size = UDim2.fromOffset(150, 30),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
end

-- ===== Пылесосы и скины =====

local function statBar(card: Instance, label: string, value: number, maxValue: number, y: number, color: Color3)
	Theme.label(card, label, 12, {
		Position = UDim2.fromOffset(150, y),
		Size = UDim2.fromOffset(62, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.muted,
	})
	local track = Theme.panel(card, C.slot, { Position = UDim2.fromOffset(214, y + 2), Size = UDim2.new(1, -224, 0, 10) })
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = color
	bar.Size = UDim2.fromScale(math.clamp(value / maxValue, 0.04, 1), 1)
	Theme.corner(bar, 5)
	bar.Parent = track
end

local function vacuumModel(vacuumId: string, skinId: string?): Model
	local model = VacuumModels.build(Vacuums.get(vacuumId).style)
	VacuumModels.applySkin(model, skinId)
	return model
end

local function vacuumAction(action: string, id: string)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("VacuumAction", action, id)
	busy = false
	if type(result) == "table" and not result.ok and result.reason then
		Theme.pop(window)
		AudioManager.play("not_enough")
	elseif type(result) == "table" and result.ok then
		AudioManager.play(if action == "buy" then "purchase" else "equip")
	end
	render()
end

local function vacuumCard(def: any, data: any, order: number)
	local owned = data.vacuums.owned[def.id] == true
	local equipped = data.vacuums.equipped == def.id
	local card = Theme.panel(list, if equipped then Theme.tint(C.blue) else C.card, { LayoutOrder = order })
	if equipped then
		Theme.stroke(card, 3, C.blue)
	end
	Showcase.preview(card, vacuumModel(def.id, data.skins.equipped), {
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(140, 140),
	})
	Theme.label(card, def.displayName, 19, {
		Position = UDim2.fromOffset(150, 6),
		Size = UDim2.new(1, -158, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(card, `Tier {def.order} · {def.tagline}`, 12, {
		Position = UDim2.fromOffset(150, 30),
		Size = UDim2.new(1, -158, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local last = Vacuums.list[#Vacuums.list]
	statBar(card, `Power {def.power}`, def.power, last.power, 64, C.pink)
	statBar(card, `Tank {def.capacity}`, def.capacity, 8, 82, C.yellow)
	statBar(card, "Suction", 1 / def.hold, 1 / last.hold, 100, C.green)
	statBar(card, `Range {def.range}`, def.range, last.range, 118, C.blue)

	local caption, color, action = "", C.gray, nil :: string?
	if equipped then
		caption, color = "Equipped", C.panelDark
	elseif owned then
		caption, color, action = "Equip", C.blue, "equip"
	else
		local ok, reason = Shop.checkVacuum(data, def.id)
		if ok then
			caption, color, action = `Buy · {def.cost}`, C.green, "buy"
		else
			caption = if reason == "Not enough Sparks" then `{def.cost} Sparks` else (reason or "—")
		end
	end
	local button = Theme.button(card, caption, color, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -8),
		Size = UDim2.new(1, -16, 0, 40),
	})
	if action then
		button.Activated:Connect(function()
			vacuumAction(action :: string, def.id)
		end)
	end
end

local function skinAction(action: string, id: string?)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("SkinAction", action, id)
	busy = false
	if type(result) == "table" and not result.ok then
		AudioManager.play("not_enough")
	elseif action == "equip" then
		AudioManager.play("equip")
	end
	if action == "open" and type(result) == "table" and result.ok then
		local skin = VacuumSkins.get(result.skinId)
		local data = DataController:Get()
		Showcase.show({
			title = "SKIN UNLOCKED",
			name = skin.displayName,
			rarity = skin.rarity,
			model = vacuumModel(if data then data.vacuums.equipped else Vacuums.STARTER, skin.id),
			note = if result.duplicate then `Duplicate · +{result.refund} Sparks back` else skin.theme,
			badge = if result.duplicate then nil else "NEW!",
		})
	end
	render()
end

local function capsuleCard(data: any)
	local card = Theme.panel(list, Theme.tint(C.purple), { LayoutOrder = 0 })
	Theme.stroke(card, 3, C.purple)
	Theme.label(card, "Skin Capsule", 20, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24) })
	local y = 36
	for _, id in Rarity.ORDER do
		local odds = Capsule.odds()[id]
		if odds then
			local r = Rarity.get(id)
			Theme.label(card, `{r.displayName}  {string.format("%.1f", odds)}%`, 13, {
				Position = UDim2.fromOffset(12, y),
				Size = UDim2.new(1, -24, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Theme.deep(r.color),
			})
			y += 17
		end
	end
	local can = data.sparks >= Capsule.COST
	local button = Theme.button(card, `Open · {Capsule.COST}`, if can then C.yellow else C.gray, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -16, 0, 38),
	})
	if can then
		button.Activated:Connect(function()
			skinAction("open", nil)
		end)
	end
end

local function skinCard(skin: any, data: any, order: number)
	local owned = data.skins.owned[skin.id] == true
	local equipped = data.skins.equipped == skin.id
	local rarity = Rarity.get(skin.rarity)
	local card = Theme.panel(list, C.card, { LayoutOrder = order })
	Theme.stroke(card, if equipped then 3 else 2, rarity.color)
	local strip = Instance.new("Frame")
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = rarity.color
	strip.Size = UDim2.new(1, 0, 0, 6)
	strip.Parent = card
	if owned then
		Showcase.preview(card, vacuumModel(data.vacuums.equipped, skin.id), {
			Position = UDim2.fromOffset(6, 10),
			Size = UDim2.new(1, -12, 0, 104),
		})
	else
		Theme.label(card, "?", 54, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 90), TextColor3 = C.panelDark })
	end
	Theme.label(card, if owned then skin.displayName else "Locked", 15, {
		Position = UDim2.fromOffset(6, 116),
		Size = UDim2.new(1, -12, 0, 20),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(card, rarity.displayName, 12, {
		Position = UDim2.fromOffset(6, 136),
		Size = UDim2.new(1, -12, 0, 14),
		TextColor3 = Theme.deep(rarity.color),
	})
	local caption = if equipped then "Equipped" elseif owned then "Equip" elseif skin.exclusive then "Exploration" else "Capsule"
	local button = Theme.button(card, caption, if equipped then C.panelDark elseif owned then C.blue else C.gray, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(1, -12, 0, 32),
	})
	if owned and not equipped then
		button.Activated:Connect(function()
			skinAction("equip", skin.id)
		end)
	end
end

render = function()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	for _, tab in tabRow:GetChildren() do
		if tab:IsA("TextButton") then
			Theme.setButton(tab, nil, if tab.Name == activeTab then TAB_COLORS[tab.Name] else C.panelDark)
		end
	end

	clear(corralRow)
	corralRow.Visible = activeTab == "Upgrades"
	selectedCorral = math.clamp(selectedCorral, 1, #data.ranch.corrals)
	if corralRow.Visible then
		Theme.label(corralRow, "Corral:", 16, { Size = UDim2.fromOffset(64, 34), LayoutOrder = 0 })
		for index = 1, #data.ranch.corrals do
			local b = Theme.button(corralRow, tostring(index), if index == selectedCorral then C.yellow else C.panelDark, {
				Size = UDim2.fromOffset(44, 36),
				LayoutOrder = index,
			})
			b.Activated:Connect(function()
				selectedCorral = index
				render()
			end)
		end
	end
	list.Position = UDim2.fromOffset(0, if corralRow.Visible then 98 else 56)
	list.Size = UDim2.new(1, 0, 1, if corralRow.Visible then -98 else -56)

	clear(list)
	grid.CellSize = if activeTab == "Special" then UDim2.new(1, -8, 0, 210)
		elseif activeTab == "Vacuums" then UDim2.new(0.5, -8, 0, 196)
		elseif activeTab == "Skins" then UDim2.new(0.25, -8, 0, 196)
		else UDim2.new(0.5, -8, 0, 118)
	if activeTab ~= "Special" then
		rebirthArmed = false
	end
	if activeTab == "Special" then
		capsuleCard(data)
		rebirthCard(data)
		return
	end
	if activeTab == "Vacuums" then
		for order, def in Vacuums.list do
			vacuumCard(def, data, order)
		end
		return
	end
	if activeTab == "Skins" then
		capsuleCard(data)
		local skins = table.clone(VacuumSkins.list)
		table.sort(skins, function(a, b)
			local ra, rb = Rarity.get(a.rarity).order, Rarity.get(b.rarity).order
			return if ra == rb then a.displayName < b.displayName else ra < rb
		end)
		for order, skin in skins do
			skinCard(skin, data, order)
		end
		return
	end
	if activeTab == "Orders" then
		for index, request in data.requests or {} do
			orderCard(request, index, data)
		end
		return
	end
	if activeTab == "Prices" then
		local ids = {}
		for itemId in prices do
			if Items[itemId] then
				table.insert(ids, itemId)
			end
		end
		table.sort(ids, function(a, b)
			return prices[a] < prices[b]
		end)
		for order, itemId in ids do
			priceRow(itemId, prices[itemId], order)
		end
		return
	end
	local defs = {}
	for _, def in Upgrades do
		table.insert(defs, def)
	end
	table.sort(defs, function(a, b)
		local ca, cb = UPGRADE_ORDER[a.category] or 9, UPGRADE_ORDER[b.category] or 9
		return if ca == cb then a.cost < b.cost else ca < cb
	end)
	for order, def in defs do
		upgradeCard(def, data, order)
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Market", C.pink, function()
		ShopController:Close()
	end)

	tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.new(1, 0, 0, 46)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow
	tabRow.Parent = body
	for order, name in TABS do
		local tab = Theme.button(tabRow, TAB_LABELS[name] or name, C.panelDark, {
			Name = name,
			Size = UDim2.new(1 / #TABS, -5, 1, 0),
			LayoutOrder = order,
		})
		tab.Activated:Connect(function()
			activeTab = name
			render()
		end)
	end

	corralRow = Instance.new("Frame")
	corralRow.BackgroundTransparency = 1
	corralRow.Position = UDim2.fromOffset(0, 54)
	corralRow.Size = UDim2.new(1, 0, 0, 38)
	local corralLayout = Instance.new("UIListLayout")
	corralLayout.FillDirection = Enum.FillDirection.Horizontal
	corralLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	corralLayout.Padding = UDim.new(0, 6)
	corralLayout.SortOrder = Enum.SortOrder.LayoutOrder
	corralLayout.Parent = corralRow
	corralRow.Parent = body

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.muted
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -8, 0, 118)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = list
	list.Parent = body

	gui.Parent = player:WaitForChild("PlayerGui")
end

function ShopController.Open(_self, tab: string?)
	if tab then
		activeTab = tab
	end
	if window.Visible then
		render()
		return
	end
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	AudioManager.pushMusic("shop")
	render()
end

function ShopController.Close(_self)
	if not window.Visible then
		return
	end
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
	AudioManager.popMusic("shop")
end

function ShopController.Toggle(_self)
	if window.Visible then
		ShopController:Close()
	else
		ShopController:Open()
	end
end

function ShopController.IsOpen(_self): boolean
	return window.Visible
end

function ShopController.Start(_self)
	build()
	for _, key in { "sparks", "upgrades", "ranch", "wandCapacity", "unlockedZones", "mellowdex", "requests", "bubbles", "rebirths", "vacuums", "skins" } do
		DataController:Observe(key, function()
			render()
		end)
	end
	Net.onClientEvent("MarketPrices", function(newPrices: { [string]: number })
		prices = newPrices
		render()
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "ShopPrompt" then
			ShopController:Open()
		end
	end)
end

return ShopController
