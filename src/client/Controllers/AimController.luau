--!strict
--[[
	AimController — камера и прицел палочки.

	Режимы (по последнему устройству ввода):
	  Mouse   — обычная камера Roblox: курсор свободен, ПКМ с движением мыши вращает камеру, колесо приближает и отдаляет.
	            Целимся курсором: цель — то, на что он наведён. Персонаж бежит куда идёт, а когда пылесос работает
	            или что-то выпускают — поворачивается к курсору. Ctrl — камера через плечо с прицелом в центре и обратно;
	  Gamepad — камера через плечо, прицел в центре;
	  Touch   — обычная камера, авто-прицел по направлению камеры в широком конусе.
	Цель — объект с тегом WandTarget в конусе и дальности палочки, с прямой видимостью; подсвечивается Highlight.
	Поворот делает AlignOrientation. Запись root.CFrame каждый кадр сбивала физику прыжка: он выходил ниже и рывками.

	API:
		AimController.TargetChanged: Signal<Instance?>
		AimController:GetTarget() -> Instance?
		AimController:GetAimRay() -> Ray                   -- куда целимся (курсор, прицел или центр экрана)
		AimController:FaceAim(seconds)                     -- повернуться к прицелу на время (бросок)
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
local IS_STUDIO = RunService:IsStudio()
local AIM_INTERVAL = 1 / W.AIM_UPDATE_HZ

local AimController = {
	Name = "AimController",
	TargetChanged = Signal.new() :: Signal.Signal<Instance?>,
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mode: AimMode = if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then "Touch" else "Mouse"
local unlockReasons: { [string]: boolean } = {}
local shoulderMode = false -- Ctrl: камера через плечо с зажатым курсором
local wasLocked = false
local faceUntil = 0
local align: AlignOrientation? = nil
local ZOOM_MIN, ZOOM_MAX = 6, 60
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
	return mode == "Mouse" and shoulderMode and next(unlockReasons) == nil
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

-- Свободный курсор: объект прямо под ним (или в полшаге — лучом потолще), если пылесос до него достаёт.
local POINT_RADIUS = 1.2
local function underCursor(ray: Ray, root: BasePart, character: Model): Instance?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local reach = (ray.Origin - root.Position).Magnitude + range + 4
	local direction = ray.Direction.Unit * reach
	for _, hit in { workspace:Raycast(ray.Origin, direction, params) or false, workspace:Spherecast(ray.Origin, POINT_RADIUS, direction, params) or false } do
		local node: Instance? = if hit then (hit :: RaycastResult).Instance else nil
		while node and node ~= workspace do
			if CollectionService:HasTag(node, Tags.WAND_TARGET) then
				local position = targetPosition(node)
				if node:GetAttribute("State") ~= "Penned" and position and (position - root.Position).Magnitude <= range then
					return node
				end
				break
			end
			node = node.Parent
		end
	end
	return nil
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
	local ray = AimController:GetAimRay()
	local origin, direction = ray.Origin, ray.Direction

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
	if mode == "Mouse" and not cursorLocked() then
		local pointed = underCursor(ray, root, character)
		if pointed then
			setTarget(pointed)
			return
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

-- Поворот к прицелу: крутит физика, позиция и вертикальная скорость персонажа не трогаются.
local function turn(root: BasePart, on: boolean)
	local current = align
	if current == nil or current.Parent ~= root then
		local attachment = root:FindFirstChild("AimAttachment") :: Attachment? or Instance.new("Attachment")
		attachment.Name = "AimAttachment"
		attachment.Parent = root
		current = Instance.new("AlignOrientation")
		current.Name = "AimAlign"
		current.Mode = Enum.OrientationAlignmentMode.OneAttachment
		current.Attachment0 = attachment
		current.MaxTorque = 1e6
		current.Responsiveness = 60
		current.Enabled = false
		current.Parent = root
		align = current
	end
	local constraint = current :: AlignOrientation
	if on then
		local ray = AimController:GetAimRay()
		local flat: Vector3
		if mode == "Mouse" and not cursorLocked() then
			-- К точке под курсором: плоскость на высоте персонажа, для неба — просто направление взгляда.
			local t = if math.abs(ray.Direction.Y) > 1e-3 then (root.Position.Y - ray.Origin.Y) / ray.Direction.Y else -1
			flat = if t > 0 and t < 400 then ray.Origin + ray.Direction * t - root.Position else ray.Direction
		else
			flat = ray.Direction
		end
		flat *= Vector3.new(1, 0, 1)
		if flat.Magnitude > 1e-3 then
			constraint.CFrame = CFrame.lookAt(Vector3.zero, flat)
		end
	end
	constraint.Enabled = on
end

local function update(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Курсор — до раннего выхода: в главном меню (MenuOpen) он должен освободиться.
	-- Без прицела MouseBehavior не трогаем каждый кадр: им управляет камера Roblox, пока зажата ПКМ.
	local locked = cursorLocked() and player:GetAttribute("MenuOpen") ~= true
	if locked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif wasLocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if locked ~= wasLocked then
		UserInputService.MouseIconEnabled = not locked
	end
	wasLocked = locked
	if character == nil or humanoid == nil or root == nil or humanoid.Health <= 0 or player:GetAttribute("MenuOpen") == true then
		setTarget(nil)
		if crosshair then
			crosshair.Visible = false
		end
		return
	end

	local shoulder = locked or (mode == "Gamepad" and next(unlockReasons) == nil)
	humanoid.CameraOffset = if shoulder then W.SHOULDER_OFFSET else Vector3.zero
	if crosshair then
		crosshair.Visible = shoulder
	end
	local busy = InputController:IsHeld("Capture") or InputController:IsHeld("Attack") or os.clock() < faceUntil
	local facing = not humanoid.Sit and (shoulder or (mode == "Mouse" and busy and next(unlockReasons) == nil))
	humanoid.AutoRotate = not facing
	turn(root, facing)

	aimAccumulator += dt
	if aimAccumulator >= AIM_INTERVAL then
		aimAccumulator = 0
		selectTarget(character, root)
	end
end

function AimController.Start(_self)
	buildCrosshair()

	player.CameraMinZoomDistance = ZOOM_MIN
	player.CameraMaxZoomDistance = ZOOM_MAX

	InputController.ActionBegan:Connect(function(action)
		if action == "ToggleCursor" then
			shoulderMode = not shoulderMode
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

function AimController.GetAimRay(_self): Ray
	if mode == "Mouse" and not cursorLocked() then
		local mouse = UserInputService:GetMouseLocation()
		local simulated = IS_STUDIO and player:GetAttribute("DevMouse")
		if typeof(simulated) == "Vector2" then
			mouse = simulated
		end
		if mouse.X > 0 and mouse.Y > 0 then -- мышь ещё не двигали: целимся в центр
			return camera:ViewportPointToRay(mouse.X, mouse.Y)
		end
	end
	local viewport = camera.ViewportSize
	return camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
end

function AimController.FaceAim(_self, seconds: number)
	faceUntil = os.clock() + seconds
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
