--!strict
--[[
	DevBossController — окно Boss Lab (PROMPT 04). Видно только при атрибуте Developer, который ставит сервер
	(DevBossService: Studio или владелец места). Обычный игрок кнопку не видит, а сервер всё равно проверяет доступ.
	Строка на каждого босса: Go (к входу) · Start · Attack (следующая) · 50% · 10% · Kill · Reset · Rewards.
	Сверху: Unlock (врата и условия), Heal, агрессивные виды перед собой.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Bosses = require(Shared:WaitForChild("Config"):WaitForChild("Bosses"))
local Hostiles = require(Shared:WaitForChild("Config"):WaitForChild("Hostiles"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "BossLab"
local ACCENT = Color3.fromHex("FF5C8A")

local DevBossController = {
	Name = "DevBossController",
}

local player = Players.LocalPlayer
local window: Frame?
local toggle: TextButton?

local function send(action: string, bossId: string, arg: any)
	Net.fireServer("DevBoss", action, bossId, arg)
end

local function smallButton(parent: Instance, text: string, color: Color3, order: number, onClick: () -> ())
	local b = Theme.button(parent, text, color, { Size = UDim2.fromOffset(62, 30), LayoutOrder = order })
	b.TextSize = 13
	b.Activated:Connect(onClick)
	return b
end

local function row(parent: Instance, order: number): Frame
	local r = Instance.new("Frame")
	r.BackgroundTransparency = 1
	r.Size = UDim2.new(1, -8, 0, 34)
	r.LayoutOrder = order
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = r
	r.Parent = parent
	return r
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BossLab"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	Theme.autoScale(gui)
	local w, body = Theme.window(gui, "Boss Lab · Studio only", ACCENT, function()
		DevBossController:Close()
	end)
	window = w
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.fromScale(1, 1)
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = body

	local top = row(list, 0)
	smallButton(top, "Unlock", C.green, 1, function()
		send("unlock", "", nil)
	end).Size = UDim2.fromOffset(80, 30)
	smallButton(top, "Heal", C.blue, 2, function()
		send("heal", "", nil)
	end)
	local order = 3
	local ids = {}
	for id in Hostiles.SPECIES do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		order += 1
		smallButton(top, id, C.purple, order, function()
			send("hostile", "", id)
		end).Size = UDim2.fromOffset(84, 30)
	end

	for index, def in Bosses.list do
		local label = Theme.label(list, `{def.displayName} — {def.title}`, 14, {
			FontFace = Theme.FONT_HEAVY,
			Size = UDim2.new(1, -8, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = index * 3,
		})
		label.TextTruncate = Enum.TextTruncate.AtEnd
		local r = row(list, index * 3 + 1)
		local id = def.id
		smallButton(r, "Go", C.blue, 1, function()
			send("go", id, nil)
		end)
		smallButton(r, "Start", C.green, 2, function()
			send("start", id, nil)
		end)
		smallButton(r, "Attack", ACCENT, 3, function()
			send("attack", id, nil)
		end)
		smallButton(r, "50%", C.yellow, 4, function()
			send("hp", id, 0.5)
		end)
		smallButton(r, "10%", C.yellow, 5, function()
			send("hp", id, 0.1)
		end)
		smallButton(r, "Kill", C.red, 6, function()
			send("kill", id, nil)
		end)
		smallButton(r, "Reset", C.gray, 7, function()
			send("reset", id, nil)
		end)
		smallButton(r, "Rewards", C.purple, 8, function()
			send("rewards", id, nil)
		end).Size = UDim2.fromOffset(78, 30)
	end

	-- Кнопка-ярлык справа (только разработчикам).
	toggle = Theme.button(gui, "LAB", ACCENT, {
		Name = "LabToggle",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, -140),
		Size = UDim2.fromOffset(58, 36),
	})
	-- На телефоне на этом месте панель пылесоса — уводим ярлык ниже.
	local function placeToggle()
		(toggle :: TextButton).Position = if Theme.isCompact() then UDim2.new(1, -222, 0, 24) else UDim2.new(1, -10, 0.5, -140)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeToggle)
	placeToggle()
	;(toggle :: TextButton).Activated:Connect(function()
		if DevBossController:IsOpen() then
			DevBossController:Close()
		else
			DevBossController:Open()
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
end

function DevBossController.Open(_self)
	if window then
		Widgets.openWindow(window)
		AimController:PushCursorUnlock(UNLOCK_REASON)
	end
end

function DevBossController.Close(_self)
	if window then
		Widgets.closeWindow(window)
		AimController:PopCursorUnlock(UNLOCK_REASON)
	end
end

function DevBossController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function DevBossController.Start(_self)
	local function check()
		if player:GetAttribute("Developer") == true and window == nil then
			build()
		end
	end
	player:GetAttributeChangedSignal("Developer"):Connect(check)
	check()
end

return DevBossController
