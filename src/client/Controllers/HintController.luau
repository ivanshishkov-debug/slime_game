--!strict
--[[
	HintController — подсказка рядом с прицелом (пилюля под центром экрана), только когда она нужна:
	  • идёт засасывание           → «Catching…» + полоска прогресса;
	  • пузыри полны, цель — существо → «Bubbles full — release or sell first»;
	  • цель можно поймать          → «Hold LMB to catch» (пока поймано меньше CATCH_HINT_UNTIL);
	  • в активном пузыре существо и рядом свой загон → «RMB — release into corral».
	Кнопки подписываются по последнему устройству ввода (мышь / геймпад / тач).
	Слишком сильные цели подписывает AimController (метка над целью).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local W = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Gameplay")).Wand
local Capacity = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Capacity"))
local Items = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Items"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)
local WandController = require(script.Parent.WandController)

local C = Theme.COLORS
local UPDATE_INTERVAL = 0.1
local CATCH_HINT_UNTIL = 15 -- после стольких поимок подсказку «как ловить» больше не показываем
local FEED_HINT_UNTIL = 10 -- проданных ресурсов: дальше игрок уже знает, как кормить
local BAG_HINT_UNTIL = 20
local CORRAL_RADIUS = 30

type Device = "Mouse" | "Gamepad" | "Touch"
local BUTTONS: { [Device]: { capture: string, release: string, bag: string } } = {
	Mouse = { capture = "LMB", release = "RMB", bag = "Q" },
	Gamepad = { capture = "R2", release = "L2", bag = "D-pad up" },
	Touch = { capture = "the green button", release = "the purple button", bag = "Tap the slime slot" },
}

local HintController = {
	Name = "HintController",
}

local player = Players.LocalPlayer
local pill: Frame
local label: TextLabel
local bar: Frame
local fill: Frame
local shownText = ""

local function device(): Device
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(last.Name, "Gamepad") then
		return "Gamepad"
	end
	return "Mouse"
end

local function corralPosition(): Vector3?
	local index = player:GetAttribute("PlotIndex")
	local world = workspace:FindFirstChild("World")
	local plot = world and type(index) == "number" and world:FindFirstChild(`Plot{index}`)
	local ranch = plot and plot:FindFirstChild(`Ranch_{player.UserId}`)
	if ranch == nil then
		return nil
	end
	-- Ближайший из своих загонов (Corral1..N).
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best: Vector3?, bestDistance = nil, math.huge
	for _, child in ranch:GetChildren() do
		local floor = string.match(child.Name, "^Corral%d+$") and child:FindFirstChild("Floor") :: BasePart?
		if floor and root then
			local distance = (floor.Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = floor.Position, distance
			end
		end
	end
	return best
end

local function nearCorral(): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local corral = corralPosition()
	return root ~= nil and corral ~= nil and (corral - root.Position).Magnitude < CORRAL_RADIUS
end

local function bubblesFull(data: any): boolean
	for index = 1, data.wandCapacity do
		local slot = data.bubbles[index]
		if slot == nil or slot.kind == "empty" then
			return false
		end
	end
	return true
end

-- Текст подсказки и прогресс (nil — без полоски); "" — спрятать.
local function compute(): (string, number?)
	local data = DataController:Get()
	if data == nil then
		return "", nil
	end
	local keys = BUTTONS[device()]
	local suction = WandController:GetSuction()
	if suction.drain then
		return "", nil -- идёт бой: прогресс показывает полоса здоровья врага
	end
	if suction.active and suction.catchable and suction.target then
		return "Catching…", suction.progress
	end
	local target = AimController:GetTarget()
	if target and AimController:IsCatchable() then
		if target:GetAttribute("SpeciesId") ~= nil and #(data.slimeBag or {}) >= Capacity.bag(data, workspace:GetServerTimeNow()) then
			return "Slime bag full — release Mellows first", nil
		elseif target:GetAttribute("ItemId") ~= nil and bubblesFull(data) then
			return "Bubbles full — use or sell first", nil
		end
		if data.stats.caught < CATCH_HINT_UNTIL then
			return `Hold {keys.capture} to catch`, nil
		end
		return "", nil
	end
	local activeSlot = WandController:GetActiveSlot()
	local active = if activeSlot > W.BAG_OFFSET then (data.slimeBag or {})[activeSlot - W.BAG_OFFSET] else data.bubbles[activeSlot]
	if active and active.kind == "creature" and nearCorral() then
		return `{keys.release} — release into corral`, nil
	end
	if nearCorral() then
		local def = active and active.kind == "item" and Items[active.itemId]
		if def and def.kind == "Food" and data.stats.sold < FEED_HINT_UNTIL then
			return `{keys.release} — throw food into the corral`, nil
		elseif #(data.slimeBag or {}) > 0 and data.stats.caught <= BAG_HINT_UNTIL then
			return `{keys.bag} — pick a Mellow from your bag`, nil
		end
	end
	return "", nil
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hint"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true -- центр как у прицела
	gui.DisplayOrder = 6
	Theme.autoScale(gui)
	gui.ScreenInsets = Enum.ScreenInsets.None

	pill = Theme.panel(gui, C.panel, {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 34),
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
	})
	local round = pill:FindFirstChildOfClass("UICorner") :: UICorner
	round.CornerRadius = UDim.new(0.5, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = pill
	label = Theme.label(pill, "", 16, {
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.FONT_BODY_HEAVY,
	})

	bar = Instance.new("Frame")
	bar.Name = "Progress"
	bar.BackgroundColor3 = C.panelDark
	bar.BorderSizePixel = 0
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 1, 5)
	bar.Size = UDim2.new(1, 8, 0, 8)
	Theme.corner(bar, 4)
	Theme.stroke(bar, 2)
	bar.Visible = false
	bar.Parent = pill
	fill = Instance.new("Frame")
	fill.BackgroundColor3 = C.green
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	Theme.corner(fill, 4)
	fill.Parent = bar

	gui.Parent = player:WaitForChild("PlayerGui")
end

local function update()
	local text, progress = compute()
	if text == "" then
		pill.Visible = false
		shownText = ""
		return
	end
	label.Text = text
	if text ~= shownText then
		shownText = text
		pill.Visible = true
		Theme.pop(pill, 0.8)
	end
	bar.Visible = progress ~= nil
	if progress then
		TweenService:Create(fill, TweenInfo.new(UPDATE_INTERVAL), { Size = UDim2.fromScale(progress, 1) }):Play()
	end
end

function HintController.Start(_self)
	build()
	task.spawn(function()
		while true do
			update()
			task.wait(UPDATE_INTERVAL)
		end
	end)
end

return HintController
