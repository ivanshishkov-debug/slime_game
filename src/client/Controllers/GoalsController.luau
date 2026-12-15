--!strict
--[[
	GoalsController — окно «Goals» (Config/Goals, Logic/Goals, сервер — GoalsService):
	  • Journey — путь новичка: текущий шаг крупно, ниже все шаги с галочками;
	  • Achievements — достижения со ступенями, полоской и кнопкой «Claim».
	Пройденный шаг (GoalEvent) — тост и звук; метка на плитке HUD — сколько наград можно забрать.
	API: :Open(tab?), :Close(), :Toggle(), :IsOpen(), PendingChanged: Signal<number>, :PendingCount()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GoalsConfig = require(Shared:WaitForChild("Config"):WaitForChild("Goals"))
local Goals = require(Shared:WaitForChild("Logic"):WaitForChild("Goals"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Goals"
local TABS = { "Journey", "Achievements" }

local GoalsController = {
	Name = "GoalsController",
	PendingChanged = Signal.new() :: Signal.Signal<number>,
}

local window: Frame
local list: ScrollingFrame
local tabs: any
local tab = "Journey"
local busy = false
local lastPending = -1
local renderQueued = false

local function toast(kind: string, text: string)
	local Hud = require(script.Parent:WaitForChild("HudController")) :: any
	Hud:Toast(kind, text)
end

local function bar(parent: Instance, done: number, goal: number, props: { [string]: any }): Frame
	local track = Theme.panel(parent, C.panelDark, props)
	;(track:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = if done >= goal then C.green else C.yellow
	fill.Size = UDim2.fromScale(math.clamp(done / goal, 0.001, 1), 1)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = fill
	fill.Parent = track
	return track
end

local function left(props: { [string]: any }): { [string]: any }
	props.TextXAlignment = Enum.TextXAlignment.Left
	return props
end

local function renderJourney(data: any)
	local current, index = Goals.currentStep(data)
	local total = #GoalsConfig.JOURNEY
	if current then
		local done, goal = Goals.stepProgress(data, current)
		local card = Theme.panel(list, Theme.tint(C.yellow, 0.6), { Size = UDim2.new(1, -6, 0, 112), LayoutOrder = 0 })
		Theme.stroke(card, 4, C.yellow)
		Theme.label(card, `Goal {index} of {total}`, 13, left({ Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 16), TextColor3 = C.muted, FontFace = Theme.FONT_BODY_HEAVY }))
		Theme.label(card, current.text, 22, left({ Position = UDim2.fromOffset(16, 26), Size = UDim2.new(1, -150, 0, 44), FontFace = Theme.FONT_HEAVY, TextWrapped = true }))
		bar(card, done, goal, { Position = UDim2.new(0, 16, 1, -28), Size = UDim2.new(1, -110, 0, 16) })
		Theme.label(card, `{done}/{goal}`, 15, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -10), Size = UDim2.fromOffset(72, 20), FontFace = Theme.FONT_HEAVY, TextXAlignment = Enum.TextXAlignment.Right })
		Theme.outlinedLabel(card, `+{current.reward}`, 24, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(110, 30), TextColor3 = C.yellow, TextXAlignment = Enum.TextXAlignment.Right })
		local missing = Goals.missingSparks(data, current)
		if missing and missing > 0 then
			Theme.label(card, `{missing} more Sparks`, 13, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 44), Size = UDim2.fromOffset(150, 16), TextColor3 = Theme.deep(C.pink), FontFace = Theme.FONT_BODY_HEAVY, TextXAlignment = Enum.TextXAlignment.Right })
		end
	else
		local card = Theme.panel(list, Theme.tint(C.green, 0.6), { Size = UDim2.new(1, -6, 0, 70), LayoutOrder = 0 })
		Theme.label(card, "Journey complete! Every land has met its rancher.", 20, { FontFace = Theme.FONT_HEAVY, TextWrapped = true })
	end
	-- Сначала то, что впереди, пройденное — в конце списка.
	for i, step in GoalsConfig.JOURNEY do
		if i == index then
			continue
		end
		-- Шаги идут по порядку, но сделанное заранее тоже отмечаем: награда придёт, как только дойдёт очередь.
		local finished = i < index or Goals.stepDone(data, step)
		local row = Theme.panel(list, if finished then Theme.tint(C.green, 0.8) else C.card, { Size = UDim2.new(1, -6, 0, 40), LayoutOrder = if i < index then 1000 + i else i })
		;(row:FindFirstChildOfClass("UIStroke") :: UIStroke).Thickness = 1.5
		local badge = Theme.panel(row, if finished then C.green else C.panelDark, { Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(26, 26) })
		;(badge:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
		if finished then
			Theme.tick(badge, 16, C.white)
		else
			Theme.label(badge, tostring(i), 13, { FontFace = Theme.FONT_HEAVY, TextColor3 = C.muted })
		end
		Theme.label(row, step.text, 15, left({ Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -130, 1, 0), TextColor3 = if finished then C.muted else C.ink, TextTruncate = Enum.TextTruncate.AtEnd }))
		Theme.label(row, `+{step.reward}`, 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0, 70, 1, 0), FontFace = Theme.FONT_HEAVY, TextColor3 = if finished then C.muted else Theme.deep(C.yellow), TextXAlignment = Enum.TextXAlignment.Right })
	end
end

local function claim(def: GoalsConfig.Achievement)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("GoalClaim", def.id)
	busy = false
	if type(result) == "table" and result.ok then
		AudioManager.play("reward")
		local texts = {}
		for _, reward in result.rewards or {} do
			table.insert(texts, reward.text)
		end
		toast("purchase", `{def.title}: {table.concat(texts, ", ")}`)
	else
		AudioManager.play("not_enough")
	end
end

local function renderAchievements(data: any)
	local order = {}
	for i, def in GoalsConfig.ACHIEVEMENTS do
		local tier = Goals.nextTier(data, def)
		-- Готовые к выдаче — сверху, полностью закрытые — снизу.
		order[def.id] = if tier == nil then 200 + i elseif Goals.canClaim(data, def) then i else 100 + i
	end
	for _, def in GoalsConfig.ACHIEVEMENTS do
		local tier, index = Goals.nextTier(data, def)
		local value = Goals.metric(data, def.metric)
		local ready = tier ~= nil and value >= tier.goal
		local card = Theme.panel(list, if tier == nil then Theme.tint(C.green, 0.8) elseif ready then Theme.tint(C.yellow, 0.6) else C.card, { Size = UDim2.new(1, -6, 0, 76), LayoutOrder = order[def.id] })
		local icon = Theme.itemIcon(card, def.art, C.blue, 56)
		icon.Position = UDim2.fromOffset(10, 10)
		Theme.label(card, def.title, 18, left({ Position = UDim2.fromOffset(78, 7), Size = UDim2.new(1, -300, 0, 22), FontFace = Theme.FONT_HEAVY, TextTruncate = Enum.TextTruncate.AtEnd }))
		Theme.label(card, def.text, 13, left({ Position = UDim2.fromOffset(78, 28), Size = UDim2.new(1, -250, 0, 16), TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd }))
		-- Ступени: закрашенные кружки.
		for i = 1, #def.tiers do
			local pip = Instance.new("Frame")
			pip.BorderSizePixel = 0
			pip.AnchorPoint = Vector2.new(1, 0)
			pip.Position = UDim2.new(1, -168 - (#def.tiers - i) * 18, 0, 12)
			pip.Size = UDim2.fromOffset(12, 12)
			pip.BackgroundColor3 = if i < index then C.yellow else C.panelDark
			Theme.corner(pip, 6)
			Theme.stroke(pip, 1.5)
			pip.Parent = card
		end
		local goal = if tier then tier.goal else def.tiers[#def.tiers].goal
		bar(card, value, goal, { Position = UDim2.fromOffset(78, 50), Size = UDim2.new(1, -326, 0, 14) })
		Theme.label(card, `{math.min(value, goal)}/{goal}`, 13, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -164, 0, 48), Size = UDim2.fromOffset(78, 18), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.muted, FontFace = Theme.FONT_BODY_HEAVY })
		local caption = if tier == nil then "Complete" elseif ready then `Claim +{tier.sparks}` else `+{tier.sparks}`
		local button = Theme.button(card, caption, if tier == nil then C.panelDark elseif ready then C.green else C.gray, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(142, 46) })
		if ready then
			button.Activated:Connect(function()
				claim(def)
			end)
		else
			button:SetAttribute("Disabled", true)
		end
	end
end

local function updatePending(data: any)
	local pending = Goals.pendingCount(data)
	if pending ~= lastPending then
		lastPending = pending
		GoalsController.PendingChanged:Fire(pending)
	end
end

local function render()
	local data = DataController:Get()
	if data == nil then
		return
	end
	updatePending(data)
	if not window.Visible then
		return
	end
	local scroll = list.CanvasPosition
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if tab == "Journey" then
		renderJourney(data)
	else
		renderAchievements(data)
	end
	list.CanvasPosition = scroll
end

-- Одно действие меняет сразу несколько полей профиля: перерисовываем один раз за кадр.
local function queueRender()
	if renderQueued then
		return
	end
	renderQueued = true
	task.defer(function()
		renderQueued = false
		render()
	end)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Goals"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Goals", C.green, function()
		GoalsController:Close()
	end)
	tabs = Widgets.tabs(body, TABS, function(name)
		tab = name
		list.CanvasPosition = Vector2.zero
		render()
	end, { Journey = C.yellow, Achievements = C.purple })
	tabs.select(tab)
	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 52)
	list.Size = UDim2.new(1, 0, 1, -52)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = C.muted
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingLeft = UDim.new(0, 5)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = list
	list.Parent = body
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function GoalsController.Open(_self, name: string?)
	if name and table.find(TABS, name) then
		tab = name
		tabs.select(name)
	elseif lastPending > 0 then
		tab = "Achievements" -- есть что забрать — сразу туда
		tabs.select(tab)
	end
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	render()
end

function GoalsController.Close(_self)
	if window.Visible then
		Widgets.closeWindow(window)
	end
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function GoalsController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function GoalsController.Toggle(_self)
	if window.Visible then
		GoalsController:Close()
	else
		GoalsController:Open()
	end
end

function GoalsController.PendingCount(_self): number
	return math.max(lastPending, 0)
end

function GoalsController.Start(_self)
	build()
	for _, key in { "stats", "mellowdex", "achievements", "guideStep", "exploration", "ranch", "vacuums", "skins", "unlockedZones", "rebirths", "sparks" } do
		DataController:Observe(key, queueRender)
	end
	Net.onClientEvent("GoalEvent", function(kind: string, text: string, sparks: number)
		if kind == "step" then
			AudioManager.play("reward")
			toast("purchase", `Goal done: {text}  +{sparks} Sparks`)
		end
	end)
	-- Studio: открыть окно без мыши (dev-команда «goalsui Journey»).
	if game:GetService("RunService"):IsStudio() then
		local player = Players.LocalPlayer
		player:GetAttributeChangedSignal("DevOpenGoals"):Connect(function()
			local name = player:GetAttribute("DevOpenGoals")
			if type(name) == "string" and name ~= "" then
				GoalsController:Open(name)
			else
				GoalsController:Close()
			end
		end)
	end
end

return GoalsController
