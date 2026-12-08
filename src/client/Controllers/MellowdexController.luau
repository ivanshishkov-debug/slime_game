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

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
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

local function card(def: any, caught: boolean, order: number, shimmer: boolean)
	local panel = Theme.panel(list, if caught then C.card else C.panelDark, { LayoutOrder = order })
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
	Theme.label(panel, if caught then def.displayName .. (if shimmer then " · Shimmer!" else "") else "???", 22, {
		Position = UDim2.fromOffset(84, 8),
		Size = UDim2.new(1, -92, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lines: { string }
	if caught then
		local food = Items[def.favoriteFood]
		local resource = Items[def.resourceId]
		lines = {
			`{def.temperament} · {wildHabit(def)} · {if zone then zone.displayName else def.zoneId}{if def.nightOnly then " (night)" else ""}`,
			`Eats: {def.diet} · loves {if food then food.displayName else def.favoriteFood}`,
			`Drops: {if resource then resource.displayName else def.resourceId}`,
			`Friends: {names(def.likes)}`,
			`Dislikes: {names(def.dislikes)}{if def.loner then " · prefers own kind" else ""}`,
		}
	else
		lines = { `Not caught yet`, `Found in: {if zone then zone.displayName else def.zoneId}{if def.nightOnly then " · only at night" else ""}` }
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

local function render()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local total, caughtCount = 0, 0
	for order, def in sortedSpecies() do
		local entry = data.mellowdex[def.id]
		local caught = entry ~= nil and entry.caught == true
		total += 1
		if caught then
			caughtCount += 1
		end
		card(def, caught, order, entry ~= nil and entry.shimmer == true)
	end
	progress.Text = `Caught {caughtCount} / {total}`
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

	progress = Theme.label(body, "", 20, { Size = UDim2.new(1, 0, 0, 28) })

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 34)
	list.Size = UDim2.new(1, 0, 1, -34)
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.muted
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	local grid = Instance.new("UIGridLayout")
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
end

return MellowdexController
