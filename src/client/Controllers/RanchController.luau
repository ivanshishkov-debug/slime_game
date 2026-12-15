--!strict
--[[
	RanchController — окно загона (табличка «Manage» у загона, RanchService):
	  • гармония: шкала, настроение и из чего она складывается (Logic/Harmony.breakdown) — почему грустят и что исправить;
	  • жители по видам, кнопка «To bag» — забрать слайма в сумку;
	  • кормушка и сборник: сколько внутри, кнопки «Fill» и «Collect».
	Все действия — запрос CorralAction, решает сервер.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Variants = require(Config:WaitForChild("Variants"))
local Gameplay = require(Config:WaitForChild("Gameplay"))
local HarmonyConfig = require(Config:WaitForChild("Harmony"))
local Harmony = require(Shared:WaitForChild("Logic"):WaitForChild("Harmony"))
local Offline = require(Shared:WaitForChild("Logic"):WaitForChild("Offline"))
local CreatureModels = require(Shared:WaitForChild("Visual"):WaitForChild("CreatureModels"))
local Net = require(Shared:WaitForChild("Net"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local Preview3D = require(UI:WaitForChild("Preview3D"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Ranch"
local MOOD_COLORS = { Grumpy = C.red, Content = C.green, Happy = C.yellow }
local MOOD_HINT = {
	Grumpy = "Grumpy Mellows make nothing and may escape.",
	Content = "Content Mellows make drops at normal speed.",
	Happy = "Happy Mellows make 25% more and may sing Chord Gems.",
}

local RanchController = {
	Name = "RanchController",
}

local player = Players.LocalPlayer
local window: Frame
local body: Frame
local title: TextLabel
local index = 1
local busy = false
local lastKey = ""

local function toast(kind: string, text: string)
	local Hud = require(script.Parent:WaitForChild("HudController")) :: any
	Hud:Toast(kind, text)
end

local function nameOf(id: string?): string
	local def = id and Species[id]
	return if def then def.displayName else "?"
end

local function explain(part: Harmony.Part): string
	if part.kind == "like" then
		return if part.a == part.b then `{nameOf(part.a)}s love company` else `{nameOf(part.a)} + {nameOf(part.b)}: friends`
	elseif part.kind == "dislike" then
		return `{nameOf(part.a)} + {nameOf(part.b)}: do not get along`
	elseif part.kind == "fed" then
		return "Well fed (hungry ones lower this)"
	elseif part.kind == "crowded" then
		return "Too crowded"
	elseif part.kind == "loner" then
		return `{nameOf(part.a)}s enjoy the quiet`
	end
	return `Too many {nameOf(part.a)}s: they are loners`
end

local function act(action: string, speciesId: string?, variant: string?)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("CorralAction", action, index, speciesId, variant)
	busy = false
	if type(result) == "table" and result.ok then
		AudioManager.play(if action == "take" then "capture_pop" else "pickup")
	else
		AudioManager.play("not_enough")
		if type(result) == "table" and result.reason and result.reason ~= "rejected" then
			toast("warning", result.reason)
		end
	end
end

local function left(props: { [string]: any }): { [string]: any }
	props.TextXAlignment = Enum.TextXAlignment.Left
	return props
end

local function storeRow(order: number, art: string, text: string, hint: string, caption: string?, onClick: (() -> ())?)
	local row = Theme.panel(body, C.card, { Position = UDim2.new(0, 0, 1, -124 + order * 64), Size = UDim2.new(0.4, -8, 0, 58) })
	local icon = Theme.itemIcon(row, art, C.yellow, 42)
	icon.Position = UDim2.fromOffset(8, 8)
	Theme.label(row, text, 15, left({ Position = UDim2.fromOffset(58, 8), Size = UDim2.new(1, -156, 0, 20), FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd }))
	Theme.label(row, hint, 12, left({ Position = UDim2.fromOffset(58, 29), Size = UDim2.new(1, if caption then -156 else -64, 0, 18), TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd }))
	if caption and onClick then
		local b = Theme.button(row, caption, C.green, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(88, 38) })
		b.Activated:Connect(onClick)
	end
end

-- Состав загона с живым голодом (атрибуты моделей). Модели не прогрузились — берём сохранённый состав.
local function liveMembers(corral: any): { Harmony.Member }
	local runtime = workspace:FindFirstChild("Runtime")
	local folder = runtime and runtime:FindFirstChild("Creatures")
	local tag = `{player.UserId}_{index}`
	local members = {}
	for _, model in if folder then folder:GetChildren() else {} do
		if model:GetAttribute("Corral") == tag then
			table.insert(members, { speciesId = model:GetAttribute("SpeciesId") :: string, hunger = (model:GetAttribute("Hunger") :: number?) or 0 })
		end
	end
	return if #members == #corral.creatures then members else corral.creatures
end

local function render()
	local data = DataController:Get()
	if data == nil or not window.Visible then
		return
	end
	local corral = data.ranch.corrals[index]
	if corral == nil then
		RanchController:Close()
		return
	end
	local drops = corral.drops or {}
	local stock = corral.feederStock
	-- Голод меняется постоянно, но в профиль попадает только состав: перерисовка — лишь при видимых изменениях.
	local members = liveMembers(corral)
	local fed = 0
	for _, member in members do
		fed += if member.hunger < Gameplay.Creature.HUNGRY_FROM then 1 else 0
	end
	local keyParts = { fed, index, corral.level, stock.itemId or "", stock.count, Offline.total(drops), #(data.slimeBag or {}) }
	for _, creature in corral.creatures do
		table.insert(keyParts, `{creature.speciesId}{(creature :: any).variant or ""}`)
	end
	local key = table.concat(keyParts, "|")
	if key == lastKey then
		return
	end
	lastKey = key
	body:ClearAllChildren()
	title.Text = `Corral {index}`

	local comfort = Gameplay.Corral.COMFORT_CAPACITY[corral.level] or Gameplay.Corral.COMFORT_CAPACITY[1]
	local value, mood = Harmony.compute(members, comfort)
	local color = MOOD_COLORS[mood] or C.green

	-- ===== Слева: гармония =====
	local card = Theme.panel(body, C.card, { Size = UDim2.new(0.4, -8, 1, -134) })
	Theme.label(card, mood, 24, left({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(0.6, 0, 0, 28), FontFace = Theme.FONT_HEAVY, TextColor3 = Theme.deep(color) }))
	Theme.label(card, `{value}/100`, 18, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 10), Size = UDim2.fromOffset(90, 24), FontFace = Theme.FONT_HEAVY, TextXAlignment = Enum.TextXAlignment.Right })
	local track = Theme.panel(card, C.panelDark, { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 16) })
	;(track:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color
	fill.Size = UDim2.fromScale(math.max(value / 100, 0.02), 1)
	Theme.corner(fill, 8)
	fill.Parent = track
	-- Засечки порогов Grumpy / Happy.
	for _, at in { HarmonyConfig.GRUMPY_BELOW, HarmonyConfig.HAPPY_FROM } do
		local mark = Instance.new("Frame")
		mark.BorderSizePixel = 0
		mark.BackgroundColor3 = C.ink
		mark.BackgroundTransparency = 0.4
		mark.Position = UDim2.fromScale(at / 100, 0)
		mark.Size = UDim2.new(0, 2, 1, 0)
		mark.ZIndex = 3
		mark.Parent = track
	end
	Theme.label(card, MOOD_HINT[mood], 12, left({ Position = UDim2.fromOffset(14, 62), Size = UDim2.new(1, -28, 0, 30), TextColor3 = C.muted, TextWrapped = true }))
	local reasons = Instance.new("Frame")
	reasons.BackgroundTransparency = 1
	reasons.ClipsDescendants = true
	reasons.Position = UDim2.fromOffset(14, 96)
	reasons.Size = UDim2.new(1, -28, 1, -104)
	local reasonList = Instance.new("UIListLayout")
	reasonList.Padding = UDim.new(0, 3)
	reasonList.SortOrder = Enum.SortOrder.LayoutOrder
	reasonList.Parent = reasons
	reasons.Parent = card
	local parts = Harmony.breakdown(members, comfort)
	table.sort(parts, function(a, b)
		return a.delta < b.delta -- проблемы — первыми
	end)
	for order, part in parts do
		local rounded = math.floor(part.delta + 0.5)
		if rounded ~= 0 then
			local line = Instance.new("Frame")
			line.BackgroundTransparency = 1
			line.Size = UDim2.new(1, 0, 0, 18)
			line.LayoutOrder = order
			line.Parent = reasons
			Theme.label(line, explain(part), 13, left({ Size = UDim2.new(1, -44, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd }))
			Theme.label(line, if rounded > 0 then `+{rounded}` else tostring(rounded), 14, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 40, 1, 0), FontFace = Theme.FONT_HEAVY, TextColor3 = Theme.deep(if rounded > 0 then C.green else C.red), TextXAlignment = Enum.TextXAlignment.Right })
		end
	end

	-- ===== Слева внизу: кормушка и сборник =====
	if corral.feeder then
		local food = stock.itemId and Items[stock.itemId]
		storeRow(0, if food then food.id else "up_auto_feeder", if food then food.displayName else "Feeder is empty", `Food {stock.count}/{Gameplay.Corral.FEEDER_CAPACITY}`, "Fill", function()
			act("fill")
		end)
	else
		storeRow(0, "up_auto_feeder", "No Auto-Feeder", "Buy it at the Market: Upgrades")
	end
	if corral.collector then
		local total = Offline.total(drops)
		storeRow(1, if next(drops) then next(drops) :: string else "chest", "Auto-Collector", `Drops {total}/{Gameplay.Corral.DROPS_LIMIT}`, if total > 0 then "Collect" else nil, function()
			act("collect")
		end)
	else
		storeRow(1, "chest", "No Auto-Collector", "Gathers drops, even while you are away")
	end

	-- ===== Справа: жители =====
	Theme.label(body, `Mellows {#corral.creatures}/{comfort} comfortable (max {Gameplay.Corral.HARD_LIMIT})`, 14, left({ Position = UDim2.new(0.4, 4, 0, 0), Size = UDim2.new(0.6, -4, 0, 20), FontFace = Theme.FONT_BODY_HEAVY, TextColor3 = C.muted }))
	local grid = Instance.new("ScrollingFrame")
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Position = UDim2.new(0.4, 0, 0, 24)
	grid.Size = UDim2.new(0.6, 0, 1, -24)
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ScrollBarThickness = 6
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = grid
	grid.Parent = body

	local groups: { [string]: any } = {}
	local order: { any } = {}
	for _, entry in corral.creatures do
		local creature = entry :: any
		local groupKey = `{creature.speciesId}:{creature.variant or ""}`
		if groups[groupKey] == nil then
			groups[groupKey] = { speciesId = creature.speciesId, variant = creature.variant, count = 0 }
			table.insert(order, groups[groupKey])
		end
		groups[groupKey].count += 1
	end
	table.sort(order, function(a, b)
		return a.speciesId < b.speciesId or (a.speciesId == b.speciesId and (a.variant or "") < (b.variant or ""))
	end)
	if #order == 0 then
		Widgets.empty(grid, "Nobody lives here yet. Pick a Mellow from your slime bag (Q), face the corral and release it (RMB or G).")
		return
	end
	for i, group in order do
		local def = Species[group.speciesId]
		if def == nil then
			continue
		end
		local variant = Variants.get(group.variant)
		local row = Theme.panel(grid, C.card, { Size = UDim2.new(1, 0, 0, 78), LayoutOrder = i })
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Position = UDim2.fromOffset(6, 5)
		holder.Size = UDim2.fromOffset(68, 68)
		holder.Parent = row
		local model = CreatureModels.get(def.id)
		if group.variant then
			CreatureModels.applyVariant(model, group.variant)
		end
		Preview3D.thumbnail(holder, model, { Size = UDim2.fromScale(1, 1) })
		Theme.label(row, `{if variant then variant.displayName .. " " else ""}{def.displayName}  x{group.count}`, 17, left({ Position = UDim2.fromOffset(82, 8), Size = UDim2.new(1, -190, 0, 22), FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd }))
		local favorite = Items[def.favoriteFood]
		local food = Theme.itemIcon(row, def.favoriteFood, favorite.color, 22)
		food.Position = UDim2.fromOffset(82, 32)
		Theme.label(row, `Loves {favorite.displayName}`, 13, left({ Position = UDim2.fromOffset(108, 34), Size = UDim2.new(1, -216, 0, 18), TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd }))
		local likes = {}
		for _, id in def.likes do
			table.insert(likes, if id == def.id then "its own kind" else nameOf(id))
		end
		Theme.label(row, if #likes > 0 then `Friends: {table.concat(likes, ", ")}` elseif def.loner then "Prefers to live alone" else "Gets along with most", 12, left({ Position = UDim2.fromOffset(82, 55), Size = UDim2.new(1, -190, 0, 16), TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd }))
		local take = Theme.button(row, "To bag", C.blue, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(94, 42) })
		take.Activated:Connect(function()
			act("take", group.speciesId, group.variant)
		end)
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Ranch"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	Theme.autoScale(gui)
	local header: Frame
	window, body, header = Theme.window(gui, "Corral", Color3.fromHex("E0A04F"), function()
		RanchController:Close()
	end)
	title = header:FindFirstChild("Title") :: TextLabel
	gui.Parent = player:WaitForChild("PlayerGui")
end

function RanchController.Open(_self, corralIndex: number?)
	index = corralIndex or 1
	lastKey = ""
	if not window.Visible then
		Widgets.openWindow(window)
		AimController:PushCursorUnlock(UNLOCK_REASON)
	end
	render()
end

function RanchController.Close(_self)
	if window.Visible then
		Widgets.closeWindow(window)
	end
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function RanchController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function RanchController.Start(_self)
	build()
	for _, key in { "ranch", "slimeBag" } do
		DataController:Observe(key, render)
	end
	task.spawn(function()
		while true do
			task.wait(2)
			render() -- сытость меняется без дельт профиля; ключ не изменился — ничего не перерисуется
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name ~= "CorralPrompt" then
			return
		end
		if prompt:GetAttribute("OwnerUserId") ~= player.UserId then
			toast("info", "This corral belongs to another rancher")
			return
		end
		if window.Visible then
			RanchController:Close() -- повторное E закрывает
		else
			RanchController:Open(prompt:GetAttribute("CorralIndex") :: number)
		end
	end)
	if game:GetService("RunService"):IsStudio() then
		player:GetAttributeChangedSignal("DevOpenRanch"):Connect(function()
			local n = player:GetAttribute("DevOpenRanch")
			if type(n) == "number" and n > 0 then
				RanchController:Open(n)
			else
				RanchController:Close()
			end
		end)
	end
end

return RanchController
