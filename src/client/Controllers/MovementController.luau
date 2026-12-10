--!strict
--[[
	MovementController — бег с выносливостью. Скорость задаётся на клиенте (физика персонажа принадлежит клиенту),
	сервер лишь проверяет фактическую скорость (PlayerService).

	API:
		MovementController.StaminaChanged: Signal<number, number>  -- value, max (для HUD)
		MovementController:GetStamina() -> (number, number)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Stamina = require(Shared:WaitForChild("Logic"):WaitForChild("Stamina"))

local InputController = require(script.Parent.InputController)
local DataController = require(script.Parent.DataController)

local P = Gameplay.Player
local MOVING_THRESHOLD = 0.1

local MovementController = {
	Name = "MovementController",
	StaminaChanged = Signal.new() :: Signal.Signal<number, number>,
}

local player = Players.LocalPlayer
local humanoid: Humanoid? = nil
local params: Stamina.Params = {
	max = P.STAMINA_MAX,
	drain = P.STAMINA_DRAIN,
	regen = P.STAMINA_REGEN,
	regenDelay = P.STAMINA_REGEN_DELAY,
	resumeFraction = P.STAMINA_RESUME_FRACTION,
}
local state = Stamina.new(params.max)
local lastReported = -1
local slowUntil, slowFactor = 0, 1

local function onCharacter(character: Model)
	humanoid = character:WaitForChild("Humanoid") :: Humanoid
	state.value = params.max
	state.exhausted = false
end

local function update(dt: number)
	local h = humanoid
	if h == nil or h.Health <= 0 then
		return
	end
	local moving = h.MoveDirection.Magnitude > MOVING_THRESHOLD
	local sprinting = Stamina.step(state, dt, InputController:IsHeld("Sprint"), moving, params)
	local targetSpeed = if sprinting then P.SPRINT_SPEED else P.WALK_SPEED
	if os.clock() < slowUntil then
		targetSpeed *= slowFactor -- оглушение от удара (CombatController)
	end
	if h.WalkSpeed ~= targetSpeed then
		h.WalkSpeed = targetSpeed
	end

	local rounded = math.floor(state.value + 0.5)
	if rounded ~= lastReported then
		lastReported = rounded
		MovementController.StaminaChanged:Fire(state.value, params.max)
	end
end

-- Замедлить на seconds (оглушение после удара босса или Gnashling).
function MovementController.Slow(_self, seconds: number, factor: number)
	slowUntil = os.clock() + seconds
	slowFactor = factor
end

function MovementController.Start(_self)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	DataController:Observe("upgrades", function(upgrades)
		local upgraded = type(upgrades) == "table" and (upgrades :: any).stamina_plus ~= nil
		params.max = if upgraded then P.STAMINA_MAX_UPGRADED else P.STAMINA_MAX
		state.value = math.min(state.value, params.max)
	end)

	RunService.Heartbeat:Connect(update)
end

function MovementController.GetStamina(_self): (number, number)
	return state.value, params.max
end

return MovementController
