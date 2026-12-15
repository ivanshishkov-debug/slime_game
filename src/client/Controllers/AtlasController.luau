--!strict
--[[
	AtlasController — окно «Atlas»: дневник исследования (данные — data.exploration, data.materials).
	Вкладка земли: сводка (сундуки, секреты, реликвии, боссы), реликвии карточками, найденные места,
	  сундуки (открытые — галочкой, остальные — подсказкой, где искать), стражи и число побед.
	Вкладка Materials: материалы улучшений и откуда они.
	Открывается плиткой Atlas в левом доке HUD.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Exploration = require(Shared:WaitForChild("Config"):WaitForChild("Exploration"))
local Materials = require(Shared:WaitForChild("Config"):WaitForChild("Materials"))
local Bosses = require(Shared:WaitForChild("Config"):WaitForChild("Bosses"))
local WorldAreas = require(Shared:WaitForChild("Config"):WaitForChild("WorldAreas"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Icons = require(UI:WaitForChild("Icons"))
local Widgets = require(UI:WaitForChild("Widgets"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)
local ExplorationController = require(script.Parent.ExplorationController)

local C = Theme.COLORS
local UNLOCK_REASON = "Atlas"
local ZONE_TABS = { "Mossmeadow", "Gloomwood", "Frostveil", "Ember Reach", "Everwinter", "Materials" }
local ZONE_OF_TAB = { Mossmeadow = "mossmeadow", Gloomwood = "gloomwood", Frostveil = "frostveil", ["Ember Reach"] = "ember", Everwinter = "everwinter" }
local TAB_COLORS = { Mossmeadow = Color3.fromHex("7FCB5A"), Gloomwood = Color3.fromHex("A98BFF"), Frostveil = Color3.fromHex("6CC4F0"), ["Ember Reach"] = Color3.fromHex("FF8A4C"), Everwinter = Color3.fromHex("6F7BE0"), Materials = Color3.fromHex("5DB2FF") }

local AtlasController = {
	Name = "AtlasController",
}

local window: Frame
local list: ScrollingFrame
local current = "Mossmeadow"
local order = 0

local function clear()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	order = 0
end

local function nextOrder(): number
	order += 1
	return order
end

local function heading(text: string)
	Theme.label(list, text, 15, {
		FontFace = Theme.FONT_HEAVY,
		Size = UDim2.new(1, 0, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.ink,
		LayoutOrder = nextOrder(),
	})
end

local function gem(parent: Instance, color: Color3, known: boolean, x: number)
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, x, 0.5, 0)
	dot.Size = UDim2.fromOffset(14, 14)
	dot.Rotation = 45
	dot.BackgroundColor3 = if known then color else C.gray
	dot.BorderSizePixel = 0
	Theme.corner(dot, 3)
	dot.Parent = parent
end

local function row(title: string, detail: string, done: boolean, color: Color3?)
	local r = Theme.panel(list, if done then C.card else C.panel, { Size = UDim2.new(1, -8, 0, 40), LayoutOrder = nextOrder() })
	gem(r, color or C.green, done, 12)
	Theme.label(r, title, 14, {
		FontFace = Theme.FONT_BODY_HEAVY,
		Position = UDim2.fromOffset(36, 2),
		Size = UDim2.new(0.42, -36, 1, -4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = if done then C.ink else C.muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(r, detail, 12, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 2),
		Size = UDim2.new(0.58, -12, 1, -4),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = true,
		TextColor3 = if done then Theme.deep(color or C.green) else C.muted,
	})
end

-- Страж: имя, победы, как дойти и кнопка «Show way» (маркер с расстоянием до арены).
local function guardianRow(def: any, wins: number)
	local r = Theme.panel(list, if wins > 0 then C.card else C.panel, { Size = UDim2.new(1, -8, 0, 64), LayoutOrder = nextOrder() })
	gem(r, def.colors.glow, true, 12)
	Theme.label(r, if wins > 0 then `{def.displayName} · defeated ×{wins}` else def.displayName, 15, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.fromOffset(36, 6),
		Size = UDim2.new(1, -150, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Theme.label(r, def.access, 12, {
		Position = UDim2.fromOffset(36, 26),
		Size = UDim2.new(1, -150, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
	local go = Theme.button(r, "Show way", C.blue, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(110, 36),
	})
	go.TextSize = 14
	go.Activated:Connect(function()
		local area = WorldAreas.byId[def.area]
		if area then
			ExplorationController:SetWaypoint(area.center, def.displayName, def.colors.glow)
			AtlasController:Close()
		end
	end)
end

local function summary(parts: { { string } })
	local strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(1, -8, 0, 58)
	strip.LayoutOrder = nextOrder()
	strip.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.Parent = strip
	for _, p in parts do
		local cell = Theme.panel(strip, C.card, { Size = UDim2.new(1 / #parts, -8, 1, 0) })
		Theme.label(cell, p[1], 20, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 26) })
		Theme.label(cell, p[2], 11, { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 16), TextColor3 = C.muted })
	end
end

local function renderZone(zone: string)
	local data = DataController:Get()
	if data == nil or data.exploration == nil then
		Widgets.empty(list, "Loading…")
		return
	end
	local ex = data.exploration
	local chests, opened = 0, 0
	for _, def in Exploration.CHESTS do
		if def.zone == zone then
			chests += 1
			if ex.chests[def.id] then
				opened += 1
			end
		end
	end
	local secrets, found = 0, 0
	for _, def in Exploration.SECRETS do
		if def.zone == zone then
			secrets += 1
			if ex.secrets[def.id] then
				found += 1
			end
		end
	end
	local relics, owned = 0, 0
	for _, def in Exploration.RELICS do
		if def.zone == zone then
			relics += 1
			if ex.relics[def.id] then
				owned += 1
			end
		end
	end
	local guardians, beaten = 0, 0
	for _, def in Bosses.list do
		if def.zone == zone then
			guardians += 1
			if ex.bosses[def.id] and ex.bosses[def.id].wins > 0 then
				beaten += 1
			end
		end
	end
	summary({
		{ `{opened}/{chests}`, "Chests" },
		{ `{found}/{secrets}`, "Secrets" },
		{ `{owned}/{relics}`, "Relics" },
		{ `{beaten}/{guardians}`, "Guardians" },
	})

	heading("Relics")
	for _, def in Exploration.RELICS do
		if def.zone == zone then
			local has = ex.relics[def.id] == true
			row(if has then def.displayName else "Unknown relic", if has then def.description else "Hidden in a rare chest or held by a guardian", has, def.color)
		end
	end

	heading("Guardians")
	for _, def in Bosses.list do
		if def.zone == zone then
			local record = ex.bosses[def.id]
			local wins = if record then record.wins else 0
			guardianRow(def, wins)
		end
	end

	heading("Secret places")
	for _, def in Exploration.SECRETS do
		if def.zone == zone then
			local has = ex.secrets[def.id] == true
			row(if has then def.displayName else "???", if has then def.lore else "Not found yet", has, C.purple)
		end
	end

	heading("Chests")
	for _, def in Exploration.CHESTS do
		if def.zone == zone then
			local tier = Exploration.TIERS[def.tier]
			local openedAt = ex.chests[def.id]
			local done = openedAt ~= nil
			local detail = if done then (if tier.unique then "Opened" else "Opened · refills over time") else def.hint
			row(if done then tier.displayName else `{tier.displayName}?`, detail, done, tier.colors.trim)
		end
	end

	heading("Rituals")
	for _, rite in Exploration.RITES do
		if rite.zone == zone then
			local done = ex.ritesDone[rite.id] == true
			local steps = 0
			for _, step in rite.steps do
				if (ex.rites[rite.id] or {})[step.id] then
					steps += 1
				end
			end
			row(rite.displayName, if done then "Complete" else (if rite.kind == "ordered" then "Ring them in the right order" else `{steps}/{#rite.steps} done`), done, C.yellow)
		end
	end
end

local function renderMaterials()
	local data = DataController:Get()
	local wallet = (data and data.materials) or {}
	heading("Upgrade materials")
	for _, def in Materials.list do
		local count = wallet[def.id] or 0
		row(`{def.displayName} × {count}`, def.description, count > 0, def.color)
		-- Иконка материала (Figma → UI/Icons) поверх ромбика строки.
		local last: any = nil
		for _, child in list:GetChildren() do
			if child:IsA("Frame") and (last == nil or child.LayoutOrder > last.LayoutOrder) then
				last = child
			end
		end
		if last and Icons.has(def.icon) then
			local art = Instance.new("Frame")
			art.BackgroundTransparency = 1
			art.AnchorPoint = Vector2.new(0, 0.5)
			art.Position = UDim2.new(0, 4, 0.5, 0)
			art.Size = UDim2.fromOffset(28, 28)
			art.ZIndex = 5
			art.Parent = last
			Icons.draw(art, def.icon)
			for _, d in last:GetChildren() do
				if d:IsA("Frame") and d.Rotation == 45 then
					d.Visible = false
				end
			end
		end
	end
	Theme.label(list, "Spend materials on Gear in the Shop: Seeker Lens, Thistle Guard, Kiln Nozzle.", 12, {
		Size = UDim2.new(1, -8, 0, 34),
		TextWrapped = true,
		TextColor3 = C.muted,
		LayoutOrder = nextOrder(),
	})
end

local function render()
	if list == nil then
		return
	end
	clear()
	if current == "Materials" then
		renderMaterials()
	else
		renderZone(ZONE_OF_TAB[current])
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Atlas"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Atlas", Color3.fromHex("5BB89A"), function()
		AtlasController:Close()
	end)
	Widgets.tabs(body, ZONE_TABS, function(name)
		current = name
		render()
	end, TAB_COLORS)
	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 50)
	list.Size = UDim2.new(1, 0, 1, -50)
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = C.muted
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = body
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

function AtlasController.Open(_self)
	render()
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
end

function AtlasController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function AtlasController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function AtlasController.Toggle(self)
	if self:IsOpen() then
		self:Close()
	else
		self:Open()
	end
end

function AtlasController.Start(_self)
	build()
	for _, key in { "exploration", "materials" } do
		DataController:Observe(key, function()
			if window.Visible then
				render()
			end
		end)
	end
end

return AtlasController
