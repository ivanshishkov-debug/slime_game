--!strict
--[[
	CodesController — окно Redeem Code. Поле ввода + кнопка; проверку и награды делает только сервер (RedeemCode).
	Состояния: ожидание (крутилка, кнопка неактивна), успех (зелёная рамка, список наград, звук, конфетти-«пружинка»),
	ошибка (красная рамка, причина: Unknown code / Already redeemed / Code expired / Not active yet).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Codes"

local CodesController = {
	Name = "CodesController",
}

local window: Frame
local box: TextBox
local boxStroke: UIStroke
local status: TextLabel
local submit: TextButton
local busy = false

local function setStatus(text: string, color: Color3)
	status.Text = text
	status.TextColor3 = Theme.deep(color)
	boxStroke.Color = color
	boxStroke.Transparency = 0
end

local function redeem()
	local code = box.Text
	if busy then
		return
	end
	if #code < 3 then
		setStatus("Type a code first", C.red)
		AudioManager.play("ui_error")
		return
	end
	busy = true
	Theme.setButton(submit, "Checking...", C.gray)
	local spinner = Widgets.loading(window)
	local result = Net.invokeServer("RedeemCode", code)
	spinner:Destroy()
	busy = false
	Theme.setButton(submit, "Redeem", C.green)
	if type(result) == "table" and result.ok then
		local lines = {}
		for _, reward in result.rewards or {} do
			table.insert(lines, reward.text)
		end
		setStatus("Redeemed!\n" .. table.concat(lines, "\n"), C.green)
		AudioManager.sting("code_ok")
		Theme.pop(window, 1.04)
		box.Text = ""
	else
		local reason = if type(result) == "table" and result.reason then result.reason else "Try again later"
		setStatus(reason, C.red)
		AudioManager.play("ui_error")
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Codes"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Redeem Code", Color3.fromHex("7FE0C8"), function()
		CodesController:Close()
	end)
	local limit = window:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(480, 330)
	end
	Theme.label(body, "Enter a code from our updates and socials.", 15, { Size = UDim2.new(1, 0, 0, 24), TextColor3 = C.muted })
	local field = Theme.panel(body, C.slot, { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 52) })
	boxStroke = Theme.stroke(field, 2, C.gray)
	box = Instance.new("TextBox")
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, -24, 1, 0)
	box.Position = UDim2.fromOffset(12, 0)
	box.PlaceholderText = "CODE"
	box.PlaceholderColor3 = C.gray
	box.Text = ""
	box.ClearTextOnFocus = false
	box.FontFace = Theme.FONT_HEAVY
	box.TextSize = 24
	box.TextColor3 = C.ink
	box.Parent = field
	box.FocusLost:Connect(function(enter)
		if enter then
			redeem()
		end
	end)
	submit = Theme.button(body, "Redeem", C.green, { Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 0, 46) })
	submit.Activated:Connect(redeem)
	status = Theme.label(body, "", 15, { Position = UDim2.fromOffset(0, 150), Size = UDim2.new(1, 0, 1, -150), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function CodesController.Open(_self)
	status.Text = ""
	boxStroke.Color = C.gray
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
end

function CodesController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function CodesController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function CodesController.Start(_self)
	build()
end

return CodesController
