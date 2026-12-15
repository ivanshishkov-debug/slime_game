--!strict
--[[
	InputController — переводит ввод любого устройства в игровые действия.

	Действия: Capture, Release, Sprint (удержание), NextSlot, PrevSlot, SelectSlot(n), ToggleCursor (Ctrl — свободный курсор).
	ПК: ЛКМ / ПКМ / Shift / 1–8 / колесо. Геймпад: RT / LT / L3 / RB / LB. Тач: экранные кнопки.

	API:
		InputController.ActionBegan: Signal<string, number?>  -- action, slot (только для SelectSlot)
		InputController.ActionEnded: Signal<string>
		InputController:IsHeld(action) -> boolean
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

type Binding = {
	inputs: { Enum.KeyCode | Enum.UserInputType },
	touchTitle: string?,
}

local BINDINGS: { [string]: Binding } = {
	Capture = { inputs = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2 }, touchTitle = "Bubble" },
	-- G — выпустить без ПКМ (при свободном курсоре ПКМ вращает камеру).
	Release = { inputs = { Enum.UserInputType.MouseButton2, Enum.KeyCode.G, Enum.KeyCode.ButtonL2 }, touchTitle = "Release" },
	-- Q — сумка для слаймов: выбрать слайма (повторно — следующий) (WandController). В бою с боссом Q — рывок.
	BagSlot = { inputs = { Enum.KeyCode.Q, Enum.KeyCode.DPadUp } },
	Sprint = { inputs = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 }, touchTitle = "Sprint" },
	NextSlot = { inputs = { Enum.KeyCode.ButtonR1 } },
	PrevSlot = { inputs = { Enum.KeyCode.ButtonL1 } },
	ToggleCursor = { inputs = { Enum.KeyCode.LeftControl } },
	ToggleAuto = { inputs = { Enum.KeyCode.V, Enum.KeyCode.ButtonY } }, -- автопылесос вкл/выкл (HudController)
	-- PvE: зажать — пылесос высасывает здоровье ближайшего противника перед тобой (DrainController).
	-- ЛКМ / RT по противнику в прицеле делает то же самое.
	Attack = { inputs = { Enum.KeyCode.F, Enum.KeyCode.ButtonX }, touchTitle = "Drain" },
	-- Бой с боссом (BossFightController): рывок-уворот и бросок подобранного снаряда обратно в босса.
	Dash = { inputs = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }, touchTitle = "Dash" },
	Throw = { inputs = { Enum.KeyCode.E, Enum.KeyCode.DPadUp }, touchTitle = "Throw" },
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

-- Тач-кнопки ContextActionService в стиле Jelly Pop: цветной круг, тёмный контур, белый текст с обводкой.
local TOUCH_ACCENTS = { Bubble = Theme.COLORS.green, Release = Theme.COLORS.purple, Sprint = Theme.COLORS.yellow, Drain = Color3.fromHex("FF5C8A"), Dash = Theme.COLORS.blue, Throw = Theme.COLORS.yellow }
local function styleTouchButton(actionName: string, title: string)
	local button = ContextActionService:GetButton(actionName)
	if button == nil then
		return
	end
	button.Image = ""
	button.PressedImage = ""
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = TOUCH_ACCENTS[title] or Theme.COLORS.blue
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = button
	Theme.stroke(button, 3)
	local caption = button:FindFirstChild("ActionTitle")
	if caption and caption:IsA("TextLabel") then
		caption.FontFace = Theme.FONT_HEAVY
		caption.TextColor3 = Theme.COLORS.white
		local outline = Instance.new("UIStroke")
		outline.Thickness = 2
		outline.Color = Theme.COLORS.ink
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		outline.Parent = caption
	end
end

function InputController.Init(_self)
	-- Стандартный хотбар занимает клавиши 1–9; инвентарь у нас — пузыри палочки.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end

function InputController.Start(_self)
	for action, binding in BINDINGS do
		local actionName = ACTION_PREFIX .. action
		ContextActionService:BindAction(actionName, function(_, state, input)
			-- ПКМ при свободном курсоре остаётся камере (поворот). ЛКМ работает всегда: клики по окнам
			-- забирает сам интерфейс, а клик в мир — всасывание/атака по цели под мышью (DrainController).
			local isMouseButton = input.UserInputType == Enum.UserInputType.MouseButton2
			if isMouseButton and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				if state ~= Enum.UserInputState.Begin then
					setHeld(action, state)
				end
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin then
				local inCombat = Players.LocalPlayer:GetAttribute("InCombat") == true
				if (COMBAT_ONLY[action] and not inCombat) or (PEACE_ONLY[action] and inCombat) then
					return Enum.ContextActionResult.Pass
				end
			elseif not held[action] then
				return Enum.ContextActionResult.Pass
			end
			setHeld(action, state)
			return Enum.ContextActionResult.Sink
		end, binding.touchTitle ~= nil, table.unpack(binding.inputs))
		if binding.touchTitle then
			ContextActionService:SetTitle(actionName, binding.touchTitle)
			styleTouchButton(actionName, binding.touchTitle)
		end
	end

	ContextActionService:BindAction(ACTION_PREFIX .. "SelectSlot", function(_, state, input)
		if state == Enum.UserInputState.Begin then
			local slot = table.find(SLOT_KEYS, input.KeyCode)
			if slot then
				InputController.ActionBegan:Fire("SelectSlot", slot)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, table.unpack(SLOT_KEYS))

	ContextActionService:BindAction(ACTION_PREFIX .. "Wheel", function(_, state, input)
		if state == Enum.UserInputState.Change and input.Position.Z ~= 0 then
			InputController.ActionBegan:Fire(if input.Position.Z > 0 then "PrevSlot" else "NextSlot", nil)
		end
		-- Sink: колесо переключает слоты (зум камеры в режиме прицела не нужен).
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseWheel)
end

-- Показать или спрятать тач-кнопку действия (Drain — только когда рядом противник).
function InputController.SetTouchVisible(_self, action: string, visible: boolean)
	local button = ContextActionService:GetButton(ACTION_PREFIX .. action)
	if button then
		button.Visible = visible
	end
end

function InputController.IsHeld(_self, action: string): boolean
	return held[action] == true
end

return InputController
