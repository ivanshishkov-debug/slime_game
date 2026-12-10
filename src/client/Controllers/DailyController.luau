--!strict
--[[
	DailyController — окно «Daily» (Logic/Daily, сервер — DailyService):
	  • полоска из 7 дней серии: забранные — галочка, сегодняшний — подсвечен, кнопка «Claim»;
	  • 3 задания дня с прогрессом и кнопкой «Claim» у выполненных;
	  • при входе окно само открывается один раз, если награду дня ещё не забрали.
	API: :Open(), :Close(), :Toggle(), :PendingCount() -> number, PendingChanged: Signal<number> (метка на кнопке HUD).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared:WaitForChild("Logic"):WaitForChild("Daily"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Icons = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Icons"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Daily"
local AUTO_OPEN_DELAY = 4

local DailyController = {
	Name = "DailyController",
	PendingChanged = Signal.new() :: Signal.Signal<number>,
}

local player = Players.LocalPlayer
local window: Frame
local streakRow: Frame
local claimButton: TextButton
local questList: Frame
local busy = false
local lastPending = -1

local function today(): number
	return Daily.dayOf(workspace:GetServerTimeNow())
end

local function stateOf(data: any): Daily.State
	return data.daily or Daily.empty()
end

local function claim(index: number)
	if busy then
		return
	end
	busy = true
	local result = Net.invokeServer("DailyClaim", index)
	busy = false
	if type(result) == "table" and not result.ok then
		Theme.pop(window, 0.96)
	end
end

local function renderStreak(state: Daily.State, day: number)
	for _, child in streakRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local canClaim = Daily.canClaim(state, day)
	-- Какой день серии «сегодня»: если уже забрали — текущая серия, иначе — следующая.
	local current = if canClaim then Daily.nextStreak(state, day) else state.streak
	local cycleStart = math.floor((current - 1) / #Daily.REWARDS) * #Daily.REWARDS
	for i = 1, #Daily.REWARDS do
		local streakDay = cycleStart + i
		local isToday = streakDay == current
		local taken = streakDay < current or (isToday and not canClaim)
		local color = if taken then Theme.tint(C.green, 0.55) elseif isToday then C.slotActive else C.card
		local cell = Theme.panel(streakRow, color, { LayoutOrder = i })
		if isToday then
			Theme.stroke(cell, 4, C.ink)
		end
		Theme.label(cell, `Day {i}`, 13, {
			Position = UDim2.fromOffset(0, 4),
			Size = UDim2.new(1, 0, 0, 16),
			TextColor3 = C.muted,
			FontFace = Theme.FONT_BODY_HEAVY,
		})
		-- Значок дня (без эмодзи): получено — зелёная галочка; последний день — подарок из Icons; иначе — монета-ромб.
		local mark = Instance.new("Frame")
		mark.AnchorPoint = Vector2.new(0.5, 0)
		mark.Position = UDim2.new(0.5, 0, 0, 20)
		mark.Size = UDim2.fromOffset(30, 30)
		mark.BackgroundTransparency = 1
		mark.Parent = cell
		if taken then
			Theme.label(mark, "✓", 24, { FontFace = Theme.FONT_HEAVY, TextColor3 = Theme.deep(C.green) })
		elseif i == #Daily.REWARDS and Icons.has("gift") then
			Icons.draw(mark, "gift")
		else
			local coin = Instance.new("Frame")
			coin.AnchorPoint = Vector2.new(0.5, 0.5)
			coin.Position = UDim2.fromScale(0.5, 0.5)
			coin.Size = UDim2.fromOffset(16, 16)
			coin.Rotation = 45
			coin.BackgroundColor3 = C.yellow
			coin.BorderSizePixel = 0
			Theme.corner(coin, 3)
			Theme.stroke(coin, 2)
			coin.Parent = mark
		end
		Theme.label(cell, tostring(Daily.REWARDS[i]), 16, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -4),
			Size = UDim2.new(1, 0, 0, 18),
			FontFace = Theme.FONT_HEAVY,
			TextColor3 = Theme.deep(C.yellow),
		})
	end
	if canClaim then
		Theme.setButton(claimButton, `Claim +{Daily.rewardFor(current)}`, C.green)
	else
		Theme.setButton(claimButton, "Come back tomorrow", C.panelDark)
	end
end

local function renderQuests(state: Daily.State, day: number, stats: any)
	for _, child in questList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if state.questDay ~= day then
		Theme.label(questList, "New quests are on their way…", 16, { Size = UDim2.new(1, 0, 0, 40), TextColor3 = C.muted })
		return
	end
	for index, quest in state.quests do
		local def = Daily.def(quest.id)
		if def then
			local done, goal = Daily.progress(quest, stats)
			local complete = done >= goal
			local card = Theme.panel(questList, if quest.claimed then Theme.tint(C.green, 0.75) else C.card, {
				Size = UDim2.new(1, 0, 0, 64),
				LayoutOrder = index,
			})
			Theme.label(card, def.text, 18, {
				Position = UDim2.fromOffset(14, 8),
				Size = UDim2.new(1, -170, 0, 22),
				TextXAlignment = Enum.TextXAlignment.Left,
				FontFace = Theme.FONT_HEAVY,
			})
			local track = Theme.panel(card, C.panelDark, {
				Position = UDim2.fromOffset(14, 38),
				Size = UDim2.new(1, -230, 0, 14),
			})
			local trackRound = track:FindFirstChildOfClass("UICorner") :: UICorner
			trackRound.CornerRadius = UDim.new(0.5, 0)
			local fill = Instance.new("Frame")
			fill.BorderSizePixel = 0
			fill.BackgroundColor3 = if complete then C.green else C.yellow
			fill.Size = UDim2.fromScale(math.max(done / goal, 0.001), 1)
			local fillRound = Instance.new("UICorner")
			fillRound.CornerRadius = UDim.new(0.5, 0)
			fillRound.Parent = fill
			fill.Parent = track
			Theme.label(card, `{done}/{goal}`, 14, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -160, 0, 36),
				Size = UDim2.fromOffset(60, 18),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.muted,
				FontFace = Theme.FONT_BODY_HEAVY,
			})
			local caption, color = `+{def.reward}`, C.gray
			if quest.claimed then
				caption, color = "Done ✓", C.panelDark
			elseif complete then
				caption, color = `Claim +{def.reward}`, C.green
			end
			local button = Theme.button(card, caption, color, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(140, 44),
			})
			if complete and not quest.claimed then
				button.Activated:Connect(function()
					claim(index)
				end)
			end
		end
	end
end

local function updatePending(data: any)
	local pending = Daily.pendingCount(stateOf(data), today(), data.stats)
	if pending ~= lastPending then
		lastPending = pending
		DailyController.PendingChanged:Fire(pending)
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
	local state, day = stateOf(data), today()
	renderStreak(state, day)
	renderQuests(state, day, data.stats)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Daily"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Daily", C.yellow, function()
		DailyController:Close()
	end)

	Theme.label(body, "Login streak", 18, {
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.FONT_HEAVY,
	})
	streakRow = Instance.new("Frame")
	streakRow.Name = "Streak"
	streakRow.BackgroundTransparency = 1
	streakRow.Position = UDim2.fromOffset(0, 28)
	streakRow.Size = UDim2.new(1, 0, 0, 84)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / #Daily.REWARDS, -7, 1, 0)
	grid.CellPadding = UDim2.fromOffset(8, 0)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = streakRow
	streakRow.Parent = body

	claimButton = Theme.button(body, "Claim", C.green, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 122),
		Size = UDim2.fromOffset(260, 48),
	})
	claimButton.Activated:Connect(function()
		claim(0)
	end)

	Theme.label(body, "Today's quests", 18, {
		Position = UDim2.fromOffset(0, 182),
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.FONT_HEAVY,
	})
	questList = Instance.new("Frame")
	questList.Name = "Quests"
	questList.BackgroundTransparency = 1
	questList.Position = UDim2.fromOffset(0, 210)
	questList.Size = UDim2.new(1, 0, 1, -210)
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = questList
	questList.Parent = body

	gui.Parent = player:WaitForChild("PlayerGui")
end

function DailyController.Open(_self)
	window.Visible = true
	Theme.pop(window, 0.9)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	render()
end

function DailyController.Close(_self)
	if window.Visible then
		window.Visible = false
	end
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function DailyController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function DailyController.Toggle(_self)
	if window.Visible then
		DailyController:Close()
	else
		DailyController:Open()
	end
end

function DailyController.PendingCount(_self): number
	return math.max(lastPending, 0)
end

function DailyController.Start(_self)
	build()
	for _, key in { "daily", "stats" } do
		DataController:Observe(key, render)
	end
	-- Один раз за сессию: если награда дня ещё не забрана — показать окно.
	-- В Studio не открываем: окно закрывает обзорные камеры DevCameraController.
	task.delay(AUTO_OPEN_DELAY, function()
		if RunService:IsStudio() then
			return
		end
		local data = DataController:Get()
		if data and Daily.canClaim(stateOf(data), today()) and not window.Visible then
			DailyController:Open()
		end
	end)
	-- Полночь UTC наступает и без изменения данных.
	task.spawn(function()
		while true do
			task.wait(30)
			render()
		end
	end)
end

return DailyController
