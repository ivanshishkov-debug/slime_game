--!strict
--[[
	AimController — камера и прицел палочки.

	Режимы (по последнему устройству ввода):
	  Mouse   — камера через плечо, курсор зафиксирован в центре, прицел-точка, персонаж смотрит по камере;
	  Gamepad — камера через плечо без фиксации курсора;
	  Touch   — обычная камера, авто-прицел по направлению камеры в широком конусе.
	Цель — объект с тегом WandTarget в конусе и дальности палочки, с прямой видимостью; подсвечивается Highlight.

	API:
		AimController.TargetChanged: Signal<Instance?>
		AimController:GetTarget() -> Instance?
		AimController:PushCursorUnlock(reason) / :PopCursorUnlock(reason)  -- для открытых окон UI
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Tags = require(Shared:WaitForChild("Tags"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local AimMath = require(Shared:WaitForChild("Logic"):WaitForChild("AimMath"))
local Suction = require(Shared:WaitForChild("Logic"):WaitForChild("Suction"))
local Vacuums = require(Shared:WaitForChild("Config"):WaitForChild("Vacuums"))

local DataController = require(script.Parent.DataController)
local InputController = require(script.Parent.InputController)

type AimMode = "Mouse" | "Gamepad" | "Touch"

local W = Gameplay.Wand
local RENDER_STEP_NAME = "SlimeWorld_Aim"
local AIM_INTERVAL = 1 / W.AIM_UPDATE_HZ

local AimController = {
	Name = "AimController",
	TargetChanged = Signal.new() :: Signal.Signal<Instance?>,
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mode: AimMode = if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then "Touch" else "Mouse"
local unlockReasons: { [string]: boolean } = {}
local vacuum = Vacuums.get(nil)
local range = vacuum.range
local targetCatchable = true
local STICKY_CONE_MULTIPLIER = 2.2 -- захваченная цель держится, пока не уйдёт далеко из конуса
local COLOR_OK = Color3.fromHex("9FE7FF")
local COLOR_STRONG = Color3.fromHex("FF5A5A")
local target: Instance? = nil
local aimAccumulator = 0

local highlight = Instance.new("Highlight")
highlight.Name = "WandTargetHighlight"
highlight.FillColor = Color3.fromHex("9FE7FF")
highlight.FillTransparency = 0.75
highlight.OutlineColor = Color3.new(1, 1, 1)
highlight.DepthMode = Enum.HighlightDepthMode.Occluded

local crosshair: Frame? = nil

-- Подсказка над слишком сильной целью.
local strongTag = Instance.new("BillboardGui")
strongTag.Name = "TooStrongTag"
strongTag.Size = UDim2.fromOffset(170, 30)
strongTag.MaxDistance = 60
strongTag.StudsOffset = Vector3.new(0, 3.2, 0)
strongTag.AlwaysOnTop = true
strongTag.LightInfluence = 0
local strongLabel = Instance.new("TextLabel")
strongLabel.Size = UDim2.fromScale(1, 1)
strongLabel.BackgroundTransparency = 1
strongLabel.Font = Enum.Font.FredokaOne
strongLabel.TextScaled = true
strongLabel.TextColor3 = Color3.fromHex("FFE3E3")
strongLabel.TextStrokeColor3 = Color3.fromHex("7A1010")
strongLabel.TextStrokeTransparency = 0.1
strongLabel.Parent = strongTag

-- Можно ли поймать цель текущим пылесосом (предметы — всегда; слаймы в загоне сюда не попадают).
local function catchable(instance: Instance): boolean
	local speciesId = instance:GetAttribute("SpeciesId")
	if type(speciesId) ~= "string" then
		return true
	end
	if instance:GetAttribute("State") == "Penned" then
		return false
	end
	-- Агрессивных не ловят — их высасывают (DrainController, PROMPT 04).
	if instance:GetAttribute("Aggressive") == true then
		return false
	end
	local variant = instance:GetAttribute("Variant")
	return Suction.canCatch(vacuum.power, speciesId, if type(variant) == "string" then variant else nil)
end

local function neededVacuum(instance: Instance): string
	local variant = instance:GetAttribute("Variant")
	local need = Suction.resist(instance:GetAttribute("SpeciesId") :: string, if type(variant) == "string" then variant else nil)
	local def = Vacuums.list[math.clamp(need, 1, #Vacuums.list)]
	return def.displayName
end

local function modeFromInput(inputType: Enum.UserInputType): AimMode?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(inputType.Name, "Gamepad") then
		return "Gamepad"
	elseif inputType == Enum.UserInputType.Keyboard or string.find(inputType.Name, "Mouse") then
		return "Mouse"
	end
	return nil
end

local function cursorLocked(): boolean
	return mode == "Mouse" and next(unlockReasons) == nil
end

local function buildCrosshair()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Crosshair"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5

	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromHex("3A2E4A")
	stroke.Parent = dot
	dot.Parent = gui

	gui.Parent = player:WaitForChild("PlayerGui")
	crosshair = dot
end

local function targetPosition(instance: Instance): Vector3?
	if instance:IsA("Model") then
		return instance:GetPivot().Position
	elseif instance:IsA("BasePart") then
		return instance.Position
	end
	return nil
end

local function hasLineOfSight(origin: Vector3, candidate: Instance, position: Vector3, character: Model): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = workspace:Raycast(origin, position - origin, params)
	return result == nil or result.Instance:IsDescendantOf(candidate) or result.Instance == candidate
end

local function setTarget(newTarget: Instance?)
	local ok = newTarget == nil or catchable(newTarget)
	if newTarget == target and ok == targetCatchable then
		return
	end
	local changed = newTarget ~= target
	target = newTarget
	targetCatchable = ok
	highlight.Adornee = newTarget
	highlight.Parent = if newTarget then camera else nil
	highlight.FillColor = if ok then COLOR_OK else COLOR_STRONG
	highlight.OutlineColor = if ok then Color3.new(1, 1, 1) else COLOR_STRONG
	highlight.FillTransparency = if ok then 0.75 else 0.6
	if newTarget and not ok then
		strongLabel.Text = if newTarget:GetAttribute("Aggressive") == true then "Hold to drain it!" else `Too strong! Needs {neededVacuum(newTarget)}`
		strongTag.Adornee = if newTarget:IsA("Model") then newTarget.PrimaryPart else newTarget :: any
		strongTag.Parent = player:FindFirstChildOfClass("PlayerGui")
	else
		strongTag.Parent = nil
	end
	if changed then
		AimController.TargetChanged:Fire(newTarget)
	end
end

local function selectTarget(character: Model, root: BasePart)
	local origin: Vector3
	local direction: Vector3
	if mode == "Touch" then
		origin = camera.CFrame.Position
		direction = camera.CFrame.LookVector
	else
		local viewport = camera.ViewportSize
		local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
		origin = ray.Origin
		direction = ray.Direction
	end

	local candidates: { AimMath.Candidate } = {}
	for _, instance in CollectionService:GetTagged(Tags.WAND_TARGET) do
		-- Слаймы в загоне — не цели: пылесос их не трогает (иначе автоприцел вытаскивает их из будки).
		if instance:IsDescendantOf(workspace) and instance:GetAttribute("State") ~= "Penned" then
			local position = targetPosition(instance)
			if position then
				table.insert(candidates, { position = position, ref = instance })
			end
		end
	end

	-- Автоприцел: конус шире у сильных пылесосов (lockCone); пойманная в прицел цель «липнет».
	local cone = math.max(W.AIM_CONE_DEGREES[mode], vacuum.lockCone)
	if target and target:IsDescendantOf(workspace) and target:GetAttribute("State") ~= "Penned" and InputController:IsHeld("Capture") then
		local position = targetPosition(target)
		if position then
			local sticky = AimMath.rank(origin, direction, root.Position, { { position = position, ref = target } }, cone * STICKY_CONE_MULTIPLIER, range)
			if #sticky > 0 then
				setTarget(target)
				return
			end
		end
	end
	local ranked = AimMath.rank(origin, direction, root.Position, candidates, cone, range)
	local fallback: Instance? = nil
	for index = 1, math.min(#ranked, W.AIM_MAX_LOS_CHECKS + 3) do
		local candidate = ranked[index]
		if hasLineOfSight(origin, candidate.ref, candidate.position, character) then
			if catchable(candidate.ref) then
				setTarget(candidate.ref)
				return
			end
			fallback = fallback or candidate.ref
		end
	end
	-- Ловить нечего — показываем ближайшую «слишком сильную» цель красным.
	setTarget(fallback)
end

local function update(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Курсор — до раннего выхода: в главном меню (MenuOpen) он должен освободиться.
	-- Раньше выход был выше, мышь оставалась зажатой в центре экрана, и в меню нажималась только Play (по центру).
	local locked = cursorLocked() and player:GetAttribute("MenuOpen") ~= true
	UserInputService.MouseBehavior = if locked then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = not locked
	if character == nil or humanoid == nil or root == nil or humanoid.Health <= 0 or player:GetAttribute("MenuOpen") == true then
		setTarget(nil)
		return
	end

	local shoulder = mode ~= "Touch" and next(unlockReasons) == nil
	humanoid.CameraOffset = if shoulder then W.SHOULDER_OFFSET else Vector3.zero
	humanoid.AutoRotate = not shoulder or humanoid.Sit
	if crosshair then
		crosshair.Visible = shoulder
	end

	if shoulder and not humanoid.Sit then
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 1e-3 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
	end

	aimAccumulator += dt
	if aimAccumulator >= AIM_INTERVAL then
		aimAccumulator = 0
		selectTarget(character, root)
	end
end

function AimController.Start(_self)
	buildCrosshair()

	-- Ctrl: свободный курсор (выход из режима прицела) и обратно.
	InputController.ActionBegan:Connect(function(action)
		if action == "ToggleCursor" then
			if unlockReasons.ToggleCursor then
				unlockReasons.ToggleCursor = nil
			else
				unlockReasons.ToggleCursor = true
			end
		end
	end)

	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		local newMode = modeFromInput(inputType)
		if newMode then
			mode = newMode
		end
	end)

	DataController:Observe("vacuums", function(vacuums)
		vacuum = Vacuums.get(if type(vacuums) == "table" then (vacuums :: any).equipped else nil)
		range = vacuum.range
	end)

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, update)
end

function AimController.GetTarget(_self): Instance?
	return target
end

function AimController.IsCatchable(_self): boolean
	return target ~= nil and targetCatchable
end

-- Может ли текущий пылесос поймать этот объект (для автопылесоса WandController).
function AimController.CanCatch(_self, instance: Instance): boolean
	return catchable(instance)
end

function AimController.GetVacuum(_self): any
	return vacuum
end

function AimController.PushCursorUnlock(_self, reason: string)
	unlockReasons[reason] = true
end

function AimController.PopCursorUnlock(_self, reason: string)
	unlockReasons[reason] = nil
end

return AimController
