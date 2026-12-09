--!strict
--[[
	AmbientLifeController — мелкая жизнь вокруг игрока (только на клиенте, без физики):
	  • Mossmeadow днём — бабочки (машут крыльями, петляют над травой) и пух одуванчиков по ветру;
	  • Mossmeadow ночью — светлячки, мигают над землёй;
	  • Gloomwood — светящиеся споры медленно поднимаются вверх;
	  • Ember Reach — искры взлетают от земли и гаснут.
	Набор зависит от зоны (AmbienceController:GetZone()) и времени суток (Lighting.ClockTime).
	Частицы — простые части в Workspace.AmbientLife; двигаются через BulkMoveTo, держатся в SPAWN_MAX от игрока.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AmbienceController = require(script.Parent.AmbienceController)

local SPAWN_MIN, SPAWN_MAX = 10, 55
local DESPAWN_DISTANCE = 90
local CHECK_INTERVAL = 1
local WIND = Vector3.new(1, 0, 0.35).Unit
local HIDDEN = CFrame.new(0, -500, 0)

type Kind = "butterfly" | "pollen" | "firefly" | "spore" | "ember"
type Mote = {
	kind: Kind,
	parts: { BasePart },
	home: Vector3,
	age: number,
	life: number,
	phase: number,
	alive: boolean,
	heading: Vector3,
	last: Vector3,
}

local COUNTS: { [Kind]: number } = { butterfly = 10, pollen = 22, firefly = 34, spore = 30, ember = 40 }
local BUTTERFLY_COLORS = {
	Color3.fromHex("FF86BD"),
	Color3.fromHex("FFC93C"),
	Color3.fromHex("5DB2FF"),
	Color3.fromHex("A98BFF"),
	Color3.fromHex("FF9248"),
	Color3.fromHex("FFFFFF"),
}
local SPORE_COLORS = { Color3.fromHex("7DF9FF"), Color3.fromHex("FF7DE9"), Color3.fromHex("C9A6FF") }

local AmbientLifeController = {
	Name = "AmbientLifeController",
}

local player = Players.LocalPlayer
local folder: Folder
local motes: { Mote } = {}
local active: { [Kind]: boolean } = {}
local random = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }

local function newPart(size: Vector3, color: Color3, neon: boolean, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.CFrame = HIDDEN
	p.Parent = folder
	return p
end

local function makeMote(kind: Kind): Mote
	local parts: { BasePart } = {}
	if kind == "butterfly" then
		local color = BUTTERFLY_COLORS[random:NextInteger(1, #BUTTERFLY_COLORS)]
		table.insert(parts, newPart(Vector3.new(0.7, 0.05, 0.55), color, false))
		table.insert(parts, newPart(Vector3.new(0.7, 0.05, 0.55), color, false))
		table.insert(parts, newPart(Vector3.new(0.12, 0.12, 0.5), Color3.fromHex("3B2A4D"), false))
	elseif kind == "pollen" then
		table.insert(parts, newPart(Vector3.one * 0.22, Color3.fromHex("FFFDF2"), false, Enum.PartType.Ball))
	elseif kind == "firefly" then
		table.insert(parts, newPart(Vector3.one * 0.28, Color3.fromHex("E8FF6A"), true, Enum.PartType.Ball))
	elseif kind == "spore" then
		table.insert(parts, newPart(Vector3.one * 0.32, SPORE_COLORS[random:NextInteger(1, #SPORE_COLORS)], true, Enum.PartType.Ball))
	else
		table.insert(parts, newPart(Vector3.one * 0.22, Color3.fromHex("FF8A3D"), true, Enum.PartType.Ball))
	end
	return {
		kind = kind,
		parts = parts,
		home = Vector3.zero,
		age = 0,
		life = 0,
		phase = random:NextNumber(0, 100),
		alive = false,
		heading = Vector3.xAxis,
		last = Vector3.zero,
	}
end

local function groundAt(x: number, z: number): number?
	local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -420, 0), rayParams)
	if hit == nil or hit.Material == Enum.Material.Water then
		return nil
	end
	return hit.Position.Y
end

local LIFE: { [Kind]: NumberRange } = {
	butterfly = NumberRange.new(14, 24),
	pollen = NumberRange.new(7, 11),
	firefly = NumberRange.new(16, 28),
	spore = NumberRange.new(10, 16),
	ember = NumberRange.new(2.5, 4.5),
}
local HEIGHT: { [Kind]: NumberRange } = {
	butterfly = NumberRange.new(1.4, 3.5),
	pollen = NumberRange.new(1, 4),
	firefly = NumberRange.new(0.8, 3.5),
	spore = NumberRange.new(0.3, 2),
	ember = NumberRange.new(0.2, 0.6),
}

local function spawn(mote: Mote, center: Vector3): boolean
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = random:NextNumber(SPAWN_MIN, SPAWN_MAX)
	local x, z = center.X + math.cos(angle) * distance, center.Z + math.sin(angle) * distance
	local ground = groundAt(x, z)
	if ground == nil then
		return false
	end
	local height, life = HEIGHT[mote.kind], LIFE[mote.kind]
	mote.home = Vector3.new(x, ground + random:NextNumber(height.Min, height.Max), z)
	mote.age = 0
	mote.life = random:NextNumber(life.Min, life.Max)
	mote.alive = true
	mote.last = mote.home
	return true
end

local function hide(mote: Mote)
	mote.alive = false
	for _, part in mote.parts do
		part.CFrame = HIDDEN
	end
end

-- Плавное появление и исчезание по возрасту: 0..1.
local function fade(mote: Mote, edge: number): number
	return math.clamp(math.min(mote.age / edge, (mote.life - mote.age) / edge), 0, 1)
end

local function refreshActive()
	local zone = AmbienceController:GetZone()
	local clock = Lighting.ClockTime
	local night = clock >= 18.5 or clock < 6
	active.butterfly = zone == "meadow" and not night
	active.pollen = zone == "meadow" and not night
	active.firefly = (zone == "meadow" or zone == "gloomwood") and night
	active.spore = zone == "gloomwood"
	active.ember = zone == "ember"
end

local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function update(dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local center = root.Position
	local now = os.clock()
	table.clear(parts)
	table.clear(frames)
	local n = 0

	for _, mote in motes do
		if not mote.alive then
			if active[mote.kind] and random:NextNumber() < dt * 2 then
				spawn(mote, center)
			end
			continue
		end
		mote.age += dt
		local far = (Vector3.new(mote.home.X - center.X, 0, mote.home.Z - center.Z)).Magnitude > DESPAWN_DISTANCE
		if mote.age >= mote.life or far or not active[mote.kind] then
			hide(mote)
			continue
		end
		local t, ph = mote.age, mote.phase
		local kind = mote.kind
		if kind == "butterfly" then
			local position = mote.home
				+ Vector3.new(
					math.sin(t * 0.55 + ph) * 5 + math.sin(t * 1.7 + ph * 2) * 1.2,
					math.sin(t * 1.3 + ph) * 0.7 + math.abs(math.sin(t * 3.1)) * 0.3,
					math.cos(t * 0.47 + ph) * 5 + math.cos(t * 1.3 + ph) * 1.2
				)
			local velocity = position - mote.last
			if velocity.Magnitude > 1e-3 then
				mote.heading = mote.heading:Lerp(Vector3.new(velocity.X, 0, velocity.Z).Unit, 0.15)
			end
			mote.last = position
			local look = if mote.heading.Magnitude > 1e-3 then mote.heading.Unit else Vector3.xAxis
			local base = CFrame.lookAt(position, position + look)
			local flap = math.sin(now * 16 + ph) * 0.95
			n += 1
			parts[n], frames[n] = mote.parts[1], base * CFrame.Angles(0, 0, flap) * CFrame.new(-0.36, 0, 0)
			n += 1
			parts[n], frames[n] = mote.parts[2], base * CFrame.Angles(0, 0, -flap) * CFrame.new(0.36, 0, 0)
			n += 1
			parts[n], frames[n] = mote.parts[3], base
		elseif kind == "pollen" then
			local position = mote.home + WIND * t * 1.8 + Vector3.new(math.sin(t * 1.3 + ph) * 0.6, math.sin(t * 0.9 + ph) * 0.5 + t * 0.12, math.cos(t * 1.1 + ph) * 0.6)
			mote.parts[1].Transparency = 1 - fade(mote, 1.5) * 0.85
			n += 1
			parts[n], frames[n] = mote.parts[1], CFrame.new(position)
		elseif kind == "firefly" then
			local position = mote.home + Vector3.new(math.sin(t * 0.5 + ph) * 2.5, math.sin(t * 0.8 + ph) * 1, math.cos(t * 0.43 + ph) * 2.5)
			local glow = math.max(0, math.sin(t * 1.9 + ph)) ^ 2
			mote.parts[1].Transparency = 1 - glow * fade(mote, 2) * 0.95
			n += 1
			parts[n], frames[n] = mote.parts[1], CFrame.new(position)
		elseif kind == "spore" then
			local position = mote.home + Vector3.new(math.sin(t * 0.6 + ph) * 0.9, t * 0.55, math.cos(t * 0.5 + ph) * 0.9)
			mote.parts[1].Transparency = 1 - fade(mote, 2.5) * 0.8
			n += 1
			parts[n], frames[n] = mote.parts[1], CFrame.new(position)
		else -- ember
			local position = mote.home + Vector3.new(math.sin(t * 2.4 + ph) * 0.5, t * 2.4 + t * t * 0.3, math.cos(t * 2 + ph) * 0.5)
			local k = mote.age / mote.life
			local part = mote.parts[1]
			part.Transparency = 1 - fade(mote, 0.6) * 0.9
			part.Color = Color3.fromHex("FFC46B"):Lerp(Color3.fromHex("C23A1E"), k)
			n += 1
			parts[n], frames[n] = part, CFrame.new(position)
		end
	end
	if n > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function AmbientLifeController.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "AmbientLife"
	folder.Parent = workspace
	for kind, count in COUNTS do
		for _ = 1, count do
			table.insert(motes, makeMote(kind))
		end
	end
	refreshActive()
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			refreshActive()
		end
	end)
	RunService.RenderStepped:Connect(update)
end

return AmbientLifeController
