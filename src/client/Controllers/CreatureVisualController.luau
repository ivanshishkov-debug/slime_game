--!strict
--[[
	CreatureVisualController — процедурная анимация существ на клиенте (ADR-004):
	squash & stretch по вертикальной скорости + «дыхание» в покое. Только для существ ближе VISUAL_RADIUS.
	Сжатие «от земли»: низ желе остаётся на месте (SpecialMesh.Offset). Приземление — дрожь и облачко пыли.
	Физика (шар Body) не меняется: клиент масштабирует SpecialMesh видимого эллипсоида Shell (или свою, если её нет).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gameplay = require(Shared:WaitForChild("Config"):WaitForChild("Gameplay"))
local Tags = require(Shared:WaitForChild("Tags"))

local RADIUS = Gameplay.Creature.VISUAL_RADIUS
local STRETCH_SCALE = 1 / 60 -- растяжение на единицу вертикальной скорости
local MAX_STRETCH = 0.3
local BREATH_AMPLITUDE = 0.04
local BREATH_SPEED = 2.2
local SMOOTHING = 12

-- Настроение (атрибут Mood от CreatureAI, Logic/Mood): значок над головой, глаза, «дыхание».
local MOOD_ICONS: { [string]: { text: string, color: Color3 } } = {
	scared = { text = "!", color = Color3.fromHex("FF5A5A") },
	curious = { text = "?", color = Color3.fromHex("FFE27A") },
	happy = { text = "{2665}", color = Color3.fromHex("FF7FB6") },
	eat = { text = "nom", color = Color3.fromHex("FFD08A") },
	sleep = { text = "z Z", color = Color3.fromHex("BFD4FF") },
	hungry = { text = "...", color = Color3.fromHex("FFFFFF") },
}
local ICON_DISTANCE = 70
local DUST_DISTANCE = 60
local DUST_COLOR = Color3.fromHex("F3E6CF")
local DUST_TWEEN = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Tracked = { body: BasePart, mesh: SpecialMesh, base: Vector3, baseOffset: Vector3, owned: boolean, stretch: number, phase: number, eyes: { SpecialMesh }, nextBlink: number, rainbow: { BasePart }?, wobble: number, lastVy: number, icon: BillboardGui?, iconLabel: TextLabel?, iconMood: string? }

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
	tracked[instance] = {
		rainbow = rainbow,
		body = body,
		mesh = mesh,
		base = mesh.Scale,
		baseOffset = mesh.Offset,
		owned = existing == nil,
		stretch = 0,
		phase = math.random() * math.pi * 2,
		eyes = eyes,
		nextBlink = os.clock() + math.random() * 4,
		wobble = 0,
		lastVy = 0,
	}
end

local dustFolder: Folder? = nil

-- Облачко пыли из-под желе при приземлении: несколько шариков разлетаются по земле и тают.
local function dust(position: Vector3, strength: number)
	if dustFolder == nil then
		local folder = Instance.new("Folder")
		folder.Name = "CreatureDust"
		folder.Parent = workspace
		dustFolder = folder
	end
	local count = 3 + math.floor(strength * 4)
	for i = 1, count do
		local angle = (i / count + math.random() * 0.15) * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local size = 0.5 + math.random() * 0.5 * (0.5 + strength)
		local puff = Instance.new("Part")
		puff.Shape = Enum.PartType.Ball
		puff.Anchored = true
		puff.CanCollide = false
		puff.CanQuery = false
		puff.CanTouch = false
		puff.CastShadow = false
		puff.Material = Enum.Material.SmoothPlastic
		puff.Color = DUST_COLOR
		puff.Transparency = 0.25
		puff.Size = Vector3.one * size
		puff.Position = position + direction * 0.6
		puff.Parent = dustFolder
		local tween = TweenService:Create(puff, DUST_TWEEN, {
			Position = position + direction * (1.6 + strength * 1.8) + Vector3.new(0, 0.5 + math.random() * 0.5, 0),
			Size = Vector3.one * size * 2,
			Transparency = 1,
		})
		tween.Completed:Once(function()
			puff:Destroy()
		end)
		tween:Play()
	end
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
			if entry.wobble > 0.25 and (body.Position - origin).Magnitude < DUST_DISTANCE then
				dust(body.Position - Vector3.new(0, body.Size.Y * entry.base.Y * 0.5, 0), entry.wobble)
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
		-- В полёте желе вытягивается по направлению прыжка (в осях тела) и чуть сужается поперёк.
		local lx, lz = 0, 0
		if math.abs(vy) > 2 then
			local localVelocity = body.CFrame:VectorToObjectSpace(body.AssemblyLinearVelocity)
			lx = math.clamp(math.abs(localVelocity.X) / 50, 0, 0.16)
			lz = math.clamp(math.abs(localVelocity.Z) / 50, 0, 0.16)
		end
		entry.mesh.Scale = entry.base * Vector3.new(1 - s * 0.5 + sway + lx - lz * 0.5, 1 + s, 1 - s * 0.5 - sway + lz - lx * 0.5)
		-- Низ желе стоит на земле: при сжатии/растяжении центр смещается на половину изменения высоты.
		entry.mesh.Offset = entry.baseOffset + Vector3.new(0, body.Size.Y * entry.base.Y * s * 0.5, 0)
		setIcon(model, entry, mood, (body.Position - origin).Magnitude)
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

function CreatureVisualController.Start(_self)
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
