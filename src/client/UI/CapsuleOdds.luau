--!strict
--[[
	CapsuleOdds — окно с точным шансом каждого скина из капсулы (правила Roblox о платных случайных предметах:
	Sparks продаются за Robux, значит шансы всех исходов видны до покупки).
	CapsuleOdds.open() / .close()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Capsule = require(Shared:WaitForChild("Logic"):WaitForChild("Capsule"))
local Rarity = require(Shared:WaitForChild("Config"):WaitForChild("Rarity"))
local VacuumSkins = require(Shared:WaitForChild("Config"):WaitForChild("VacuumSkins"))
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

local C = Theme.COLORS
local CapsuleOdds = {}

local window: Frame? = nil

local function percent(value: number): string
	local text = string.format("%.5f", value)
	return (string.gsub(string.gsub(text, "0+$", ""), "%.$", "")) .. "%"
end

local function build(): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "CapsuleOdds"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 26
	Theme.autoScale(gui)
	local frame, body = Theme.window(gui, "Capsule Details", C.purple, CapsuleOdds.close)
	local limit = frame:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(520, 500)
	end
	Theme.label(body, "One capsule gives one skin. A skin you already own turns into Sparks.", 14, { Size = UDim2.new(1, 0, 0, 20), TextColor3 = C.muted })
	local list = Instance.new("ScrollingFrame")
	list.Name = "Odds"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 26)
	list.Size = UDim2.new(1, 0, 1, -46)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.muted
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for order, entry in Capsule.list() do
		local skin = VacuumSkins.get(entry.id)
		local rarity = Rarity.get(skin.rarity)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = Theme.tint(rarity.color, 0.82)
		row.BorderSizePixel = 0
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -14, 0, 30)
		Theme.corner(row, 10)
		local color = Theme.deep(rarity.color)
		Theme.label(row, skin.displayName, 15, { FontFace = Theme.FONT_BODY_HEAVY, Position = UDim2.fromOffset(12, 0), Size = UDim2.fromScale(0.46, 1), TextXAlignment = Enum.TextXAlignment.Left })
		Theme.label(row, rarity.displayName, 13, { Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.24, 1), TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left })
		Theme.label(row, percent(entry.percent), 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.fromScale(0.28, 1), FontFace = Theme.FONT_BODY_HEAVY, TextXAlignment = Enum.TextXAlignment.Right })
		row.Parent = list
	end
	list.Parent = body
	Theme.label(body, "Probabilities are rounded; total of displayed individual probabilities may not equal 100%.", 12, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 16), TextColor3 = C.muted, TextScaled = true })
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return frame
end

function CapsuleOdds.open()
	local frame = window or build()
	window = frame
	Widgets.openWindow(frame)
end

function CapsuleOdds.close()
	if window and window.Visible then
		Widgets.closeWindow(window)
	end
end

return CapsuleOdds
