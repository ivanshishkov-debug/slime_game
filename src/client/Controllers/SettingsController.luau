--!strict
--[[
	SettingsController — окно «Settings»: громкость музыки и звуков (ползунки 0–100 % + кнопка «вкл/выкл»).
	Громкость применяется сразу (группы Music / SFX / UI в SoundService), в профиль уходит через
	SettingsUpdate не чаще раза в SEND_DELAY секунд (SettingsService).
	API: :Open(), :Close(), :Toggle().
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Settings"
local SEND_DELAY = 0.5
local DEFAULTS = { music = 0.5, sfx = 0.8 }

local SettingsController = {
	Name = "SettingsController",
}

local player = Players.LocalPlayer
local window: Frame
local values = { music = DEFAULTS.music, sfx = DEFAULTS.sfx }
local remembered = { music = DEFAULTS.music, sfx = DEFAULTS.sfx } -- громкость до «выключить»
local sendPending = false
local refreshers: { () -> () } = {}

local function apply()
	Sfx.setVolume("Music", values.music)
	Sfx.setVolume("SFX", values.sfx)
	Sfx.setVolume("UI", values.sfx)
end

local function scheduleSend()
	if sendPending then
		return
	end
	sendPending = true
	task.delay(SEND_DELAY, function()
		sendPending = false
		Net.fireServer("SettingsUpdate", values.music, values.sfx)
	end)
end

local function setValue(key: "music" | "sfx", value: number)
	values[key] = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
	apply()
	scheduleSend()
	for _, refresh in refreshers do
		refresh()
	end
end

-- Строка: иконка, название, ползунок, процент, кнопка вкл/выкл.
local function slider(parent: Instance, key: "music" | "sfx", icon: string, title: string, y: number, accent: Color3)
	local row = Theme.panel(parent, C.card, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, 84),
	})
	Theme.label(row, `{icon}  {title}`, 20, {
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -170, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.FONT_HEAVY,
	})
	local percent = Theme.label(row, "", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -150, 0, 10),
		Size = UDim2.fromOffset(60, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.muted,
		FontFace = Theme.FONT_BODY_HEAVY,
	})

	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.Text = ""
	track.AutoButtonColor = false
	track.BackgroundColor3 = C.panelDark
	track.Position = UDim2.fromOffset(16, 46)
	track.Size = UDim2.new(1, -182, 0, 16)
	local trackRound = Instance.new("UICorner")
	trackRound.CornerRadius = UDim.new(0.5, 0)
	trackRound.Parent = track
	Theme.stroke(track, 2.5)
	track.Parent = row
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = accent
	fill.BorderSizePixel = 0
	local fillRound = Instance.new("UICorner")
	fillRound.CornerRadius = UDim.new(0.5, 0)
	fillRound.Parent = fill
	fill.Parent = track
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.BackgroundColor3 = C.white
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(28, 28)
	knob.ZIndex = 3
	local knobRound = Instance.new("UICorner")
	knobRound.CornerRadius = UDim.new(0.5, 0)
	knobRound.Parent = knob
	Theme.stroke(knob, 3)
	knob.Parent = track

	local mute = Theme.button(row, "", accent, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(120, 46),
	})
	mute.Activated:Connect(function()
		if values[key] > 0 then
			remembered[key] = values[key]
			setValue(key, 0)
		else
			setValue(key, if remembered[key] > 0 then remembered[key] else DEFAULTS[key])
		end
	end)

	table.insert(refreshers, function()
		local v = values[key]
		fill.Size = UDim2.fromScale(math.max(v, 0.001), 1)
		knob.Position = UDim2.fromScale(v, 0.5)
		percent.Text = `{math.floor(v * 100 + 0.5)}%`
		Theme.setButton(mute, if v > 0 then "On" else "Off", if v > 0 then accent else C.panelDark)
	end)

	-- Перетаскивание: нажать на дорожку и вести мышью/пальцем.
	local dragging = false
	local function setFromX(x: number)
		local relative = (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
		setValue(key, relative)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if dragging and key == "sfx" then
				Sfx.play("ui_click") -- услышать новую громкость
			end
			dragging = false
		end
	end)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Settings", C.blue, function()
		SettingsController:Close()
	end)
	local limit = window:FindFirstChildOfClass("UISizeConstraint") :: UISizeConstraint
	limit.MaxSize = Vector2.new(560, 320)

	slider(body, "music", "🎵", "Music", 0, C.purple)
	slider(body, "sfx", "🔊", "Sounds", 96, C.green)
	Theme.label(body, "Saved to your profile automatically", 14, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = C.muted,
	})

	gui.Parent = player:WaitForChild("PlayerGui")
end

function SettingsController.Open(_self)
	window.Visible = true
	Theme.pop(window, 0.9)
	AimController:PushCursorUnlock(UNLOCK_REASON)
end

function SettingsController.Close(_self)
	if window.Visible then
		window.Visible = false
	end
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function SettingsController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function SettingsController.Toggle(_self)
	if window.Visible then
		SettingsController:Close()
	else
		SettingsController:Open()
	end
end

function SettingsController.Start(_self)
	build()
	DataController:Observe("settings", function(settings)
		-- Пока игрок тянет ползунок, своё значение важнее эха с сервера.
		if type(settings) ~= "table" or sendPending then
			return
		end
		values.music = (settings :: any).music or DEFAULTS.music
		values.sfx = (settings :: any).sfx or DEFAULTS.sfx
		apply()
		for _, refresh in refreshers do
			refresh()
		end
	end)
	for _, refresh in refreshers do
		refresh()
	end
end

return SettingsController
