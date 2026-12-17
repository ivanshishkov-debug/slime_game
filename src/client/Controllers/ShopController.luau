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
local BackpackSkins = require(Config:WaitForChild("BackpackSkins"))
local Rarity = require(Config:WaitForChild("Rarity"))
local VacuumModels = require(Shared:WaitForChild("Visual"):WaitForChild("VacuumModels"))
local Showcase = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Showcase"))
local CapsuleOdds = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("CapsuleOdds"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local ImageAtlas = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ImageAtlas"))
local DataController = require(script.Parent.DataController)
local StoreController = require(script.Parent.StoreController)
local Capacity = require(Shared:WaitForChild("Logic"):WaitForChild("Capacity"))
local PurchaseFx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("PurchaseFx"))
local AimController = require(script.Parent.AimController)
local Widgets = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Widgets"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local C = Theme.COLORS
-- Разделы: модели пылесосов, скины, улучшения (ранч, снаряжение, земли), особое (капсулы, перерождение), заказы, цены.
local TABS = { "Store", "Vacuums", "Skins", "Upgrades", "Special", "Orders", "Prices" }
local TAB_LABELS: { [string]: string } = { Store = "Store", Vacuums = "Vacuum Models", Skins = "Vacuum Skins", Upgrades = "Upgrades", Special = "Special Items", Orders = "Orders", Prices = "Prices" }
local UPGRADE_ORDER: { [string]: number } = { Ranch = 1, Bag = 2, Gear = 3, Zone = 4 }
local TAB_COLORS: { [string]: Color3 } = {
	Store = C.pink,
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

local CATEGORY_COLORS: { [string]: Color3 } = { Ranch = C.green, Gear = C.blue, Zone = C.purple, Bag = C.pink }
-- Картинки разделов (PROMPT 06c): вкладки, кнопки разделов Store, категории улучшений.
local TAB_ART: { [string]: string } = {
	Store = "tab_store",
	Vacuums = "tab_vacuums",
	Skins = "tab_skins",
	Upgrades = "tab_upgrades",
	Special = "tab_special",
	Orders = "tab_orders",
	Prices = "tab_prices",
}
local CATEGORY_ART: { [string]: string } = { Ranch = "cat_ranch", Gear = "cat_gear", Zone = "cat_zone", Bag = "st_expanded_bag" }
local TAB_HEIGHT = 62

-- Иконка + число в строке цены (Sparks или материал). short — красным, если не хватает.
local function priceChip(parent: Instance, art: string, text: string, short: boolean, order: number)
	local chip = Instance.new("Frame")
	chip.BackgroundTransparency = 1
	chip.Size = UDim2.fromOffset(0, 26)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.LayoutOrder = order
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 3)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = chip
	local icon = Theme.itemIcon(chip, art, C.yellow, 26)
	icon.LayoutOrder = 1
	Theme.label(chip, text, 15, {
		FontFace = Theme.FONT_HEAVY,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = if short then C.red else C.ink,
		LayoutOrder = 2,
	})
	chip.Parent = parent
end

-- Карточка улучшения (макет Figma «Shop / Upgrade Card», PROMPT 04b): ореол с иллюстрацией, категория,
-- лента OWNED, цена иконками, кнопка Buy / Owned / причина отказа.
local function upgradeCard(def: any, data: any, order: number)
	local corralIndex = if def.perCorral then selectedCorral else 0
	local ok, reason = Shop.check(data, def.id, corralIndex)
	local owned = reason == "Already owned"
	local accent = CATEGORY_COLORS[def.category] or C.gray
	local card = Theme.panel(list, if owned then C.panel else C.card, { LayoutOrder = order, ClipsDescendants = true })
	Theme.stroke(card, 3)

	-- Ореол: мягкий круг цвета категории за иллюстрацией.
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0)
	halo.Position = UDim2.new(0.5, 0, 0, 14)
	halo.Size = UDim2.fromOffset(108, 108)
	halo.BackgroundColor3 = accent:Lerp(C.white, 0.55)
	halo.BorderSizePixel = 0
	Theme.corner(halo, 54)
	local haloShade = Instance.new("UIGradient")
	haloShade.Rotation = 90
	haloShade.Color = ColorSequence.new(accent:Lerp(C.white, 0.75), accent:Lerp(C.white, 0.35))
	haloShade.Parent = halo
	Theme.stroke(halo, 2.5, accent:Lerp(C.ink, 0.35))
	halo.Parent = card
	local art = Theme.itemIcon(halo, ImageAtlas.upgradeName(def.id), accent, 96)
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	if owned then
		local check = Theme.panel(halo, C.green, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -10, 1, -10), Size = UDim2.fromOffset(30, 30), ZIndex = 6 })
		local round = check:FindFirstChildOfClass("UICorner") :: UICorner
		round.CornerRadius = UDim.new(0.5, 0)
		-- Галочка из двух полосок (в шрифте нет символа ✓).
		for _, bar in { { 0.36, 0.56, 10, 45 }, { 0.58, 0.46, 18, -50 } } do
			local stroke = Instance.new("Frame")
			stroke.BorderSizePixel = 0
			stroke.BackgroundColor3 = C.white
			stroke.AnchorPoint = Vector2.new(0.5, 0.5)
			stroke.Position = UDim2.fromScale(bar[1], bar[2])
			stroke.Size = UDim2.fromOffset(bar[3], 4)
			stroke.Rotation = bar[4]
			stroke.ZIndex = 7
			stroke.Parent = check
		end
	end

	-- Категория (слева сверху).
	local chip = Theme.panel(card, accent, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 4 })
	local chipRound = chip:FindFirstChildOfClass("UICorner") :: UICorner
	chipRound.CornerRadius = UDim.new(0.5, 0)
	local chipPad = Instance.new("UIPadding")
	chipPad.PaddingLeft = UDim.new(0, 10)
	chipPad.PaddingRight = UDim.new(0, 10)
	chipPad.Parent = chip
	local chipRow = Instance.new("UIListLayout")
	chipRow.FillDirection = Enum.FillDirection.Horizontal
	chipRow.VerticalAlignment = Enum.VerticalAlignment.Center
	chipRow.Padding = UDim.new(0, 3)
	chipRow.SortOrder = Enum.SortOrder.LayoutOrder
	chipRow.Parent = chip
	local categoryArt = CATEGORY_ART[def.category]
	if categoryArt and ImageAtlas.has(categoryArt) then
		chipPad.PaddingLeft = UDim.new(0, 4)
		local icon = Theme.itemIcon(chip, categoryArt, accent, 24)
		icon.ZIndex = 5
		icon.LayoutOrder = 1
		for _, child in icon:GetChildren() do
			(child :: GuiObject).ZIndex = 6
		end
	end
	Theme.outlinedLabel(chip, string.upper(def.category or ""), 12, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 5, LayoutOrder = 2 })
	if def.perCorral then
		Theme.label(card, `Corral {selectedCorral}`, 12, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(80, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = C.muted,
			FontFace = Theme.FONT_BODY_HEAVY,
		})
	end

	Theme.label(card, def.displayName, 19, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(10, 128),
		Size = UDim2.new(1, -20, 0, 24),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(card, def.description or "", 12, {
		Position = UDim2.fromOffset(12, 152),
		Size = UDim2.new(1, -24, 0, 32),
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})

	-- Цена: Sparks + материалы иконками (красное число — не хватает).
	local price = Instance.new("Frame")
	price.Name = "Price"
	price.BackgroundTransparency = 1
	price.Position = UDim2.fromOffset(10, 186)
	price.Size = UDim2.new(1, -20, 0, 26)
	local priceRowLayout = Instance.new("UIListLayout")
	priceRowLayout.FillDirection = Enum.FillDirection.Horizontal
	priceRowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	priceRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	priceRowLayout.Padding = UDim.new(0, 10)
	priceRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	priceRowLayout.Parent = price
	price.Parent = card
	if not owned then
		priceChip(price, "spark", tostring(def.cost), (data.sparks or 0) < def.cost, 1)
		local index = 1
		for materialId, count in def.materials or {} do
			index += 1
			local have = (data.materials or {})[materialId] or 0
			local material = Materials.byId[materialId]
			priceChip(price, if material then material.icon else materialId, `{have}/{count}`, have < count, index)
		end
	end

	local caption = if ok then "Buy" elseif owned then "Owned" else (reason or "—")
	local color = if ok then C.green elseif owned then C.panelDark else C.gray
	local button = Theme.button(card, caption, color, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 38),
	})
	if ok then
		button.Activated:Connect(function()
			buy(def)
		end)
	else
		button:SetAttribute("Disabled", true)
	end
end

-- Заказ рынка: «привези N штук» → награда; кнопка активна, когда в пузырях хватает ресурса.
local function orderCard(request: any, index: number, data: any)
	local def = Items[request.itemId]
	local have = Requests.countIn(data.bubbles, request.itemId)
	local ready = have >= request.count
	local card = Theme.panel(list, C.card, { LayoutOrder = index })
	local icon = Theme.itemIcon(card, request.itemId, def.color, 48)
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
	local art = Theme.itemIcon(card, "rebirth", C.yellow, 88)
	art.AnchorPoint = Vector2.new(1, 0)
	art.Position = UDim2.new(1, -14, 0, 10)
	Theme.label(card, `Rebirth {n} → {n + 1}`, 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -32, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lines = {
		`Sparks bonus now: x{Rebirth.multiplier(n)}   after: x{Rebirth.multiplier(n + 1)} (selling and orders)`,
		`Cost: {cost} Sparks. Needs Gloomwood open.`,
		"Resets: Sparks, upgrades, vacuums, corrals and all your Mellows (slime bag too), zone gates, orders.",
		"Keeps: Mellowdex, skins, relics, chests, boss wins, materials, goals and store purchases.",
	}
	Theme.label(card, table.concat(lines, "\n"), 15, {
		Position = UDim2.fromOffset(16, 46),
		Size = UDim2.new(1, -124, 0, 96),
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
	local icon = Theme.itemIcon(row, itemId, def.color, 48)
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

local function capsuleCard(data: any, wide: boolean?)
	local card = Theme.panel(list, Theme.tint(C.purple), { LayoutOrder = 0 })
	Theme.stroke(card, 3, C.purple)
	-- Узкая карточка (Skins) — значок в углу; широкая (Special) — крупная капсула справа.
	local art = Theme.itemIcon(card, "sk_capsule", C.purple, if wide then 130 else 46)
	art.AnchorPoint = Vector2.new(1, 0)
	art.Position = if wide then UDim2.new(1, -40, 0, 14) else UDim2.new(1, -6, 0, 4)
	Theme.label(card, "Skin Capsule", 20, {
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -60, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = true,
	})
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
	local details = Theme.button(card, "Details", C.purple, {
		AnchorPoint = Vector2.new(1, 1),
		Position = if wide then UDim2.new(1, -190, 1, -56) else UDim2.new(1, -8, 1, -54),
		Size = if wide then UDim2.fromOffset(120, 34) else UDim2.fromOffset(74, 28),
	})
	details.Activated:Connect(CapsuleOdds.open)
	local blocked = game:GetService("Players").LocalPlayer:GetAttribute("CapsuleBlocked") ~= false
	local can = data.sparks >= Capsule.COST and not blocked
	local button = Theme.button(card, if blocked then "Not available in your region" else `Open · {Capsule.COST}`, if can then C.yellow else C.gray, {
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

-- Карточка-вход в коллекцию рюкзаков.
local function backpackPromo(data: any)
	local card = Theme.panel(list, Theme.tint(C.pink), { LayoutOrder = 1 })
	Theme.stroke(card, 3, C.pink)
	local owned, total = 0, 0
	for _, def in BackpackSkins.list do
		total += 1
		owned += if data.backpacks.owned[def.id] then 1 else 0
	end
	local art = Theme.itemIcon(card, "tab_backpacks", C.pink, 130)
	art.AnchorPoint = Vector2.new(1, 0)
	art.Position = UDim2.new(1, -40, 0, 14)
	Theme.label(card, "Backpacks", 22, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -190, 0, 26), TextXAlignment = Enum.TextXAlignment.Left })
	Theme.label(card, `Your newest Mellows ride inside: some nap, some float, some race. {owned} of {total} collected.`, 15, {
		Position = UDim2.fromOffset(12, 42),
		Size = UDim2.new(1, -200, 0, 70),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local button = Theme.button(card, "Browse backpacks", C.pink, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 38) })
	button.Activated:Connect(function()
		ShopController:Close()
		local Collection = require(script.Parent:WaitForChild("CollectionController")) :: any
		Collection:Open("Backpacks")
	end)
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
		local locked = Theme.itemIcon(card, "skin_locked", C.panelDark, 86)
		locked.AnchorPoint = Vector2.new(0.5, 0)
		locked.Position = UDim2.new(0.5, 0, 0, 20)
		if ImageAtlas.has("skin_locked") then
			for _, child in locked:GetChildren() do
				if child:IsA("ImageLabel") then
					child.ImageColor3 = Color3.fromRGB(205, 195, 215) -- приглушённо: ещё не открыт
				end
			end
		end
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
	local caption = if equipped then "Equipped" elseif owned then "Equip" elseif skin.store then "Store" elseif skin.exclusive then "Exploration" else "Capsule"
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

-- ===== Вкладка Store (PROMPT 06): временный вид поверх StoreController, пока друг рисует дизайн в Figma =====
local STORE_SECTIONS = { "gamepasses", "products", "inventory", "offers", "donation", "loadouts" }
local SECTION_LABELS: { [string]: string } = { gamepasses = "Passes", products = "Sparks", inventory = "Inventory", offers = "Offers", donation = "Support", loadouts = "Loadouts" }
local SECTION_ART: { [string]: string } = { gamepasses = "sec_passes", products = "st_sparks_small", inventory = "st_expanded_bag", offers = "st_starter_bundle", donation = "st_donate_small", loadouts = "st_loadouts" }
local storeSection = "gamepasses"
local storeMessage = ""
local storeCards: { [string]: Frame } = {} -- карточки последней отрисовки: тряска при ошибке

local function storeCard(view: any, order: number)
	local accent = Color3.fromHex(view.accent or "FFC83D")
	local card = Theme.panel(list, if view.owned then C.panel else C.card, { LayoutOrder = order, ClipsDescendants = true })
	Theme.stroke(card, 3, if view.owned then C.green else C.ink)
	storeCards[view.id] = card
	local halo = Instance.new("Frame")
	halo.AnchorPoint = Vector2.new(0.5, 0)
	halo.Position = UDim2.new(0.5, 0, 0, 14)
	halo.Size = UDim2.fromOffset(84, 84)
	halo.BackgroundColor3 = accent
	halo.BorderSizePixel = 0
	Theme.corner(halo, 42)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(accent:Lerp(C.white, 0.35), accent)
	shade.Parent = halo
	Theme.stroke(halo, 3, accent:Lerp(C.ink, 0.45))
	halo.Parent = card
	if view.art and ImageAtlas.has(view.art) then
		-- Нарисованная иконка (атлас магазина) крупнее ореола: выступает за круг, как на карточках меню.
		halo.BackgroundTransparency = 0.15
		local art = Theme.itemIcon(halo, view.art, accent, 108)
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = UDim2.fromScale(0.5, 0.5)
		art.Name = "Art"
	elseif view.icon and view.icon ~= "" then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(0.9, 0.9)
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Image = view.icon
		image.Parent = halo
	else
		Theme.outlinedLabel(halo, view.glyph or "", 24, { Size = UDim2.fromScale(1, 1) })
	end
	if view.badge then
		local ribbon = Theme.panel(card, C.red, { Position = UDim2.fromOffset(6, 8), Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 4 })
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = ribbon
		Theme.outlinedLabel(ribbon, view.badge, 11, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 5 })
	end
	Theme.label(card, view.displayName, 18, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(10, 104),
		Size = UDim2.new(1, -20, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(card, view.description, 12, {
		Position = UDim2.fromOffset(10, 126),
		Size = UDim2.new(1, -20, 0, 56),
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local pending = view.state == "pending"
	local caption = if pending then "..." elseif view.owned then view.label elseif view.canBuy then view.priceText else (view.reason or view.label)
	local color = if view.owned then C.panelDark elseif pending then C.gray elseif view.canBuy then (if view.currency == "Robux" then C.green else C.yellow) else C.gray
	local button = Theme.button(card, caption, color, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -16, 0, 36),
	})
	if pending then
		PurchaseFx.pending(button) -- бегущие точки, пока открыто окно Roblox
	end
	if view.canBuy and not pending then
		button.Activated:Connect(function()
			StoreController:Purchase(view.id)
		end)
	else
		button:SetAttribute("Disabled", true)
	end
	if view.sandbox then
		Theme.label(card, "Studio test", 10, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(70, 14),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = C.muted,
		})
	end
end

local function loadoutCard(data: any, index: number, slots: number)
	local loadout = (data.loadouts or {})[index] or {}
	local locked = index > slots
	local card = Theme.panel(list, if locked then C.panelDark else C.card, { LayoutOrder = index })
	Theme.stroke(card, 3)
	local vacuum = loadout.vacuum and Vacuums.byId[loadout.vacuum]
	local skin = loadout.skin and VacuumSkins.byId[loadout.skin]
	local badge = Theme.itemIcon(card, "st_loadouts", C.blue, 44)
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -8, 0, 6)
	Theme.label(card, `Loadout {index}`, 18, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 22) })
	Theme.label(card, if locked then "Extra Vacuum Loadout pass" elseif vacuum then `{vacuum.displayName}\n{if skin then skin.displayName else ""}` else "Empty", 13, {
		Position = UDim2.fromOffset(10, 36),
		Size = UDim2.new(1, -20, 0, 40),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = C.muted,
	})
	if locked then
		return
	end
	local function act(action: string)
		local result = Net.invokeServer("LoadoutAction", action, index)
		local ok = type(result) == "table" and result.ok == true
		AudioManager.play(if ok then "purchase" else "not_enough")
		storeMessage = if ok then "" else (type(result) == "table" and result.reason or "Failed")
		render()
	end
	local save = Theme.button(card, "Save current", C.blue, { Position = UDim2.new(0, 8, 1, -44), Size = UDim2.new(0.5, -12, 0, 36) })
	save.Activated:Connect(function()
		act("save")
	end)
	local equip = Theme.button(card, "Equip", if vacuum then C.green else C.gray, { Position = UDim2.new(0.5, 4, 1, -44), Size = UDim2.new(0.5, -12, 0, 36) })
	if vacuum then
		equip.Activated:Connect(function()
			act("apply")
		end)
	else
		equip:SetAttribute("Disabled", true)
	end
end

local function renderStore(data: any)
	Theme.label(corralRow, "", 1, { Size = UDim2.fromOffset(0, 34), LayoutOrder = 0 })
	for index, section in STORE_SECTIONS do
		local b = Theme.button(corralRow, SECTION_LABELS[section], if section == storeSection then C.pink else C.panelDark, {
			Size = UDim2.fromOffset(92, 36),
			LayoutOrder = index,
		})
		Theme.buttonArt(b, SECTION_ART[section], 26, "left")
		b.Activated:Connect(function()
			storeSection = section
			storeMessage = ""
			render()
		end)
	end
	local summary = Capacity.summary(data, workspace:GetServerTimeNow())
	local boost = StoreController:GetBoosterLeft()
	local info = `Bag {summary.bag.used}/{summary.bag.max} · Stack {summary.stack.max} · Loadouts {summary.loadouts.max}`
	if boost > 0 then
		info ..= ` · Boost {math.ceil(boost / 60)}m`
	end
	Theme.label(corralRow, if storeMessage ~= "" then storeMessage else info, 12, {
		Size = UDim2.fromOffset(150, 34),
		LayoutOrder = 20,
		TextColor3 = if storeMessage ~= "" then C.red else C.muted,
		TextWrapped = true,
		FontFace = Theme.FONT_BODY_HEAVY,
	})
	if storeSection == "loadouts" then
		grid.CellSize = UDim2.new(1 / 3, -8, 0, 140)
		local slots = Capacity.loadouts(data)
		for index = 1, math.max(slots, Capacity.loadouts({ store = { passes = { extra_loadout = true } } })) do
			loadoutCard(data, index, slots)
		end
		return
	end
	grid.CellSize = UDim2.new(1 / 3, -8, 0, 236)
	table.clear(storeCards)
	for order, view in StoreController:GetItems(storeSection) do
		storeCard(view, order)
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
	corralRow.Visible = activeTab == "Upgrades" or activeTab == "Store"
	selectedCorral = math.clamp(selectedCorral, 1, #data.ranch.corrals)
	if activeTab == "Upgrades" then
		local corralArt = Theme.itemIcon(corralRow, "corral", C.green, 34)
		corralArt.LayoutOrder = -1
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
	local top = TAB_HEIGHT + if corralRow.Visible then 52 else 10
	list.Position = UDim2.fromOffset(0, top)
	list.Size = UDim2.new(1, 0, 1, -top)

	clear(list)
	if activeTab == "Store" then
		rebirthArmed = false
		renderStore(data)
		return
	end
	grid.CellSize = if activeTab == "Special" then UDim2.new(1, -8, 0, 210)
		elseif activeTab == "Vacuums" then UDim2.new(0.5, -8, 0, 196)
		elseif activeTab == "Skins" then UDim2.new(0.25, -8, 0, 196)
		elseif activeTab == "Upgrades" then UDim2.new(1 / 3, -8, 0, 266)
		else UDim2.new(0.5, -8, 0, 118)
	if activeTab ~= "Special" then
		rebirthArmed = false
	end
	if activeTab == "Special" then
		capsuleCard(data, true)
		backpackPromo(data)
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
	tabRow.Size = UDim2.new(1, 0, 0, TAB_HEIGHT)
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
		Theme.buttonArt(tab, TAB_ART[name], 36, "top")
		tab.Activated:Connect(function()
			activeTab = name
			render()
		end)
	end

	corralRow = Instance.new("Frame")
	corralRow.BackgroundTransparency = 1
	corralRow.Position = UDim2.fromOffset(0, TAB_HEIGHT + 8)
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
	CapsuleOdds.close()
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
	-- Studio: открыть вкладку без мыши (dev-команда «shopui Upgrades» ставит атрибут игроку).
	if game:GetService("RunService"):IsStudio() then
		player:GetAttributeChangedSignal("DevOpenShop"):Connect(function()
			local tab = player:GetAttribute("DevOpenShop")
			if tab == "Odds" then
				CapsuleOdds.open()
				return
			end
			if type(tab) == "string" and tab ~= "" then
				ShopController:Open(tab)
			else
				ShopController:Close()
			end
		end)
	end
	for _, key in { "sparks", "upgrades", "ranch", "wandCapacity", "unlockedZones", "mellowdex", "requests", "bubbles", "rebirths", "vacuums", "skins" } do
		DataController:Observe(key, function()
			render()
		end)
	end
	StoreController.Changed:Connect(function()
		if activeTab == "Store" then
			render()
		end
	end)
	StoreController.PurchaseResult:Connect(function(itemId: string, ok: boolean, message: string)
		storeMessage = if ok then "" else message
		render()
		if not ok then
			AudioManager.play("not_enough")
			local card = storeCards[itemId]
			if card and card.Parent then
				PurchaseFx.shake(card)
			end
		end
	end)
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
