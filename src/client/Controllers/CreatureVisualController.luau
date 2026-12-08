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

type Tracked = { body: BasePart, mesh: SpecialMesh, base: Vector3, owned: boolean, stretch: number, phase: number }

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
	tracked[instance] = { body = body, mesh = mesh, base = mesh.Scale, owned = existing == nil, stretch = 0, phase = math.random() * math.pi * 2 }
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
		local s = entry.stretch + math.sin(now * BREATH_SPEED + entry.phase) * BREATH_AMPLITUDE
		entry.mesh.Scale = entry.base * Vector3.new(1 - s * 0.5, 1 + s, 1 - s * 0.5)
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
