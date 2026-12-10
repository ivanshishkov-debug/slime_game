--!strict
--[[
	GuideController — метка цели в мире (виден сквозь стены): прыгающий ромб, подпись и расстояние.
	Цель следует за шагом обучения (как строка цели в HUD):
	  1. ничего не поймано      → ближайший дикий Меллоу;
	  2. загон пуст             → свой загон 1;
	  3. ничего не продано      → Sell Station в хабе, если в пузырях есть ресурс, иначе свой загон (покормить);
	  4. путь в Gloomwood       → новый вид (N/3) → «Buy the Gloomwood Gate» → врата, пока не пойман Thornback;
	  5. дальше                 → рынок в хабе, если хватает Sparks на какое-нибудь улучшение; иначе метки нет.
	Метка прячется, когда игрок ближе HIDE_DISTANCE.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local Upgrades = require(Shared:WaitForChild("Config"):WaitForChild("Upgrades"))
local Shop = require(Shared:WaitForChild("Logic"):WaitForChild("Shop"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local DataController = require(script.Parent.DataController)

local UPDATE_INTERVAL = 0.25
local HIDE_DISTANCE = 10
local MAX_CREATURE_SEARCH = 450

local GuideController = {
	Name = "GuideController",
}

local player = Players.LocalPlayer
local anchor: Part
local billboard: BillboardGui
local caption: TextLabel
local diamond: Frame

type Goal = { position: Vector3, text: string }

local function ranchFolder(): Instance?
	local index = player:GetAttribute("PlotIndex")
	local world = workspace:FindFirstChild("World")
	local plot = world and type(index) == "number" and world:FindFirstChild(`Plot{index}`)
	return plot and plot:FindFirstChild(`Ranch_{player.UserId}`)
end

local function corralPosition(): Vector3?
	local ranch = ranchFolder()
	local corral = ranch and ranch:FindFirstChild("Corral1")
	local floor = corral and corral:FindFirstChild("Floor") :: BasePart?
	return floor and floor.Position
end

local function binPosition(): Vector3?
	local world = workspace:FindFirstChild("World")
	local bin = world and world:FindFirstChild("SellStation") :: BasePart?
	return bin and bin.Position
end

local function marketPosition(): Vector3?
	local world = workspace:FindFirstChild("World")
	local counter = world and world:FindFirstChild("MarketCounter") :: BasePart?
	return counter and counter.Position
end

local function gatePosition(name: string?): Vector3?
	local world = workspace:FindFirstChild("World")
	local gate = world and world:FindFirstChild(name or "GloomwoodGate") :: BasePart?
	return gate and gate.Position
end

-- skip: виды, которых искать не нужно (уже пойманы).
local function nearestWild(origin: Vector3, skip: { [string]: any }?): Vector3?
	local runtime = workspace:FindFirstChild("Runtime")
	local creatures = runtime and runtime:FindFirstChild("Creatures")
	if creatures == nil then
		return nil
	end
	local best, bestDistance = nil, MAX_CREATURE_SEARCH
	for _, model in creatures:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("State") == "Wild" and not (skip and skip[model:GetAttribute("SpeciesId") :: any]) then
			local position = model:GetPivot().Position
			local distance = (position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = position, distance
			end
		end
	end
	return best
end

local function hasResource(data: any): boolean
	for _, slot in data.bubbles do
		local def = slot.kind == "item" and Items[slot.itemId]
		if def and def.basePrice then
			return true
		end
	end
	return false
end

local function canBuySomething(data: any): boolean
	for id, def in Upgrades do
		local corral = if def.perCorral then 1 else 0
		local ok = Shop.check(data, id, corral)
		if ok then
			return true
		end
	end
	return false
end

local function goal(data: any, origin: Vector3): Goal?
	if data.stats.caught == 0 then
		local target = nearestWild(origin)
		return if target then { position = target, text = "Catch a Mellow" } else nil
	end
	local penned = 0
	for _, corral in data.ranch.corrals do
		penned += #corral.creatures
	end
	if penned == 0 then
		local target = corralPosition()
		return if target then { position = target, text = "Your corral" } else nil
	end
	if data.stats.sold == 0 then
		if hasResource(data) then
			local target = binPosition()
			return if target then { position = target, text = "Sell here" } else nil
		end
		local target = corralPosition()
		return if target then { position = target, text = "Feed & collect drops" } else nil
	end
	-- Путь к Gloomwood: 3 вида → купить врата → войти.
	if not data.unlockedZones.gloomwood then
		local ok = Shop.check(data, "gate_gloomwood", 0)
		if ok then
			local target = marketPosition()
			return if target then { position = target, text = "Buy the Gloomwood Gate" } else nil
		end
		local kinds = Shop.caughtSpecies(data)
		if kinds < 3 then
			local caught = {}
			for id, entry in data.mellowdex do
				if entry.caught then
					caught[id] = true
				end
			end
			local target = nearestWild(origin, caught)
			if target then
				return { position = target, text = `New kind of Mellow ({kinds}/3)` }
			end
		end
	elseif not (data.mellowdex.thornback and data.mellowdex.thornback.caught) then
		local target = gatePosition()
		return if target then { position = target, text = "Gloomwood" } else nil
	end
	-- Frostveil (PROMPT 05): после Gloomwood можно открыть западный перевал (дешевле Ember Reach).
	if data.unlockedZones.gloomwood and not data.unlockedZones.frostveil and Shop.check(data, "gate_frostveil", 0) then
		local target = marketPosition()
		return if target then { position = target, text = "Buy the Frostveil Pass" } else nil
	elseif data.unlockedZones.frostveil and not (data.mellowdex.drifflet and data.mellowdex.drifflet.caught) then
		local target = gatePosition("FrostveilGate")
		return if target then { position = target, text = "Frostveil" } else nil
	end
	-- Путь к Ember Reach: после Gloomwood — купить врата → войти, пока не пойман Emberkin.
	if data.unlockedZones.gloomwood and not data.unlockedZones.ember then
		local canBuy = Shop.check(data, "gate_ember", 0)
		if canBuy then
			local target = marketPosition()
			return if target then { position = target, text = "Buy the Ember Reach Gate" } else nil
		end
	elseif data.unlockedZones.ember and not (data.mellowdex.emberkin and data.mellowdex.emberkin.caught) then
		local target = gatePosition("EmberGate")
		return if target then { position = target, text = "Ember Reach" } else nil
	end
	if canBuySomething(data) then
		local target = marketPosition()
		return if target then { position = target, text = "Market: upgrade!" } else nil
	end
	return nil
end

local function build()
	anchor = Instance.new("Part")
	anchor.Name = "GuideAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Parent = workspace

	billboard = Instance.new("BillboardGui")
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(160, 84)
	billboard.StudsOffset = Vector3.new(0, 6, 0)
	billboard.LightInfluence = 0
	billboard.Adornee = anchor
	billboard.Enabled = false

	caption = Theme.outlinedLabel(billboard, "", 18, {
		Size = UDim2.new(1, 0, 0, 40),
		TextWrapped = true,
	})
	diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.new(0.5, 0, 0, 62)
	diamond.Size = UDim2.fromOffset(22, 22)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = Theme.COLORS.yellow
	diamond.BorderSizePixel = 0
	Theme.stroke(diamond, 3)
	diamond.Parent = billboard
	billboard.Parent = player:WaitForChild("PlayerGui")
end

function GuideController.Start(_self)
	build()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		-- Подпрыгивание ромба каждый кадр, поиск цели — реже.
		diamond.Position = UDim2.new(0.5, 0, 0, 62 + math.sin(os.clock() * 5) * 5)
		elapsed += dt
		if elapsed < UPDATE_INTERVAL then
			return
		end
		elapsed = 0
		local data = DataController:Get()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if data == nil or root == nil then
			billboard.Enabled = false
			return
		end
		local target = goal(data, root.Position)
		if target == nil then
			billboard.Enabled = false
			return
		end
		local distance = (target.position - root.Position).Magnitude
		anchor.Position = target.position
		billboard.Enabled = distance > HIDE_DISTANCE and player:GetAttribute("MenuOpen") ~= true and player:GetAttribute("InCombat") ~= true -- в главном меню метки нет
		caption.Text = `{target.text}\n{math.floor(distance)}m`
	end)
end

return GuideController
