--!strict
--[[
	BackpackController — рюкзак на спине каждого персонажа и живые слаймы внутри (только клиент).
	Источник — атрибуты персонажа Backpack и BackpackView (BackpackService), то есть настоящая сумка.
	  • поймал — слайм влетает в рюкзак и подпрыгивает; выпустил — сжимается и исчезает;
	  • слаймы дышат, моргают, выглядывают, плавают, ездят в трубках, спят или летают по кругу (motion скина);
	  • при прыжке и беге игрока их качает по инерции.
	Модели приварены к спине (физика двигает их сама), анимируется только C0 корня слайма и масштаб тела.
	Чужие рюкзаки — ближе OTHERS_RADIUS; на Low у чужих виден только сам рюкзак.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bubbles = require(Shared:WaitForChild("Logic"):WaitForChild("Bubbles"))
local Species = require(Shared:WaitForChild("Config"):WaitForChild("Species"))
local BackpackModels = require(Shared:WaitForChild("Visual"):WaitForChild("BackpackModels"))
local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local OTHERS_RADIUS = 90
local POP_TIME = 0.35

type Rider = {
	key: string,
	model: Model,
	weld: Weld,
	slot: Attachment,
	shell: SpecialMesh?,
	shellScale: Vector3,
	jelly: SpecialMesh?,
	jellyScale: Vector3,
	eyes: { { mesh: SpecialMesh, scale: Vector3 } },
	phase: number,
	born: number,
	leaving: number?,
	blinkAt: number,
}
type Pack = { character: Model, id: string, view: string, model: Model, torso: BasePart, riders: { Rider }, slots: { Attachment }, sway: Vector3, velocity: Vector3 }

local BackpackController = {
	Name = "BackpackController",
}

local player = Players.LocalPlayer
local packs: { [Player]: Pack } = {}
local folder: Folder
local random = Random.new()

local function removePack(owner: Player)
	local pack = packs[owner]
	if pack then
		for _, rider in pack.riders do
			rider.model:Destroy()
		end
		pack.model:Destroy()
		packs[owner] = nil
	end
end

local function meshOf(model: Model, name: string): SpecialMesh?
	local part = model:FindFirstChild(name)
	return part and part:FindFirstChildOfClass("SpecialMesh")
end

local function addRider(pack: Pack, key: string, speciesId: string, variant: string?, slot: Attachment, fresh: boolean): Rider
	local model = BackpackModels.slime(speciesId, variant, slot:GetAttribute("Size") :: number)
	local root = model.PrimaryPart :: BasePart
	local rig = pack.model.PrimaryPart :: BasePart
	model:PivotTo(rig.CFrame * CFrame.new(slot.Position))
	local weld = Instance.new("Weld")
	weld.Part0 = rig
	weld.Part1 = root
	weld.C0 = CFrame.new(slot.Position)
	weld.Parent = root
	local eyes = {}
	for _, part in model:GetChildren() do
		if part.Name == "Eye" or part.Name == "Shine" then
			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh then
				table.insert(eyes, { mesh = mesh, scale = mesh.Scale })
			end
		end
	end
	local shell, jelly = meshOf(model, "Shell"), meshOf(model, "Jelly")
	model.Parent = folder
	return {
		key = key,
		model = model,
		weld = weld,
		slot = slot,
		shell = shell,
		shellScale = if shell then shell.Scale else Vector3.one,
		jelly = jelly,
		jellyScale = if jelly then jelly.Scale else Vector3.one,
		eyes = eyes,
		phase = random:NextNumber(0, 6),
		born = if fresh then os.clock() else os.clock() - 10,
		leaving = nil,
		blinkAt = os.clock() + random:NextNumber(1, 4),
	}
end

-- Слаймы в рюкзаке = последние в сумке. Кто остался на своём месте — сидит дальше, новые влетают, лишние уходят.
local function refill(owner: Player, pack: Pack, encoded: string, first: boolean)
	pack.view = encoded
	local wanted: { { key: string, speciesId: string, variant: string? } } = {}
	if owner == player or ClientSettings.graphicsLevel() ~= "Low" then
		for _, entry in Bubbles.decode(encoded) do
			local e = entry :: any
			if e.kind == "creature" and Species[e.speciesId] and #wanted < #pack.slots then
				table.insert(wanted, { key = `{e.speciesId}:{e.variant or ""}`, speciesId = e.speciesId, variant = e.variant })
			end
		end
	end
	local kept: { [Rider]: boolean } = {}
	local nextRiders: { Rider } = {}
	local arrived = false
	for index, want in wanted do
		local slot = pack.slots[index]
		local match: Rider? = nil
		for _, rider in pack.riders do
			if rider.leaving == nil and not kept[rider] and rider.key == want.key and rider.slot == slot then
				match = rider
				break
			end
		end
		if match then
			kept[match] = true
			table.insert(nextRiders, match)
		else
			arrived = true
			table.insert(nextRiders, addRider(pack, want.key, want.speciesId, want.variant, slot, not first))
		end
	end
	for _, rider in pack.riders do
		if not kept[rider] then
			rider.leaving = rider.leaving or os.clock()
			table.insert(nextRiders, rider)
		end
	end
	pack.riders = nextRiders
	if arrived and not first and owner == player then
		AudioManager.play("capture_pop", pack.torso, 1.25)
	end
end

local function buildPack(owner: Player, character: Model, torso: BasePart)
	removePack(owner)
	local id = character:GetAttribute("Backpack") :: string
	local model = BackpackModels.build(id)
	local rig = model.PrimaryPart :: BasePart
	local offset = CFrame.new(0, 0.05, torso.Size.Z / 2)
	model:PivotTo(torso.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = rig
	weld.C0 = offset
	weld.Parent = rig
	model.Parent = folder
	local pack: Pack = {
		character = character,
		id = id,
		view = "",
		model = model,
		torso = torso,
		riders = {},
		slots = BackpackModels.slots(model),
		sway = Vector3.zero,
		velocity = torso.AssemblyLinearVelocity,
	}
	packs[owner] = pack
	refill(owner, pack, (character:GetAttribute("BackpackView") :: string?) or "", true)
end

local function place(pack: Pack, rider: Rider, index: number, now: number): CFrame
	local motion = rider.slot:GetAttribute("Motion")
	local at = rider.slot.Position
	local size = rider.slot:GetAttribute("Size") :: number
	local t = now + rider.phase
	local sway = pack.sway
	if motion == "orbit" then
		local a = now * 0.7 + index / math.max(#pack.riders, 1) * math.pi * 2
		return CFrame.new(at) * CFrame.new(math.cos(a) * 1.15, math.sin(a) * 1.02, math.sin(a) * 0.35) * CFrame.Angles(math.sin(t) * 0.2, 0, math.sin(t * 0.8) * 0.35)
	elseif motion == "tube" then
		return CFrame.new(at + Vector3.new(0, math.sin(t * 0.9) * 0.62 + sway.Y * 0.3, 0)) * CFrame.Angles(0, math.sin(t * 0.5) * 0.7, 0)
	elseif motion == "float" then
		return CFrame.new(at + Vector3.new(math.sin(t * 0.7) * 0.12 + sway.X * 0.25, math.sin(t * 1.1) * 0.14 + sway.Y * 0.25, math.cos(t * 0.6) * 0.05))
			* CFrame.Angles(math.sin(t * 0.9) * 0.16, math.sin(t * 0.4) * 0.5, math.cos(t * 0.7) * 0.2)
	elseif motion == "peek" then
		-- Прячутся в корзину и снова выглядывают.
		local peek = math.sin(t * 0.8)
		local down = if peek < -0.75 then (peek + 0.75) * 1.4 else 0
		return CFrame.new(at + Vector3.new(0, down + math.sin(t * 2.4) * 0.03 + sway.Y * 0.2, 0)) * CFrame.Angles(0, math.sin(t * 0.6) * 0.7, sway.X * 0.4)
	elseif motion == "nap" then
		return CFrame.new(at + Vector3.new(0, math.sin(t * 1.1) * 0.03, 0)) * CFrame.Angles(0, math.sin(rider.phase) * 0.8, math.sin(rider.phase * 2) * 0.12)
	end
	-- sit: иногда поворачивается посмотреть по сторонам.
	local look = math.clamp(math.sin(t * 0.45) * 2.2, -1, 1) * 0.5
	return CFrame.new(at + Vector3.new(0, sway.Y * size * 0.2, 0)) * CFrame.Angles(0, look, sway.X * 0.3)
end

local function animate(pack: Pack, dt: number, now: number)
	-- Инерция: разница скоростей персонажа раскачивает пассажиров и затухает.
	local velocity = pack.torso.AssemblyLinearVelocity
	local jolt = pack.torso.CFrame:VectorToObjectSpace(velocity - pack.velocity)
	pack.velocity = velocity
	local sway = (pack.sway - Vector3.new(math.clamp(jolt.X, -20, 20), math.clamp(jolt.Y, -20, 20), 0) * 0.03) * math.max(0, 1 - dt * 5)
	pack.sway = Vector3.new(math.clamp(sway.X, -1, 1), math.clamp(sway.Y, -1, 1), 0)
	for index = #pack.riders, 1, -1 do
		local rider = pack.riders[index]
		local grow = math.clamp((now - rider.born) / POP_TIME, 0, 1)
		if rider.leaving then
			grow = 1 - math.clamp((now - rider.leaving) / 0.2, 0, 1)
			if grow <= 0 then
				rider.model:Destroy()
				table.remove(pack.riders, index)
				continue
			end
		end
		local cf = place(pack, rider, index, now)
		if grow < 1 then
			-- Влетает снаружи и «плюхается» на место; уходя — вылетает обратно.
			cf = CFrame.new(0, (1 - grow) * 1.4, (1 - grow) * 2) * cf
		end
		rider.weld.C0 = cf
		local asleep = rider.slot:GetAttribute("Motion") == "nap"
		local breath = math.sin((now + rider.phase) * (if asleep then 1.3 else 2.4)) * (if asleep then 0.08 else 0.045)
		local settle = now - rider.born
		if settle < 1.2 then
			breath += math.exp(-settle * 4) * math.sin(settle * 20) * 0.3
		end
		breath += math.clamp(pack.sway.Y, -0.5, 0.5) * 0.35
		local scale = Vector3.new(1 - breath * 0.5, 1 + breath, 1 - breath * 0.5)
		if rider.shell then
			rider.shell.Scale = rider.shellScale * scale
		end
		if rider.jelly then
			rider.jelly.Scale = rider.jellyScale * scale
		end
		local closed = asleep
		if not asleep and now >= rider.blinkAt then
			closed = true
			if now > rider.blinkAt + 0.13 then
				rider.blinkAt = now + random:NextNumber(2, 5)
			end
		end
		for _, eye in rider.eyes do
			eye.mesh.Scale = if closed then eye.scale * Vector3.new(1, 0.14, 1) else eye.scale
		end
	end
end

local function torsoOf(character: Model): BasePart?
	return (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
end

local checkAt = 0
local function update(dt: number)
	local now = os.clock()
	if now >= checkAt then
		checkAt = now + 0.15
		local eye = workspace.CurrentCamera.CFrame.Position
		for _, owner in Players:GetPlayers() do
			local character = owner.Character
			local torso = character and torsoOf(character)
			local id = character and character:GetAttribute("Backpack")
			if character == nil or torso == nil or type(id) ~= "string" or character.Parent == nil or (owner ~= player and (torso.Position - eye).Magnitude > OTHERS_RADIUS) then
				removePack(owner)
				continue
			end
			local pack = packs[owner]
			if pack == nil or pack.character ~= character or pack.id ~= id or pack.torso ~= torso then
				buildPack(owner, character, torso)
			else
				local view = (character:GetAttribute("BackpackView") :: string?) or ""
				if view ~= pack.view then
					refill(owner, pack, view, false)
				end
			end
		end
		for owner in table.clone(packs) do
			if owner.Parent == nil then
				removePack(owner)
			end
		end
	end
	for _, pack in packs do
		if pack.torso.Parent then
			animate(pack, dt, now)
		end
	end
end

function BackpackController.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "Backpacks"
	folder.Parent = workspace
	RunService.Heartbeat:Connect(update)
end

return BackpackController
