--!strict
--[[
	CollectionController — коллекции пылесосов, их скинов и рюкзаков (одно окно, три вкладки).
	Слева — сетка карточек (миниатюра 3D, имя, рамка цвета редкости, состояние Owned / Locked / Equipped),
	сверху — фильтры: Skins — по редкости и по наличию (All / Owned / Locked); Vacuums — All / Owned / Locked.
	Справа — большой интерактивный 3D-просмотр (UI/Preview3D) выбранного предмета, имя, редкость, описание,
	характеристики (пылесос) или тема (скин) и действия:
	  пылесос — Equip / Buy (VacuumAction) / причина блокировки;
	  скин — Equip / Unequip (вернуть Graphite) / «Get from capsule» (открывает магазин на вкладке Skins).
	Сравнение: у скина есть переключатель модели ◀ ▶ — тот же скин на любой модели пылесоса.
	Все действия проверяет сервер; окно перерисовывается по изменениям data.vacuums / data.skins / sparks.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Vacuums = require(Config:WaitForChild("Vacuums"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))
local BackpackSkins = require(Config:WaitForChild("BackpackSkins"))
local Rarity = require(Config:WaitForChild("Rarity"))
local Net = require(Shared:WaitForChild("Net"))
local Shop = require(Shared:WaitForChild("Logic"):WaitForChild("Shop"))
local VacuumModels = require(Shared:WaitForChild("Visual"):WaitForChild("VacuumModels"))
local BackpackModels = require(Shared:WaitForChild("Visual"):WaitForChild("BackpackModels"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local Preview3D = require(UI:WaitForChild("Preview3D"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Collection"

local CollectionController = {
	Name = "CollectionController",
}

-- Редкость модели пылесоса — по уровню (для оформления коллекции).
local VACUUM_RARITY = { "Common", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

local window: Frame
local filterRow: Frame
local grid: ScrollingFrame
local detail: Frame
local preview: Preview3D.View
local tabs: any
local activeTab = "Vacuums"
local rarityFilter = "All"
local ownFilter = "All"
local selectedVacuum = Vacuums.STARTER
local selectedSkin = VacuumSkins.DEFAULT
local selectedBackpack = BackpackSkins.DEFAULT
local compareModel: string? = nil
local busy = false
local render: () -> ()

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function vacuumModel(vacuumId: string, skinId: string?): Model
	local model = VacuumModels.build(Vacuums.get(vacuumId).style)
	VacuumModels.applySkin(model, skinId)
	return model
end

local function card(order: number, name: string, rarity: string, state: string, selected: boolean, model: Model?, onClick: () -> ())
	local def = Rarity.get(rarity)
	local button = Instance.new("TextButton")
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundColor3 = if selected then Theme.tint(def.color, 0.55) else C.card
	button.BorderSizePixel = 0
	button.LayoutOrder = order
	Theme.corner(button, 14)
	Theme.stroke(button, if selected then 3 else 2, def.color)
	button.Parent = grid
	if model then
		Preview3D.thumbnail(button, model, { Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -46) }, state == "Locked")
	end
	Theme.label(button, name, 14, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -20),
		Size = UDim2.new(1, -12, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local stateColor = if state == "Equipped" then Theme.deep(C.green) elseif state == "Owned" then Theme.deep(C.blue) else C.muted
	Theme.label(button, state, 12, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -4),
		Size = UDim2.new(1, -12, 0, 16),
		TextColor3 = stateColor,
	})
	local strip = Instance.new("Frame")
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = def.color
	strip.Size = UDim2.new(1, 0, 0, 4)
	strip.Parent = button
	button.MouseEnter:Connect(function()
		AudioManager.play("ui_hover")
	end)
	button.Activated:Connect(function()
		AudioManager.play("ui_tab")
		onClick()
	end)
end

local function statLine(parent: Instance, y: number, text: string, value: number, maxValue: number, color: Color3)
	Theme.label(parent, text, 14, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(0.4, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.muted })
	local track = Theme.panel(parent, C.slot, { Position = UDim2.new(0.42, 0, 0, y + 4), Size = UDim2.new(0.58, 0, 0, 10) })
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color
	fill.Size = UDim2.fromScale(math.clamp(value / maxValue, 0.05, 1), 1)
	Theme.corner(fill, 5)
	fill.Parent = track
end

local function action(remote: string, verb: string, id: string?)
	if busy then
		return
	end
	busy = true
	local spinner = Widgets.loading(detail)
	local result = Net.invokeServer(remote, verb, id)
	spinner:Destroy()
	busy = false
	if type(result) == "table" and result.ok then
		AudioManager.play(if verb == "buy" then "purchase" else "equip")
	else
		AudioManager.play("ui_error")
		Theme.pop(detail, 1.03)
	end
	render()
end

local function detailPanel(title: string, rarity: string, description: string)
	for _, child in detail:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "Preview3D" then
			child:Destroy()
		end
	end
	Theme.label(detail, title, 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.new(0, 0, 0.52, 4),
		Size = UDim2.new(1, -100, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Widgets.rarityTag(detail, rarity, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0.52, 8), Size = UDim2.fromOffset(96, 22) })
	Theme.label(detail, description, 14, {
		Position = UDim2.new(0, 0, 0.52, 36),
		Size = UDim2.new(1, 0, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
end

local function renderVacuumDetail(data: any)
	local def = Vacuums.get(selectedVacuum)
	local rarity = VACUUM_RARITY[def.order] or "Common"
	preview:setSilhouette(false)
	preview:setModel(vacuumModel(def.id, data.skins.equipped), rarity)
	detailPanel(def.displayName, rarity, `Tier {def.order} · {def.tagline}`)
	local stats = Instance.new("Frame")
	stats.BackgroundTransparency = 1
	stats.Position = UDim2.new(0, 0, 0.52, 76)
	stats.Size = UDim2.new(1, 0, 0, 80)
	stats.Parent = detail
	local last = Vacuums.list[#Vacuums.list]
	statLine(stats, 0, `Power {def.power}`, def.power, last.power, C.pink)
	statLine(stats, 20, `Tank {def.capacity}`, def.capacity, 8, C.yellow)
	statLine(stats, 40, `Suction {string.format("%.2f", def.hold)}s`, 1 / def.hold, 1 / last.hold, C.green)
	statLine(stats, 60, `Range {def.range}`, def.range, last.range, C.blue)
	local owned = data.vacuums.owned[def.id] == true
	local equipped = data.vacuums.equipped == def.id
	local caption, color, verb = "", C.gray, nil :: string?
	if equipped then
		caption, color = "Equipped", C.panelDark
	elseif owned then
		caption, color, verb = "Equip", C.blue, "equip"
	else
		local ok, reason = Shop.checkVacuum(data, def.id)
		if ok then
			caption, color, verb = `Buy · {def.cost} Sparks`, C.green, "buy"
		else
			caption = if reason == "Not enough Sparks" then `{def.cost} Sparks needed` else (reason or "Locked")
		end
	end
	local button = Theme.button(detail, caption, color, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 44) })
	if verb then
		button.Activated:Connect(function()
			action("VacuumAction", verb :: string, def.id)
		end)
	end
end

local function renderSkinDetail(data: any)
	local skin = VacuumSkins.get(selectedSkin)
	local owned = data.skins.owned[skin.id] == true
	local equipped = data.skins.equipped == skin.id
	local modelId = compareModel or data.vacuums.equipped
	preview:setSilhouette(not owned)
	preview:setModel(vacuumModel(modelId, skin.id), skin.rarity)
	detailPanel(if owned then skin.displayName else `{skin.displayName} (locked)`, skin.rarity, skin.theme)
	-- Сравнение: тот же скин на любой модели.
	local switcher = Instance.new("Frame")
	switcher.BackgroundTransparency = 1
	switcher.Position = UDim2.new(0, 0, 0.52, 80)
	switcher.Size = UDim2.new(1, 0, 0, 36)
	switcher.Parent = detail
	local index = Vacuums.get(modelId).order
	local function shift(delta: number)
		local nextIndex = (index - 1 + delta) % #Vacuums.list + 1
		compareModel = Vacuums.list[nextIndex].id
		render()
	end
	local left = Theme.button(switcher, "<", C.panelDark, { Size = UDim2.fromOffset(40, 36) })
	left.Activated:Connect(function()
		shift(-1)
	end)
	Theme.label(switcher, `On: {Vacuums.get(modelId).displayName}`, 15, { Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -92, 1, 0) })
	local right = Theme.button(switcher, ">", C.panelDark, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(40, 36) })
	right.Activated:Connect(function()
		shift(1)
	end)
	local caption, color, verb, id = "", C.gray, nil :: string?, nil :: string?
	if equipped and skin.id ~= VacuumSkins.DEFAULT then
		caption, color, verb, id = "Unequip", C.panelDark, "equip", VacuumSkins.DEFAULT
	elseif equipped then
		caption, color = "Equipped", C.panelDark
	elseif owned then
		caption, color, verb, id = "Equip", C.blue, "equip", skin.id
	else
		caption, color = "Get from a Skin Capsule", C.purple
	end
	local button = Theme.button(detail, caption, color, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 44) })
	button.Activated:Connect(function()
		if verb then
			action("SkinAction", verb :: string, id)
		elseif not owned then
			CollectionController:Close()
			local ShopController = require(script.Parent.ShopController) :: any
			ShopController:Open("Skins")
		end
	end)
end

-- Рюкзаки: превью с примером слаймов внутри, покупка за Sparks, «снять» возвращает Explorer Pack.
local function backpackPreview(id: string, big: boolean?): Model
	local model = BackpackModels.demo(id)
	if big then
		return model -- большой просмотр смотрит со стороны +Z, туда же смотрит и рюкзак
	end
	-- Миниатюра показывает −Z: разворачиваем саму точку опоры.
	local rig = model.PrimaryPart :: BasePart
	rig.PivotOffset = CFrame.Angles(0, math.pi, 0)
	model:PivotTo(CFrame.identity)
	return model
end

local function renderBackpackDetail(data: any)
	local def = BackpackSkins.get(selectedBackpack)
	local owned = data.backpacks.owned[def.id] == true
	local equipped = data.backpacks.equipped == def.id
	preview:setSilhouette(false)
	preview:setModel(backpackPreview(def.id, true), def.rarity)
	detailPanel(def.displayName, def.rarity, def.theme)
	Theme.label(detail, "Looks only: bag size stays the same. Your newest Mellows ride inside.", 13, {
		Position = UDim2.new(0, 0, 0.52, 78),
		Size = UDim2.new(1, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local caption, color, verb, id = "", C.gray, nil :: string?, def.id
	if equipped and def.id ~= BackpackSkins.DEFAULT then
		caption, color, verb, id = "Unequip", C.panelDark, "equip", BackpackSkins.DEFAULT
	elseif equipped then
		caption, color = "Equipped", C.panelDark
	elseif owned then
		caption, color, verb = "Equip", C.blue, "equip"
	else
		local ok, reason = BackpackSkins.check(data, def.id)
		if ok then
			caption, color, verb = `Buy · {def.cost} Sparks`, C.green, "buy"
		elseif reason == "Not enough Sparks" then
			caption = `{def.cost} Sparks needed`
		else
			caption = reason or "Locked"
		end
	end
	local button = Theme.button(detail, caption, color, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 44) })
	if verb then
		button.Activated:Connect(function()
			action("BackpackAction", verb :: string, id)
		end)
	end
end

local function renderFilters()
	clear(filterRow)
	local function chips(options: { string }, current: string, colorOf: (string) -> Color3, onPick: (string) -> ())
		for _, option in options do
			Widgets.chip(filterRow, option, colorOf(option), option == current, function()
				onPick(option)
				render()
			end)
		end
	end
	if activeTab == "Skins" then
		local rarities = { "All" }
		for _, id in Rarity.ORDER do
			table.insert(rarities, id)
		end
		chips(rarities, rarityFilter, function(id)
			return if id == "All" then C.blue else Rarity.get(id).color
		end, function(id)
			rarityFilter = id
		end)
	end
	chips({ "All", "Owned", "Locked" }, ownFilter, function()
		return C.yellow
	end, function(id)
		ownFilter = id
	end)
end

render = function()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	renderFilters()
	clear(grid)
	local layout = Instance.new("UIGridLayout")
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.CellSize = UDim2.new(0.33, -8, 0, 150)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local shown = 0
	if activeTab == "Vacuums" then
		for order, def in Vacuums.list do
			local owned = data.vacuums.owned[def.id] == true
			if ownFilter == "All" or (ownFilter == "Owned") == owned then
				shown += 1
				local state = if data.vacuums.equipped == def.id then "Equipped" elseif owned then "Owned" else "Locked"
				card(order, def.displayName, VACUUM_RARITY[def.order] or "Common", state, def.id == selectedVacuum, vacuumModel(def.id, data.skins.equipped), function()
					selectedVacuum = def.id
					render()
				end)
			end
		end
		renderVacuumDetail(data)
	elseif activeTab == "Backpacks" then
		for order, def in BackpackSkins.list do
			local owned = data.backpacks.owned[def.id] == true
			if ownFilter == "All" or (ownFilter == "Owned") == owned then
				shown += 1
				local state = if data.backpacks.equipped == def.id then "Equipped" elseif owned then "Owned" elseif def.cost then `{def.cost} Sparks` else "Boss trophy"
				card(order, def.displayName, def.rarity, state, def.id == selectedBackpack, backpackPreview(def.id), function()
					selectedBackpack = def.id
					render()
				end)
			end
		end
		renderBackpackDetail(data)
	else
		local skins = table.clone(VacuumSkins.list)
		table.sort(skins, function(a, b)
			local ra, rb = Rarity.get(a.rarity).order, Rarity.get(b.rarity).order
			return if ra == rb then a.displayName < b.displayName else ra < rb
		end)
		for order, skin in skins do
			local owned = data.skins.owned[skin.id] == true
			if (rarityFilter == "All" or skin.rarity == rarityFilter) and (ownFilter == "All" or (ownFilter == "Owned") == owned) then
				shown += 1
				local state = if data.skins.equipped == skin.id then "Equipped" elseif owned then "Owned" else "Locked"
				card(order, if owned then skin.displayName else "???", skin.rarity, state, skin.id == selectedSkin, vacuumModel(data.vacuums.equipped, skin.id), function()
					selectedSkin = skin.id
					compareModel = nil
					render()
				end)
			end
		end
		renderSkinDetail(data)
	end
	if shown == 0 then
		Widgets.empty(grid, "Nothing here yet — try another filter.")
	end
	-- Счётчик коллекции.
	local count, total = 0, 0
	if activeTab == "Vacuums" then
		for _, def in Vacuums.list do
			total += 1
			count += if data.vacuums.owned[def.id] then 1 else 0
		end
	elseif activeTab == "Backpacks" then
		for _, def in BackpackSkins.list do
			total += 1
			count += if data.backpacks.owned[def.id] then 1 else 0
		end
	else
		for _, skin in VacuumSkins.list do
			total += 1
			count += if data.skins.owned[skin.id] then 1 else 0
		end
	end
	local counter = window:FindFirstChild("Counter", true) :: TextLabel?
	if counter then
		counter.Text = `{count} / {total} collected`
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Collection"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Collection", C.purple, function()
		CollectionController:Close()
	end)
	local limit = window:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(980, 600)
	end
	tabs = Widgets.tabs(body, { "Vacuums", "Skins", "Backpacks" }, function(name)
		activeTab = name
		ownFilter = "All"
		render()
	end, { Vacuums = C.blue, Skins = C.purple, Backpacks = C.pink })
	tabs.row.Size = UDim2.new(0.6, 0, 0, 40)
	Theme.label(body, "", 16, {
		Name = "Counter",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.3, 0, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
	})

	filterRow = Instance.new("Frame")
	filterRow.BackgroundTransparency = 1
	filterRow.Position = UDim2.fromOffset(0, 48)
	filterRow.Size = UDim2.new(0.58, 0, 0, 72)
	local filterLayout = Instance.new("UIGridLayout")
	filterLayout.CellSize = UDim2.fromOffset(92, 32)
	filterLayout.CellPadding = UDim2.fromOffset(6, 6)
	filterLayout.Parent = filterRow
	filterRow.Parent = body

	grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Position = UDim2.fromOffset(0, 126)
	grid.Size = UDim2.new(0.58, 0, 1, -126)
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ScrollBarThickness = 6
	grid.Parent = body

	detail = Instance.new("Frame")
	detail.Name = "Detail"
	detail.BackgroundTransparency = 1
	detail.AnchorPoint = Vector2.new(1, 0)
	detail.Position = UDim2.new(1, 0, 0, 48)
	detail.Size = UDim2.new(0.4, 0, 1, -48)
	detail.Parent = body
	preview = Preview3D.new(detail, { Size = UDim2.fromScale(1, 0.5) })
	tabs.select(activeTab)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function CollectionController.Open(_self, tab: string?)
	if tab then
		activeTab = tab
		tabs.select(tab)
	end
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	AudioManager.pushMusic("shop")
	render()
end

function CollectionController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
	AudioManager.popMusic("shop")
end

function CollectionController.IsOpen(_self): boolean
	return window.Visible
end

function CollectionController.Start(_self)
	build()
	-- Studio: открыть вкладку без мыши (dev-команда «collectionui Backpacks orrery»).
	if game:GetService("RunService"):IsStudio() then
		Players.LocalPlayer:GetAttributeChangedSignal("DevOpenCollection"):Connect(function()
			local value = Players.LocalPlayer:GetAttribute("DevOpenCollection")
			local tab, id = string.match(if type(value) == "string" then value else "", "^(%a*)%s*(%S*)$")
			if id and BackpackSkins.byId[id] then
				selectedBackpack = id
			end
			if tab and tab ~= "" then
				CollectionController:Open(tab)
			else
				CollectionController:Close()
			end
		end)
	end
	for _, key in { "vacuums", "skins", "backpacks", "sparks", "unlockedZones" } do
		DataController:Observe(key, function()
			render()
		end)
	end
end

return CollectionController
