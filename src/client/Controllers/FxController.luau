--!strict
--[[
	FxController — блочные эффекты: разлёт кубиков (без текстур и частиц), только у игроков рядом.
	Сервер шлёт FxEvent(kind, position, color?) через UnreliableRemoteEvent:
	  capture — кубики стягиваются в точку и исчезают (поймали);
	  release — разлёт в стороны;
	  produce — фонтанчик вверх цвета ресурса;
	  sell    — золотые «монетки» поднимаются вверх;
	  discovery — конфетти вокруг.
	Клиент сам вызывает Fx для покупки (вокруг персонажа).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local FxController = {
	Name = "FxController",
}

local MAX_DISTANCE = 160
local GOLD = Color3.fromHex("FFD23F")
local CONFETTI = { Color3.fromHex("FF5C8A"), Color3.fromHex("FFD23F"), Color3.fromHex("5BD65B"), Color3.fromHex("3E9BFF"), Color3.fromHex("A06BFF") }

local folder: Folder
local random = Random.new()

local function cube(position: Vector3, size: number, color: Color3, neon: boolean): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.CFrame = CFrame.new(position) * CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), 0)
	p.Parent = folder
	return p
end

local function fly(p: Part, target: Vector3, duration: number, style: Enum.EasingStyle?)
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(p, info, {
		CFrame = CFrame.new(target) * CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), 0),
		Size = Vector3.one * 0.05,
		Transparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		p:Destroy()
	end)
end

local function randomDirection(): Vector3
	return Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-0.2, 1), random:NextNumber(-1, 1)).Unit
end

local EFFECTS: { [string]: (Vector3, Color3) -> () } = {
	capture = function(position, color)
		for _ = 1, 10 do
			local start = position + randomDirection() * random:NextNumber(2, 3.5)
			fly(cube(start, 0.6, color, true), position, 0.3, Enum.EasingStyle.Quad)
		end
	end,
	release = function(position, color)
		for _ = 1, 10 do
			fly(cube(position, 0.6, color, false), position + randomDirection() * random:NextNumber(2.5, 4), 0.45)
		end
	end,
	produce = function(position, color)
		for _ = 1, 8 do
			local direction = Vector3.new(random:NextNumber(-0.5, 0.5), 1, random:NextNumber(-0.5, 0.5)).Unit
			fly(cube(position, 0.6, color, true), position + direction * random:NextNumber(3, 5), 0.6)
		end
	end,
	sell = function(position, _color)
		for _ = 1, 12 do
			local start = position + Vector3.new(random:NextNumber(-2, 2), 0, random:NextNumber(-2, 2))
			fly(cube(start, 0.6, GOLD, true), start + Vector3.new(0, random:NextNumber(5, 8), 0), 0.8, Enum.EasingStyle.Sine)
		end
	end,
	discovery = function(position, _color)
		for _ = 1, 24 do
			local c = CONFETTI[random:NextInteger(1, #CONFETTI)]
			fly(cube(position, 0.8, c, false), position + randomDirection() * random:NextNumber(4, 7), 0.9)
		end
	end,
}

function FxController.Play(_self, kind: string, position: Vector3, color: Color3?)
	local effect = EFFECTS[kind]
	local camera = workspace.CurrentCamera
	if effect == nil or (camera.CFrame.Position - position).Magnitude > MAX_DISTANCE then
		return
	end
	effect(position, color or Color3.new(1, 1, 1))
end

function FxController.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "ClientFx"
	folder.Parent = workspace
	Net.onClientEvent("FxEvent", function(kind: string, position: Vector3, color: Color3?)
		if typeof(position) == "Vector3" then
			FxController:Play(kind, position, color)
		end
	end)
	-- Покупки и открытия — свои, по тостам.
	Net.onClientEvent("Notify", function(kind: string)
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root == nil then
			return
		end
		if kind == "purchase" then
			FxController:Play("sell", root.Position - Vector3.new(0, 2, 0))
		elseif kind == "discovery" then
			FxController:Play("discovery", root.Position + Vector3.new(0, 2, 0))
		end
	end)
end

return FxController
