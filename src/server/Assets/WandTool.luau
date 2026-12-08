--!strict
--[[
	Плейсхолдер Bubble Wand из примитивов (ADR-008). Логики в инструменте нет —
	захват/выпуск обрабатывают WandController (клиент) и CaptureService (сервер, Ф5).
]]

local WandTool = {}

WandTool.NAME = "BubbleWand"

local STICK_LENGTH = 2.4
local STICK_COLOR = Color3.fromHex("C98B5A")
local TIP_COLOR = Color3.fromHex("9FE7FF")

local function makePart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	return part
end

function WandTool.build(): Tool
	local tool = Instance.new("Tool")
	tool.Name = WandTool.NAME
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	-- Палочка вдоль оси Z ручки, держится за нижнюю треть и смотрит вперёд.
	tool.Grip = CFrame.new(0, 0, STICK_LENGTH * 0.25)

	local handle = makePart("Handle", Enum.PartType.Block, Vector3.new(0.22, 0.22, STICK_LENGTH), STICK_COLOR, Enum.Material.Wood)
	handle.Parent = tool

	local tip = makePart("Tip", Enum.PartType.Ball, Vector3.new(0.55, 0.55, 0.55), TIP_COLOR, Enum.Material.Neon)
	tip.CFrame = handle.CFrame * CFrame.new(0, 0, -STICK_LENGTH / 2)
	tip.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = tip
	weld.Parent = tip

	local light = Instance.new("PointLight")
	light.Color = TIP_COLOR
	light.Range = 6
	light.Brightness = 1.5
	light.Parent = tip

	return tool
end

return WandTool
