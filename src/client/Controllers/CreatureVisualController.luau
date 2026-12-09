--!strict
--[[
	CreatureVisualController — процедурная анимация существ на клиенте (ADR-004):
	squash & stretch по вертикальной скорости + «дыхание» в покое. Только для существ ближе VISUAL_RADIUS.
	Физика (шар Body) не меняется: клиент масштабирует SpecialMesh видимого эллипсоида Shell (или свою, если её нет).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Tags = require(Shared:WaitForChild("Tags"))

local RADIUS = Gameplay.Creature.VISUAL_RADIUS
local STRETCH_SCALE = 1 / 60 -- растяжение на единицу вертикальной скорости
local MAX_STRETCH = 0.3
local BREATH_AMPLITUDE = 0.04
local BREATH_SPEED = 2.2
local SMOOTHING = 12

type Tracked = { body: BasePart, mesh: SpecialMesh, base: Vector3, owned: boolean, stretch: number, phase: number, eyes: { SpecialMesh }, nextBlink: number, rainbow: { BasePart }?, wobble: number, lastVy: number }

local CreatureVisualController = {
	Name = "CreatureVisualController",
}

local tracked: { [Model]: Tracked } = {}
local player = Players.LocalPlayer

local function track(instance: Instance)
	if not instance:IsA("Model") or tracked[instance] then
		return
	end
	local body = instance:FindFirstChild("Shell") or instance:FindFirstChild("Body")
	if body == nil or not body:IsA("BasePart") then
		return
	end
	-- Shell приходит с сервера со своей SpecialMesh (эллипсоид) — сжимаем её; иначе создаём свою.
	local existing = body:FindFirstChildOfClass("SpecialMesh")
	local mesh = existing or Instance.new("SpecialMesh")
	if existing == nil then
		mesh.Name = "SquashMesh"
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = body
	end
	local eyes = {}
	for _, child in instance:GetChildren() do
		if child.Name == "Eye" or child.Name == "Shine" then
			local eyeMesh = child:FindFirstChildOfClass("SpecialMesh")
			if eyeMesh then
				table.insert(eyes, eyeMesh)
			end
		end
	end
	local rainbow: { BasePart }? = nil
	if instance:GetAttribute("Variant") == "rainbow" then
		rainbow = { body }
		local jelly = instance:FindFirstChild("Jelly")
		if jelly and jelly:IsA("BasePart") then
			table.insert(rainbow, jelly)
		end
	end
	tracked[instance] = {
		rainbow = rainbow,
		body = body,
		mesh = mesh,
		base = mesh.Scale,
		owned = existing == nil,
		stretch = 0,
		phase = math.random() * math.pi * 2,
		eyes = eyes,
		nextBlink = os.clock() + math.random() * 4,
		wobble = 0,
		lastVy = 0,
	}
end

local function untrack(instance: Instance)
	local entry = tracked[instance :: Model]
	if entry and entry.owned then
		entry.mesh:Destroy()
	end
	tracked[instance :: Model] = nil
end

local function update(dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local origin = root.Position
	local alpha = math.min(1, dt * SMOOTHING)
	local now = os.clock()

	for model, entry in tracked do
		local body = entry.body
		if body.Parent == nil then
			tracked[model] = nil
			continue
		end
		if (body.Position - origin).Magnitude > RADIUS then
			continue
		end
		local targetStretch = math.clamp(body.AssemblyLinearVelocity.Y * STRETCH_SCALE, -MAX_STRETCH, MAX_STRETCH)
		entry.stretch += (targetStretch - entry.stretch) * alpha
		-- Приземление: резкая смена вертикальной скорости — желе «дрожит» затухающей волной.
		local vy = body.AssemblyLinearVelocity.Y
		if entry.lastVy < -8 and vy > entry.lastVy + 8 then
			entry.wobble = math.min(1, -entry.lastVy / 30)
		end
		entry.lastVy = vy
		entry.wobble = math.max(0, entry.wobble - dt * 1.6)
		local jiggle = math.sin(now * 22) * entry.wobble * 0.18
		local s = entry.stretch + math.sin(now * BREATH_SPEED + entry.phase) * BREATH_AMPLITUDE + jiggle
		-- Пылесос тянет (атрибуты Attract 0..1 и Resist ставит VacuumFxController): тело вытягивается и дрожит,
		-- «сильная» цель упирается — сплющивается и мелко трясётся.
		local attract = model:GetAttribute("Attract")
		if type(attract) == "number" and attract > 0 then
			local resist = model:GetAttribute("Resist") == true
			local tremble = math.sin(now * (if resist then 55 else 38) + entry.phase) * (if resist then 0.08 else 0.05) * attract
			if resist then
				s = -0.12 + tremble
			else
				s = attract * 0.35 + tremble
			end
		end
		entry.mesh.Scale = entry.base * Vector3.new(1 - s * 0.5, 1 + s, 1 - s * 0.5)
		-- Радужный вариант: цвет плавно переливается.
		if entry.rainbow then
			for index, part in entry.rainbow do
				part.Color = Color3.fromHSV((now * 0.18 + entry.phase) % 1, if index == 1 then 0.55 else 0.7, if index == 1 then 1 else 0.85)
			end
		end
		-- Моргание раз в 2–5 с.
		local blinking = now > entry.nextBlink
		if now > entry.nextBlink + 0.12 then
			entry.nextBlink = now + 2 + math.random() * 3
			blinking = false
		end
		for _, eye in entry.eyes do
			eye.Scale = if blinking then Vector3.new(1, 0.12, 1) else Vector3.one
		end
	end
end

function CreatureVisualController.Start(_self)
	for _, instance in CollectionService:GetTagged(Tags.CREATURE) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(Tags.CREATURE):Connect(function(instance)
		-- Части модели могут догружаться при стриминге.
		task.defer(track, instance)
	end)
	CollectionService:GetInstanceRemovedSignal(Tags.CREATURE):Connect(untrack)
	RunService.RenderStepped:Connect(update)
end

return CreatureVisualController
