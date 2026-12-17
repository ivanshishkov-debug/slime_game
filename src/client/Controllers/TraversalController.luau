--!strict
--[[
	TraversalController — проходимость мира для локального игрока.
	• Врата зон (тег Gate, атрибут RequiresUpgrade): с купленным улучшением барьер локально становится
	  проходимым (персонаж симулируется на клиенте, существа и чужие игроки по-прежнему упираются).
	• Puffer Pack: второе нажатие прыжка в воздухе (и удержание) — планирование, спуск не быстрее GLIDE_FALL_SPEED.
	  Обычный прыжок с зажатым пробелом остаётся обычным.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Upgrades = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades"))
local ZoneAccess = require(Shared:WaitForChild("Logic"):WaitForChild("ZoneAccess"))

local DataController = require(script.Parent.DataController)

local TraversalController = {
	Name = "TraversalController",
}

local player = Players.LocalPlayer
local owned: { [string]: boolean } = {}
local hasPufferPack = false
local RELEASE_GAP = 0.08 -- сек: короткий провал кнопки на тач-экране отпусканием не считаем
local releasedFor = 0
local armed = false -- прыжок отпущен уже в воздухе: следующее нажатие раскроет ранец

local function ownsGate(gate: Instance): boolean
	local zone = gate:GetAttribute("RequiresZone") -- врата за перерождение (Everwinter)
	if type(zone) == "string" then
		return ZoneAccess.allowed(DataController:Get(), zone)
	end
	local required = gate:GetAttribute("RequiresUpgrade")
	if type(required) ~= "string" then
		return false
	end
	local data = DataController:Get()
	local def = Upgrades[required]
	if def and def.unlocksZone and data and data.unlockedZones[def.unlocksZone] then
		return true
	end
	return owned[required] == true
end

local function applyGate(gate: Instance)
	if not gate:IsA("BasePart") then
		return
	end
	local open = ownsGate(gate)
	gate.CanCollide = not open
	gate.Transparency = if open then 0.85 else 0.2
end

local function applyAll()
	for _, gate in CollectionService:GetTagged(Tags.GATE) do
		applyGate(gate)
	end
end

local function jumpHeld(humanoid: Humanoid): boolean
	return humanoid.Jump
		or UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
end

function TraversalController.Start(_self)
	DataController:Observe("upgrades", function(upgrades)
		owned = {}
		if type(upgrades) == "table" then
			for id in upgrades :: any do
				owned[id] = true
			end
		end
		hasPufferPack = owned.puffer_pack == true
		applyAll()
	end)
	DataController:Observe("unlockedZones", applyAll)
	CollectionService:GetInstanceAddedSignal(Tags.GATE):Connect(applyGate)

	RunService.Heartbeat:Connect(function(dt)
		if not hasPufferPack then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid == nil or root == nil then
			return
		end
		if humanoid.FloorMaterial ~= Enum.Material.Air then
			armed, releasedFor = false, 0
			return
		end
		if not jumpHeld(humanoid) then
			releasedFor += dt
			armed = armed or releasedFor > RELEASE_GAP
			return
		end
		releasedFor = 0
		local velocity = root.AssemblyLinearVelocity
		if armed and humanoid:GetState() == Enum.HumanoidStateType.Freefall and velocity.Y < -Gameplay.Player.GLIDE_FALL_SPEED then
			root.AssemblyLinearVelocity = Vector3.new(velocity.X, -Gameplay.Player.GLIDE_FALL_SPEED, velocity.Z)
		end
	end)
end

return TraversalController
