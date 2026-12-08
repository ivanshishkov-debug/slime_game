--!strict
--[[
	BubbleVisualController — пузыри «гусеницей» за персонажами (только клиент, без физики).
	Источник — атрибут персонажа Bubbles (CaptureService). Пустые слоты не рисуются.
	Свой персонаж: активный слот ярче. Чужие — только ближе BUBBLE_OTHERS_RADIUS.
	Внутри пузыря — цветной шар (цвет вида/предмета).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Gameplay = require(Config:WaitForChild("Gameplay"))
local Species = require(Config:WaitForChild("Species"))
local Items = require(Config:WaitForChild("Items"))
local Bubbles = require(Shared:WaitForChild("Logic"):WaitForChild("Bubbles"))

local WandController = require(script.Parent.WandController)

local W = Gameplay.Wand
local FOLLOW_SPEED = 10
local LEADER_OFFSET = CFrame.new(-1.6, 2.4, 2.4) -- за левым плечом: не закрывает голову и прицел
local BUBBLE_COLOR = Color3.fromHex("CFF4FF")

type Bubble = { shell: Part, core: Part, slot: number }
type Train = { player: Player, signature: string, bubbles: { Bubble } }

local BubbleVisualController = {
	Name = "BubbleVisualController",
}

local localPlayer = Players.LocalPlayer
local trains: { [Player]: Train } = {}
local folder = Instance.new("Folder")
folder.Name = "Bubbles"

local function makePart(shape: Enum.PartType, size: number, color: Color3, material: Enum.Material, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = Vector3.one * size
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function contentColor(slot: any): Color3?
	if slot.kind == "creature" then
		local def = Species[slot.speciesId]
		return def and def.color
	elseif slot.kind == "item" then
		local def = Items[slot.itemId]
		return def and def.color
	end
	return nil
end

local function clearTrain(train: Train)
	for _, bubble in train.bubbles do
		bubble.shell:Destroy()
		bubble.core:Destroy()
	end
	table.clear(train.bubbles)
end

local function rebuild(train: Train, encoded: string, origin: Vector3)
	clearTrain(train)
	train.signature = encoded
	for index, slot in Bubbles.decode(encoded) do
		local color = contentColor(slot)
		if color then
			local shell = makePart(Enum.PartType.Ball, W.BUBBLE_SIZE, BUBBLE_COLOR, Enum.Material.Glass, 0.65)
			local coreSize = if (slot :: any).kind == "creature" then W.BUBBLE_SIZE * 0.6 else W.BUBBLE_SIZE * 0.4
			local core = makePart(Enum.PartType.Block, coreSize, color :: Color3, Enum.Material.SmoothPlastic, 0)
			shell.Position = origin
			core.Position = origin
			shell.Parent = folder
			core.Parent = folder
			table.insert(train.bubbles, { shell = shell, core = core, slot = index })
		end
	end
end

local function updateTrain(train: Train, dt: number, rootCFrame: CFrame)
	local alpha = math.min(1, dt * FOLLOW_SPEED)
	local leader = (rootCFrame * LEADER_OFFSET).Position
	local previous = leader
	local isLocal = train.player == localPlayer
	local active = if isLocal then WandController:GetActiveSlot() else -1
	for index, bubble in train.bubbles do
		local current = bubble.shell.Position
		local desired: Vector3
		if index == 1 then
			desired = leader
		else
			local offset = current - previous
			desired = previous + (if offset.Magnitude > 1e-3 then offset.Unit else rootCFrame.LookVector * -1) * W.BUBBLE_SPACING
		end
		local position = current:Lerp(desired, alpha)
		bubble.shell.Position = position
		bubble.core.Position = position
		bubble.shell.Transparency = if bubble.slot == active then 0.35 else 0.65
		previous = position
	end
end

local function update(dt: number)
	local myRoot = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local origin = if myRoot then myRoot.Position else nil

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local encoded = character and character:GetAttribute("Bubbles")
		local visible = root ~= nil
			and type(encoded) == "string"
			and (player == localPlayer or (origin ~= nil and ((root :: BasePart).Position - origin).Magnitude <= W.BUBBLE_OTHERS_RADIUS))

		local train = trains[player]
		if not visible then
			if train then
				clearTrain(train)
				trains[player] = nil
			end
			continue
		end
		if train == nil then
			train = { player = player, signature = "", bubbles = {} }
			trains[player] = train
		end
		local rootPart = root :: BasePart
		if train.signature ~= encoded then
			rebuild(train, encoded :: string, (rootPart.CFrame * LEADER_OFFSET).Position)
		end
		updateTrain(train, dt, rootPart.CFrame)
	end

	for player, train in trains do
		if player.Parent == nil then
			clearTrain(train)
			trains[player] = nil
		end
	end
end

function BubbleVisualController.Start(_self)
	folder.Parent = workspace.CurrentCamera
	RunService.RenderStepped:Connect(update)
end

return BubbleVisualController
