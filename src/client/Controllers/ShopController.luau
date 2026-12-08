--!strict
--[[
	ShopController — ВРЕМЕННОЕ окно магазина (до Ф10): улучшения, выбор загона, цены продажи ресурсов.
	Открывается кнопкой Shop в HUD или промптом киоска в хабе (ShopPrompt). Пока открыто — курсор свободен.
	Доступность кнопок считается Logic/Shop, окончательно решает сервер (ShopPurchase).
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Upgrades = require(Config:WaitForChild("Upgrades"))
local Items = require(Config:WaitForChild("Items"))
local Net = require(Shared:WaitForChild("Net"))
local Shop = require(Shared:WaitForChild("Logic"):WaitForChild("Shop"))

local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local PANEL = Color3.fromHex("FFF8EC")
local TEXT = Color3.fromHex("3A2E4A")
local ACCENT = Color3.fromHex("FFC857")
local MUTED = Color3.fromHex("B8AC9A")
local GOOD = Color3.fromHex("7CCB6B")
local CATEGORY_ORDER = { Ranch = 1, Wand = 2, Gear = 3, Zone = 4 }
local UNLOCK_REASON = "Shop"

local ShopController = {
	Name = "ShopController",
}

local player = Players.LocalPlayer
local gui: ScreenGui
local panel: Frame
local list: ScrollingFrame
local corralRow: Frame
local pricesLabel: TextLabel
local selectedCorral = 1
local prices: { [string]: number } = {}
local busy = false

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, value: string, size: number, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = TEXT
	l.TextSize = size
	l.Text = value
	l.Size = UDim2.fromScale(1, 1)
	for key, v in props or {} do
		(l :: any)[key] = v
	end
	l.Parent = parent
	return l
end

local function button(parent: Instance, caption: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 16
	b.TextColor3 = TEXT
	b.Text = caption
	b.BackgroundColor3 = color
	b.AutoButtonColor = true
	corner(b, 10)
	b.Parent = parent
	return b
end

local function sortedUpgrades(): { any }
	local result = {}
	for _, def in Upgrades do
		table.insert(result, def)
	end
	table.sort(result, function(a, b)
		local ca, cb = CATEGORY_ORDER[a.category] or 9, CATEGORY_ORDER[b.category] or 9
		if ca ~= cb then
			return ca < cb
		end
		return a.cost < b.cost
	end)
	return result
end

local render: () -> ()

local function buy(def: any)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("ShopPurchase", def.id, if def.perCorral then selectedCorral else 0)
	busy = false
	if type(result) == "table" and not result.ok and result.reason then
		-- Сервер уже прислал бы тост при успехе; при отказе показываем причину в строке.
		warn(`[Shop] {def.displayName}: {result.reason}`)
	end
	render()
end

render = function()
	local data = DataController:Get()
	if data == nil or not panel.Visible then
		return
	end
	-- Загоны
	for _, child in corralRow:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	selectedCorral = math.clamp(selectedCorral, 1, #data.ranch.corrals)
	for index = 1, #data.ranch.corrals do
		local b = button(corralRow, `Corral {index}`, if index == selectedCorral then ACCENT else PANEL)
		b.Size = UDim2.fromOffset(96, 30)
		b.LayoutOrder = index
		b.Activated:Connect(function()
			selectedCorral = index
			render()
		end)
	end

	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for order, def in sortedUpgrades() do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 44)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BackgroundTransparency = 0.3
		row.LayoutOrder = order
		corner(row, 10)
		row.Parent = list
		local name = if def.perCorral then `{def.displayName} (Corral {selectedCorral})` else def.displayName
		text(row, name, 16, { Size = UDim2.fromScale(0.55, 1), Position = UDim2.fromOffset(10, 0), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
		text(row, `{def.cost} Sparks`, 15, { Size = UDim2.fromScale(0.2, 1), Position = UDim2.fromScale(0.55, 0) })

		local ok, reason = Shop.check(data, def.id, if def.perCorral then selectedCorral else 0)
		local owned = reason == "Already owned"
		local caption = if ok then "Buy" elseif owned then "Owned" else (reason or "—")
		local b = button(row, caption, if ok then GOOD elseif owned then PANEL else MUTED)
		b.TextSize = if ok or owned then 16 else 11
		b.TextWrapped = true
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, -6, 0.5, 0)
		b.Size = UDim2.new(0.25, 0, 0, 34)
		b.AutoButtonColor = ok
		if ok then
			b.Activated:Connect(function()
				buy(def)
			end)
		end
	end

	local parts = {}
	for itemId, price in prices do
		local def = Items[itemId]
		if def then
			table.insert(parts, `{def.displayName} {price}`)
		end
	end
	table.sort(parts)
	pricesLabel.Text = if #parts > 0 then "Sell prices: " .. table.concat(parts, " · ") else "Sell prices: loading…"
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ShopTemp"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10

	panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0.8)
	panel.BackgroundColor3 = PANEL
	panel.Visible = false
	corner(panel, 18)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(580, 480)
	limit.Parent = panel
	panel.Parent = gui

	text(panel, "Shop", 26, { Size = UDim2.new(1, 0, 0, 40) })
	local close = button(panel, "X", ACCENT)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 6)
	close.Size = UDim2.fromOffset(34, 34)
	close.Activated:Connect(function()
		ShopController:Close()
	end)

	corralRow = Instance.new("Frame")
	corralRow.BackgroundTransparency = 1
	corralRow.Position = UDim2.fromOffset(10, 42)
	corralRow.Size = UDim2.new(1, -20, 0, 30)
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = corralRow
	corralRow.Parent = panel

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(10, 78)
	list.Size = UDim2.new(1, -20, 1, -130)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 6
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = panel

	pricesLabel = text(panel, "", 13, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -6),
		Size = UDim2.new(1, -20, 0, 42),
		TextWrapped = true,
	})

	gui.Parent = player:WaitForChild("PlayerGui")
end

function ShopController.Open(_self)
	panel.Visible = true
	AimController:PushCursorUnlock(UNLOCK_REASON)
	render()
end

function ShopController.Close(_self)
	panel.Visible = false
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function ShopController.Toggle(_self)
	if panel.Visible then
		ShopController:Close()
	else
		ShopController:Open()
	end
end

function ShopController.Start(_self)
	build()
	for _, key in { "sparks", "upgrades", "ranch", "wandCapacity", "unlockedZones", "mellowdex" } do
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
