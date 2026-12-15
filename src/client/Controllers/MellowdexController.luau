--!strict
--[[
	MellowdexController — книга коллекции: карточка на каждый вид Меллоу.
	Пойманный вид — цвет, зона, характер, диета и любимая еда, ресурс, с кем дружит/ссорится (подсказки для гармонии).
	Не пойманный — серый силуэт «???» и только зона. Сверху прогресс «Caught N / M».
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Zones = require(Config:WaitForChild("Zones"))
local Rarity = require(Config:WaitForChild("Rarity"))
local Variants = require(Config:WaitForChild("Variants"))
local Vacuums = require(Config:WaitForChild("Vacuums"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Preview3D = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Preview3D"))
local Widgets = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Widgets"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Mellowdex"
local MUTED = C.muted

local MellowdexController = {
	Name = "MellowdexController",
}

local player = Players.LocalPlayer
local window: Frame
local progress: TextLabel
local list: ScrollingFrame
local grid: UIGridLayout
local tabRow: Frame
local activeTab = "Mellows"
local detail: Frame
local preview: Preview3D.View
local selectedSpecies: string? = nil
local render: () -> ()

local function names(ids: { string }): string
	local result = {}
	for _, id in ids do
		local def = Species[id]
		if def then
			table.insert(result, def.displayName)
		end
	end
	return if #result > 0 then table.concat(result, ", ") else "—"
end

local function sortedSpecies(): { any }
	local result = {}
	for _, def in Species do
		table.insert(result, def)
	end
	table.sort(result, function(a, b)
		if a.zoneId ~= b.zoneId then
			return a.zoneId > b.zoneId -- mossmeadow раньше gloomwood
		end
		return a.displayName < b.displayName
	end)
	return result
end

local function wildHabit(def: any): string
	local wild = def.wild
	if wild and wild.flee then
		return if wild.flee >= 14 then "runs away" else "keeps away"
	elseif wild and wild.curious then
		return "curious"
	end
	return "calm"
end

local function card(def: any, entry: any, order: number)
	local caught = entry ~= nil and entry.caught == true
	local rarity = Rarity.get(def.rarity)
	local panel = Theme.panel(list, if caught then C.card else C.panelDark, { LayoutOrder = order })
	-- Клик — подробности справа (3D, место обитания).
	local hit = Instance.new("TextButton")
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 5
	hit.Parent = panel
	hit.Activated:Connect(function()
		selectedSpecies = def.id
		render()
	end)
	if selectedSpecies == def.id then
		panel.BackgroundColor3 = Theme.tint(rarity.color, 0.55)
	end
	-- Редкость видна и у непойманных: рамка и плашка её цвета.
	-- Collector Pack (косметика): пойманные виды в золотой рамке с мягким бликом.
	local gilded = caught and player:GetAttribute("Collector") == true
	Theme.stroke(panel, if gilded then 4 elseif caught then 3 else 2, if gilded then Color3.fromHex("FFC83D") else rarity.color)
	if gilded then
		local shine = Instance.new("UIGradient")
		shine.Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("FFF1C9"))
		shine.Rotation = 35
		shine.Parent = panel
	end
	local tag = Theme.panel(panel, rarity.color, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(92, 22),
	})
	Theme.label(tag, rarity.displayName, 14, { Size = UDim2.fromScale(1, 1), TextColor3 = C.ink })
	local icon = Theme.cube(panel, if caught then def.color else C.gray, 64)
	icon.Position = UDim2.fromOffset(10, 10)
	for _, x in { 0.32, 0.6 } do
		local eye = Instance.new("Frame")
		eye.BorderSizePixel = 0
		eye.BackgroundColor3 = C.ink
		eye.Position = UDim2.fromScale(x, 0.46)
		eye.Size = UDim2.fromScale(0.1, 0.16)
		eye.ZIndex = 3
		eye.Parent = icon
	end

	local zone = Zones[def.zoneId]
	Theme.label(panel, if caught then def.displayName else "???", 22, {
		Position = UDim2.fromOffset(84, 8),
		Size = UDim2.new(1, -192, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lines: { string }
	if caught then
		local food = Items[def.favoriteFood]
		local resource = Items[def.resourceId]
		local found = {}
		for _, id in Variants.ORDER do
			if entry.variants and entry.variants[id] then
				table.insert(found, (Variants.get(id) :: any).displayName)
			end
		end
		if #found == 0 and entry.shimmer then
			found = { "Rare" }
		end
		local need = Vacuums.list[math.clamp(def.resist, 1, #Vacuums.list)]
		lines = {
			def.description or "",
			`Caught x{entry.count or 1} · needs {need.displayName}+`,
			`{def.temperament} · {wildHabit(def)} · {if zone then zone.displayName else def.zoneId}{if def.nightOnly then " (night)" else ""}`,
			`Eats: {def.diet} · loves {if food then food.displayName else def.favoriteFood}`,
			`Drops: {if resource then resource.displayName else def.resourceId}`,
			`Friends: {names(def.likes)}`,
			`Dislikes: {names(def.dislikes)}{if def.loner then " · prefers own kind" else ""}`,
			`Variants found: {if #found > 0 then table.concat(found, ", ") else "none yet"}`,
		}
	else
		lines = { `Not caught yet · needs {Vacuums.list[math.clamp(def.resist, 1, #Vacuums.list)].displayName}+`, `Found in: {if zone then zone.displayName else def.zoneId}{if def.nightOnly then " · only at night" else ""}` }
	end
	Theme.label(panel, table.concat(lines, "\n"), 15, {
		Position = UDim2.fromOffset(84, 36),
		Size = UDim2.new(1, -92, 1, -42),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = MUTED,
	})
end

-- Вкладка Places: индекс локаций — открыта ли, сколько видов поймано, какая еда растёт.
local PLACES = { "mossmeadow", "gloomwood", "frostveil", "ember", "everwinter" }
local PLACE_BLURB: { [string]: string } = {
	mossmeadow = "Sunny meadow around the hub. Gentle Mellows, berries and roots.",
	gloomwood = "Misty violet forest beyond the north ridge. Glowing mushrooms.",
	ember = "Warm volcanic valley to the east. Lava pools and ash trees.",
	everwinter = "The valley of endless night behind Frostveil. Opens after your first Rebirth.",
	frostveil = "Snowy valley past the western pass. Frozen lake, hot springs and the aurora.",
}
local PLACE_COLOR: { [string]: Color3 } = {
	mossmeadow = Color3.fromHex("7CC544"),
	gloomwood = Color3.fromHex("8A6BD1"),
	ember = Color3.fromHex("FF6A2B"),
	frostveil = Color3.fromHex("5FB8E8"),
	everwinter = Color3.fromHex("6F7BE0"),
}

local function placeCard(zoneId: string, data: any, order: number): (number, number)
	local zone = Zones[zoneId]
	local open = data.unlockedZones[zoneId] == true
	local kinds, caught, night = 0, 0, false
	for _, def in Species do
		if def.zoneId == zoneId then
			kinds += 1
			local entry = data.mellowdex[def.id]
			if entry and entry.caught then
				caught += 1
			end
			night = night or def.nightOnly == true
		end
	end
	local foods = {}
	for _, itemId in zone.foods do
		table.insert(foods, Items[itemId] and Items[itemId].displayName or itemId)
	end
	local panel = Theme.panel(list, C.card, { LayoutOrder = order })
	local stripe = Instance.new("Frame")
	stripe.BorderSizePixel = 0
	stripe.BackgroundColor3 = PLACE_COLOR[zoneId] or C.green
	stripe.Size = UDim2.new(0, 8, 1, 0)
	stripe.Parent = panel
	Theme.label(panel, zone.displayName, 20, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(20, 8),
		Size = UDim2.new(1, -130, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local status = Theme.label(panel, if open then "Open" else "Locked", 15, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(100, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	status.TextColor3 = if open then Theme.deep(C.green) else C.muted
	local lines = {
		PLACE_BLURB[zoneId] or "",
		`Mellows caught: {caught} / {kinds}{if night then " (one comes out only at night)" else ""}`,
		`Food: {if #foods > 0 then table.concat(foods, ", ") else "—"}`,
	}
	if not open and zone.gateUpgrade then
		table.insert(lines, "Unlock: buy its gate in the Market (Zone tab)")
	end
	Theme.label(panel, table.concat(lines, "\n"), 15, {
		Position = UDim2.fromOffset(20, 38),
		Size = UDim2.new(1, -32, 1, -44),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = MUTED,
	})
	return (if open then 1 else 0), 1
end

local function renderDetail(def: any, entry: any)
	for _, child in detail:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "Preview3D" then
			child:Destroy()
		end
	end
	local caught = entry ~= nil and entry.caught == true
	preview:setSilhouette(not caught)
	preview:setModel(CreatureModels.get(def.id), def.rarity)
	Theme.label(detail, if caught then def.displayName else "???", 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.new(0, 0, 0.55, 6),
		Size = UDim2.new(1, -100, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Widgets.rarityTag(detail, def.rarity, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0.55, 10), Size = UDim2.fromOffset(96, 22) })
	local zone = Zones[def.zoneId]
	local habitat = if def.habitat and zone and zone.habitats then zone.habitats[def.habitat] else nil
	local where = `{if zone then zone.displayName else def.zoneId}{if habitat then " · " .. habitat.displayName else ""}{if def.nightOnly then " · night only" else ""}`
	local lines = { `Habitat: {where}` }
	if caught then
		local food = Items[def.favoriteFood]
		local resource = Items[def.resourceId]
		table.insert(lines, def.description or "")
		table.insert(lines, `Favorite food: {if food then food.displayName else def.favoriteFood} ({def.diet})`)
		table.insert(lines, `Produces: {if resource then resource.displayName else def.resourceId}`)
		table.insert(lines, `Caught: {entry.count or 1}   ·   {def.temperament}, {wildHabit(def)}`)
	else
		table.insert(lines, "Catch it to learn what it eats and produces.")
	end
	Theme.label(detail, table.concat(lines, "\n"), 14, {
		Position = UDim2.new(0, 0, 0.55, 40),
		Size = UDim2.new(1, 0, 0.45, -40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = MUTED,
	})
end

render = function()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for _, tab in tabRow:GetChildren() do
		if tab:IsA("TextButton") then
			Theme.setButton(tab, nil, if tab.Name == activeTab then C.purple else C.panelDark)
		end
	end
	detail.Visible = activeTab ~= "Places"
	list.Size = UDim2.new(if activeTab == "Places" then 1 else 0.56, 0, 1, -44)
	if activeTab == "Places" then
		grid.CellSize = UDim2.new(1, -8, 0, 128)
		local opened = 0
		for order, zoneId in PLACES do
			opened += placeCard(zoneId, data, order)
		end
		progress.Text = `Places open {opened} / {#PLACES}`
		return
	end
	grid.CellSize = UDim2.new(1, -8, 0, 214)
	local total, caughtCount = 0, 0
	for order, def in sortedSpecies() do
		local entry = data.mellowdex[def.id]
		local caught = entry ~= nil and entry.caught == true
		total += 1
		if caught then
			caughtCount += 1
		end
		card(def, entry, order)
	end
	progress.Text = `Caught {caughtCount} / {total}`
	local species = sortedSpecies()
	local chosen = selectedSpecies and Species[selectedSpecies] or species[1]
	if chosen then
		renderDetail(chosen, data.mellowdex[chosen.id])
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Mellowdex"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Mellowdex", C.purple, function()
		MellowdexController:Close()
	end)

	progress = Theme.label(body, "", 20, { Size = UDim2.new(0.5, 0, 0, 36), TextXAlignment = Enum.TextXAlignment.Left })
	tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.AnchorPoint = Vector2.new(1, 0)
	tabRow.Position = UDim2.fromScale(1, 0)
	tabRow.Size = UDim2.new(0.5, 0, 0, 36)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow
	tabRow.Parent = body
	for order, name in { "Mellows", "Places" } do
		local tab = Theme.button(tabRow, name, C.panelDark, { Name = name, Size = UDim2.fromOffset(110, 36), LayoutOrder = order })
		tab.Activated:Connect(function()
			activeTab = name
			render()
		end)
	end

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 44)
	list.Size = UDim2.new(0.56, 0, 1, -44)
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.muted
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -8, 0, 150)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = list
	list.Parent = body

	detail = Instance.new("Frame")
	detail.Name = "Detail"
	detail.BackgroundTransparency = 1
	detail.AnchorPoint = Vector2.new(1, 0)
	detail.Position = UDim2.new(1, 0, 0, 44)
	detail.Size = UDim2.new(0.42, 0, 1, -44)
	detail.Parent = body
	preview = Preview3D.new(detail, { Size = UDim2.fromScale(1, 0.55) })
	local limit = window:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(980, 600)
	end

	gui.Parent = player:WaitForChild("PlayerGui")
end

function MellowdexController.Open(_self)
	window.Visible = true
	Theme.pop(window, 0.9)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	render()
end

function MellowdexController.Close(_self)
	window.Visible = false
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function MellowdexController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function MellowdexController.Toggle(_self)
	if window.Visible then
		MellowdexController:Close()
	else
		MellowdexController:Open()
	end
end

function MellowdexController.Start(_self)
	build()
	DataController:Observe("mellowdex", function()
		render()
	end)
	DataController:Observe("unlockedZones", function()
		render()
	end)
end

return MellowdexController
