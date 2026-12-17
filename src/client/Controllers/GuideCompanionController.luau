--!strict
--[[
	GuideCompanionController — живой гид Button (Config/Tutorial, UI/GuidePuppet, UI/GuideDialogue).
	  • Обучение: прыгает рядом с игроком, говорит реплики шага, показывает на цель, радуется успехам.
	    Прогресс хранит сервер (TutorialService): вышел посреди шага — вернётся к нему же.
	  • Игрок долго не справляется — сам подсказывает (hint), но не чаще HINT_REPEAT.
	  • После обучения стоит у прилавка рынка: «Talk» — реплика по прогрессу игрока.
	  • В главном меню, в открытых окнах и в бою с боссом молчит и не мешает.
	API: GuideCompanionController:Restart() — пройти обучение заново (Settings).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tutorial = require(Shared:WaitForChild("Config"):WaitForChild("Tutorial"))
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local Goals = require(Shared:WaitForChild("Logic"):WaitForChild("Goals"))
local Net = require(Shared:WaitForChild("Net"))

local UI = script.Parent.Parent:WaitForChild("UI")
local GuidePuppet = require(UI:WaitForChild("GuidePuppet"))
local GuideDialogue = require(UI:WaitForChild("GuideDialogue"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local GuideController = require(script.Parent.GuideController)
local InputController = require(script.Parent.InputController)

local SIZE = 2.1
local FOLLOW_DISTANCE = 5
local HOP_SPEED = 17
local LOST_DISTANCE = 45
local WINDOWS = { "ShopController", "AtlasController", "MellowdexController", "InventoryController", "CollectionController", "DailyController", "GoalsController", "RanchController", "SettingsController", "NewsController", "CodesController" }

local GuideCompanionController = {
	Name = "GuideCompanionController",
}

local player = Players.LocalPlayer
local folder: Folder
local puppet: GuidePuppet.Puppet? = nil
local position = Vector3.zero
local facing = Vector3.new(0, 0, -1)
local hopFrom, hopTo = Vector3.zero, Vector3.zero
local appearAt = 0
local leaving = false

local active = 0 -- номер шага, который сейчас ведёт гид (0 — ничего)
local spoken = false -- реплики шага дослушаны
local waitingServer = false
local nextHintAt = 0
local walked = 0
local lastRoot: Vector3? = nil
local actionSeen = false
local windowSeen: string? = nil
local lastChat = 0

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function ground(at: Vector3): Vector3
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(at + Vector3.new(0, 14, 0), Vector3.new(0, -60, 0), rayParams)
	return if hit then hit.Position else at
end

local function controller(name: string): any
	return require(script.Parent:FindFirstChild(name) :: ModuleScript)
end

local function openWindow(): string?
	for _, name in WINDOWS do
		if controller(name):IsOpen() then
			return name
		end
	end
	return nil
end

local function poof(at: Vector3)
	if ClientSettings.particleScale() <= 0 then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = at + Vector3.new(0, 1, 0)
	holder.Parent = folder
	for _, look in {
		{ "rbxasset://textures/particles/smoke_main.dds", "FFF3C9", 1.1, 12, 5 },
		{ "rbxasset://textures/particles/sparkles_main.dds", "FFD34D", 0.55, 18, 12 },
	} do
		local e = Instance.new("ParticleEmitter")
		e.Texture = look[1] :: string
		e.Color = ColorSequence.new(Color3.fromHex(look[2] :: string))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, look[3] :: number), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new(0.1, 1)
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new((look[5] :: number) * 0.5, look[5] :: number)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 3
		e.LightEmission = 0.4
		e.Rate = 0
		e.Parent = holder
		e:Emit(look[4] :: number)
	end
	task.delay(1.5, function()
		holder:Destroy()
	end)
end

local function appear(at: Vector3)
	position = ground(at)
	hopFrom, hopTo = position, position
	if puppet == nil then
		puppet = GuidePuppet.new(folder, SIZE)
	end
	leaving = false
	appearAt = os.clock()
	poof(position)
	AudioManager.play("guide_pop")
end

local function vanish()
	if puppet and not leaving then
		leaving = true
		appearAt = os.clock()
		poof(position)
		AudioManager.play("guide_pop", nil, 0.8)
	end
end

local function hasResource(data: any): boolean
	if data.stats.sold > 0 then
		return true
	end
	for _, slot in data.bubbles do
		local def = slot.kind == "item" and Items[slot.itemId]
		if def and def.basePrice then
			return true
		end
	end
	return false
end

-- Куда показывать и сколько до цели.
local function placePosition(place: string?): Vector3?
	return if place then GuideController:PlacePosition(place) else nil
end

local function goalDone(data: any, step: Tutorial.Step): boolean
	local goal = step.goal
	if goal.kind == "talk" then
		return true
	elseif goal.kind == "metric" then
		return Goals.metric(data, goal.name :: string) >= (goal.count or 1)
	elseif goal.kind == "resource" then
		return hasResource(data)
	elseif goal.kind == "move" then
		return walked >= (goal.distance or 20)
	elseif goal.kind == "action" then
		return actionSeen
	elseif goal.kind == "window" then
		return windowSeen == goal.name
	elseif goal.kind == "near" then
		local root = rootPart()
		local target = placePosition(goal.place)
		return root ~= nil and target ~= nil and (target - root.Position).Magnitude <= (goal.distance or 20)
	end
	return true
end

-- Счёт «1/3» и доля шага для полосы пути.
local function progress(data: any, step: Tutorial.Step): (string?, number)
	local goal = step.goal
	if goal.kind == "metric" and (goal.count or 1) > 1 then
		local count = goal.count :: number
		local done = math.min(Goals.metric(data, goal.name :: string), count)
		return `{done}/{count}`, done / count
	elseif goal.kind == "move" then
		return nil, math.clamp(walked / (goal.distance or 20), 0, 1)
	end
	return nil, 0
end

local function begin(index: number)
	active = index
	spoken = false
	waitingServer = false
	nextHintAt = math.huge
	walked = 0
	lastRoot = nil
	actionSeen = false
	windowSeen = nil
	local step = Tutorial.STEPS[index]
	GuideDialogue.setStep(step.title, index, #Tutorial.STEPS)
	GuideController:SetTour(nil)
	GuideDialogue.say(step.lines, function()
		spoken = true
		nextHintAt = os.clock() + Tutorial.HINT_AFTER
		GuideController:SetTour(step.place, step.title)
	end)
end

local function stopTutorial()
	active = 0
	GuideController:SetTour(nil)
	GuideDialogue.hide()
end

local function complete(index: number)
	if waitingServer then
		return
	end
	waitingServer = true
	local step = Tutorial.STEPS[index]
	if step.goal.kind ~= "talk" then
		AudioManager.play("guide_cheer")
		if puppet then
			puppet.mood = "joy"
			puppet:hop(2.2)
			poof(position)
		end
	end
	Net.fireServer("TutorialAction", "next", index)
	-- Ответ не пришёл (лимит, обрыв) — попробуем ещё раз.
	task.delay(3, function()
		if active == index then
			waitingServer = false
		end
	end)
end

-- ===== Движение =====

local function moveAlong(dt: number, target: Vector3)
	local p = puppet :: GuidePuppet.Puppet
	local flat = Vector3.new(target.X - position.X, 0, target.Z - position.Z)
	if p:isHopping() then
		-- В прыжке летит из hopFrom в hopTo.
		local k = math.clamp((os.clock() - p.hopAt) / 0.42, 0, 1)
		position = hopFrom:Lerp(hopTo, k)
	elseif flat.Magnitude > 1.6 then
		local length = math.min(flat.Magnitude, math.clamp(flat.Magnitude * 0.6, 2.5, HOP_SPEED * 0.42))
		hopFrom = position
		hopTo = ground(position + flat.Unit * length)
		p:hop(1 + length * 0.16)
		AudioManager.play("creature_hop", p.root, 1.2)
	end
	local look = if flat.Magnitude > 2.5 then flat else nil
	if look then
		facing = facing:Lerp(look.Unit, math.min(1, dt * 10))
	end
end

local function face(dt: number, at: Vector3)
	local flat = Vector3.new(at.X - position.X, 0, at.Z - position.Z)
	if flat.Magnitude > 0.5 then
		facing = facing:Lerp(flat.Unit, math.min(1, dt * 7))
	end
end

-- Точка рядом с игроком: слева-впереди от камеры, чтобы гида было видно и он не стоял в прицеле.
local function besidePlayer(root: BasePart, target: Vector3?): Vector3
	local camera = workspace.CurrentCamera
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 1e-3 then look.Unit else Vector3.zAxis
	local right = Vector3.new(-look.Z, 0, look.X)
	local spot = root.Position + look * FOLLOW_DISTANCE - right * 4.2
	if target and (target - root.Position).Magnitude > 16 then
		-- Ведёт: чуть впереди в сторону цели.
		local toward = (target - root.Position) * Vector3.new(1, 0, 1)
		spot = root.Position + toward.Unit * 7 - right * 2.5
	end
	return spot
end

local counter: Vector3? = nil
local function counterSpot(): Vector3?
	if counter == nil then
		local at = GuideController:PlacePosition("market")
		if at then
			counter = at + Vector3.new(6.5, 0, 6)
		end
	end
	return counter
end

local prompt: ProximityPrompt? = nil
local function setPrompt(on: boolean)
	if on and prompt == nil and puppet then
		local holder = Instance.new("Part")
		holder.Name = "ButtonTalk"
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.Transparency = 1
		holder.Size = Vector3.one
		holder.Position = position + Vector3.new(0, 2, 0)
		holder.Parent = folder
		local created = Instance.new("ProximityPrompt")
		created.ActionText = "Talk"
		created.ObjectText = Tutorial.GUIDE_NAME
		created.MaxActivationDistance = 9
		created.RequiresLineOfSight = false
		created.Parent = holder
		created.Triggered:Connect(function()
			local data = DataController:Get()
			if data == nil or GuideDialogue.busy() then
				return
			end
			local options = {}
			for index, chat in Tutorial.CHATS do
				local when = chat.when
				local value = if when then Goals.metric(data, when.metric) else 0
				if index ~= lastChat and (when == nil or ((when.atLeast == nil or value >= when.atLeast) and (when.below == nil or value < when.below))) then
					table.insert(options, index)
				end
			end
			lastChat = options[math.random(1, #options)]
			GuideDialogue.setStep(nil)
			GuideDialogue.say({ Tutorial.CHATS[lastChat] })
		end)
		prompt = created
	elseif not on and prompt then
		(prompt.Parent :: Instance):Destroy()
		prompt = nil
	end
end

-- ===== Кадр =====

local slow = 0
local function think(data: any, root: BasePart)
	local state = data.tutorial
	local busy = player:GetAttribute("MenuOpen") == true
	local fighting = player:GetAttribute("InCombat") == true
	local opened = openWindow()
	if opened then
		windowSeen = opened
	end
	GuideDialogue.setEnabled(not busy and not fighting and opened == nil)
	if busy then
		return
	end
	if state.done then
		if active ~= 0 then
			stopTutorial()
			vanish()
		end
		return
	end
	if fighting or (opened ~= nil and active == 0) then
		return
	end
	if active ~= state.step then
		begin(math.clamp(state.step, 1, #Tutorial.STEPS))
		return
	end
	local step = Tutorial.STEPS[active]
	local here = root.Position
	if lastRoot then
		local moved = ((here - lastRoot) * Vector3.new(1, 0, 1)).Magnitude
		if moved < 12 then
			walked += moved -- телепорт прогулкой не считается
		end
	end
	lastRoot = here
	-- Успел раньше, чем договорил: реплики не обрываем, но шаг закроется сразу после них.
	if spoken and goalDone(data, step) then
		GuideDialogue.task(nil)
		complete(active)
		return
	end
	if spoken and not GuideDialogue.busy() then
		GuideDialogue.task(step.task, progress(data, step))
		if step.hint and os.clock() > nextHintAt and opened == nil then
			nextHintAt = os.clock() + Tutorial.HINT_REPEAT
			GuideDialogue.say({ step.hint })
		end
	end
end

local function update(dt: number)
	local data = DataController:Get()
	local root = rootPart()
	if data == nil or root == nil then
		return
	end
	slow += dt
	if slow >= 0.2 then
		slow = 0
		think(data, root)
	end
	GuideDialogue.step(dt)

	-- Где сейчас быть: рядом с учеником или у прилавка.
	local teaching = active ~= 0 and player:GetAttribute("MenuOpen") ~= true and player:GetAttribute("InCombat") ~= true
	local spot = counterSpot()
	local atCounter = not teaching and data.tutorial.done and spot ~= nil and (root.Position - (spot :: Vector3)).Magnitude < 110
	if puppet == nil then
		if teaching then
			appear(besidePlayer(root, nil))
		elseif atCounter then
			appear(spot :: Vector3)
		else
			return
		end
	end
	local p = puppet :: GuidePuppet.Puppet
	local age = os.clock() - appearAt
	if leaving then
		p.scale = math.max(1 - age / 0.2, 0)
		if age > 0.22 then
			setPrompt(false)
			p:destroy()
			puppet = nil
			return
		end
	else
		local k = math.clamp(age / 0.35, 0, 1)
		p.scale = if k < 1 then 1 - (1 - k) ^ 2 * math.cos(k * 8) else 1
		if not teaching and not atCounter then
			vanish()
			return
		end
	end
	p.mood = if GuideDialogue.busy() then GuideDialogue.mood() elseif teaching and waitingServer then "joy" else "happy"
	p.talking = GuideDialogue.talking()
	if teaching then
		setPrompt(false)
		local target = if spoken then placePosition(Tutorial.STEPS[active].place) else nil
		if (root.Position - position).Magnitude > LOST_DISTANCE then
			appear(besidePlayer(root, nil))
		end
		local beside = besidePlayer(root, target)
		local away = ((beside - position) * Vector3.new(1, 0, 1)).Magnitude
		if away > 5 or p:isHopping() then
			moveAlong(dt, beside)
		else
			-- Стоит и смотрит на игрока; когда есть цель — поглядывает на неё и подпрыгивает.
			local glance = target ~= nil and math.sin(os.clock() * 0.9) > 0.2
			face(dt, if glance then target :: Vector3 else root.Position)
			if glance and not GuideDialogue.busy() and math.random() < dt * 0.6 then
				hopFrom, hopTo = position, position
				p:hop(1.2)
			end
		end
	else
		if atCounter and (position - (spot :: Vector3)).Magnitude > 12 then
			appear(spot :: Vector3)
		end
		setPrompt(true)
		if (root.Position - position).Magnitude < 26 then
			face(dt, root.Position)
			if math.random() < dt * 0.12 then
				hopFrom, hopTo = position, position
				p:hop(0.9)
			end
		end
	end
	p:step(CFrame.lookAt(position, position + facing), dt)
end

function GuideCompanionController.Restart(_self)
	active = 0
	Net.fireServer("TutorialAction", "restart", 1)
end

function GuideCompanionController.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "Guide"
	folder.Parent = workspace
	GuideDialogue.build({
		onSkip = function()
			Net.fireServer("TutorialAction", "skip", 1)
		end,
		onRepeat = function()
			if active ~= 0 and not GuideDialogue.busy() then
				GuideDialogue.say(Tutorial.STEPS[active].lines)
			end
		end,
	})
	InputController.ActionBegan:Connect(function(action)
		if action == "Talk" then
			GuideDialogue.advance()
		elseif (action == "Capture" or action == "ToggleAuto") and active ~= 0 and Tutorial.STEPS[active].goal.name == "Capture" then
			actionSeen = true
		end
	end)
	RunService.RenderStepped:Connect(update)
end

return GuideCompanionController
