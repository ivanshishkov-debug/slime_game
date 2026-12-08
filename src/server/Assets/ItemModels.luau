--!strict
--[[
	Модели предметов в блочном стиле. Физика и цель палочки — один корневой Part (его возвращает create);
	детали (листики, шляпка, сердцевина) — дочерние кубики, приваренные, без коллизий, массы и лучей.
	  Еда: Rootbulb — корнеплод с ботвой, Sunberry — ягода с листком, Crunchcap — грибок, Glowmite — светлячок.
	  Ресурсы: стеклянный кристалл с неоновой сердцевиной; Chord Gem — крупнее, с ореолом.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)
local Gameplay = require(ReplicatedStorage.Shared.Config.Gameplay)

local ItemModels = {}

local LEAF = Color3.fromHex("4FC944")

local function detail(root: Part, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = root
end

local function food(root: Part, itemId: string, size: number)
	local half = size / 2
	if itemId == "rootbulb" then
		root.Size = Vector3.new(size, size * 0.9, size)
		detail(root, "Leaf", Vector3.new(0.2, 0.6, 0.5), CFrame.new(-0.15, half + 0.25, 0) * CFrame.Angles(0, 0, math.rad(15)), LEAF)
		detail(root, "Leaf", Vector3.new(0.2, 0.7, 0.5), CFrame.new(0.15, half + 0.3, 0) * CFrame.Angles(0, 0, math.rad(-15)), LEAF)
	elseif itemId == "sunberry" then
		root.Size = Vector3.one * size * 0.85
		detail(root, "Shine", Vector3.one * size * 0.25, CFrame.new(-size * 0.2, size * 0.2, -size * 0.32), Color3.fromHex("FFF3B0"), Enum.Material.Neon)
		detail(root, "Leaf", Vector3.new(0.5, 0.15, 0.3), CFrame.new(0.15, half * 0.85 + 0.08, 0) * CFrame.Angles(0, math.rad(30), math.rad(-15)), LEAF)
	elseif itemId == "crunchcap" then
		root.Size = Vector3.new(size * 0.45, size * 0.7, size * 0.45)
		detail(root, "Cap", Vector3.new(size * 1.1, size * 0.35, size * 1.1), CFrame.new(0, size * 0.45, 0), root.Color)
		detail(root, "Spot", Vector3.new(size * 0.25, 0.08, size * 0.25), CFrame.new(size * 0.2, size * 0.63, size * 0.15), Color3.new(1, 1, 1))
		root.Color = Color3.fromHex("FFF6E5")
	elseif itemId == "glowmite" then
		root.Size = Vector3.one * size * 0.7
		root.Material = Enum.Material.Neon
		for _, side in { -1, 1 } do
			detail(root, "Wing", Vector3.new(0.5, 0.08, 0.35), CFrame.new(side * size * 0.45, size * 0.2, 0) * CFrame.Angles(0, 0, math.rad(side * 20)), Color3.new(1, 1, 1), Enum.Material.Glass, 0.4)
		end
	end
end

function ItemModels.create(itemId: string): Part
	local def = Items[itemId]
	assert(def, `unknown item {itemId}`)

	local part = Instance.new("Part")
	part.Name = def.displayName
	part.Color = def.color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CustomPhysicalProperties = PhysicalProperties.new(0.5, 0.8, 0.2, 1, 1)

	if def.kind == "Food" then
		local size = Gameplay.Item.FOOD_SIZE
		part.Size = Vector3.one * size
		food(part, itemId, size)
	else
		local chord = def.kind == "ChordGem"
		local size = if chord then Gameplay.Item.CHORD_SIZE else Gameplay.Item.RESOURCE_SIZE
		part.Size = Vector3.one * size
		part.Material = Enum.Material.Glass
		part.Transparency = 0.15
		part.CFrame = CFrame.Angles(math.rad(45), 0, math.rad(45))
		detail(part, "Core", Vector3.one * size * 0.5, CFrame.identity, def.color, Enum.Material.Neon)
		if chord then
			detail(part, "Halo", Vector3.one * size * 1.35, CFrame.Angles(0, math.rad(45), 0), def.color, Enum.Material.ForceField, 0.3)
		end
		local light = Instance.new("PointLight")
		light.Color = def.color
		light.Range = if chord then 8 else 4
		light.Brightness = 1
		light.Parent = part
	end

	return part
end

return ItemModels
