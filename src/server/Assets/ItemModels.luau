--!strict
-- Модели предметов (еда, ресурсы, Chord Gems) из примитивов. Один Part на предмет.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)
local Gameplay = require(ReplicatedStorage.Shared.Config.Gameplay)

local ItemModels = {}

function ItemModels.create(itemId: string): Part
	local def = Items[itemId]
	assert(def, `unknown item {itemId}`)

	local part = Instance.new("Part")
	part.Name = def.displayName
	part.Color = def.color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CustomPhysicalProperties = PhysicalProperties.new(0.5, 0.8, 0.2, 1, 1)

	if def.kind == "Food" then
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * Gameplay.Item.FOOD_SIZE
		part.Material = if def.foodCategory == "Critter" then Enum.Material.Neon else Enum.Material.SmoothPlastic
	else
		-- Кристалл: повернутый куб из стекла с неоновым сердечником.
		local size = if def.kind == "ChordGem" then Gameplay.Item.CHORD_SIZE else Gameplay.Item.RESOURCE_SIZE
		part.Shape = Enum.PartType.Block
		part.Size = Vector3.one * size
		part.Material = Enum.Material.Glass
		part.Transparency = 0.1
		part.CFrame = CFrame.Angles(math.rad(45), 0, math.rad(45))
		local light = Instance.new("PointLight")
		light.Color = def.color
		light.Range = if def.kind == "ChordGem" then 8 else 4
		light.Brightness = 1
		light.Parent = part
	end

	return part
end

return ItemModels
