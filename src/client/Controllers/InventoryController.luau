--!strict
--[[
	InventoryController — окно Inventory (клавиша Tab / кнопка Bag в HUD).
	Содержимое бака пылесоса (data.bubbles) и обитатели ранчо, по категориям: All / Mellows / Food / Resources / Ranch.
	Карточка: иконка (3D-миниатюра существа или «камушек» цвета предмета), название, количество, редкость, описание.
	Клик по предмету бака делает его активным слотом (его выпустит ПКМ) — WandController:SetActiveSlot.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Variants = require(Config:WaitForChild("Variants"))
local Gameplay = require(Config:WaitForChild("Gameplay"))
local Capacity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Capacity"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local Preview3D = require(UI:WaitForChild("Preview3D"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)
local WandController = require(script.Parent.WandController)

local C = Theme.COLORS
local UNLOCK_REASON = "Inventory"
local CATEGORIES = { "All", "Mellows", "Food", "Resources", "Ranch" }

local InventoryController = {
	Name = "InventoryController",
}

local window: Frame
local grid: ScrollingFrame
local info: TextLabel
local category = "All"

-- Редкость ресурса — по цене (для оформления).
local function itemRarity(def: any): string
	if def.kind == "Food" then
		return "Common"
	end
	local price = def.basePrice or 0
	return if price >= 120 then "Mythic" elseif price >= 70 then "Legendary" elseif price >= 40 then "Epic" elseif price >= 25 then "Rare" elseif price >= 12 then "Uncommon" else "Common"
end

local function itemDescription(def: any): string
	if def.kind == "Food" then
		return `Food · {def.foodCategory}. Feed Mellows that like it.`
	elseif def.kind == "ChordGem" then
		return "Chord Gem — made by happy friends together. Sells high."
	end
	return `Resource · sells for about {def.basePrice} Sparks.`
end

local function entryCard(order: number, title: string, count: number, rarity: string, description: string, icon: (Frame) -> (), active: boolean, onClick: (() -> ())?)
	local def = require(Config:WaitForChild("Rarity")).get(rarity)
	local card = Instance.new("TextButton")
	card.Text = ""
	card.AutoButtonColor = false
	card.BackgroundColor3 = if active then Theme.tint(def.color, 0.55) else C.card
	card.BorderSizePixel = 0
	card.LayoutOrder = order
	Theme.corner(card, 12)
	Theme.stroke(card, if active then 3 else 1, def.color)
	card.Parent = grid
	local iconHolder = Instance.new("Frame")
	iconHolder.BackgroundTransparency = 1
	iconHolder.Position = UDim2.fromOffset(6, 6)
	iconHolder.Size = UDim2.fromOffset(72, 72)
	iconHolder.Parent = card
	icon(iconHolder)
	Theme.label(card, title, 16, { Position = UDim2.fromOffset(86, 8), Size = UDim2.new(1, -150, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd })
	Theme.label(card, `×{count}`, 18, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(56, 22), TextXAlignment = Enum.TextXAlignment.Right })
	Widgets.rarityTag(card, rarity, { Position = UDim2.fromOffset(86, 30), Size = UDim2.fromOffset(88, 18) })
	Theme.label(card, description, 12, { Position = UDim2.fromOffset(86, 52), Size = UDim2.new(1, -96, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
	if onClick then
		card.Activated:Connect(onClick)
	end
end

local function gem(color: Color3, itemId: string?): (Frame) -> ()
	return function(holder: Frame)
		local stone = Theme.itemIcon(holder, itemId, color, 64)
		stone.Position = UDim2.fromOffset(4, 4)
	end
end

local function render()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	for _, child in grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.5, -8, 0, 88)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local activeSlot = WandController:GetActiveSlot()
	local shown, used = 0, 0
	-- Сумка для слаймов (клик — выбрать слайма; его выпустит ПКМ / G).
	local B = Gameplay.Wand.BAG_OFFSET
	for index, entry in data.slimeBag or {} do
		local def = Species[(entry :: any).speciesId]
		if def and (category == "All" or category == "Mellows") then
			shown += 1
			local e = entry :: any
			local variant = e.variant and Variants.get(e.variant)
			entryCard(B + index, if variant then `{variant.displayName} {def.displayName}` else def.displayName, 1, def.rarity, `Slime bag {index}/{Capacity.bag(data, workspace:GetServerTimeNow())} · hunger {e.hunger}. {def.description or ""}`, function(holder)
				Preview3D.thumbnail(holder, CreatureModels.get(def.id), { Size = UDim2.fromScale(1, 1) })
			end, B + index == activeSlot, function()
				WandController:SetActiveSlot(B + index)
				render()
			end)
		end
	end
	for slot, entry in data.bubbles do
		if entry.kind ~= "empty" then
			used += 1
		end
		if entry.kind == "creature" and (category == "All" or category == "Mellows") then
			local def = Species[entry.speciesId]
			if def then
				shown += 1
				local variant = entry.variant and Variants.get(entry.variant)
				entryCard(slot, if variant then `{variant.displayName} {def.displayName}` else def.displayName, 1, def.rarity, `Slot {slot} · hunger {entry.hunger}. {def.description or ""}`, function(holder)
					Preview3D.thumbnail(holder, CreatureModels.get(def.id), { Size = UDim2.fromScale(1, 1) })
				end, slot == activeSlot, function()
					WandController:SetActiveSlot(slot)
					render()
				end)
			end
		elseif entry.kind == "item" then
			local def = Items[entry.itemId]
			local fits = category == "All" or (category == "Food" and def and def.kind == "Food") or (category == "Resources" and def and def.kind ~= "Food")
			if def and fits then
				shown += 1
				entryCard(slot, def.displayName, entry.count, itemRarity(def), `Slot {slot}. {itemDescription(def)}`, gem(def.color, entry.itemId), slot == activeSlot, function()
					WandController:SetActiveSlot(slot)
					render()
				end)
			end
		end
	end
	if category == "Ranch" or category == "All" then
		local counts: { [string]: number } = {}
		for _, corral in data.ranch.corrals do
			for _, creature in corral.creatures do
				counts[creature.speciesId] = (counts[creature.speciesId] or 0) + 1
			end
		end
		local order = 100
		for speciesId, count in counts do
			local def = Species[speciesId]
			if def then
				order += 1
				shown += 1
				entryCard(order, `{def.displayName} (ranch)`, count, def.rarity, `Living in your corrals. Eats {def.diet}.`, function(holder)
					Preview3D.thumbnail(holder, CreatureModels.get(def.id), { Size = UDim2.fromScale(1, 1) })
				end, false, nil)
			end
		end
	end
	if shown == 0 then
		Widgets.empty(grid, if category == "Ranch" then "No Mellows on your ranch yet." else "Your vacuum tank is empty. Catch Mellows or pick up food!")
	end
	info.Text = `Tank {used} / {#data.bubbles}   ·   click an item to make it active (RMB releases it)`
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Inventory"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Inventory", C.yellow, function()
		InventoryController:Close()
	end)
	local tabs = Widgets.tabs(body, CATEGORIES, function(name)
		category = name
		render()
	end)
	tabs.select(category)
	info = Theme.label(body, "", 13, { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.muted })
	grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Position = UDim2.fromOffset(0, 68)
	grid.Size = UDim2.new(1, 0, 1, -68)
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ScrollBarThickness = 6
	grid.Parent = body
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function InventoryController.Open(_self)
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	render()
end

function InventoryController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function InventoryController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function InventoryController.Toggle(_self)
	if window.Visible then
		InventoryController:Close()
	else
		InventoryController:Open()
	end
end

function InventoryController.Start(_self)
	build()
	for _, key in { "bubbles", "ranch", "slimeBag" } do
		DataController:Observe(key, function()
			render()
		end)
	end
	WandController.ActiveSlotChanged:Connect(function()
		render()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.DPadLeft) then
			InventoryController:Toggle()
		end
	end)
end

return InventoryController
