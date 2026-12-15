--!strict
--[[
	Preview3D — большой интерактивный 3D-просмотр (коллекции, магазин, Mellowdex).
	  local view = Preview3D.new(parent, { Position = ..., Size = ... })
	  view:setModel(model, rarity?)   -- модель копируется не нужно: передайте свежую; старая уничтожается
	  view:setSilhouette(true)        -- неоткрытое: чёрный силуэт
	  view:destroy()
	Управление: перетаскивание мышью/пальцем — вращение (yaw/pitch), колесо или щипок — приближение,
	двойной клик — сброс. Когда пользователь не трогает модель, она медленно вращается сама.
	Модель «вырастает» при появлении (0.35 с). Legendary/Mythic — вращающийся ореол и искры (только UI-кадры).
	Кадры считаются только пока просмотр видим; без ввода — одно PivotTo в кадр (дёшево).
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rarity = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Rarity"))

local Preview3D = {}
Preview3D.__index = Preview3D

export type View = typeof(setmetatable(
	{} :: {
		frame: Frame,
		viewport: ViewportFrame,
		camera: Camera,
		halo: Frame,
		sparkles: Frame,
		model: Model?,
		radius: number,
		yaw: number,
		pitch: number,
		zoom: number,
		dragging: boolean,
		lastInput: number,
		grow: number,
		silhouette: boolean,
		connections: { RBXScriptConnection },
		rarity: string?,
	},
	Preview3D
))

local MIN_ZOOM, MAX_ZOOM = 0.55, 1.8
local random = Random.new()

local function stripForView(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			if d.Name == "Body" or d.Name == "Rig" or d.Name == "Handle" then
				d.Transparency = 1
			end
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Constraint") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
end

function Preview3D.new(parent: Instance, props: { [string]: any }?): View
	local frame = Instance.new("Frame")
	frame.Name = "Preview3D"
	frame.BackgroundColor3 = Color3.fromHex("0B1220")
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = frame
	local backdrop = Instance.new("UIGradient")
	backdrop.Rotation = 90
	backdrop.Color = ColorSequence.new(Color3.fromHex("2A3B5E"), Color3.fromHex("0E1624"))
	backdrop.Parent = frame

	-- Ореол редкости (вращающийся градиент) и искры — под моделью.
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.52)
	halo.Size = UDim2.fromScale(0.9, 0.9)
	halo.SizeConstraint = Enum.SizeConstraint.RelativeYY
	halo.BackgroundColor3 = Color3.new(1, 1, 1)
	halo.BackgroundTransparency = 1
	halo.BorderSizePixel = 0
	local haloCorner = Instance.new("UICorner")
	haloCorner.CornerRadius = UDim.new(0.5, 0)
	haloCorner.Parent = halo
	local haloGradient = Instance.new("UIGradient")
	haloGradient.Name = "Spin"
	haloGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	haloGradient.Parent = halo
	halo.Parent = frame

	local sparkles = Instance.new("Frame")
	sparkles.Name = "Sparkles"
	sparkles.BackgroundTransparency = 1
	sparkles.Size = UDim2.fromScale(1, 1)
	sparkles.ZIndex = 3
	sparkles.Parent = frame

	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.Ambient = Color3.fromHex("8E99AE")
	viewport.LightColor = Color3.fromHex("FFF6E8")
	viewport.LightDirection = Vector3.new(-0.8, -1.2, -1)
	viewport.ZIndex = 2
	viewport.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -6)
	hint.Size = UDim2.new(1, -12, 0, 16)
	hint.Font = Enum.Font.GothamMedium
	hint.TextSize = 12
	hint.TextColor3 = Color3.fromHex("8C9AB3")
	hint.Text = if UserInputService.TouchEnabled then "drag to rotate · pinch to zoom" else "drag to rotate · wheel to zoom"
	hint.ZIndex = 4
	hint.Parent = frame

	frame.Parent = parent

	local self = setmetatable({
		frame = frame,
		viewport = viewport,
		camera = camera,
		halo = halo,
		sparkles = sparkles,
		model = nil,
		radius = 4,
		yaw = 0.6,
		pitch = 0.18,
		zoom = 1,
		dragging = false,
		lastInput = 0,
		grow = 1,
		silhouette = false,
		connections = {},
		rarity = nil,
	}, Preview3D) :: View

	local lastPosition: Vector2? = nil
	local lastClick = 0
	table.insert(self.connections, viewport.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local now = os.clock()
			if now - lastClick < 0.3 then
				self.yaw, self.pitch, self.zoom = 0.6, 0.18, 1
			end
			lastClick = now
			self.dragging = true
			lastPosition = Vector2.new(input.Position.X, input.Position.Y)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			self.zoom = math.clamp(self.zoom - input.Position.Z * 0.1, MIN_ZOOM, MAX_ZOOM)
			self.lastInput = os.clock()
		end
	end))
	table.insert(self.connections, viewport.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			self.zoom = math.clamp(self.zoom - input.Position.Z * 0.1, MIN_ZOOM, MAX_ZOOM)
			self.lastInput = os.clock()
		end
	end))
	table.insert(self.connections, UserInputService.InputChanged:Connect(function(input)
		if self.dragging and lastPosition and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local position = Vector2.new(input.Position.X, input.Position.Y)
			local delta = position - lastPosition
			lastPosition = position
			self.yaw -= delta.X * 0.012
			self.pitch = math.clamp(self.pitch + delta.Y * 0.008, -0.6, 0.9)
			self.lastInput = os.clock()
		end
	end))
	table.insert(self.connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.dragging = false
			lastPosition = nil
		end
	end))
	table.insert(self.connections, UserInputService.TouchPinch:Connect(function(_, scale, _, state)
		if frame.Visible and frame.Parent and state == Enum.UserInputState.Change then
			self.zoom = math.clamp(self.zoom / math.max(scale, 0.01) ^ 0.05, MIN_ZOOM, MAX_ZOOM)
			self.lastInput = os.clock()
		end
	end))
	table.insert(self.connections, RunService.RenderStepped:Connect(function(dt)
		self:_step(dt)
	end))
	return self
end

function Preview3D._step(self: View, dt: number)
	if self.model == nil or not self.frame.Visible or self.frame.AbsoluteSize.X < 2 then
		return
	end
	local now = os.clock()
	if not self.dragging and now - self.lastInput > 2.5 then
		self.yaw += dt * 0.5 -- авто-вращение, пока не трогают
	end
	self.grow = math.min(1, self.grow + dt / 0.35)
	local g = 1 - (1 - self.grow) ^ 3
	local distance = self.radius / math.tan(math.rad(self.camera.FieldOfView / 2)) * 1.1 * self.zoom / math.max(g, 0.05)
	local rotation = CFrame.Angles(0, self.yaw, 0) * CFrame.Angles(-self.pitch, 0, 0)
	self.camera.CFrame = CFrame.lookAt(rotation:VectorToWorldSpace(Vector3.new(0, 0, distance)), Vector3.zero)
	-- Ореол.
	local spin = self.halo:FindFirstChild("Spin") :: UIGradient?
	if spin and self.halo.BackgroundTransparency < 1 then
		spin.Rotation = (spin.Rotation + dt * 40) % 360
	end
end

local function sparkle(self: View, color: Color3)
	local dot = Instance.new("Frame")
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = color
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(random:NextNumber(0.15, 0.85), random:NextNumber(0.55, 0.9))
	dot.Size = UDim2.fromOffset(random:NextInteger(4, 8), random:NextInteger(4, 8))
	dot.Rotation = 45
	dot.ZIndex = 3
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.3, 0)
	c.Parent = dot
	dot.Parent = self.sparkles
	local tween = TweenService:Create(dot, TweenInfo.new(random:NextNumber(1.2, 2), Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		Position = dot.Position - UDim2.fromScale(0, random:NextNumber(0.25, 0.45)),
		BackgroundTransparency = 1,
		Rotation = 225,
	})
	tween:Play()
	tween.Completed:Once(function()
		dot:Destroy()
	end)
end

function Preview3D.setModel(self: View, model: Model?, rarity: string?)
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
	self.rarity = rarity
	local def = if rarity then Rarity.get(rarity) else nil
	-- Подсветка фона и ореол по редкости.
	local backdrop = self.frame:FindFirstChildOfClass("UIGradient")
	if backdrop then
		local top = if def then def.color:Lerp(Color3.fromHex("1A2540"), 0.55) else Color3.fromHex("2A3B5E")
		backdrop.Color = ColorSequence.new(top, Color3.fromHex("0E1624"))
	end
	local tier = if def then def.order else 1
	self.halo.BackgroundColor3 = if def then def.glow else Color3.new(1, 1, 1)
	self.halo.BackgroundTransparency = if tier >= 5 then 0.35 elseif tier >= 4 then 0.65 else 1
	if model == nil then
		return
	end
	stripForView(model)
	local cf, size = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() - cf.Position)
	self.radius = math.max(size.Magnitude / 2, 0.5)
	if self.silhouette then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				d.Color = Color3.fromHex("101626")
				d.Material = Enum.Material.SmoothPlastic
				d.Reflectance = 0
			elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
				d:Destroy()
			end
		end
	end
	model.Parent = self.viewport
	self.model = model
	self.grow = 0
	self.zoom = 1
	-- Искры для Legendary / Mythic: короткая очередь при показе.
	if tier >= 5 and not self.silhouette and def then
		for i = 1, if tier >= 6 then 18 else 10 do
			task.delay(i * 0.08, function()
				if self.model == model then
					sparkle(self, if i % 2 == 0 then def.color else def.glow)
				end
			end)
		end
	end
end

-- Статичная миниатюра для карточек (без ввода и покадровой работы).
function Preview3D.thumbnail(parent: Instance, model: Model, props: { [string]: any }?, silhouette: boolean?): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromHex("8E99AE")
	viewport.LightColor = Color3.fromHex("FFF6E8")
	viewport.LightDirection = Vector3.new(-0.8, -1.2, -1)
	for key, value in props or {} do
		(viewport :: any)[key] = value
	end
	stripForView(model)
	if silhouette then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				d.Color = Color3.fromHex("101626")
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	-- Мордочка слайма смотрит в −Z: его снимаем спереди и крупнее, иначе в карточке видно только спину.
	local creature = model:FindFirstChild("Shell") ~= nil
	local cf, size = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() - cf.Position)
	model.Parent = viewport
	if creature then
		viewport.LightDirection = Vector3.new(0.6, -1.2, 1)
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local radius = math.max(size.Magnitude / 2, 0.5)
	local distance = radius / math.tan(math.rad(15)) * (if creature then 0.72 else 1.05)
	camera.CFrame = CFrame.lookAt(CFrame.Angles(0, if creature then math.pi - 0.4 else 0.7, 0):VectorToWorldSpace(Vector3.new(0, distance * 0.25, distance)), Vector3.zero)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	return viewport
end

function Preview3D.setSilhouette(self: View, on: boolean)
	self.silhouette = on
end

function Preview3D.destroy(self: View)
	for _, c in self.connections do
		c:Disconnect()
	end
	self.frame:Destroy()
end

return Preview3D
