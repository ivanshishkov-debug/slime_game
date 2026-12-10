--!strict
--[[
	VacuumFxController — «ощущение» пылесоса на клиенте (VACUUM_SYSTEM.md, раздел «Всасывание»).

	Свой пылесос (анимация через RigWeld.C0 инструмента — только у себя):
	  Equip   — пылесос «выпрыгивает» в руку (масштаб и поворот с пружинкой);
	  Idle    — лёгкое покачивание, моторчик молчит;
	  Start   — щелчок включения, рывок назад, разгон мотора;
	  Loop    — вибрация корпуса (сильнее у слабых моделей на «тяжёлой» цели), поток частиц в насадку,
	            луч-воронка к цели, цель тянется к насадке и дрожит (атрибут Attract — CreatureVisualController);
	  Stop    — мотор затихает, корпус возвращается;
	  Full    — контейнер полон: красная пульсация, глухой «бум»;
	  TooStrong — цель не поддаётся: луч красный, мотор надрывается (низкий тон), корпус трясёт.
	Ощущение (CameraFxController): дрожь камеры при работе (сильнее на «тяжёлой» цели), толчок FOV при поимке;
	  поток искр от цели в насадку; выстрел (ПКМ с полным слотом) — сильная отдача, облачко из насадки, хлопок.
	Захват (FxEvent "suck", у всех клиентов): копия цели летит по дуге в насадку, уменьшаясь и вращаясь;
	  вспышка в насадке, звук по типу (предмет / малое / крупное существо), отдача корпуса у своего.
	Анимации скинов (Skin anim: hue / pulse / flicker) и вращающиеся детали (Spin) — у всех пылесосов поблизости.
	Уровень контейнера (Fill) — по заполненности пузырей у себя.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))

local Sfx = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))
local WandController = require(script.Parent.WandController)
local CameraFxController = require(script.Parent.CameraFxController)
local InputController = require(script.Parent.InputController)
local DataController = require(script.Parent.DataController)

local VacuumFxController = {
	Name = "VacuumFxController",
}

local player = Players.LocalPlayer
local random = Random.new()
local FX_DISTANCE = 150
local RED = Color3.fromHex("FF4A4A")
local DRAIN_COLOR = Color3.fromHex("FF5C8A") -- поток «жизненной силы» при высасывании (PvE)

type Rig = {
	tool: Tool,
	weld: Weld,
	mouth: Attachment,
	fills: { BasePart },
	glows: { BasePart },
	spins: { { part: BasePart, weld: Weld, center: CFrame, base: CFrame, speed: number } },
	anim: string,
	glow: Color3,
	equipT: number,
}

local mine: Rig? = nil
local others: { [Tool]: Rig } = {}

-- Эффекты потока (создаются один раз, переставляются на свой пылесос).
local inflowAttachment = Instance.new("Attachment")
inflowAttachment.Name = "Inflow"
local inflowDust = Instance.new("ParticleEmitter")
inflowDust.Name = "InflowDust"
inflowDust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
inflowDust.EmissionDirection = Enum.NormalId.Back
inflowDust.Speed = NumberRange.new(9, 12)
inflowDust.Lifetime = NumberRange.new(0.18, 0.24)
inflowDust.SpreadAngle = Vector2.new(28, 28)
inflowDust.Rate = 0
inflowDust.LightEmission = 0.8
inflowDust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.06), NumberSequenceKeypoint.new(0.5, 0.16), NumberSequenceKeypoint.new(1, 0.02) })
inflowDust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(1, 0.6) })
inflowDust.Parent = inflowAttachment
local inflowAir = Instance.new("ParticleEmitter")
inflowAir.Name = "InflowAir"
inflowAir.Texture = "rbxasset://textures/particles/smoke_main.dds"
inflowAir.EmissionDirection = Enum.NormalId.Back
inflowAir.Speed = NumberRange.new(8, 10)
inflowAir.Lifetime = NumberRange.new(0.22, 0.28)
inflowAir.SpreadAngle = Vector2.new(22, 22)
inflowAir.Rate = 0
inflowAir.LightEmission = 0.3
inflowAir.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.15) })
inflowAir.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.82), NumberSequenceKeypoint.new(1, 0.95) })
inflowAir.Parent = inflowAttachment

local mouthLight = Instance.new("PointLight")
mouthLight.Range = 7
mouthLight.Brightness = 0
mouthLight.Shadows = false

local beamTargetAttachment = Instance.new("Attachment")
beamTargetAttachment.Name = "SuctionTarget"
local funnel = Instance.new("Beam")
funnel.Name = "SuctionFunnel"
funnel.Texture = "rbxasset://textures/particles/smoke_main.dds"
funnel.TextureMode = Enum.TextureMode.Wrap
funnel.TextureLength = 2.5
funnel.TextureSpeed = -2.2 -- поток бежит к насадке
funnel.FaceCamera = true
funnel.LightEmission = 0.7
funnel.Width0 = 0.5
funnel.Width1 = 2.4
funnel.Segments = 16
funnel.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 0.85) })
local funnelCore = Instance.new("Beam")
funnelCore.Name = "SuctionCore"
funnelCore.Texture = "rbxasset://textures/particles/sparkles_main.dds"
funnelCore.TextureMode = Enum.TextureMode.Wrap
funnelCore.TextureLength = 1.2
funnelCore.TextureSpeed = -4
funnelCore.FaceCamera = true
funnelCore.LightEmission = 1
funnelCore.Width0 = 0.25
funnelCore.Width1 = 0.9
funnelCore.Segments = 12

-- Поток от цели к насадке: искры рождаются у цели и летят прямо в насадку.
local streamSparks = Instance.new("ParticleEmitter")
streamSparks.Name = "StreamSparks"
streamSparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
streamSparks.EmissionDirection = Enum.NormalId.Front
streamSparks.Rate = 0
streamSparks.LightEmission = 1
streamSparks.SpreadAngle = Vector2.new(6, 6)
streamSparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 0.05) })
streamSparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(1, 0.4) })
streamSparks.Parent = beamTargetAttachment

-- Выстрел: облачко воздуха вперёд из насадки.
local shootPuff = Instance.new("ParticleEmitter")
shootPuff.Name = "ShootPuff"
shootPuff.Texture = "rbxasset://textures/particles/smoke_main.dds"
shootPuff.EmissionDirection = Enum.NormalId.Front
shootPuff.Rate = 0
shootPuff.Speed = NumberRange.new(10, 16)
shootPuff.Drag = 6
shootPuff.Lifetime = NumberRange.new(0.3, 0.5)
shootPuff.SpreadAngle = Vector2.new(18, 18)
shootPuff.LightEmission = 0.4
shootPuff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.4) })
shootPuff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
local shootSparks = shootPuff:Clone()
shootSparks.Name = "ShootSparks"
shootSparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
shootSparks.LightEmission = 1
shootSparks.Drag = 3
shootSparks.Speed = NumberRange.new(12, 20)
shootSparks.SpreadAngle = Vector2.new(25, 25)
shootSparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
shootSparks.Transparency = NumberSequence.new(0.1)
local shootAttachment = Instance.new("Attachment")
shootAttachment.Name = "ShootFx"
shootPuff.Parent = shootAttachment
shootSparks.Parent = shootAttachment

local engine: Sound? = nil
local strain: Sound? = nil
local wasActive = false
local wasFull = false
local strainShake = 0
local recoil = 0
local fxFolder: Folder

-- ===== Сбор деталей модели =====

local function collect(tool: Tool): Rig?
	local model = tool:FindFirstChild("VacuumModel")
	local rigPart = model and model:FindFirstChild("Rig")
	local weld = rigPart and rigPart:FindFirstChild("RigWeld")
	local mouth = rigPart and rigPart:FindFirstChild("Mouth")
	if model == nil or weld == nil or mouth == nil or not weld:IsA("Weld") or not mouth:IsA("Attachment") then
		return nil
	end
	local rig: Rig = {
		tool = tool,
		weld = weld,
		mouth = mouth,
		fills = {},
		glows = {},
		spins = {},
		anim = (model:GetAttribute("SkinAnim") :: string?) or "",
		glow = (model:GetAttribute("GlowColor") :: Color3?) or Color3.fromHex("9FE7FF"),
		equipT = 0,
	}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local role = part:GetAttribute("Role")
			if role == "Fill" then
				table.insert(rig.fills, part)
			elseif role == "Glow" then
				table.insert(rig.glows, part)
			end
			local speed = part:GetAttribute("Spin")
			local spinWeld = part:FindFirstChild("SpinWeld")
			if type(speed) == "number" and spinWeld and spinWeld:IsA("Weld") then
				table.insert(rig.spins, { part = part, weld = spinWeld, center = (part:GetAttribute("SpinCenter") :: CFrame?) or spinWeld.C0, base = spinWeld.C0, speed = speed })
			end
		end
	end
	return rig
end

local function attachMine(tool: Tool)
	local rig = collect(tool)
	if rig == nil then
		return
	end
	mine = rig
	inflowAttachment.CFrame = rig.mouth.CFrame * CFrame.new(0, 0, -2.4)
	inflowAttachment.Parent = rig.mouth.Parent
	shootAttachment.CFrame = rig.mouth.CFrame
	shootAttachment.Parent = rig.mouth.Parent
	streamSparks.Color = ColorSequence.new(rig.glow)
	shootSparks.Color = ColorSequence.new(rig.glow)
	inflowDust.Color = ColorSequence.new(rig.glow)
	mouthLight.Color = rig.glow
	mouthLight.Parent = rig.mouth
	funnel.Attachment0 = rig.mouth
	funnel.Attachment1 = beamTargetAttachment
	funnelCore.Attachment0 = rig.mouth
	funnelCore.Attachment1 = beamTargetAttachment
	if engine then
		engine:Destroy()
	end
	if strain then
		strain:Destroy()
	end
	engine = Sfx.loop("vacuum_loop", rig.mouth.Parent :: Instance)
	strain = Sfx.loop("vacuum_strain", rig.mouth.Parent :: Instance)
	Sfx.play("equip", rig.mouth.Parent)
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			task.defer(function()
				if child.Parent == character then
					attachMine(child)
				end
			end)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if mine and child == mine.tool then
			mine = nil
			funnel.Parent = nil
			funnelCore.Parent = nil
		end
	end)
	local tool = character:FindFirstChildOfClass("Tool")
	if tool then
		attachMine(tool)
	end
end

-- ===== Анимации своего пылесоса =====

local function fullness(): number
	local data = DataController:Get()
	if data == nil then
		return 0
	end
	local used = 0
	for _, slot in data.bubbles do
		if slot.kind ~= "empty" then
			used += 1
		end
	end
	return used / math.max(#data.bubbles, 1)
end

local function setAttract(target: Instance?, amount: number, resisting: boolean)
	if target then
		target:SetAttribute("Attract", amount)
		target:SetAttribute("Resist", resisting)
		local root = if target:IsA("Model") then target.PrimaryPart else target
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and hrp then
			target:SetAttribute("AttractFrom", hrp.Position)
		end
	end
end

local lastTarget: Instance? = nil

local function updateMine(dt: number, now: number)
	local rig = mine
	if rig == nil then
		CameraFxController:SetRumble(0)
		return
	end
	local s = WandController:GetSuction()
	local full = fullness() >= 1 and not s.drain -- высасывание здоровья (PvE) бак не заполняет
	local active = s.active

	-- Цель: атрибуты для анимации существа.
	if lastTarget and lastTarget ~= s.target then
		lastTarget:SetAttribute("Attract", nil)
		lastTarget:SetAttribute("Resist", nil)
	end
	lastTarget = if active then s.target else nil
	if active and s.target then
		setAttract(s.target, if s.catchable and not full then 0.3 + s.progress * 0.7 else 0.25, not s.catchable)
	end

	-- Включение / выключение.
	if active and not wasActive then
		Sfx.play("vacuum_on", rig.mouth.Parent)
		recoil = math.max(recoil, 0.35)
	elseif not active and wasActive then
		Sfx.play("vacuum_off", rig.mouth.Parent)
	end
	wasActive = active
	if active and full and not wasFull then
		Sfx.play("tank_full", rig.mouth.Parent)
	end
	wasFull = active and full

	local resisting = active and s.target ~= nil and not s.catchable
	if engine then
		engine.Volume += ((if active then 0.32 else 0) - engine.Volume) * math.min(1, dt * 8)
		engine.PlaybackSpeed = 1.4 + (if active then 0.25 + s.progress * 0.35 else 0)
	end
	if strain then
		strain.Volume += ((if resisting then 0.35 else 0) - strain.Volume) * math.min(1, dt * 6)
	end
	strainShake += ((if resisting then 1 else 0) - strainShake) * math.min(1, dt * 6)
	-- Камера: мелкая дрожь, пока мотор работает; растёт по ходу захвата, сильно — когда цель упирается.
	CameraFxController:SetRumble(if active then 0.25 + s.progress * 0.45 + strainShake * 0.8 else 0)

	-- Поток частиц и свет в насадке.
	local flowColor = if s.drain then DRAIN_COLOR elseif resisting or full then RED else rig.glow
	local particleScale = ClientSettings.particleScale()
	inflowDust.Rate = if active and not full then 70 * particleScale else 0
	inflowAir.Rate = if active and not full then 26 * particleScale else 0
	inflowDust.Color = ColorSequence.new(flowColor)
	mouthLight.Color = flowColor
	mouthLight.Brightness += ((if active then 1.2 + s.progress * 2 else 0) - mouthLight.Brightness) * math.min(1, dt * 10)

	-- Луч-воронка к цели.
	local targetPart = s.target and (if s.target:IsA("Model") then s.target.PrimaryPart else s.target)
	if active and targetPart and targetPart:IsA("BasePart") and not full then
		beamTargetAttachment.Parent = targetPart
		funnel.Color = ColorSequence.new(flowColor)
		funnelCore.Color = ColorSequence.new(flowColor:Lerp(Color3.new(1, 1, 1), 0.4))
		funnel.Width1 = 1.6 + targetPart.Size.Magnitude * 0.25
		funnel.CurveSize0 = math.sin(now * 9) * 0.25
		funnel.CurveSize1 = math.cos(now * 7) * 0.4
		funnelCore.Transparency = NumberSequence.new(0.2 + (1 - s.progress) * 0.5, 0.6)
		funnel.Parent = rig.mouth.Parent
		funnelCore.Parent = rig.mouth.Parent
		-- Искры летят от цели прямо в насадку: скорость = расстояние / время жизни.
		local from = targetPart.Position
		local to = rig.mouth.WorldPosition
		local distance = (to - from).Magnitude
		if distance > 0.5 then
			beamTargetAttachment.WorldCFrame = CFrame.lookAt(from, to)
			local life = 0.35
			streamSparks.Lifetime = NumberRange.new(life * 0.9, life)
			streamSparks.Speed = NumberRange.new(distance / life)
			streamSparks.Color = ColorSequence.new(flowColor)
			streamSparks.Rate = 35 + s.progress * 45
		else
			streamSparks.Rate = 0
		end
	else
		funnel.Parent = nil
		funnelCore.Parent = nil
		beamTargetAttachment.Parent = nil
		streamSparks.Rate = 0
	end

	-- Корпус: доставание, покачивание, вибрация, отдача.
	rig.equipT = math.min(1, rig.equipT + dt * 3)
	local e = rig.equipT
	local pop = 1 - (1 - e) ^ 3
	local overshoot = math.sin(e * math.pi) * 0.25 * (1 - e)
	local equipOffset = CFrame.new(0, -0.7 * (1 - pop), 0.5 * (1 - pop)) * CFrame.Angles(math.rad(-55) * (1 - pop) + overshoot, 0, math.rad(25) * (1 - pop))
	local bob = CFrame.new(0, math.sin(now * 2.1) * 0.025, 0) * CFrame.Angles(math.sin(now * 1.3) * 0.015, 0, 0)
	local vibration = CFrame.identity
	if active then
		local amp = (0.012 + strainShake * 0.05 + (if full then 0.03 else 0)) * (if ClientSettings.motion() then 1 else 0.15)
		vibration = CFrame.new(random:NextNumber(-amp, amp), random:NextNumber(-amp, amp), random:NextNumber(-amp, amp))
			* CFrame.new(0, 0.04, 0.05) * CFrame.Angles(math.rad(6), 0, 0) -- рабочая стойка: чуть приподнят
	end
	recoil = math.max(0, recoil - dt * 4)
	if not ClientSettings.motion() then
		recoil *= 0.3
	end
	local kick = CFrame.new(0, 0, recoil * 0.35) * CFrame.Angles(math.rad(recoil * 14), 0, 0)
	rig.weld.C0 = equipOffset * bob * vibration * kick

	-- Контейнер.
	local level = fullness()
	for _, part in rig.fills do
		local fullSize = part:GetAttribute("FullSize")
		if typeof(fullSize) == "Vector3" then
			part.Size = fullSize * (0.15 + 0.85 * level)
		end
		part.Color = if full then RED:Lerp(rig.glow, (math.sin(now * 8) + 1) * 0.25) else rig.glow
	end
end

-- ===== Скины и вращение (у всех пылесосов поблизости) =====

local function animateRig(rig: Rig, now: number, sucking: boolean)
	for _, spin in rig.spins do
		local speed = spin.speed * (if sucking then 3 else 1)
		local angle = math.rad(now * speed % 360)
		spin.weld.C0 = spin.center * CFrame.Angles(0, 0, angle) * spin.center:Inverse() * spin.base
	end
	if rig.anim == "hue" then
		local color = Color3.fromHSV((now * 0.12) % 1, 0.55, 1)
		for _, part in rig.glows do
			part.Color = color
		end
	elseif rig.anim == "pulse" then
		local t = 0.15 + (math.sin(now * 3) + 1) * 0.25
		for _, part in rig.glows do
			part.Transparency = t
		end
	elseif rig.anim == "flicker" then
		local t = if random:NextNumber() < 0.12 then 0.5 else 0
		for _, part in rig.glows do
			part.Transparency = t
		end
	end
end

local otherScanAt = 0
local function updateOthers(now: number)
	if now >= otherScanAt then
		otherScanAt = now + 1
		local camera = workspace.CurrentCamera
		for tool in others do
			if tool.Parent == nil then
				others[tool] = nil
			end
		end
		for _, other in Players:GetPlayers() do
			local character = other.Character
			local tool = character and character:FindFirstChildOfClass("Tool")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if tool and root and other ~= player and others[tool] == nil and (root.Position - camera.CFrame.Position).Magnitude < FX_DISTANCE then
				local rig = collect(tool)
				if rig then
					others[tool] = rig
				end
			end
		end
	end
	for _, rig in others do
		animateRig(rig, now, false)
	end
end

-- ===== Захват: копия цели летит в насадку =====

local function findTarget(id: string): Instance?
	for _, instance in CollectionService:GetTagged(Tags.WAND_TARGET) do
		if instance:GetAttribute("CreatureId") == id or instance:GetAttribute("ItemUid") == id then
			return instance
		end
	end
	return nil
end

local function mouthOf(userId: number): Attachment?
	local who = Players:GetPlayerByUserId(userId)
	local character = who and who.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local model = tool and tool:FindFirstChild("VacuumModel")
	local rigPart = model and model:FindFirstChild("Rig")
	local mouth = rigPart and rigPart:FindFirstChild("Mouth")
	return if mouth and mouth:IsA("Attachment") then mouth else nil
end

local function flash(at: Vector3, color: Color3, big: boolean)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Material = Enum.Material.Neon
	orb.Color = color
	orb.Size = Vector3.one * 0.3
	orb.Position = at
	orb.Parent = fxFolder
	local size = if big then 2.6 else 1.6
	TweenService:Create(orb, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * size, Transparency = 1 }):Play()
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(color)
	sparks.LightEmission = 1
	sparks.Speed = NumberRange.new(4, 9)
	sparks.Lifetime = NumberRange.new(0.25, 0.45)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Rate = 0
	sparks.Parent = orb
	sparks:Emit(math.floor((if big then 26 else 14) * ClientSettings.particleScale()))
	task.delay(0.7, function()
		orb:Destroy()
	end)
end

local function strip(clone: Instance)
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("Constraint") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Highlight") then
			d:Destroy()
		end
	end
	CollectionService:RemoveTag(clone, Tags.WAND_TARGET)
	CollectionService:RemoveTag(clone, Tags.CREATURE)
end

local function onSuck(userId: number, id: string, from: Vector3)
	local camera = workspace.CurrentCamera
	if (camera.CFrame.Position - from).Magnitude > FX_DISTANCE then
		return
	end
	local mouth = mouthOf(userId)
	local source = findTarget(id)
	local isCreature = source ~= nil and source:GetAttribute("CreatureId") ~= nil
	if isCreature and source and source:IsA("Model") then
		AudioManager.voice(source, "scared") -- писк в момент захвата
	end
	local clone: Instance? = nil
	if source then
		local ok, result = pcall(function()
			return source:Clone()
		end)
		if ok and result then
			clone = result
			strip(clone :: Instance)
			-- Оригинал сервер удалит; локально прячем сразу, чтобы не было «двойника».
			for _, d in source:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1
				end
			end
			if source:IsA("BasePart") then
				source.LocalTransparencyModifier = 1
			end
			;(clone :: Instance).Parent = fxFolder
		end
	end
	local size = 1
	if clone and clone:IsA("Model") then
		local _, extents = clone:GetBoundingBox()
		size = extents.Magnitude
	elseif clone and clone:IsA("BasePart") then
		size = clone.Size.Magnitude
	end
	local big = isCreature and size > 6
	local soundName = if not isCreature then "suck_item" elseif big then "suck_big" else "suck_small"
	local duration = if not isCreature then 0.2 elseif big then 0.42 else 0.3
	local soundParent = if mouth then mouth.Parent else nil
	Sfx.play(soundName, soundParent)

	local startCF = if clone and clone:IsA("Model") then clone:GetPivot() elseif clone and clone:IsA("BasePart") then clone.CFrame else CFrame.new(from)
	local startScale = if clone and clone:IsA("Model") then clone:GetScale() else 1
	local baseSize = if clone and clone:IsA("BasePart") then clone.Size else Vector3.one
	local started = os.clock()
	local spinDir = if random:NextNumber() < 0.5 then -1 else 1
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / duration, 0, 1)
		local eased = t * t -- разгон к насадке
		local target = if mouth and mouth.Parent then mouth.WorldPosition else from
		-- Дуга: сначала чуть приподнимается, затем ныряет в насадку; к концу ужимается.
		local lift = math.sin(t * math.pi) * (if big then 1.2 else 0.8)
		local position = startCF.Position:Lerp(target, eased) + Vector3.new(0, lift, 0)
		local stretch = 1 - t * 0.92
		local rotation = CFrame.Angles(0, spinDir * t * math.pi * 3, math.sin(t * 12) * 0.3 * (1 - t))
		if clone and clone.Parent then
			if clone:IsA("Model") then
				clone:ScaleTo(math.max(startScale * stretch, 0.02))
				clone:PivotTo(CFrame.new(position) * startCF.Rotation * rotation)
			elseif clone:IsA("BasePart") then
				clone.Size = baseSize * math.max(stretch, 0.05)
				clone.CFrame = CFrame.new(position) * rotation
			end
		end
		if t >= 1 then
			connection:Disconnect()
			if clone then
				clone:Destroy()
			end
			local glow = if mouth and mouth.Parent and mouth.Parent.Parent then (mouth.Parent.Parent:GetAttribute("GlowColor") :: Color3?) else nil
			flash(target, glow or Color3.fromHex("9FE7FF"), big)
			Sfx.play("capture_pop", soundParent)
			if userId == player.UserId then
				recoil = math.max(recoil, if big then 1 else 0.6)
				CameraFxController:Punch(if big then 4 else 2.5, if big then 0.7 else 0.4)
			end
		end
	end)
end

-- Выстрел своего пылесоса (ПКМ, в активном слоте что-то есть): отдача, облачко, хлопок, толчок камеры.
local function onShoot()
	local rig = mine
	local data = DataController:Get()
	if rig == nil or data == nil then
		return
	end
	local slot = data.bubbles[WandController:GetActiveSlot()]
	if slot == nil or slot.kind == "empty" then
		return
	end
	recoil = math.max(recoil, 1.4)
	shootPuff:Emit(10)
	shootSparks:Emit(14)
	Sfx.play("shoot", rig.mouth.Parent)
	Sfx.play("shoot_pop", rig.mouth.Parent)
	CameraFxController:Punch(5, 0.8)
end

function VacuumFxController.Start(_self)
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "VacuumFx"
	fxFolder.Parent = workspace

	InputController.ActionBegan:Connect(function(action)
		if action == "Release" then
			onShoot()
		end
	end)

	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	Net.onClientEvent("FxEvent", function(kind: string, a: any, b: any, c: any)
		if kind == "suck" and type(a) == "number" and type(b) == "string" and typeof(c) == "Vector3" then
			onSuck(a, b, c)
		end
	end)
	Net.onClientEvent("Notify", function(kind: string, text: string?)
		if kind == "warning" and type(text) == "string" and string.find(text, "Too strong", 1, true) then
			Sfx.play("too_strong")
		end
	end)


	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		updateMine(dt, now)
		if mine then
			animateRig(mine, now, WandController:GetSuction().active)
		end
		updateOthers(now)
	end)
end

return VacuumFxController
