--!strict
--[[
	SettingsController — окно настроек и их применение (Config/Settings, сохранение в data.settings через SaveSettings).
	Каждое изменение применяется сразу:
	  • звук — громкость групп AudioManager (Master, Music, Ambient, Creatures, SFX, UI);
	  • Graphics Quality — свой уровень детализации: Low — без огней декора, теней декора и объёмной травы;
	    Medium — огни есть, тени декора выключены; High — всё;
	  • Particle Effects — множитель частиц эффектов (ClientSettings.particleScale) и выключение частиц декора/скинов при Off;
	  • Screen Effects — Bloom, SunRays, ColorCorrection, DepthOfField;
	  • Motion Effects — тряска пылесоса, отдача, «пружинки» интерфейса;
	  • Camera Sensitivity — UserInputService.MouseDeltaSensitivity; Field of View — камера;
	  • UI Scale — множитель масштаба всех окон (Theme.setUserScale).
	Сохранение на сервер — пакетом через 0.6 с после последнего изменения (не на каждое движение ползунка).
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Settings = require(Shared:WaitForChild("Config"):WaitForChild("Settings"))
local Net = require(Shared:WaitForChild("Net"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Settings"

local SettingsController = {
	Name = "SettingsController",
}

local window: Frame
local list: ScrollingFrame
local section = "Audio"
local pending: { [string]: any } = {}
local saveToken = 0
local tabs: any

-- ===== Применение =====

local function decorFolder(): Instance?
	local world = workspace:FindFirstChild("World")
	return world and world:FindFirstChild("Decor")
end

local function applyGraphics(level: string)
	local decor = decorFolder()
	if decor then
		for _, d in decor:GetDescendants() do
			if d:IsA("PointLight") or d:IsA("SpotLight") then
				d.Enabled = level ~= "Low"
			elseif d:IsA("BasePart") then
				if d:GetAttribute("OrigShadow") == nil then
					d:SetAttribute("OrigShadow", d.CastShadow)
				end
				d.CastShadow = level == "High" and d:GetAttribute("OrigShadow") == true
			end
		end
	end
	pcall(function()
		workspace.Terrain.Decoration = level ~= "Low"
	end)
end

local function applyParticles(mode: string)
	local decor = decorFolder()
	local enabled = mode ~= "Off"
	for _, root in { decor, workspace:FindFirstChild("Runtime") } do
		if root then
			for _, d in (root :: Instance):GetDescendants() do
				if d:IsA("ParticleEmitter") or d:IsA("Smoke") or d:IsA("Sparkles") or d:IsA("Fire") then
					(d :: any).Enabled = enabled
				end
			end
		end
	end
end

local function applyScreenEffects(on: boolean)
	for _, effect in Lighting:GetChildren() do
		if effect:IsA("BloomEffect") or effect:IsA("SunRaysEffect") or effect:IsA("ColorCorrectionEffect") or effect:IsA("DepthOfFieldEffect") then
			effect.Enabled = on
		end
	end
end

local function apply(key: string, value: any)
	if key == "master" or key == "music" or key == "ambient" or key == "creature" or key == "sfx" or key == "ui" then
		AudioManager.applySettings(ClientSettings.all())
	elseif key == "graphics" then
		applyGraphics(ClientSettings.graphicsLevel())
	elseif key == "particles" then
		applyParticles(value)
	elseif key == "screenEffects" then
		applyScreenEffects(value)
	elseif key == "motion" then
		Theme.motion = value
	elseif key == "sensitivity" then
		UserInputService.MouseDeltaSensitivity = value
	elseif key == "fov" then
		workspace.CurrentCamera.FieldOfView = value
	elseif key == "uiScale" then
		Theme.setUserScale(value)
	end
end

local function applyAll()
	for key, value in ClientSettings.all() do
		apply(key, value)
	end
end

local function change(key: string, value: any)
	ClientSettings.set(key, value)
	apply(key, value)
	pending[key] = value
	saveToken += 1
	local token = saveToken
	task.delay(0.6, function()
		if token == saveToken and next(pending) then
			Net.fireServer("SaveSettings", pending)
			pending = {}
		end
	end)
end

-- ===== Окно =====

local function render()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local order = 0
	for _, def in Settings.list do
		if def.section == section then
			order += 1
			local value = ClientSettings.get(def.key)
			if def.kind == "slider" then
				Widgets.slider(list, def.label, def, value, function(v)
					change(def.key, v)
				end, order)
			elseif def.kind == "toggle" then
				Widgets.toggle(list, def.label, def.hint, value, function(v)
					change(def.key, v)
				end, order)
			elseif def.kind == "choice" then
				Widgets.choice(list, def.label, def.hint, def.options :: { string }, value, function(v)
					change(def.key, v)
				end, order)
			end
		end
	end
	if section == "Gameplay" then
		order += 1
		local replay = Theme.button(list, "Replay the tour with Button", C.yellow, { Size = UDim2.fromOffset(260, 38), LayoutOrder = order })
		replay.Activated:Connect(function()
			SettingsController:Close()
			local Guide = require(script.Parent:WaitForChild("GuideCompanionController")) :: any
			Guide:Restart()
		end)
		order += 1
		local codes = Theme.button(list, "Redeem a code", C.green, { Size = UDim2.fromOffset(260, 38), LayoutOrder = order })
		codes.Activated:Connect(function()
			SettingsController:Close()
			local Codes = require(script.Parent:WaitForChild("CodesController")) :: any
			Codes:Open()
		end)
	end
	order += 1
	local reset = Theme.button(list, `Reset {section} to defaults`, C.panelDark, { Size = UDim2.fromOffset(260, 38), LayoutOrder = order })
	reset.Activated:Connect(function()
		for _, def in Settings.list do
			if def.section == section then
				change(def.key, def.default)
			end
		end
		render()
	end)
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Settings", C.blue, function()
		SettingsController:Close()
	end)
	tabs = Widgets.tabs(body, Settings.SECTIONS, function(name)
		section = name
		render()
	end)
	tabs.select(section)
	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 50)
	list.Size = UDim2.new(1, 0, 1, -50)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = body
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Изменить настройку извне окна (кнопка Auto-Vacuum в HUD): применяется и сохраняется как из окна.
function SettingsController.Change(_self, key: string, value: any)
	change(key, value)
end

function SettingsController.Open(_self)
	render()
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
end

function SettingsController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function SettingsController.Toggle(_self)
	if window.Visible then
		SettingsController:Close()
	else
		SettingsController:Open()
	end
end

function SettingsController.IsOpen(_self): boolean
	return window.Visible
end

function SettingsController.Start(_self)
	build()
	AudioManager.applySettings(ClientSettings.all())
	-- «Auto» понизил уровень сам (PerformanceController).
	ClientSettings.Changed:Connect(function(key)
		if key == "graphics" then
			applyGraphics(ClientSettings.graphicsLevel())
		end
	end)
	DataController:Observe("settings", function(saved)
		if type(saved) ~= "table" then
			return
		end
		for _, def in Settings.list do
			local v = (saved :: any)[def.key]
			if v ~= nil and pending[def.key] == nil then
				ClientSettings.set(def.key, v)
			end
		end
		applyAll()
	end)
	-- Декор догружается стримингом после входа: повторяем применение несколько раз в первые секунды (без постоянного обхода).
	for _, delay in { 5, 15, 40 } do
		task.delay(delay, function()
			if ClientSettings.graphicsLevel() ~= "High" then
				applyGraphics(ClientSettings.graphicsLevel())
			end
			if ClientSettings.get("particles") == "Off" then
				applyParticles("Off")
			end
		end)
	end
end

return SettingsController
