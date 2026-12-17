--!strict
--[[
	InputController — переводит ввод любого устройства в игровые действия.

	Действия: Capture, Release, Sprint (удержание), NextSlot, PrevSlot, SelectSlot(n), ToggleCursor.
	ПК: ЛКМ / G / Shift / 1–8. ПКМ вращает камеру, колесо приближает: это обычная камера Roblox, мы её не перехватываем.
	ToggleCursor (Ctrl) — камера через плечо: курсор зажат, ПКМ выпускает. Геймпад: RT / LT / L3 / RB / LB. Тач: экранные кнопки.

	API:
		InputController.ActionBegan: Signal<string, number?>  -- action, slot (только для SelectSlot)
		InputController.ActionEnded: Signal<string>
		InputController:IsHeld(action) -> boolean
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local TouchButtons = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("TouchButtons"))

type Binding = {
	inputs: { Enum.KeyCode | Enum.UserInputType },
}

local BINDINGS: { [string]: Binding } = {
	Capture = { inputs = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2 } },
	-- G — выпустить. ПКМ выпускает только в режиме Ctrl (курсор зажат), иначе она вращает камеру.
	Release = { inputs = { Enum.KeyCode.G, Enum.KeyCode.ButtonL2 } },
	-- Q — сумка для слаймов: выбрать слайма (повторно — следующий) (WandController). В бою с боссом Q — рывок.
	BagSlot = { inputs = { Enum.KeyCode.Q, Enum.KeyCode.DPadUp } },
	Sprint = { inputs = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 } },
	NextSlot = { inputs = { Enum.KeyCode.ButtonR1 } },
	PrevSlot = { inputs = { Enum.KeyCode.ButtonL1 } },
	ToggleCursor = { inputs = { Enum.KeyCode.LeftControl } },
	ToggleAuto = { inputs = { Enum.KeyCode.V, Enum.KeyCode.ButtonY } }, -- автопылесос вкл/выкл (HudController)
	-- PvE: зажать — пылесос высасывает здоровье ближайшего противника перед тобой (DrainController).
	-- ЛКМ / RT по противнику в прицеле делает то же самое.
	Attack = { inputs = { Enum.KeyCode.F, Enum.KeyCode.ButtonX } },
	-- Бой с боссом (BossFightController): рывок-уворот и бросок подобранного снаряда обратно в босса.
	Dash = { inputs = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB } },
	Talk = { inputs = { Enum.KeyCode.T, Enum.KeyCode.DPadDown } }, -- следующая реплика гида
	Throw = { inputs = { Enum.KeyCode.E, Enum.KeyCode.DPadUp } },
}

-- Q, E, B и D-pad заняты дважды: в бою с боссом — рывок и бросок, вне боя — сумка и подсказки «E».
-- Действие не своего режима пропускает нажатие дальше (Pass), иначе оно съедало бы чужую кнопку.
local COMBAT_ONLY: { [string]: boolean } = { Dash = true, Throw = true }
local PEACE_ONLY: { [string]: boolean } = { BagSlot = true }

local SLOT_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
}

local ACTION_PREFIX = "SlimeWorld_"

local InputController = {
	Name = "InputController",
	ActionBegan = Signal.new() :: Signal.Signal<string, number?>,
	ActionEnded = Signal.new() :: Signal.Signal<string>,
}

local held: { [string]: boolean } = {}

local function setHeld(action: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		if not held[action] then
			held[action] = true
			InputController.ActionBegan:Fire(action, nil)
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		if held[action] then
			held[action] = false
			InputController.ActionEnded:Fire(action)
		end
	end
end

-- Действие не своего режима (рывок вне боя, сумка в бою) игнорируем.
local function allowed(action: string): boolean
	local inCombat = Players.LocalPlayer:GetAttribute("InCombat") == true
	return not ((COMBAT_ONLY[action] and not inCombat) or (PEACE_ONLY[action] and inCombat))
end

function InputController.Init(_self)
	-- Стандартный хотбар занимает клавиши 1–9; инвентарь у нас — пузыри палочки.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end

function InputController.Start(_self)
	for action, binding in BINDINGS do
		local actionName = ACTION_PREFIX .. action
		ContextActionService:BindAction(actionName, function(_, state)
			if state == Enum.UserInputState.Begin then
				if not allowed(action) then
					return Enum.ContextActionResult.Pass
				end
			elseif not held[action] then
				return Enum.ContextActionResult.Pass
			end
			setHeld(action, state)
			return Enum.ContextActionResult.Sink
		end, false, table.unpack(binding.inputs))
	end
	-- ПКМ не привязываем: она принадлежит камере Roblox. Выпуск по ней — только с зажатым курсором (Ctrl).
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			setHeld("Release", Enum.UserInputState.Begin)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			setHeld("Release", Enum.UserInputState.End)
		end
	end)
	TouchButtons.build(function(action)
		if allowed(action) then
			setHeld(action, Enum.UserInputState.Begin)
		end
	end, function(action)
		setHeld(action, Enum.UserInputState.End)
	end)

	ContextActionService:BindAction(ACTION_PREFIX .. "SelectSlot", function(_, state, input)
		if state == Enum.UserInputState.Begin then
			local slot = table.find(SLOT_KEYS, input.KeyCode)
			if slot then
				InputController.ActionBegan:Fire("SelectSlot", slot)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(SLOT_KEYS))
end

-- Показать или спрятать тач-кнопку действия (Drain — только когда рядом противник).
function InputController.SetTouchVisible(_self, action: string, visible: boolean)
	TouchButtons.setVisible(action, visible)
end

-- Studio: нажать или отпустить действие из dev-проверки (виртуальная мышь до Play не доходит).
function InputController.DevHold(_self, action: string, on: boolean)
	if RunService:IsStudio() then
		setHeld(action, if on then Enum.UserInputState.Begin else Enum.UserInputState.End)
	end
end

function InputController.IsHeld(_self, action: string): boolean
	return held[action] == true
end

return InputController
