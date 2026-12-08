--!strict
--[[
	HudController — ВРЕМЕННЫЙ минимальный HUD (до Ф10): Sparks, слоты пузырей, тосты уведомлений.
	Слоты кликабельны (тач/мышь при свободном курсоре) — выбирают активный слот.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Net = require(Shared:WaitForChild("Net"))

local DataController = require(script.Parent.DataController)
local WandController = require(script.Parent.WandController)

local SLOT_SIZE = 64
local SLOT_GAP = 8
local PANEL_COLOR = Color3.fromHex("FFF8EC")
local TEXT_COLOR = Color3.fromHex("3A2E4A")
local ACCENT = Color3.fromHex("FFC857")
local TOAST_SECONDS = 3

local HudController = {
	Name = "HudController",
}

local player = Players.LocalPlayer
local gui: ScreenGui
local slotRow: Frame
local sparksLabel: TextLabel
local toastLabel: TextLabel
local slotFrames: { TextButton } = {}
local toastToken = 0

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, text: string, size: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = TEXT_COLOR
	l.TextSize = size
	l.Text = text
	l.Size = UDim2.fromScale(1, 1)
	l.Parent = parent
	return l
end

local function describe(slot: any): (string, Color3?)
	if slot.kind == "creature" then
		local def = Species[slot.speciesId]
		return if def then def.displayName else "?", def and def.color
	elseif slot.kind == "item" then
		local def = Items[slot.itemId]
		return `{if def then def.displayName else "?"}\n×{slot.count}`, def and def.color
	end
	return "", nil
end

local function renderSlots()
	local data = DataController:Get()
	if data == nil then
		return
	end
	local capacity = data.wandCapacity
	for index = #slotFrames + 1, capacity do
		local button = Instance.new("TextButton")
		button.Text = ""
		button.AutoButtonColor = false
		button.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		button.BackgroundColor3 = PANEL_COLOR
		button.BackgroundTransparency = 0.1
		button.LayoutOrder = index
		corner(button, 16)
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Stroke"
		stroke.Thickness = 2
		stroke.Parent = button
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0.5, 0)
		dot.Position = UDim2.new(0.5, 0, 0, 6)
		dot.Size = UDim2.fromOffset(22, 22)
		corner(dot, 11)
		dot.Parent = button
		local text = label(button, "", 11)
		text.Name = "Caption"
		text.Position = UDim2.fromOffset(0, 16)
		text.Size = UDim2.new(1, 0, 1, -16)
		text.TextWrapped = true
		local number = label(button, tostring(index), 10)
		number.Size = UDim2.fromOffset(14, 14)
		number.Position = UDim2.fromOffset(4, 2)
		button.Activated:Connect(function()
			WandController:SetActiveSlot(index)
		end)
		button.Parent = slotRow
		slotFrames[index] = button
	end

	local active = WandController:GetActiveSlot()
	for index, button in slotFrames do
		local slot = data.bubbles[index] or { kind = "empty" }
		local caption, color = describe(slot)
		local dot = button:FindFirstChild("Dot") :: Frame
		dot.Visible = color ~= nil
		dot.BackgroundColor3 = color or PANEL_COLOR;
		(button:FindFirstChild("Caption") :: TextLabel).Text = caption
		local stroke = button:FindFirstChild("Stroke") :: UIStroke
		stroke.Color = if index == active then ACCENT else Color3.fromHex("D9CBB5")
		stroke.Thickness = if index == active then 4 else 2
		button.Visible = index <= data.wandCapacity
	end
end

local function showToast(text: string)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = text
	toastLabel.Visible = true
	task.delay(TOAST_SECONDS, function()
		if toastToken == token then
			toastLabel.Visible = false
		end
	end)
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "HudTemp"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	slotRow = Instance.new("Frame")
	slotRow.Name = "Slots"
	slotRow.AnchorPoint = Vector2.new(0.5, 1)
	slotRow.Position = UDim2.new(0.5, 0, 1, -16)
	slotRow.Size = UDim2.fromOffset((SLOT_SIZE + SLOT_GAP) * 8, SLOT_SIZE)
	slotRow.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = slotRow
	slotRow.Parent = gui

	local sparksPanel = Instance.new("Frame")
	sparksPanel.AnchorPoint = Vector2.new(0.5, 0)
	sparksPanel.Position = UDim2.new(0.5, 0, 0, 12) -- сверху по центру: справа список игроков Roblox
	sparksPanel.Size = UDim2.fromOffset(150, 44)
	sparksPanel.BackgroundColor3 = PANEL_COLOR
	corner(sparksPanel, 22)
	sparksPanel.Parent = gui
	sparksLabel = label(sparksPanel, "✦ 0", 24)

	toastLabel = label(gui, "", 22)
	toastLabel.AnchorPoint = Vector2.new(0.5, 1)
	toastLabel.Position = UDim2.new(0.5, 0, 1, -(SLOT_SIZE + 32))
	toastLabel.Size = UDim2.fromOffset(520, 40)
	toastLabel.BackgroundTransparency = 0.1
	toastLabel.BackgroundColor3 = PANEL_COLOR
	toastLabel.Visible = false
	corner(toastLabel, 20)

	gui.Parent = player:WaitForChild("PlayerGui")
end

function HudController.Start(_self)
	build()
	DataController:Observe("sparks", function(value)
		sparksLabel.Text = `✦ {value or 0}`
	end)
	DataController:Observe("bubbles", function()
		renderSlots()
	end)
	DataController:Observe("wandCapacity", function()
		renderSlots()
	end)
	WandController.ActiveSlotChanged:Connect(function()
		renderSlots()
	end)
	Net.onClientEvent("Notify", function(_kind: string, text: string)
		showToast(text)
	end)
end

return HudController
