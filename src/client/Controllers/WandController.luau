--!strict
--[[
	WandController — клиентская часть Bubble Wand.
	  • Capture удерживается: на цели копится CAPTURE_HOLD с, затем WandCapture(targetId); можно ловить подряд.
	    Пока идёт захват, от наконечника к цели тянется луч (Beam, только у себя).
	  • Release: WandRelease(активный слот, направление прицела).
	  • Слоты: SelectSlot(n), NextSlot/PrevSlot — активный слот хранится на клиенте.

	API: WandController.ActiveSlotChanged: Signal<number>, WandController:GetActiveSlot()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local InputController = require(script.Parent.InputController)
local AimController = require(script.Parent.AimController)
local DataController = require(script.Parent.DataController)

local W = Gameplay.Wand
local WAND_NAME = "BubbleWand"
local BEAM_COLOR = Color3.fromHex("9FE7FF")

local WandController = {
	Name = "WandController",
	ActiveSlotChanged = Signal.new() :: Signal.Signal<number>,
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local activeSlot = 1
local holdTarget: Instance? = nil
local holdTime = 0

local beam = Instance.new("Beam")
beam.Color = ColorSequence.new(BEAM_COLOR)
beam.Width0 = 0.25
beam.Width1 = 0.6
beam.FaceCamera = true
beam.LightEmission = 1
beam.Transparency = NumberSequence.new(0.2, 0.6)
local beamStart = Instance.new("Attachment")
local beamEnd = Instance.new("Attachment")
beam.Attachment0 = beamStart
beam.Attachment1 = beamEnd

local function capacity(): number
	local data = DataController:Get()
	return if data then data.wandCapacity else W.BASE_CAPACITY
end

local function setActiveSlot(slot: number)
	local count = capacity()
	local wrapped = ((slot - 1) % count) + 1
	if wrapped ~= activeSlot then
		activeSlot = wrapped
		WandController.ActiveSlotChanged:Fire(activeSlot)
	end
end

local function targetId(target: Instance): string?
	local id = target:GetAttribute("CreatureId") or target:GetAttribute("ItemUid")
	return if type(id) == "string" then id else nil
end

local function targetPart(target: Instance): BasePart?
	if target:IsA("Model") then
		return target.PrimaryPart
	end
	return if target:IsA("BasePart") then target else nil
end

local function wandTip(): BasePart?
	local character = player.Character
	local wand = character and character:FindFirstChild(WAND_NAME)
	local tip = wand and wand:FindFirstChild("Tip")
	return if tip and tip:IsA("BasePart") then tip else nil
end

local function hideBeam()
	beam.Parent = nil
	beamStart.Parent = nil
	beamEnd.Parent = nil
end

local function showBeam(target: Instance)
	local tip = wandTip()
	local part = targetPart(target)
	if tip == nil or part == nil then
		hideBeam()
		return
	end
	beamStart.Parent = tip
	beamEnd.Parent = part
	beam.Parent = tip
end

local function updateCapture(dt: number)
	if not InputController:IsHeld("Capture") then
		holdTarget = nil
		holdTime = 0
		hideBeam()
		return
	end
	local target = AimController:GetTarget()
	if target == nil then
		holdTarget = nil
		holdTime = 0
		hideBeam()
		return
	end
	if target ~= holdTarget then
		holdTarget = target
		holdTime = 0
	end
	showBeam(target)
	holdTime += dt
	if holdTime >= W.CAPTURE_HOLD then
		holdTime = 0
		local id = targetId(target)
		if id then
			Net.fireServer("WandCapture", id)
		end
	end
end

local function aimDirection(): Vector3
	local viewport = camera.ViewportSize
	local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	return ray.Direction.Unit
end

function WandController.Start(_self)
	InputController.ActionBegan:Connect(function(action, slot)
		if action == "Release" then
			Net.fireServer("WandRelease", activeSlot, aimDirection())
		elseif action == "SelectSlot" and slot then
			if slot <= capacity() then
				setActiveSlot(slot)
			end
		elseif action == "NextSlot" then
			setActiveSlot(activeSlot + 1)
		elseif action == "PrevSlot" then
			setActiveSlot(activeSlot - 1)
		end
	end)

	RunService.Heartbeat:Connect(updateCapture)
end

function WandController.GetActiveSlot(_self): number
	return activeSlot
end

function WandController.SetActiveSlot(_self, slot: number)
	setActiveSlot(slot)
end

return WandController
