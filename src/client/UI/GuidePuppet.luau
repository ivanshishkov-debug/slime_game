--!strict
--[[
	GuidePuppet — кукла гида Button: жёлтый слайм в большой шляпе исследователя, с шарфом и сумкой.
	Одна и та же кукла живёт в мире (GuideCompanionController) и в портрете диалога (ViewportFrame).

	  local puppet = GuidePuppet.new(parent, scale)
	  puppet.mood = "joy"                       -- выражение (список — MOODS), переходит плавно
	  puppet.talking = true                     -- рот открывается в такт речи
	  puppet:hop(height)                        -- подпрыгнуть на месте
	  puppet:step(cframe, dt)                   -- кадр: cframe — точка на земле, лицо по LookVector
	  puppet:destroy()

	Детали закреплены (Anchored) и двигаются напрямую — физики и коллизий нет.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Visual = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Visual")
local CreatureModels = require(Visual:WaitForChild("CreatureModels"))
local MeshLibrary = require(Visual:WaitForChild("MeshLibrary"))

local GuidePuppet = {}
GuidePuppet.__index = GuidePuppet

local INK = Color3.fromHex("2B2140")
local BODY = Color3.fromHex("FFD34D")
local BODY_DEEP = Color3.fromHex("F4A52A")
local M = Enum.Material

-- Выражение: eye — открытость, wide — размер глаз, brow — наклон, browLift — высота, mouth — форма
-- ("smile" | "open" | "flat" | "frown"), bounce — живость, hat — шляпа подскакивает, tilt — наклон головы, blush.
type Mood = { eye: number, wide: number, brow: number, browLift: number, mouth: string, bounce: number, hat: number, tilt: number, blush: number, wink: boolean? }
local MOODS: { [string]: Mood } = {
	happy = { eye = 1, wide = 1, brow = 0, browLift = 0, mouth = "smile", bounce = 1, hat = 0, tilt = 0, blush = 0.35 },
	joy = { eye = 0.35, wide = 1.1, brow = 4, browLift = 0.05, mouth = "open", bounce = 2.4, hat = 0.03, tilt = 0, blush = 0 },
	surprised = { eye = 1.15, wide = 1.3, brow = 6, browLift = 0.1, mouth = "open", bounce = 0.6, hat = 0.22, tilt = 0, blush = 0.45 },
	thinking = { eye = 0.75, wide = 1, brow = -10, browLift = 0.02, mouth = "flat", bounce = 0.6, hat = 0, tilt = 9, blush = 0.5 },
	worried = { eye = 1.05, wide = 1.12, brow = 18, browLift = 0.04, mouth = "frown", bounce = 0.5, hat = -0.03, tilt = -4, blush = 0.6 },
	proud = { eye = 0.3, wide = 1.05, brow = -4, browLift = 0.04, mouth = "smile", bounce = 0.8, hat = 0.02, tilt = -6, blush = 0 },
	sleepy = { eye = 0.22, wide = 1, brow = 10, browLift = -0.02, mouth = "flat", bounce = 0.35, hat = -0.04, tilt = 6, blush = 0.5 },
	wink = { eye = 1, wide = 1.05, brow = 3, browLift = 0.03, mouth = "smile", bounce = 1.3, hat = 0, tilt = -8, blush = 0.1, wink = true },
}

type Piece = { part: Part, mesh: SpecialMesh, offset: CFrame, scale: Vector3, role: string }
export type Puppet = typeof(setmetatable(
	{} :: {
		model: Model,
		root: Part,
		pieces: { Piece },
		size: number,
		mood: string,
		talking: boolean,
		current: { [string]: number },
		time: number,
		blinkAt: number,
		hopAt: number,
		hopHeight: number,
		squash: number,
		lastY: number,
		lastYaw: number,
		lean: number,
		scale: number,
	},
	GuidePuppet
))

local W, H, D = 1, 0.86, 1 -- доли size
local CENTER_Y = 0.43

local function frontZ(x: number, y: number): number
	local k = 1 - (x / (W / 2)) ^ 2 - ((y - CENTER_Y) / (H / 2)) ^ 2
	return -(D / 2) * math.sqrt(math.max(k, 0))
end

function GuidePuppet.new(parent: Instance, size: number): Puppet
	local model = Instance.new("Model")
	model.Name = "Button"
	local pieces: { Piece } = {}
	local s = size
	local function add(name: string, role: string, dims: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?, key: string?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = role == "body" or role == "hat"
		p.Size = dims * s
		p.Color = color
		p.Material = material or M.SmoothPlastic
		p.Transparency = transparency or 0
		local mesh: SpecialMesh
		if key and MeshLibrary.has(key) then
			mesh = MeshLibrary.apply(p, key)
		else
			mesh = Instance.new("SpecialMesh")
			if key == "body" then
				mesh.MeshType = Enum.MeshType.FileMesh
				mesh.MeshId = CreatureModels.MESH_IDS.body
				mesh.Scale = p.Size / CreatureModels.MESH_UNIT
			else
				mesh.MeshType = Enum.MeshType.Sphere
			end
			mesh.Parent = p
		end
		p.Parent = model
		table.insert(pieces, { part = p, mesh = mesh, offset = CFrame.new(offset.Position * s) * offset.Rotation, scale = mesh.Scale, role = role })
		return p
	end
	local root = add("Shell", "body", Vector3.new(W, H, D), CFrame.new(0, CENTER_Y, 0), BODY, M.Glass, 0.12, "body")
	root.Reflectance = 0.06
	add("Jelly", "body", Vector3.new(0.84, 0.7, 0.84), CFrame.new(0, CENTER_Y - 0.03, 0.02), BODY_DEEP, nil, nil, "body")
	-- Лицо.
	for _, side in { -1, 1 } do
		local x, y = side * 0.17, 0.47
		local eye = CFrame.new(x, y, frontZ(x, y) + 0.02)
		local role = if side < 0 then "eyeL" else "eyeR"
		add("Eye", role, Vector3.new(0.16, 0.24, 0.1), eye, INK)
		add("Shine", role, Vector3.new(0.065, 0.07, 0.04), eye * CFrame.new(-side * 0.02, 0.06, -0.045), Color3.new(1, 1, 1), M.Neon)
		add("Shine", role, Vector3.new(0.035, 0.035, 0.03), eye * CFrame.new(side * 0.03, -0.05, -0.045), Color3.new(1, 1, 1), M.Neon)
		local by = 0.63
		add("Brow", if side < 0 then "browL" else "browR", Vector3.new(0.15, 0.035, 0.05), CFrame.new(x, by, frontZ(x, by) - 0.005), Color3.fromHex("8A5A1E"))
		local cx, cy = side * 0.3, 0.35
		add("Blush", "blush", Vector3.new(0.13, 0.07, 0.04), CFrame.new(cx, cy, frontZ(cx, cy) + 0.01), Color3.fromHex("FF8F7A"))
		add("Foot", if side < 0 then "footL" else "footR", Vector3.new(0.24, 0.12, 0.28), CFrame.new(side * 0.22, 0.05, -0.16), BODY_DEEP)
	end
	for i = -1, 1 do
		local mx, my = i * 0.045, 0.335
		add("Mouth", `mouth{i + 2}`, Vector3.new(0.065, 0.035, 0.05), CFrame.new(mx, my, frontZ(mx, my) + 0.01), INK)
	end
	add("MouthOpen", "mouthOpen", Vector3.new(0.13, 0.12, 0.06), CFrame.new(0, 0.32, frontZ(0, 0.32) + 0.012), Color3.fromHex("7A2B3A"))
	add("Tongue", "mouthOpen", Vector3.new(0.08, 0.05, 0.04), CFrame.new(0, 0.285, frontZ(0, 0.285) - 0.008), Color3.fromHex("FF7F8C"))
	add("Gloss", "body", Vector3.new(0.15, 0.07, 0.05), CFrame.new(-0.24, 0.66, frontZ(-0.24, 0.66) + 0.02) * CFrame.Angles(math.rad(-30), 0, math.rad(22)), Color3.new(1, 1, 1), nil, 0.35)
	-- Шляпа великовата — главное в силуэте. Лента и пуговица, в честь которой имя.
	add("Hat", "hat", Vector3.new(1.16, 0.46, 1.16), CFrame.new(0, 0.97, 0.05), Color3.fromHex("A8703C"), M.Fabric, nil, "hat")
	add("Band", "hat", Vector3.new(0.64, 0.11, 0.64), CFrame.new(0, 0.92, 0.05), Color3.fromHex("D94F45"), M.Fabric)
	add("Badge", "hat", Vector3.new(0.2, 0.2, 0.06), CFrame.new(0, 0.95, -0.28), Color3.fromHex("8FE3FF"))
	for _, hole in { Vector2.new(-0.03, 0.03), Vector2.new(0.03, 0.03), Vector2.new(-0.03, -0.03), Vector2.new(0.03, -0.03) } do
		add("Hole", "hat", Vector3.new(0.032, 0.032, 0.03), CFrame.new(hole.X, 0.95 + hole.Y, -0.31), INK)
	end
	add("Leaf", "hat", Vector3.new(0.08, 0.34, 0.16), CFrame.new(0.3, 1.1, 0.1) * CFrame.Angles(math.rad(20), 0, math.rad(-32)), Color3.fromHex("7CCB5A"))
	-- Шарф: кольцо и развевающийся хвост.
	add("Scarf", "body", Vector3.new(0.96, 0.16, 0.96), CFrame.new(0, 0.2, 0), Color3.fromHex("4FB6C9"), M.Fabric)
	add("ScarfTail", "tail1", Vector3.new(0.18, 0.1, 0.34), CFrame.new(0.24, 0.22, 0.5), Color3.fromHex("4FB6C9"), M.Fabric)
	add("ScarfTail", "tail2", Vector3.new(0.16, 0.09, 0.3), CFrame.new(0.27, 0.2, 0.74), Color3.fromHex("3FA0B4"), M.Fabric)
	model.PrimaryPart = root
	model.Parent = parent
	return (setmetatable({
		model = model,
		root = root,
		pieces = pieces,
		size = size,
		mood = "happy",
		talking = false,
		current = { eye = 1, wide = 1, brow = 0, browLift = 0, bounce = 1, hat = 0, tilt = 0, blush = 0.35, open = 0 },
		time = math.random() * 10,
		blinkAt = os.clock() + 2,
		hopAt = -10,
		hopHeight = 0,
		squash = 0,
		lastY = 0,
		lastYaw = 0,
		lean = 0,
		scale = 1,
	}, GuidePuppet) :: any) :: Puppet
end

local HOP_TIME = 0.42
function GuidePuppet.hop(self: Puppet, height: number)
	if os.clock() - self.hopAt > HOP_TIME then
		self.hopAt = os.clock()
		self.hopHeight = height
	end
end

function GuidePuppet.isHopping(self: Puppet): boolean
	return os.clock() - self.hopAt < HOP_TIME
end

function GuidePuppet.step(self: Puppet, frame: CFrame, dt: number)
	local now = os.clock()
	self.time += dt
	local t = self.time
	local s = self.size
	local mood = MOODS[self.mood] or MOODS.happy
	local c = self.current
	local alpha = math.min(1, dt * 12)
	for _, key in { "eye", "wide", "brow", "browLift", "bounce", "hat", "tilt", "blush" } do
		c[key] += ((mood :: any)[key] - c[key]) * alpha
	end
	-- Рот: открыт, когда говорит (в такт) или удивлён.
	local speaking = if self.talking then 0.5 + 0.5 * math.sin(t * 19) * math.sin(t * 7.3) else 0
	local open = if self.talking then speaking elseif mood.mouth == "open" then 1 else 0
	c.open += (open - c.open) * math.min(1, dt * 22)

	-- Прыжок: приседание, дуга, шлепок.
	local up, stretch = 0, 0
	local e = now - self.hopAt
	if e < HOP_TIME then
		local k = e / HOP_TIME
		up = math.sin(k * math.pi) * self.hopHeight
		stretch = math.cos(k * math.pi) * 0.22
	elseif e < HOP_TIME + 0.6 then
		local w = e - HOP_TIME
		stretch = -0.24 * math.exp(-w * 7) * math.cos(w * 22)
	end
	local breath = math.sin(t * 2.4) * 0.025 + math.sin(t * 8) * 0.012 * c.bounce
	local tall = 1 + breath + stretch + (if self.talking then math.sin(t * 15) * 0.02 else 0)
	local wideBody = 1 - (tall - 1) * 0.55
	local _, yaw = frame:ToOrientation()
	local turn = math.clamp((yaw - self.lastYaw + math.pi) % (math.pi * 2) - math.pi, -0.6, 0.6)
	self.lastYaw = yaw
	self.lean += (math.clamp(turn * 4, -0.3, 0.3) - self.lean) * math.min(1, dt * 8)
	local sway = math.rad(c.tilt) + math.sin(t * 2.1) * 0.03 * c.bounce + self.lean
	local g = self.scale
	local base = frame * CFrame.new(0, up, 0) * CFrame.Angles(0, 0, sway)

	local blink = 1
	if now >= self.blinkAt then
		local k = (now - self.blinkAt) / 0.15
		if k >= 1 then
			self.blinkAt = now + 1.8 + math.random() * 3
		else
			blink = math.abs(k * 2 - 1)
		end
	end
	local airHat = math.max(0, stretch) * -0.2 + up / s * 0.1 + c.hat
	local parts, frames = table.create(#self.pieces), table.create(#self.pieces)
	for index, piece in self.pieces do
		local p = piece.offset.Position
		local position = Vector3.new(p.X * wideBody, p.Y * tall, p.Z * wideBody)
		local rotation = piece.offset.Rotation
		local scale = piece.scale
		local role = piece.role
		if role == "body" then
			scale *= Vector3.new(wideBody, tall, wideBody)
		elseif role == "eyeL" or role == "eyeR" then
			local shut = if mood.wink and role == "eyeR" then 0.14 else math.max(c.eye * blink, 0.1)
			scale *= Vector3.new(c.wide, c.wide * shut, 1)
		elseif role == "browL" or role == "browR" then
			local side = if role == "browL" then 1 else -1
			position += Vector3.new(0, (c.browLift + (c.wide - 1) * 0.12) * s, 0)
			rotation *= CFrame.Angles(0, 0, math.rad(c.brow * side))
		elseif role == "blush" then
			piece.part.Transparency = c.blush
		elseif role == "mouthOpen" then
			scale *= Vector3.new(0.6 + 0.4 * c.open, math.max(c.open, 0.02), 1)
			piece.part.Transparency = if c.open > 0.12 then 0 else 1
		elseif string.sub(role, 1, 5) == "mouth" then
			local i = tonumber(string.sub(role, 6)) :: number - 2
			piece.part.Transparency = if c.open > 0.12 then 1 else 0
			local curve = if mood.mouth == "frown" then -1 elseif mood.mouth == "flat" then 0 else 1
			position += Vector3.new(0, (math.abs(i) * 0.02 * curve) * s, 0)
			rotation *= CFrame.Angles(0, 0, math.rad(i * -24 * curve))
		elseif role == "hat" then
			position += Vector3.new(0, (tall - 1) * -0.1 * s + airHat * s, 0)
			rotation = CFrame.Angles(math.sin(t * 2.4) * 0.02, 0, -self.lean * 0.8 + c.hat * 0.5) * rotation
		elseif role == "tail1" or role == "tail2" then
			local k = if role == "tail1" then 1 else 1.9
			local wave = math.sin(t * 5 - k) * 0.16 * k * (0.5 + c.bounce * 0.4)
			position += Vector3.new(wave * 0.3 * s, (wave * 0.25 + up / s * 0.12) * s, 0)
			rotation *= CFrame.Angles(wave, wave * 0.6, 0)
		elseif role == "footL" or role == "footR" then
			local lift = if up > 0.05 then 0.04 else math.max(0, math.sin(t * 8 + (if role == "footL" then 0 else math.pi))) * 0.012 * c.bounce
			position += Vector3.new(0, lift * s, 0)
		end
		piece.mesh.Scale = scale * g
		parts[index] = piece.part
		frames[index] = base * CFrame.new(position * g) * rotation
	end
	if self.model:IsDescendantOf(workspace) then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	else
		for index, part in parts do
			part.CFrame = frames[index]
		end
	end
end

function GuidePuppet.destroy(self: Puppet)
	self.model:Destroy()
end

return GuidePuppet
