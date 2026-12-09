--!strict
--[[
	WandController — управление пылесосом (клиент).
	  • Capture (ЛКМ) удерживается: пылесос «включается» (VacuumFxController рисует поток и звук);
	    на цели, которую модель может поймать (AimController:IsCatchable), копится hold модели → WandCapture(id).
	    Слишком сильная цель не засасывается: поток бьётся о неё, она дрожит.
	  • Release (ПКМ): WandRelease(активный слот, направление прицела).
	  • Слоты: SelectSlot(n), NextSlot/PrevSlot — активный слот хранится на клиенте.

	API: WandController.ActiveSlotChanged: Signal<number>, :GetActiveSlot(),
	     :GetSuction() -> { active: boolean, target: Instance?, catchable: boolean, progress: number (0..1) }
	     WandController.CaptureSent: Signal<string> — id цели, по которой отправлен захват.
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

local WandController = {
	Name = "WandController",
	ActiveSlotChanged = Signal.new() :: Signal.Signal<number>,
	CaptureSent = Signal.new() :: Signal.Signal<string>,
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local activeSlot = 1
local holdTarget: Instance? = nil
local holdTime = 0
local suction = { active = false, target = nil :: Instance?, catchable = false, progress = 0 }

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

local function hasVacuum(): boolean
	local character = player.Character
	return character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
end

local function updateCapture(dt: number)
	local held = InputController:IsHeld("Capture") and hasVacuum()
	suction.active = held
	if not held then
		holdTarget = nil
		holdTime = 0
		suction.target = nil
		suction.progress = 0
		return
	end
	local target = AimController:GetTarget()
	suction.target = target
	suction.catchable = target ~= nil and AimController:IsCatchable()
	if target == nil or not suction.catchable then
		holdTarget = nil
		holdTime = 0
		suction.progress = 0
		return
	end
	if target ~= holdTarget then
		holdTarget = target
		holdTime = 0
	end
	local hold = AimController:GetVacuum().hold
	holdTime += dt
	suction.progress = math.clamp(holdTime / hold, 0, 1)
	if holdTime >= hold then
		holdTime = 0
		local id = targetId(target)
		if id then
			Net.fireServer("WandCapture", id)
			WandController.CaptureSent:Fire(id)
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

function WandController.GetSuction(_self): any
	return suction
end

return WandController
