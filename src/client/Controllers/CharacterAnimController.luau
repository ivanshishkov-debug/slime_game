--!strict
--[[
	CharacterAnimController — набор анимаций своего персонажа (Config/CharacterAnims):
	подменяет AnimationId в стандартном скрипте Animate (idle/walk/run/jump/fall/climb/swim).
	Анимации своего Animator Roblox реплицирует всем, поэтому другие игроки видят то же самое.
	Только для R15 (у R6 другие анимации). Исходные ID запоминаются — "default" их возвращает.
	Studio: клавиша B — следующий набор, название на экране (выбор вживую).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterAnims = require(Shared:WaitForChild("Config"):WaitForChild("CharacterAnims"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local SLOTS = { "idle", "walk", "run", "jump", "fall", "climb", "swim", "swimidle" }

local CharacterAnimController = {
	Name = "CharacterAnimController",
}

local player = Players.LocalPlayer
local current = CharacterAnims.PACK
local originals: { [Animation]: string } = {}
local banner: TextLabel? = nil

local function idsFor(pack: CharacterAnims.Pack, slot: string): { number }?
	local value = (pack :: any)[slot]
	if type(value) == "number" then
		return { value }
	end
	return value
end

local function apply(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local animate = character:WaitForChild("Animate", 10)
	if humanoid == nil or animate == nil then
		return
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		warn(`[SlimeWorld][CharacterAnim] rig {humanoid.RigType.Name}: packs need R15, keeping default`)
		return
	end
	local pack = CharacterAnims.PACKS[current] or CharacterAnims.PACKS.default
	for _, slot in SLOTS do
		local holder = animate:WaitForChild(slot, 5)
		if holder == nil then
			continue
		end
		local ids = idsFor(pack, slot)
		local index = 0
		for _, child in holder:GetChildren() do
			if child:IsA("Animation") then
				index += 1
				if originals[child] == nil then
					originals[child] = child.AnimationId
				end
				local id = if ids then ids[math.min(index, #ids)] else nil
				local target = if id then `rbxassetid://{id}` else originals[child]
				if child.AnimationId ~= target then
					child.AnimationId = target
				end
			end
		end
	end
	-- Animate перечитывает ID, но текущую дорожку не меняет: остановим, он запустит новую.
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0.15)
		end
	end
end

local function showBanner(text: string)
	if banner == nil then
		local gui = Instance.new("ScreenGui")
		gui.Name = "AnimPackBanner"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 20
		gui.Parent = player:WaitForChild("PlayerGui")
		banner = Theme.outlinedLabel(gui, "", 30, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 150),
			Size = UDim2.fromOffset(600, 40),
		})
	end
	local label = banner :: TextLabel
	label.Text = text
	label.Visible = true
	task.delay(2.5, function()
		if label.Text == text then
			label.Visible = false
		end
	end)
end

function CharacterAnimController.Start(_self)
	originals = {}
	player.CharacterAdded:Connect(function(character)
		originals = {}
		apply(character)
	end)
	if player.Character then
		task.spawn(apply, player.Character)
	end
	if RunService:IsStudio() then
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed or input.KeyCode ~= Enum.KeyCode.B then
				return
			end
			local order = CharacterAnims.ORDER
			local index = table.find(order, current) or 0
			current = order[index % #order + 1]
			local character = player.Character
			if character then
				task.spawn(apply, character)
			end
			showBanner(`Animations: {CharacterAnims.PACKS[current].title}  (B — next)`)
		end)
	end
end

return CharacterAnimController
