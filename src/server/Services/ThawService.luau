--!strict
--[[
	ThawService — вмёрзшие находки Everwinter (EVERWINTER.md). Глыба льда, внутри видно силуэт добычи:
	ресурс, закуски или уснувший слайм. Держи Drain (как в бою) — лёд тает, находка на свободе.
	Глыбы общие для сервера: кто растопил, тот и рядом. На их место через RESPAWN встают новые в других точках.
	Доступ к зоне проверяет CombatService (ZoneGuard) — закрытую землю издалека не растопить.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Species = require(Shared.Config.Species)
local Variants = require(Shared.Config.Variants)
local Net = require(Shared.Net)
local MeshLibrary = require(Shared.Visual.MeshLibrary)

local CombatService = require(script.Parent.CombatService)
local CreatureService = require(script.Parent.CreatureService)
local ItemService = require(script.Parent.ItemService)
local MapService = require(script.Parent.MapService)

local COUNT = 9
local RESPAWN = { 90, 200 } -- секунд
local HP = 22
local MIN_GAP = 26
local ICE = Color3.fromHex("A9E6FF")

-- Точки вдоль троп и у примечательных мест (x, z).
local SPOTS = {
	Vector3.new(-622, 0, -122), Vector3.new(-676, 0, -128), Vector3.new(-604, 0, -176), Vector3.new(-576, 0, -190), Vector3.new(-612, 0, -300),
	Vector3.new(-664, 0, -276), Vector3.new(-702, 0, -200), Vector3.new(-738, 0, -216), Vector3.new(-776, 0, -182), Vector3.new(-712, 0, -118),
	Vector3.new(-524, 0, -216), Vector3.new(-532, 0, -158), Vector3.new(-606, 0, -340), Vector3.new(-646, 0, -350), Vector3.new(-774, 0, -256),
	Vector3.new(-690, 0, -262), Vector3.new(-560, 0, -300), Vector3.new(-770, 0, -100),
}

type Find = { kind: "resource" | "food" | "creature", id: string, amount: number, variant: string? }
type Block = { id: string, spot: Vector3, part: Part, hp: number, find: Find }

local ThawService = {
	Name = "ThawService",
}

local random = Random.new()
local blocks: { [string]: Block } = {}
local folder: Folder
local sequence = 0

-- Что внутри: чаще ресурсы этой земли, реже гость — обычно доступный, изредка редкого вида.
local function rollFind(): Find
	local r = random:NextNumber()
	if r < 0.5 then
		local list = { "hush_flake", "hush_flake", "warm_yarn", "warm_yarn", "globe_glass", "night_ribbon" }
		return { kind = "resource", id = list[random:NextInteger(1, #list)], amount = random:NextInteger(1, 3) }
	elseif r < 0.72 then
		local list = { "snowroot", "frostberry", "glowmite" }
		return { kind = "food", id = list[random:NextInteger(1, #list)], amount = random:NextInteger(3, 5) }
	end
	local list = { "flurrkin", "flurrkin", "mittlet", "mittlet", "globelin", "boreling" }
	return { kind = "creature", id = list[random:NextInteger(1, #list)], amount = 1, variant = Variants.roll(random:NextNumber(), 4) }
end

local function scheduleNext()
	task.delay(random:NextNumber(RESPAWN[1], RESPAWN[2]), function()
		ThawService:SpawnBlock()
	end)
end

local function shatter(block: Block)
	blocks[block.id] = nil
	CombatService:RemoveTarget(block.id)
	local at = block.part.Position
	Net.fireAllClients("CombatFx", "shatter", at, ICE)
	block.part:Destroy()
	local find = block.find
	if find.kind == "creature" then
		CreatureService:Spawn(find.id, CFrame.new(at + Vector3.new(0, 2, 0)), { zoneId = "everwinter", hunger = 70, variant = find.variant, force = true, wanderRadius = 18 })
	else
		for i = 1, find.amount do
			local a = i / find.amount * math.pi * 2
			ItemService:Spawn(find.id, CFrame.new(at + Vector3.new(math.cos(a) * 1.8, 1.5, math.sin(a) * 1.8)), { zoneId = "everwinter" })
		end
	end
	scheduleNext()
end

function ThawService.SpawnBlock(_self, where: Vector3?): boolean
	local spot = where
	if spot == nil then
		local free = {}
		for _, candidate in SPOTS do
			local ok = true
			for _, block in blocks do
				if (block.spot - candidate).Magnitude < MIN_GAP then
					ok = false
					break
				end
			end
			-- Не перед носом: глыба, выросшая на глазах, ломает ощущение находки.
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and (root.Position * Vector3.new(1, 0, 1) - candidate).Magnitude < 45 then
					ok = false
				end
			end
			if ok then
				table.insert(free, candidate)
			end
		end
		if #free == 0 then
			scheduleNext()
			return false
		end
		spot = free[random:NextInteger(1, #free)]
	end
	local at = spot :: Vector3
	sequence += 1
	local id = `thaw_{sequence}`
	local find = rollFind()
	local size = MeshLibrary.size("icecluster", random:NextNumber(5, 6.4))
	local part = Instance.new("Part")
	part.Name = "FrozenFind"
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = false
	part.Size = size
	part.Color = ICE
	part.Material = Enum.Material.Glass
	part.Transparency = 0.35
	part.Reflectance = 0.1
	part.CFrame = CFrame.new(at.X, MapService:GroundAt(at.X, at.Z) + size.Y / 2 - 0.4, at.Z) * CFrame.Angles(0, random:NextNumber(0, 6), 0)
	MeshLibrary.apply(part, "icecluster")
	-- Силуэт добычи просвечивает: по цвету можно угадать, что внутри.
	local color = if find.kind == "creature" then Species[find.id].color else Items[find.id].color
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Shape = Enum.PartType.Ball
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.Size = Vector3.one * (if find.kind == "creature" then 2.6 else 1.6)
	core.Material = if find.kind == "creature" then Enum.Material.SmoothPlastic else Enum.Material.Neon
	core.Color = color
	core.CFrame = part.CFrame * CFrame.new(0, -0.4, 0)
	core.Parent = part
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 1
	light.Parent = core
	part:SetAttribute("Hp", HP)
	part:SetAttribute("MaxHp", HP)
	part:SetAttribute("Thaw", find.kind)
	part.Parent = folder
	local block: Block = { id = id, spot = at, part = part, hp = HP, find = find }
	blocks[id] = block
	CombatService:AddTarget(id, {
		model = part,
		radius = 2.6,
		position = function()
			return if part.Parent then part.Position else nil
		end,
		drain = function(_player, amount)
			block.hp = math.max(block.hp - amount, 0)
			part:SetAttribute("Hp", math.ceil(block.hp))
			local k = block.hp / HP
			part.Transparency = 0.35 + (1 - k) * 0.45
			if block.hp <= 0 and blocks[id] then
				shatter(block)
			end
		end,
	})
	return true
end

function ThawService.Count(_self): number
	local n = 0
	for _ in blocks do
		n += 1
	end
	return n
end

function ThawService.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "FrozenFinds"
	folder.Parent = workspace
	for _ = 1, COUNT do
		ThawService:SpawnBlock()
	end
end

return ThawService
