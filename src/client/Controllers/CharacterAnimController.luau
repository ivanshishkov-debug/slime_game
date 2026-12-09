--!strict
--[[
	CharacterAnimController — анимации своего персонажа (Config/CharacterAnims):
	  • подменяет ID в стандартном скрипте Animate (idle/walk/run/jump/fall/climb/swim) на выбранный набор;
	    анимации, которые играет свой Animator, Roblox сам реплицирует всем игрокам;
	  • новый вид пойман (Caught с isNew) — короткий жест «Cheer» поверх ходьбы.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterAnims = require(Shared:WaitForChild("Config"):WaitForChild("CharacterAnims"))
local Net = require(Shared:WaitForChild("Net"))

local CHEER_TIME = 1.6

local CharacterAnimController = {
	Name = "CharacterAnimController",
}

local player = Players.LocalPlayer

local function asset(id: number): string
	return `rbxassetid://{id}`
end

-- Ставит id всем Animation внутри значения Animate.<slot> (по порядку для idle).
local function setSlot(animate: Instance, slot: string, ids: { number })
	local holder = animate:WaitForChild(slot, 5)
	if holder == nil then
		return
	end
	local index = 0
	for _, child in holder:GetChildren() do
		if child:IsA("Animation") then
			index += 1
			child.AnimationId = asset(ids[math.min(index, #ids)])
		end
	end
end

local function apply(character: Model)
	local pack = CharacterAnims.PACKS[CharacterAnims.PACK]
	local animate = character:WaitForChild("Animate", 10)
	if pack == nil or animate == nil then
		return
	end
	setSlot(animate, "idle", pack.idle)
	setSlot(animate, "walk", { pack.walk })
	setSlot(animate, "run", { pack.run })
	setSlot(animate, "jump", { pack.jump })
	setSlot(animate, "fall", { pack.fall })
	setSlot(animate, "climb", { pack.climb })
	setSlot(animate, "swim", { pack.swim })
	setSlot(animate, "swimidle", { pack.swimidle })
	-- Animate мог успеть запустить старую «стойку»: останавливаем дорожки, он сам запустит новые.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0.2)
		end
		humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	end
end

local cheerAnimation = Instance.new("Animation")
cheerAnimation.AnimationId = asset(CharacterAnims.EMOTES.cheer)

local function cheer()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		return
	end
	local track = animator:LoadAnimation(cheerAnimation)
	track.Priority = Enum.AnimationPriority.Action
	track:Play(0.15)
	task.delay(CHEER_TIME, function()
		track:Stop(0.3)
	end)
end

function CharacterAnimController.Start(_self)
	if player.Character then
		task.spawn(apply, player.Character)
	end
	player.CharacterAdded:Connect(apply)
	Net.onClientEvent("Caught", function(_speciesId, _variant, isNew)
		if isNew then
			cheer()
		end
	end)
end

return CharacterAnimController
