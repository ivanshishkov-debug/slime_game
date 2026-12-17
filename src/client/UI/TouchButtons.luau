--!strict
--[[
	TouchButtons — экранные кнопки действий для телефона и планшета.

	Встроенные кнопки ContextActionService не подошли: они ставятся по своей сетке, налезают на прыжок
	и слоты, а подписи в них переносятся («Bubbl-e»). На кнопке — нарисованная иконка (ImageAtlas act_*), без текста. Здесь кнопки стоят дугой вокруг кнопки прыжка Roblox,
	где бы она ни была: положение считается от неё в долях её размера.

	TouchButtons.build(onPress, onRelease) — один раз, из InputController
	TouchButtons.setVisible(action, visible)
	Release видна только вне боя, Dash — только в бою: они делят одно место под большим пальцем.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ImageAtlas = require(script.Parent.ImageAtlas)
local Theme = require(script.Parent.Theme)
local C = Theme.COLORS

type Def = { art: string, title: string, color: Color3, at: Vector2, size: number, hidden: boolean? }

-- at — смещение центра от центра прыжка, size — диаметр; всё в долях «единицы» (кнопка прыжка, но не больше MAX_UNIT).
local DEFS: { [string]: Def } = {
	Capture = { art = "act_catch", title = "Catch", color = C.green, at = Vector2.new(-1.05, -1.25), size = 1.1 },
	Attack = { art = "act_drain", title = "Drain", color = Color3.fromHex("FF5C8A"), at = Vector2.new(0.15, -1.4), size = 1, hidden = true },
	Release = { art = "act_release", title = "Release", color = C.purple, at = Vector2.new(-2.15, -0.75), size = 0.85 },
	Dash = { art = "act_dash", title = "Dash", color = C.blue, at = Vector2.new(-2.15, -0.75), size = 0.85, hidden = true },
	Sprint = { art = "act_sprint", title = "Sprint", color = C.yellow, at = Vector2.new(-2.2, -1.75), size = 0.8 },
	Throw = { art = "act_throw", title = "Throw", color = C.yellow, at = Vector2.new(-3.15, -1.2), size = 0.85, hidden = true },
}
local MAX_UNIT = 90
local DEFAULT_JUMP = { x = 60, y = 55, size = 70 } -- если TouchGui ещё нет: отступы центра от правого нижнего угла

local TouchButtons = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local buttons: { [string]: TextButton } = {}
local wanted: { [string]: boolean } = {}
local fingers: { [InputObject]: string } = {}

-- Центр и размер кнопки прыжка Roblox в пикселях экрана.
local function jump(): (Vector2, number)
	local touchGui = player.PlayerGui:FindFirstChild("TouchGui")
	local button = touchGui and touchGui:FindFirstChild("JumpButton", true)
	if button and button:IsA("GuiObject") and button.AbsoluteSize.X > 0 then
		return button.AbsolutePosition + button.AbsoluteSize / 2, button.AbsoluteSize.X
	end
	local area = (gui :: ScreenGui).AbsoluteSize
	local origin = (gui :: ScreenGui).AbsolutePosition
	return origin + area - Vector2.new(DEFAULT_JUMP.x, DEFAULT_JUMP.y), DEFAULT_JUMP.size
end

local lastCenter, lastSize = Vector2.zero, 0
local function place()
	local center, size = jump()
	if center == lastCenter and size == lastSize then
		return
	end
	lastCenter, lastSize = center, size
	local unit = math.min(size, MAX_UNIT)
	local origin = (gui :: ScreenGui).AbsolutePosition
	for action, button in buttons do
		local def = DEFS[action]
		local at = center - origin + def.at * unit
		button.Position = UDim2.fromOffset(at.X, at.Y)
		button.Size = UDim2.fromOffset(def.size * unit, def.size * unit)
	end
end

local function usingTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function refresh()
	local show = usingTouch() and player:GetAttribute("MenuOpen") ~= true
	local inCombat = player:GetAttribute("InCombat") == true;
	(gui :: ScreenGui).Enabled = show
	if not show then
		return
	end
	place()
	for action, button in buttons do
		button.Visible = wanted[action] and not (action == "Release" and inCombat)
	end
end

function TouchButtons.setVisible(action: string, visible: boolean)
	wanted[action] = visible
end

function TouchButtons.build(onPress: (string) -> (), onRelease: (string) -> ())
	local screen = Instance.new("ScreenGui")
	screen.Name = "TouchButtons"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = -1 -- под окнами и HUD
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.Enabled = false
	gui = screen

	for action, def in DEFS do
		wanted[action] = not def.hidden
		local button = Instance.new("TextButton")
		button.Name = action
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.BackgroundColor3 = def.color
		button.BackgroundTransparency = 0.12
		button.AutoButtonColor = false
		button.Text = ""
		button.Visible = false
		Theme.corner(button, 200)
		Theme.stroke(button, 3)
		local scale = Instance.new("UIScale")
		scale.Parent = button
		button:SetAttribute("Title", def.title) -- название действия: для чтения в Studio, на экране только иконка
		-- Блик сверху: кнопка объёмная, как остальные.
		local shade = Instance.new("UIGradient")
		shade.Rotation = 90
		shade.Color = ColorSequence.new(C.white, Color3.fromHex("DED8E8"))
		shade.Parent = button
		local art = Instance.new("Frame")
		art.Name = "Art"
		art.BackgroundTransparency = 1
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = UDim2.fromScale(0.5, 0.5)
		art.Size = UDim2.fromScale(0.78, 0.78)
		art.Parent = button
		ImageAtlas.apply(art, def.art)
		button.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			if input.UserInputState ~= Enum.UserInputState.Begin then
				return -- палец заехал на кнопку с другого места
			end
			fingers[input] = action
			scale.Scale = 0.9
			onPress(action)
		end)
		button.Parent = screen
		buttons[action] = button
	end

	-- Отпускание ловим по пальцу, а не по кнопке: он мог съехать с неё, пока держит захват.
	UserInputService.InputEnded:Connect(function(input)
		local action = fingers[input]
		if action then
			fingers[input] = nil
			local scale = buttons[action]:FindFirstChildOfClass("UIScale")
			if scale then
				scale.Scale = 1
			end
			onRelease(action)
		end
	end)

	screen.Parent = player:WaitForChild("PlayerGui")
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.15 then
			elapsed = 0
			refresh()
		end
	end)
end

return TouchButtons
