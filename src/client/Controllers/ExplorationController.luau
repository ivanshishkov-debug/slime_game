--!strict
--[[
	ExplorationController — как исследование выглядит у этого игрока (решает сервер: ExplorationService, BossService).
	  • Сундуки: состояние своё у каждого игрока — открытые уникальные стоят открытыми и пустыми, у Mossy после
	    открытия крышка закрывается, когда истечёт таймер. Открытие: крышка откидывается на петле, изнутри — свет
	    и искры, потом окно с наградами. Невидимые (veiled) проявляются, когда куплена Seeker Lens.
	  • Seeker Lens: над тремя ближайшими неоткрытыми сундуками (до 90 studs) — светящийся ромб-маяк.
	  • Ритуалы: зажжённые огни/открытые печати светятся; KilnGate становится проходимым после Kiln Seals (локально).
	  • Секреты и участки: баннер «Secret found» с лором, при входе в новый участок — его название.
	  • Гейзеры (тег Geyser, атрибут Launch): подбрасывают своего персонажа.
	API: ExplorationController:ShowRewards(title, subtitle, given, accent) — окно наград (и для боссов).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Exploration = require(Shared:WaitForChild("Config"):WaitForChild("Exploration"))
local WorldAreas = require(Shared:WaitForChild("Config"):WaitForChild("WorldAreas"))
local Materials = require(Shared:WaitForChild("Config"):WaitForChild("Materials"))
local Bosses = require(Shared:WaitForChild("Config"):WaitForChild("Bosses"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local DataController = require(script.Parent.DataController)
local HudController = require(script.Parent.HudController)

local C = Theme.COLORS
local LENS_RANGE = 90
local LENS_MAX = 3
local LID_OPEN_ANGLE = math.rad(-108)

local ExplorationController = {
	Name = "ExplorationController",
}

local player = Players.LocalPlayer
local gui: ScreenGui
local closedLid: { [Model]: CFrame } = {}
local lidAngle: { [Model]: number } = {}
local beacons: { [Model]: BillboardGui } = {}
local seenAreas: { [string]: boolean } = {}
local lastArea: string? = nil

local TIER_ACCENT: { [string]: Color3 } = {
	mossy = Color3.fromHex("8FCB5A"),
	bronze = Color3.fromHex("E0A050"),
	gilded = Color3.fromHex("F2C94C"),
	starlit = Color3.fromHex("8FB8FF"),
}

local function data(): any
	return DataController:Get()
end

-- ===== Сундуки =====

local function lidOf(model: Model): Model?
	return model:FindFirstChild("Lid") :: Model?
end

local function setLid(model: Model, angle: number, animate: boolean)
	local lid = lidOf(model)
	if lid == nil or lid.PrimaryPart == nil then
		return
	end
	if closedLid[model] == nil then
		closedLid[model] = lid:GetPivot()
	end
	local from = lidAngle[model] or 0
	lidAngle[model] = angle
	if not animate then
		lid:PivotTo(closedLid[model] * CFrame.Angles(angle, 0, 0))
		return
	end
	local value = Instance.new("NumberValue")
	value.Value = from
	value.Changed:Connect(function(v)
		if lid.Parent then
			lid:PivotTo(closedLid[model] * CFrame.Angles(v, 0, 0))
		end
	end)
	local tween = TweenService:Create(value, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = angle })
	tween.Completed:Connect(function()
		value:Destroy()
	end)
	tween:Play()
end

local function promptOf(model: Model): ProximityPrompt?
	local body = model.PrimaryPart
	return body and body:FindFirstChild("ChestPrompt") :: ProximityPrompt?
end

local function setVeiledVisible(model: Model, visible: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local base = d:GetAttribute("BaseTransparency")
			if type(base) == "number" then
				d.Transparency = if visible then base else 1
				if d.Name == "Body" then
					d.CanCollide = visible
				end
			end
		end
	end
end

-- Состояние сундука у этого игрока: "closed" | "opened" | "refill" | "hidden".
local function chestState(def: Exploration.ChestDef, d: any): string
	if def.veiled and not (d and d.upgrades.seeker_lens) then
		return "hidden"
	end
	local openedAt = d and d.exploration and d.exploration.chests[def.id]
	if openedAt == nil then
		return "closed"
	end
	local tier = Exploration.TIERS[def.tier]
	if tier.unique then
		return "opened"
	end
	return if os.time() < openedAt + (tier.respawn or 0) then "refill" else "closed"
end

local function refreshChest(model: Model, animate: boolean)
	local id = model:GetAttribute("ChestId")
	local def = if type(id) == "string" then Exploration.chests[id] else nil
	if def == nil then
		return
	end
	local state = chestState(def, data())
	local prompt = promptOf(model)
	if def.veiled then
		setVeiledVisible(model, state ~= "hidden")
	end
	if prompt then
		prompt.Enabled = state == "closed"
	end
	local target = if state == "opened" or state == "refill" then LID_OPEN_ANGLE else 0
	if lidAngle[model] ~= target then
		setLid(model, target, animate)
	end
end

local function refreshAllChests()
	for _, model in CollectionService:GetTagged("Chest") do
		if model:IsA("Model") then
			refreshChest(model, false)
		end
	end
end

local function burst(at: Vector3, color: Color3, count: number)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = at
	holder.Parent = workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(55, 55)
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)
	task.delay(2, function()
		holder:Destroy()
	end)
end

local function playOpen(model: Model)
	setLid(model, LID_OPEN_ANGLE, true)
	local body = model.PrimaryPart
	if body == nil then
		return
	end
	local tier = model:GetAttribute("Tier")
	local accent = TIER_ACCENT[tier :: string] or C.yellow
	local glow = body:FindFirstChild("Glow") :: PointLight?
	if glow then
		glow.Range = 0
		TweenService:Create(glow, TweenInfo.new(0.4), { Range = 16 }):Play()
		task.delay(2.5, function()
			TweenService:Create(glow, TweenInfo.new(1.5), { Range = 0 }):Play()
		end)
	end
	burst(body.Position + Vector3.new(0, 1.5, 0), accent, if tier == "mossy" then 18 else 40)
	AudioManager.play(if tier == "mossy" or tier == "bronze" then "chest_open" else "chest_rare", body)
end

-- ===== Окно наград =====

local function kindColor(kind: string, id: string?): Color3
	if kind == "material" and id and Materials.byId[id] then
		return Materials.byId[id].color
	elseif kind == "relic" and id and Exploration.relics[id] then
		return Exploration.relics[id].color
	elseif kind == "skin" then
		return C.purple
	end
	return C.yellow
end

function ExplorationController.ShowRewards(_self, title: string, subtitle: string, given: { any }, accent: Color3)
	local old = gui:FindFirstChild("Rewards")
	if old then
		old:Destroy()
	end
	local rows = math.max(#given, 1)
	local card = Theme.panel(gui, C.panel, {
		Name = "Rewards",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(340, 118 + rows * 36),
	})
	local band = Instance.new("Frame")
	band.BackgroundColor3 = accent
	band.BorderSizePixel = 0
	band.Size = UDim2.new(1, 0, 0, 8)
	Theme.corner(band, 4)
	band.Parent = card
	Theme.label(card, title, 22, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 28) })
	Theme.label(card, subtitle, 13, { Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -32, 0, 18), TextColor3 = C.muted, TextTruncate = Enum.TextTruncate.AtEnd })
	for index, item in given do
		local row = Theme.panel(card, C.card, { Position = UDim2.fromOffset(16, 66 + (index - 1) * 36), Size = UDim2.new(1, -32, 0, 30) })
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = UDim2.new(0, 10, 0.5, 0)
		dot.Size = UDim2.fromOffset(14, 14)
		dot.BackgroundColor3 = kindColor(item.kind, item.id)
		dot.BorderSizePixel = 0
		dot.Rotation = if item.kind == "relic" or item.kind == "material" then 45 else 0
		Theme.corner(dot, if item.kind == "sparks" then 7 else 3)
		dot.Parent = row
		Theme.label(row, item.text, 14, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -40, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, FontFace = Theme.FONT_BODY_HEAVY })
		row.Visible = false
		task.delay(0.15 + index * 0.12, function()
			if row.Parent then
				row.Visible = true
				Theme.pop(row, 0.8)
			end
		end)
	end
	if #given == 0 then
		Theme.label(card, "Nothing new this time.", 14, { Position = UDim2.fromOffset(16, 66), Size = UDim2.new(1, -32, 0, 30), TextColor3 = C.muted })
	end
	local ok = Theme.button(card, "Nice!", C.green, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(140, 36),
	})
	ok.Activated:Connect(function()
		card:Destroy()
	end)
	Theme.openWindow(card)
	task.delay(8, function()
		if card.Parent then
			card:Destroy()
		end
	end)
end

-- ===== Баннеры =====

local function banner(kicker: string, title: string, text: string, accent: Color3)
	local old = gui:FindFirstChild("Banner")
	if old then
		old:Destroy()
	end
	local frame = Theme.panel(gui, C.panel, {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 64),
		Size = UDim2.fromOffset(420, if text ~= "" then 86 else 62),
	})
	local band = Instance.new("Frame")
	band.BackgroundColor3 = accent
	band.BorderSizePixel = 0
	band.Size = UDim2.new(0, 6, 1, -16)
	band.Position = UDim2.fromOffset(10, 8)
	Theme.corner(band, 3)
	band.Parent = frame
	Theme.label(frame, string.upper(kicker), 11, { FontFace = Theme.FONT_BODY_HEAVY, Position = UDim2.fromOffset(26, 8), Size = UDim2.new(1, -36, 0, 14), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.deep(accent) })
	Theme.label(frame, title, 20, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(26, 22), Size = UDim2.new(1, -36, 0, 26), TextXAlignment = Enum.TextXAlignment.Left })
	if text ~= "" then
		Theme.label(frame, text, 13, { Position = UDim2.fromOffset(26, 50), Size = UDim2.new(1, -36, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
	end
	Theme.openWindow(frame)
	task.delay(5, function()
		if frame.Parent then
			TweenService:Create(frame, TweenInfo.new(0.35), { Position = UDim2.new(0.5, 0, 0, -120) }):Play()
			task.delay(0.4, function()
				frame:Destroy()
			end)
		end
	end)
end

-- ===== Ритуалы и ворота =====

local function refreshRites()
	local d = data()
	if d == nil or d.exploration == nil then
		return
	end
	for _, model in CollectionService:GetTagged("RiteStep") do
		local riteId, stepId = model:GetAttribute("RiteId"), model:GetAttribute("StepId")
		if type(riteId) == "string" and type(stepId) == "string" then
			local lit = d.exploration.ritesDone[riteId] == true or ((d.exploration.rites[riteId] or {})[stepId] == true)
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
					part.Transparency = if lit then 0 else 0.6
				elseif part:IsA("PointLight") then
					part.Range = if lit then 14 else 0
				end
			end
			local prompt = model:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt then
				prompt.Enabled = not lit or Exploration.rites[riteId].kind == "ordered" and not d.exploration.ritesDone[riteId]
			end
		end
	end
	for _, gate in CollectionService:GetTagged("RiteGate") do
		if gate:IsA("BasePart") then
			local rite = gate:GetAttribute("RiteGate")
			local open = type(rite) == "string" and d.exploration.ritesDone[rite] == true
			gate.CanCollide = not open
			gate.Transparency = if open then 0.85 else 0
			for _, child in gate:GetChildren() do
				if child:IsA("BasePart") then
					child.Color = if open then Color3.fromHex("8FFFB0") else Color3.fromHex("FF8A3D")
				end
			end
		end
	end
end

-- ===== Seeker Lens: маяки =====

local function beaconFor(model: Model): BillboardGui
	local existing = beacons[model]
	if existing then
		return existing
	end
	local board = Instance.new("BillboardGui")
	board.Name = "LensBeacon"
	board.Size = UDim2.fromOffset(26, 26)
	board.StudsOffset = Vector3.new(0, 4.5, 0)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	local gem = Instance.new("Frame")
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.fromScale(0.5, 0.5)
	gem.Size = UDim2.fromOffset(16, 16)
	gem.Rotation = 45
	gem.BackgroundColor3 = Color3.fromHex("9FE7FF")
	gem.BorderSizePixel = 0
	Theme.corner(gem, 3)
	Theme.stroke(gem, 2, C.white)
	gem.Parent = board
	board.Adornee = model.PrimaryPart
	board.Parent = gui
	beacons[model] = board
	return board
end

local function refreshLens()
	local d = data()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hasLens = d ~= nil and d.upgrades.seeker_lens ~= nil
	local candidates = {}
	if hasLens and root then
		for _, model in CollectionService:GetTagged("Chest") do
			if model:IsA("Model") and model.PrimaryPart then
				local id = model:GetAttribute("ChestId")
				local def = if type(id) == "string" then Exploration.chests[id] else nil
				if def and chestState(def, d) == "closed" then
					local distance = (model.PrimaryPart.Position - root.Position).Magnitude
					if distance <= LENS_RANGE then
						table.insert(candidates, { model = model, distance = distance })
					end
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.distance < b.distance
		end)
	end
	local keep: { [Model]: boolean } = {}
	for index = 1, math.min(#candidates, LENS_MAX) do
		local model = candidates[index].model
		keep[model] = true
		beaconFor(model).Enabled = true
	end
	for model, board in beacons do
		if not keep[model] then
			board:Destroy()
			beacons[model] = nil
		end
	end
end

-- ===== Участки =====

local function checkArea()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil or player:GetAttribute("MenuOpen") == true then
		return
	end
	local area = WorldAreas.areaAt(root.Position)
	local id = if area then area.id else nil
	if id ~= lastArea then
		lastArea = id
		if area and not seenAreas[area.id] then
			seenAreas[area.id] = true
			banner("Now exploring", area.displayName, area.description, C.blue)
		end
	end
end

-- ===== Гейзеры =====

local geyserCooldown = 0
local function hookGeyser(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	pad.Touched:Connect(function(hit)
		local character = player.Character
		if character == nil or not hit:IsDescendantOf(character) or os.clock() < geyserCooldown then
			return
		end
		local launch = pad:GetAttribute("Launch")
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if typeof(launch) == "Vector3" and root then
			geyserCooldown = os.clock() + 1.5
			root.AssemblyLinearVelocity = launch
			AudioManager.play("geyser", root)
			burst(pad.Position, Color3.fromHex("F7F4F0"), 25)
		end
	end)
end

-- ===== События сервера =====

local function onEvent(kind: string, id: string, a: any, b: any)
	if kind == "chest" then
		local def = Exploration.chests[id]
		for _, model in CollectionService:GetTagged("Chest") do
			if model:GetAttribute("ChestId") == id and model:IsA("Model") then
				playOpen(model)
			end
		end
		if def then
			local tier = Exploration.TIERS[def.tier]
			task.delay(0.6, function()
				ExplorationController:ShowRewards(tier.displayName, def.hint, a or {}, TIER_ACCENT[def.tier] or C.yellow)
			end)
		end
	elseif kind == "secret" then
		local def = Exploration.secrets[id]
		if def then
			AudioManager.sting("secret_found")
			banner(`Secret found · +{a} Sparks`, def.displayName, def.lore, C.purple)
		end
	elseif kind == "rite" then
		AudioManager.play("rite_step")
		if b == true then
			HudController:Toast("warning", "Wrong order…")
		end
		refreshRites()
	elseif kind == "boss" then
		local def = Bosses.byId[id]
		if def then
			AudioManager.sting("boss_defeat")
			ExplorationController:ShowRewards(`{def.displayName} defeated!`, if b == "first" then "First victory: special rewards" else "Repeat victory", a or {}, def.colors.glow)
		end
	elseif kind == "denied" then
		HudController:Toast("warning", tostring(a))
		AudioManager.play("ui_error")
	end
end

function ExplorationController.Start(_self)
	gui = Instance.new("ScreenGui")
	gui.Name = "Exploration"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	Theme.autoScale(gui)
	gui.Parent = player:WaitForChild("PlayerGui")

	Net.onClientEvent("ExploreEvent", onEvent)
	for _, key in { "exploration", "upgrades" } do
		DataController:Observe(key, function()
			refreshAllChests()
			refreshRites()
		end)
	end
	CollectionService:GetInstanceAddedSignal("Chest"):Connect(function(model)
		if model:IsA("Model") then
			task.defer(refreshChest, model, false)
		end
	end)
	CollectionService:GetInstanceAddedSignal("RiteStep"):Connect(function()
		task.defer(refreshRites)
	end)
	CollectionService:GetInstanceAddedSignal("RiteGate"):Connect(function()
		task.defer(refreshRites)
	end)
	for _, pad in CollectionService:GetTagged("Geyser") do
		hookGeyser(pad)
	end
	CollectionService:GetInstanceAddedSignal("Geyser"):Connect(hookGeyser)

	-- Раз в секунду: таймеры Mossy, маяки линзы, вход в участок.
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 1 then
			return
		end
		accumulator = 0
		refreshAllChests()
		refreshLens()
		checkArea()
	end)
	refreshAllChests()
	refreshRites()
end

-- Сводка для Атласа (AtlasController).
function ExplorationController.ChestState(_self, def: Exploration.ChestDef): string
	return chestState(def, data())
end

return ExplorationController
