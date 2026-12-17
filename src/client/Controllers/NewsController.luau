--!strict
--[[
	NewsController — окно News и окно Help.
	News: слева лента карточек (категория цветом, дата, заголовок, кратко), справа — подробности выбранной:
	баннер (3D-превью существа или пылесоса со скином, либо цветная плашка — Config/News.banner), заголовок,
	дата, категория, полный текст. Открытие отмечает последнюю новость прочитанной (NewsSeen → data.newsSeen).
	Новые записи добавляются в Config/News без изменений интерфейса.
	Help: разделы «как играть» по тем же правилам оформления.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local News = require(Config:WaitForChild("News"))
local Vacuums = require(Config:WaitForChild("Vacuums"))
local Species = require(Config:WaitForChild("Species"))
local Net = require(Shared:WaitForChild("Net"))
local VacuumModels = require(Shared:WaitForChild("Visual"):WaitForChild("VacuumModels"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local Preview3D = require(UI:WaitForChild("Preview3D"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "News"

local CATEGORY_COLOR: { [string]: Color3 } = {
	Update = C.blue,
	Creatures = C.green,
	Event = C.pink,
	Tips = C.yellow,
}

local HELP = {
	{ title = "Catching", text = "Hold the left mouse button (or tap Catch) while aiming at a Mellow. Your vacuum locks onto the closest Mellow it can catch. A red outline means it is too strong — buy a stronger vacuum in the Shop." },
	{ title = "Vacuums", text = "Each model has its own power, tank size, suction speed and range. Power decides which Mellows you can catch. The 5th model (Aether Relic) catches everything in Mossmeadow and opens Gloomwood." },
	{ title = "Ranch", text = "Release Mellows (G) into your corrals. Feed them: hungry Mellows droop, fed ones get happy and drop resources. Mixed corrals with friends make them happier." },
	{ title = "Selling", text = "Bring resources to the Sell Station in the hub. Prices change with demand — check the Prices tab of the Shop." },
	{ title = "Habitats", text = "Every Mellow lives in its own place: Moonpool, Lantern Glade, Lava Fields, Volcano Slopes... The Mellowdex shows where. Mythic Mellows hide in hard-to-reach spots." },
	{ title = "Moods", text = "Icons above Mellows show how they feel: ! scared, ? curious, ... hungry, heart happy, z Z asleep. Most Mellows sleep at night." },
	{ title = "Skins", text = "Skins change how your vacuum looks and fit every model. Open Skin Capsules in the Shop, compare them in the Skin Collection." },
	{ title = "Controls", text = "PC: LMB catch, G release, hold RMB to turn the camera, wheel to zoom, 1-8 slots, Q slime bag, F attack, Shift sprint, E use, Ctrl aim camera, M menu. Gamepad: RT catch, LT release, Start menu." },
}

local NewsController = {
	Name = "NewsController",
}

local window: Frame
local list: ScrollingFrame
local detail: Frame
local preview: Preview3D.View
local selected = 1
local mode = "News"
local titleLabel: TextLabel?

local function clear(container: Instance, keep: string?)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= keep then
			child:Destroy()
		end
	end
end

local function bannerModel(banner: any): (Model?, string?)
	if banner.kind == "creature" and banner.id and Species[banner.id] then
		return CreatureModels.get(banner.id), Species[banner.id].rarity
	elseif banner.kind == "vacuum" and banner.id then
		local model = VacuumModels.build(Vacuums.get(banner.id).style)
		VacuumModels.applySkin(model, banner.skin)
		return model, "Epic"
	end
	return nil, nil
end

local function textBlock(title: string, meta: string?, metaColor: Color3?, body: string)
	clear(detail, "Preview3D")
	Theme.label(detail, title, 24, {
		FontFace = Theme.FONT_HEAVY,
		Position = UDim2.new(0, 0, 0.46, 8),
		Size = UDim2.new(1, 0, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	})
	if meta then
		Theme.label(detail, meta, 13, {
			Position = UDim2.new(0, 0, 0.46, 40),
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if metaColor then Theme.deep(metaColor) else C.muted,
		})
	end
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.new(0, 0, 0.46, 62)
	scroll.Size = UDim2.new(1, 0, 0.54, -62)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollBarThickness = 5
	scroll.Parent = detail
	Theme.label(scroll, body, 15, {
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.muted,
	})
end

local function render()
	clear(list)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	if titleLabel then
		titleLabel.Text = mode
	end
	if mode == "Help" then
		for index, entry in HELP do
			local b = Theme.button(list, entry.title, if index == selected then C.yellow else C.panelDark, { LayoutOrder = index, Size = UDim2.new(1, -8, 0, 42) })
			b.Activated:Connect(function()
				selected = index
				render()
			end)
		end
		local entry = HELP[selected] or HELP[1]
		preview.frame.Visible = false
		textBlock(entry.title, nil, nil, entry.text)
		for _, child in detail:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Preview3D" then
				-- Без баннера текст поднимается наверх.
				child.Position = UDim2.new(child.Position.X.Scale, child.Position.X.Offset, 0, child.Position.Y.Offset)
				if child:IsA("ScrollingFrame") then
					child.Size = UDim2.new(1, 0, 1, -62)
				end
			end
		end
		return
	end
	preview.frame.Visible = true
	if #News == 0 then
		Widgets.empty(list, "No news yet.")
		return
	end
	local data = DataController:Get()
	for index, item in News do
		local isNew = data ~= nil and (data.newsSeen or 0) < item.id
		local card = Instance.new("TextButton")
		card.Text = ""
		card.AutoButtonColor = false
		card.BackgroundColor3 = if index == selected then Theme.tint(CATEGORY_COLOR[item.category] or C.blue, 0.55) else C.card
		card.BorderSizePixel = 0
		card.LayoutOrder = index
		card.Size = UDim2.new(1, -8, 0, 84)
		Theme.corner(card, 12)
		Theme.stroke(card, if index == selected then 2 else 1, CATEGORY_COLOR[item.category] or C.blue)
		card.Parent = list
		Theme.label(card, `{item.category} · {item.date}{if isNew then "  ● NEW" else ""}`, 12, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 14), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.deep(CATEGORY_COLOR[item.category] or C.blue) })
		Theme.label(card, item.title, 16, { Position = UDim2.fromOffset(12, 24), Size = UDim2.new(1, -24, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd })
		Theme.label(card, item.summary, 13, { Position = UDim2.fromOffset(12, 46), Size = UDim2.new(1, -24, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
		card.Activated:Connect(function()
			selected = index
			render()
		end)
	end
	local item = News[selected] or News[1]
	local model, rarity = bannerModel(item.banner)
	preview:setSilhouette(false)
	preview:setModel(model, rarity)
	textBlock(item.title, `{item.category} · {item.date}`, CATEGORY_COLOR[item.category], item.body)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "News"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	Theme.autoScale(gui)
	local body: Frame
	local header: Frame
	window, body, header = Theme.window(gui, "News", Color3.fromHex("FF9F5A"), function()
		NewsController:Close()
	end)
	for _, child in header:GetChildren() do
		if child:IsA("TextLabel") then
			titleLabel = child
		end
	end
	local limit = window:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(920, 580)
	end
	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.fromScale(0.42, 1)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 6
	list.Parent = body
	detail = Instance.new("Frame")
	detail.BackgroundTransparency = 1
	detail.AnchorPoint = Vector2.new(1, 0)
	detail.Position = UDim2.fromScale(1, 0)
	detail.Size = UDim2.fromScale(0.56, 1)
	detail.Parent = body
	preview = Preview3D.new(detail, { Size = UDim2.fromScale(1, 0.46) })
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function NewsController.Open(_self)
	mode = "News"
	selected = 1
	render()
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	if News[1] then
		Net.fireServer("NewsSeen", News[1].id)
	end
end

function NewsController.OpenHelp(_self)
	mode = "Help"
	selected = 1
	render()
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
end

function NewsController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function NewsController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function NewsController.Start(_self)
	build()
end

return NewsController
