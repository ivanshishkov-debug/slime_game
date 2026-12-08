--!strict
--[[
	PlayerService — жизненный цикл персонажа:
	  • выдаёт и экипирует Bubble Wand при каждом спавне;
	  • мягкая анти-спидхак проверка: горизонтальная скорость > SPRINT_SPEED × SPEED_TOLERANCE
	    несколько замеров подряд → запись в лог (без кика в MVP).
	Атрибут персонажа `SpeedExempt` = true временно отключает проверку (телепорты, восходящие потоки).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gameplay = require(ReplicatedStorage.Shared.Config.Gameplay)
local WandTool = require(script.Parent.Parent.Assets.WandTool)

local P = Gameplay.Player
local MAX_SPEED = P.SPRINT_SPEED * P.SPEED_TOLERANCE

type Tracker = { lastPosition: Vector3?, strikes: number, lastLog: number }

local PlayerService = {
	Name = "PlayerService",
}

local wandTemplate: Tool? = nil
local trackers: { [Player]: Tracker } = {}

local function giveWand(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local backpack = player:WaitForChild("Backpack", 10)
	if humanoid == nil or backpack == nil or wandTemplate == nil then
		return
	end
	if character:FindFirstChild(WandTool.NAME) or backpack:FindFirstChild(WandTool.NAME) then
		return
	end
	local wand = (wandTemplate :: Tool):Clone()
	wand.Parent = backpack
	humanoid:EquipTool(wand)
end

local function onCharacter(player: Player, character: Model)
	trackers[player] = { lastPosition = nil, strikes = 0, lastLog = -math.huge }
	task.spawn(giveWand, player, character)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

local function checkSpeeds(dt: number)
	local now = os.clock()
	for player, tracker in trackers do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root == nil or humanoid == nil or humanoid.Sit or character:GetAttribute("SpeedExempt") then
			tracker.lastPosition = nil
			tracker.strikes = 0
			continue
		end

		local position = root.Position
		local last = tracker.lastPosition
		tracker.lastPosition = position
		if last == nil then
			continue
		end

		local horizontal = Vector3.new(position.X - last.X, 0, position.Z - last.Z).Magnitude
		local speed = horizontal / dt
		if speed > MAX_SPEED then
			tracker.strikes += 1
			if tracker.strikes >= P.SPEED_STRIKES and now - tracker.lastLog >= P.SPEED_LOG_INTERVAL then
				tracker.lastLog = now
				warn(`[SlimeWorld][PlayerService] {player.Name} moving {math.floor(speed)} studs/s (limit {math.floor(MAX_SPEED)})`)
			end
		else
			tracker.strikes = 0
		end
	end
end

function PlayerService.Init(_self)
	wandTemplate = WandTool.build()
end

function PlayerService.Start(_self)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		trackers[player] = nil
	end)

	task.spawn(function()
		while true do
			local dt = task.wait(P.SPEED_CHECK_INTERVAL)
			checkSpeeds(dt)
		end
	end)
end

return PlayerService
