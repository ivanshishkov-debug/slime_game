--!strict
--[[
	WorldAnimController — живой декор карты (только на клиенте, сервер ничего не знает):
	  • ветер: кроны деревьев, кусты и цветы качаются вокруг основания; по лугу идёт «волна» порывов;
	  • облака медленно плывут по небу и переходят на другой край;
	  • грибы Gloomwood и жерла Ember Reach мягко пульсируют светом, огонь костров и фонари мерцают;
	  • монета над баком продажи вращается и покачивается, мельница крутит лопасти (атрибуты SpinCenter/SpinAxis/SpinSpeed);
	  • кувшинки покачиваются на воде, камыш у пруда гнётся под ветром.
	Декор строит MapService в Workspace.World.Decor (по именам частей: Leaves, Foliage, Canopy, Bush, Flower…).
	Двигаются только части рядом с камерой (до SWAY_RADIUS), обновление — WorldRoot:BulkMoveTo, 30 раз в секунду.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local SWAY_RADIUS = 160
local FLOWER_RADIUS = 80
local UPDATE_RATE = 1 / 30
local WIND = Vector3.new(1, 0, 0.35).Unit
local WIND_AXIS = Vector3.new(0, 1, 0):Cross(WIND) -- поворот вокруг этой оси наклоняет верх по ветру
local CLOUD_SPEED = 2.2
local CLOUD_MIN_X, CLOUD_SPAN = -900, 1900

type Sway = { part: BasePart, base: CFrame, pivot: Vector3, amp: number, speed: number, phase: number }
type Cloud = { part: BasePart, base: CFrame }
type Pulse = { part: BasePart, color: Color3, speed: number, phase: number, amount: number }
type Flicker = { light: PointLight, brightness: number, speed: number, phase: number, amount: number }
type Spinner = { part: BasePart, base: CFrame }
type Rotor = { part: BasePart, base: CFrame, center: Vector3, axis: Vector3, speed: number }
type Float = { part: BasePart, base: CFrame, phase: number }

local WorldAnimController = {
	Name = "WorldAnimController",
}

local sways: { Sway } = {}
local clouds: { Cloud } = {}
local pulses: { Pulse } = {}
local flickers: { Flicker } = {}
local spinners: { Spinner } = {}
local rotors: { Rotor } = {}
local floats: { Float } = {}
local seen: { [Instance]: boolean } = {}

-- Фаза ветра зависит от места: порыв «бежит» по лугу вдоль WIND.
local function windPhase(position: Vector3): number
	return position:Dot(WIND) * 0.035 + math.noise(position.X / 40, position.Z / 40) * 2
end

local function addSway(part: BasePart, pivot: Vector3, amp: number, speed: number, phase: number)
	table.insert(sways, { part = part, base = part.CFrame, pivot = pivot, amp = amp, speed = speed, phase = phase })
end

local function classify(instance: Instance)
	if seen[instance] then
		return
	end
	if instance:IsA("PointLight") then
		local parent = instance.Parent
		local name = if parent then parent.Name else ""
		if name == "FireLog" then
			seen[instance] = true
			table.insert(flickers, { light = instance, brightness = instance.Brightness, speed = 9, phase = math.random() * 10, amount = 0.45 })
		elseif name == "VentGlow" or name == "Lantern" or name == "Lamp" then
			seen[instance] = true
			table.insert(flickers, { light = instance, brightness = instance.Brightness, speed = 2.5, phase = math.random() * 10, amount = 0.18 })
		end
		return
	end
	if not instance:IsA("BasePart") then
		return
	end
	local part = instance
	local name = part.Name
	local spinAxis, spinCenter = part:GetAttribute("SpinAxis"), part:GetAttribute("SpinCenter")
	if typeof(spinAxis) == "Vector3" and typeof(spinCenter) == "Vector3" then
		seen[part] = true
		local speed = part:GetAttribute("SpinSpeed")
		table.insert(rotors, { part = part, base = part.CFrame, center = spinCenter, axis = spinAxis.Unit, speed = if type(speed) == "number" then speed else 1 })
		return
	end
	local position = part.Position
	local size = part.Size
	if name == "Leaves" then
		-- Крона из эллипсоидов: качается вокруг точки ниже кроны (там, где ствол).
		seen[part] = true
		addSway(part, position - Vector3.new(0, size.Y * 0.5 + 6, 0), 0.028, 1.1, windPhase(position))
	elseif name == "Foliage" or name == "Canopy" then
		-- Дерево из пака: вся крона модели качается вокруг основания модели, одной фазой.
		local model = part.Parent
		if model and model:IsA("Model") then
			seen[part] = true
			local base = model:GetPivot().Position
			addSway(part, base, 0.022, 1, windPhase(base))
		end
	elseif name == "Bush" then
		seen[part] = true
		addSway(part, position - Vector3.new(0, size.Y * 0.5, 0), 0.045, 1.6, windPhase(position))
	elseif name == "Stem" or name == "Flower" or name == "FlowerCore" then
		-- Все три части цветка качаются вокруг одной точки на земле (низ стебля).
		seen[part] = true
		local drop = if name == "Stem" then 0.45 elseif name == "Flower" then 1 else 1.12
		local ground = position - Vector3.new(0, drop, 0)
		addSway(part, ground, 0.16, 2.4, windPhase(ground))
	elseif name == "Reed" then
		-- Цилиндр лежит осью X вверх: Size.X — высота.
		seen[part] = true
		local ground = position - Vector3.new(0, size.X * 0.5, 0)
		addSway(part, ground, 0.12, 2, windPhase(ground))
	elseif name == "LilyPad" or name == "LilyFlower" then
		seen[part] = true
		table.insert(floats, { part = part, base = part.CFrame, phase = math.noise(position.X / 9, position.Z / 9) * 6 })
	elseif name == "Cloud" then
		seen[part] = true
		table.insert(clouds, { part = part, base = part.CFrame })
	elseif name == "ShroomCap" or name == "VentGlow" then
		seen[part] = true
		table.insert(pulses, {
			part = part,
			color = part.Color,
			speed = if name == "VentGlow" then 1.3 else 0.8 + math.random() * 0.6,
			phase = math.random() * 10,
			amount = if name == "VentGlow" then 0.35 else 0.3,
		})
	elseif name == "SellCoin" then
		seen[part] = true
		table.insert(spinners, { part = part, base = part.CFrame })
	end
end

local accumulator = 0
local movedParts: { BasePart } = {}
local movedFrames: { CFrame } = {}

local function update(dt: number)
	accumulator += dt
	if accumulator < UPDATE_RATE then
		return
	end
	accumulator = 0
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local origin = camera.CFrame.Position
	local now = os.clock()
	-- Порывы: сила ветра медленно «дышит».
	local gust = 0.75 + 0.25 * math.sin(now * 0.31) + 0.15 * math.sin(now * 0.83 + 1.7)

	table.clear(movedParts)
	table.clear(movedFrames)
	local count = 0

	for _, sway in sways do
		local radius = if sway.amp > 0.1 then FLOWER_RADIUS else SWAY_RADIUS
		if (sway.pivot - origin).Magnitude > radius or sway.part.Parent == nil then
			continue
		end
		local t = now * sway.speed + sway.phase
		local angle = (math.sin(t) * 0.7 + math.sin(t * 2.3 + 1.1) * 0.3 + 0.35) * sway.amp * gust
		local rotation = CFrame.fromAxisAngle(WIND_AXIS, angle)
		local pivot = sway.pivot
		count += 1
		movedParts[count] = sway.part
		movedFrames[count] = (CFrame.new(pivot) * rotation * CFrame.new(-pivot)) * sway.base
	end

	local drift = now * CLOUD_SPEED
	for _, cloud in clouds do
		if cloud.part.Parent == nil then
			continue
		end
		local baseX = cloud.base.Position.X
		local x = (baseX + drift - CLOUD_MIN_X) % CLOUD_SPAN + CLOUD_MIN_X
		count += 1
		movedParts[count] = cloud.part
		movedFrames[count] = cloud.base + Vector3.new(x - baseX, 0, 0)
	end

	for _, spinner in spinners do
		local position = spinner.base.Position
		count += 1
		movedParts[count] = spinner.part
		movedFrames[count] = CFrame.new(position + Vector3.new(0, math.sin(now * 2) * 0.35, 0))
			* CFrame.Angles(0, now * 1.8, 0)
			* spinner.base.Rotation
	end

	for _, rotor in rotors do
		if (rotor.center - origin).Magnitude > SWAY_RADIUS * 2 or rotor.part.Parent == nil then
			continue
		end
		-- Скорость мельницы тоже зависит от порывов.
		local rotation = CFrame.fromAxisAngle(rotor.axis, now * rotor.speed * (0.8 + gust * 0.3))
		count += 1
		movedParts[count] = rotor.part
		movedFrames[count] = CFrame.new(rotor.center) * rotation * CFrame.new(-rotor.center) * rotor.base
	end

	for _, float in floats do
		local base = float.base
		if (base.Position - origin).Magnitude > FLOWER_RADIUS or float.part.Parent == nil then
			continue
		end
		local t = now + float.phase
		count += 1
		movedParts[count] = float.part
		movedFrames[count] = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 1.1) * 0.06, 0))
			* CFrame.Angles(math.sin(t * 0.9) * 0.03, math.sin(t * 0.25) * 0.15, math.cos(t * 0.8) * 0.03)
			* base.Rotation
	end

	if count > 0 then
		workspace:BulkMoveTo(movedParts, movedFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- Свечение: ночью чуть ярче.
	local night = Lighting.ClockTime >= 18.5 or Lighting.ClockTime < 6
	for _, pulse in pulses do
		if (pulse.part.Position - origin).Magnitude > SWAY_RADIUS then
			continue
		end
		local wave = 0.5 + 0.5 * math.sin(now * pulse.speed + pulse.phase)
		local amount = pulse.amount * (if night then 1.3 else 1)
		pulse.part.Color = pulse.color:Lerp(Color3.new(1, 1, 1), wave * amount * 0.5):Lerp(Color3.new(0, 0, 0), (1 - wave) * amount * 0.4)
	end
	for _, flicker in flickers do
		local light = flicker.light
		if light.Parent == nil then
			continue
		end
		local t = now * flicker.speed + flicker.phase
		local n = math.noise(t, flicker.phase) * 2 -- -1..1
		light.Brightness = flicker.brightness * (1 + n * flicker.amount)
	end
end

function WorldAnimController.Start(_self)
	task.spawn(function()
		local world = workspace:WaitForChild("World", 60)
		if world == nil then
			return
		end
		for _, descendant in world:GetDescendants() do
			classify(descendant)
		end
		-- Части декора могут догружаться после первого обхода.
		world.DescendantAdded:Connect(function(descendant)
			task.defer(classify, descendant)
		end)
		RunService.RenderStepped:Connect(update)
	end)
end

return WorldAnimController
