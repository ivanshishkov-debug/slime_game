--!strict
--[[
	CreatureVisualController — процедурная анимация существ на клиенте (ADR-004):
	squash & stretch по вертикальной скорости + «дыхание» в покое. Только для существ ближе VISUAL_RADIUS.
	Физика (шар Body) не меняется: клиент масштабирует SpecialMesh видимого эллипсоида Shell (или свою, если её нет).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Tags = require(Shared:WaitForChild("Tags"))
local Species = require(Shared:WaitForChild("Config"):WaitForChild("Species"))
local Rarity = require(Shared:WaitForChild("Config"):WaitForChild("Rarity"))
local ImageAtlas = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ImageAtlas"))
local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))

local VOICE_RADIUS = 60
local MOOD_VOICE: { [string]: string } = { scared = "scared", happy = "happy", eat = "eat", curious = "idle", sleep = "sleep", hungry = "idle" }

local RADIUS = Gameplay.Creature.VISUAL_RADIUS
local STRETCH_SCALE = 1 / 60 -- растяжение на единицу вертикальной скорости
local MAX_STRETCH = 0.3
local BREATH_AMPLITUDE = 0.04
local BREATH_SPEED = 2.2
local SMOOTHING = 12

-- Настроение (атрибут Mood от CreatureAI, Logic/Mood): значок над головой, глаза, «дыхание».
local MOOD_ICONS: { [string]: { text: string, color: Color3, art: string? } } = {
	scared = { text = "!", color = Color3.fromHex("FF5A5A") },
	curious = { text = "?", color = Color3.fromHex("FFE27A") },
	happy = { text = "", art = "st_donate_small", color = Color3.fromHex("FF7FB6") }, -- нарисованное сердечко: символа в шрифте нет
	eat = { text = "nom", color = Color3.fromHex("FFD08A") },
	sleep = { text = "z Z", color = Color3.fromHex("BFD4FF") },
	hungry = { text = "...", color = Color3.fromHex("FFFFFF") },
}
local ICON_DISTANCE = 70
local DUST_DISTANCE = 60

type Tracked = { body: BasePart, mesh: SpecialMesh, base: Vector3, owned: boolean, stretch: number, phase: number, eyes: { SpecialMesh }, nextBlink: number, rainbow: { BasePart }?, wobble: number, lastVy: number, icon: BillboardGui?, iconLabel: TextLabel?, iconMood: string?, voicedMood: string?, nextIdleVoice: number }

local CreatureVisualController = {
	Name = "CreatureVisualController",
}

local tracked: { [Model]: Tracked } = {}
local player = Players.LocalPlayer

local function track(instance: Instance)
	if not instance:IsA("Model") or tracked[instance] then
		return
	end
	local body = instance:FindFirstChild("Shell") or instance:FindFirstChild("Body")
	if body == nil or not body:IsA("BasePart") then
		return
	end
	-- Shell приходит с сервера со своей SpecialMesh (эллипсоид) — сжимаем её; иначе создаём свою.
	local existing = body:FindFirstChildOfClass("SpecialMesh")
	local mesh = existing or Instance.new("SpecialMesh")
	if existing == nil then
		mesh.Name = "SquashMesh"
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = body
	end
	local eyes = {}
	for _, child in instance:GetChildren() do
		if child.Name == "Eye" or child.Name == "Shine" then
			local eyeMesh = child:FindFirstChildOfClass("SpecialMesh")
			if eyeMesh then
				table.insert(eyes, eyeMesh)
			end
		end
	end
	local rainbow: { BasePart }? = nil
	if instance:GetAttribute("Variant") == "rainbow" then
		rainbow = { body }
		local jelly = instance:FindFirstChild("Jelly")
		if jelly and jelly:IsA("BasePart") then
			table.insert(rainbow, jelly)
		end
	end
	-- Аура редкости в мире: Legendary — тёплое свечение; Mythic — свечение и искры цвета редкости.
	local speciesDef = Species[instance:GetAttribute("SpeciesId") :: string]
	local tier = if speciesDef then Rarity.get(speciesDef.rarity).order else 1
	if tier >= 5 and body:FindFirstChild("RarityAura") == nil then
		local rarityDef = Rarity.get((speciesDef :: any).rarity)
		local light = Instance.new("PointLight")
		light.Name = "RarityAura"
		light.Color = rarityDef.glow
		light.Range = if tier >= 6 then 14 else 9
		light.Brightness = if tier >= 6 then 1.6 else 1
		light.Parent = body
		if tier >= 6 and ClientSettings.particleScale() > 0 then
			local sparks = Instance.new("ParticleEmitter")
			sparks.Name = "RarityAura"
			sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sparks.Color = ColorSequence.new(rarityDef.color, rarityDef.glow)
			sparks.LightEmission = 1
			sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
			sparks.Transparency = NumberSequence.new(0.2, 1)
			sparks.Lifetime = NumberRange.new(1, 1.8)
			sparks.Rate = 8 * ClientSettings.particleScale()
			sparks.Speed = NumberRange.new(1, 2.5)
			sparks.SpreadAngle = Vector2.new(180, 180)
			sparks.Parent = body
		end
	end
	tracked[instance] = {
		rainbow = rainbow,
		body = body,
		mesh = mesh,
		base = mesh.Scale,
		owned = existing == nil,
		stretch = 0,
		phase = math.random() * math.pi * 2,
		eyes = eyes,
		nextBlink = os.clock() + math.random() * 4,
		wobble = 0,
		lastVy = 0,
		nextIdleVoice = os.clock() + 4 + math.random() * 10,
	}
end

-- Пыль при приземлении: один общий ParticleEmitter, переносится в точку и выпускает облачко.
local dustSource: Part? = nil
local dustEmitter: ParticleEmitter? = nil
local function dust(position: Vector3, strength: number)
	if dustSource == nil then
		local source = Instance.new("Part")
		source.Name = "CreatureDust"
		source.Anchored = true
		source.CanCollide = false
		source.CanQuery = false
		source.CanTouch = false
		source.Transparency = 1
		source.Size = Vector3.new(1.5, 0.2, 1.5)
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Rate = 0
		e.Color = ColorSequence.new(Color3.fromHex("EADBC0"))
		e.LightInfluence = 0.8
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.6) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.45, 0.75)
		e.Speed = NumberRange.new(2.5, 4.5)
		e.SpreadAngle = Vector2.new(85, 85)
		e.Drag = 5
		e.Acceleration = Vector3.new(0, 1, 0)
		e.RotSpeed = NumberRange.new(-60, 60)
		e.Rotation = NumberRange.new(0, 360)
		e.Parent = source
		source.Parent = workspace
		dustSource, dustEmitter = source, e
	end
	local source = dustSource :: Part
	local emitter = dustEmitter :: ParticleEmitter
	source.CFrame = CFrame.new(position)
	emitter:Emit(3 + math.floor(strength * 5))
end

local function untrack(instance: Instance)
	local entry = tracked[instance :: Model]
	if entry and entry.owned then
		entry.mesh:Destroy()
	end
	if entry and entry.icon then
		entry.icon:Destroy()
	end
	tracked[instance :: Model] = nil
end

local function setIcon(model: Model, entry: Tracked, mood: string?, distance: number)
	local def = if mood and distance < ICON_DISTANCE then MOOD_ICONS[mood] else nil
	if def == nil then
		if entry.icon then
			entry.icon.Enabled = false
		end
		entry.iconMood = nil
		return
	end
	if entry.icon == nil then
		local gui = Instance.new("BillboardGui")
		gui.Name = "MoodIcon"
		gui.Size = UDim2.fromOffset(46, 34)
		gui.StudsOffsetWorldSpace = Vector3.new(0, entry.body.Size.Y * 0.5 + 1.6, 0)
		gui.LightInfluence = 0
		gui.Adornee = entry.body
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.TextStrokeColor3 = Color3.fromHex("1A2233")
		label.Parent = gui
		gui.Parent = model
		entry.icon = gui
		entry.iconLabel = label
	end
	local gui = entry.icon :: BillboardGui
	local label = entry.iconLabel :: TextLabel
	gui.Enabled = true
	if entry.iconMood ~= mood then
		entry.iconMood = mood
		label.Text = def.text
		label.TextColor3 = def.color
		local art = label:FindFirstChild("Art")
		if art then
			art:Destroy()
		end
		if def.art then
			local image = ImageAtlas.apply(label, def.art)
			if image then
				image.AnchorPoint = Vector2.new(0.5, 0.5)
				image.Position = UDim2.fromScale(0.5, 0.5)
				image.Size = UDim2.fromOffset(34, 34)
			end
		end
	end
	-- Значок покачивается; «z Z» уплывает вверх и повторяется.
	local now = os.clock()
	local base = entry.body.Size.Y * 0.5 + 1.6
	if mood == "sleep" then
		local t = (now * 0.5 + entry.phase) % 1
		gui.StudsOffsetWorldSpace = Vector3.new(t * 0.8, base + t * 1.2, 0)
		label.TextTransparency = t * 0.8
	else
		gui.StudsOffsetWorldSpace = Vector3.new(0, base + math.sin(now * 4 + entry.phase) * 0.15, 0)
		label.TextTransparency = 0
		label.Rotation = if mood == "scared" then math.sin(now * 30) * 8 else 0
	end
end

local function update(dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local origin = root.Position
	local alpha = math.min(1, dt * SMOOTHING)
	local now = os.clock()

	for model, entry in tracked do
		local body = entry.body
		if body.Parent == nil then
			tracked[model] = nil
			continue
		end
		if (body.Position - origin).Magnitude > RADIUS then
			if entry.icon then
				entry.icon.Enabled = false
			end
			continue
		end
		local targetStretch = math.clamp(body.AssemblyLinearVelocity.Y * STRETCH_SCALE, -MAX_STRETCH, MAX_STRETCH)
		entry.stretch += (targetStretch - entry.stretch) * alpha
		-- Приземление: резкая смена вертикальной скорости — желе «дрожит» затухающей волной.
		local vy = body.AssemblyLinearVelocity.Y
		if entry.lastVy < -8 and vy > entry.lastVy + 8 then
			entry.wobble = math.min(1, -entry.lastVy / 30)
			if (body.Position - origin).Magnitude < VOICE_RADIUS * 0.6 then
				AudioManager.voice(model, "hop")
			end
			if entry.wobble > 0.25 and (body.Position - origin).Magnitude < DUST_DISTANCE then
				dust(body.Position - Vector3.new(0, body.Size.Y * entry.base.Y * 0.45, 0), entry.wobble)
			end
		end
		entry.lastVy = vy
		entry.wobble = math.max(0, entry.wobble - dt * 1.6)
		local jiggle = math.sin(now * 22) * entry.wobble * 0.18
		local moodAttr = model:GetAttribute("Mood")
		local mood = if type(moodAttr) == "string" then moodAttr else nil
		local breathSpeed, breathAmp, offset = BREATH_SPEED, BREATH_AMPLITUDE, 0
		if mood == "sleep" then
			breathSpeed, breathAmp, offset = 1.1, 0.08, -0.06 -- глубокое медленное дыхание, распластался
		elseif mood == "hungry" then
			breathSpeed, offset = 1.6, -0.05 -- поник
		elseif mood == "scared" then
			breathSpeed, breathAmp, offset = 32, 0.035, -0.04 -- дрожит, сжался
		elseif mood == "eat" then
			breathSpeed, breathAmp = 15, 0.11 -- жуёт
		elseif mood == "happy" then
			breathSpeed, breathAmp, offset = 7, 0.09, 0.03 -- пружинит от радости
		elseif mood == "curious" then
			offset = 0.07 -- тянется вверх
		end
		local s = entry.stretch + offset + math.sin(now * breathSpeed + entry.phase) * breathAmp + jiggle
		-- Пылесос тянет (атрибуты Attract 0..1 и Resist ставит VacuumFxController): тело вытягивается и дрожит,
		-- «сильная» цель упирается — сплющивается и мелко трясётся.
		local attract = model:GetAttribute("Attract")
		if type(attract) == "number" and attract > 0 then
			local resist = model:GetAttribute("Resist") == true
			local tremble = math.sin(now * (if resist then 55 else 38) + entry.phase) * (if resist then 0.08 else 0.05) * attract
			if resist then
				s = -0.12 + tremble
			else
				s = attract * 0.35 + tremble
			end
		end
		-- Радость: ещё и покачивание из стороны в сторону (разные X и Z).
		local sway = if mood == "happy" then math.sin(now * 3.5 + entry.phase) * 0.06 else 0
		entry.mesh.Scale = entry.base * Vector3.new(1 - s * 0.5 + sway, 1 + s, 1 - s * 0.5 - sway)
		setIcon(model, entry, mood, (body.Position - origin).Magnitude)
		-- Голос: при смене настроения и изредка «просто так» (только рядом с игроком).
		if (body.Position - origin).Magnitude < VOICE_RADIUS then
			if mood ~= entry.voicedMood then
				entry.voicedMood = mood
				local kind = if mood then MOOD_VOICE[mood] else nil
				if kind then
					AudioManager.voice(model, kind)
				end
			elseif now > entry.nextIdleVoice then
				entry.nextIdleVoice = now + 8 + math.random() * 14
				AudioManager.voice(model, if mood == "sleep" then "sleep" else "idle")
			end
			local attractAttr = model:GetAttribute("Attract")
			if type(attractAttr) == "number" and attractAttr > 0 then
				AudioManager.voice(model, if model:GetAttribute("Resist") == true then "angry" else "attracted")
			end
		end
		-- Радужный вариант: цвет плавно переливается.
		if entry.rainbow then
			for index, part in entry.rainbow do
				part.Color = Color3.fromHSV((now * 0.18 + entry.phase) % 1, if index == 1 then 0.55 else 0.7, if index == 1 then 1 else 0.85)
			end
		end
		-- Моргание раз в 2–5 с.
		local blinking = now > entry.nextBlink
		if now > entry.nextBlink + 0.12 then
			entry.nextBlink = now + 2 + math.random() * 3
			blinking = false
		end
		-- Глаза по настроению: сон — закрыты, радость — прищур, испуг и любопытство — шире, еда — полуприкрыты.
		local eyeScale = if mood == "sleep" then Vector3.new(1, 0.1, 1)
			elseif blinking then Vector3.new(1, 0.12, 1)
			elseif mood == "happy" then Vector3.new(1.05, 0.35, 1)
			elseif mood == "eat" then Vector3.new(1, 0.55, 1)
			elseif mood == "scared" then Vector3.one * 1.3
			elseif mood == "curious" then Vector3.one * 1.15
			else Vector3.one
		for _, eye in entry.eyes do
			eye.Scale = eyeScale
		end
	end
end

-- «Редкий рядом»: Legendary и Mythic в диких землях — звук и уведомление, один раз на существо.
local RARE_RADIUS = 90
local alerted: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function checkRare()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	for model, entry in tracked do
		if alerted[model] or model:GetAttribute("State") ~= "Wild" then
			continue
		end
		local def = Species[model:GetAttribute("SpeciesId") :: string]
		if def == nil or Rarity.get(def.rarity).order < 5 then
			continue
		end
		if (entry.body.Position - root.Position).Magnitude < RARE_RADIUS then
			alerted[model] = true
			AudioManager.sting("rare_nearby")
			local Hud = require(script.Parent:WaitForChild("HudController")) :: any
			Hud:Toast("discovery", `A {def.rarity} Mellow is nearby: {def.displayName}!`)
		end
	end
end

function CreatureVisualController.Start(_self)
	task.spawn(function()
		while true do
			task.wait(1.5)
			checkRare()
		end
	end)
	for _, instance in CollectionService:GetTagged(Tags.CREATURE) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(Tags.CREATURE):Connect(function(instance)
		-- Части модели могут догружаться при стриминге.
		task.defer(track, instance)
	end)
	CollectionService:GetInstanceRemovedSignal(Tags.CREATURE):Connect(untrack)
	RunService.RenderStepped:Connect(update)
end

return CreatureVisualController
