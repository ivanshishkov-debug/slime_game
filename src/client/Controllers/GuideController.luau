--!strict
--[[
	GuideController — метка цели в мире (виден сквозь стены): прыгающий ромб, подпись и расстояние.
	Цель берётся из текущего шага пути (Config/Goals, поле guide) — того же, что в карточке цели HUD.
	В арену или участок за вратами метка сначала ведёт к вратам. Путь пройден — рынок, если есть что купить.
	Метка прячется, когда игрок ближе HIDE_DISTANCE.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Config"):WaitForChild("Items"))
local Exploration = require(Shared:WaitForChild("Config"):WaitForChild("Exploration"))
local Vacuums = require(Shared:WaitForChild("Config"):WaitForChild("Vacuums"))
local WorldAreas = require(Shared:WaitForChild("Config"):WaitForChild("WorldAreas"))
local Goals = require(Shared:WaitForChild("Logic"):WaitForChild("Goals"))
local Suction = require(Shared:WaitForChild("Logic"):WaitForChild("Suction"))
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
local current: Goal? = nil
local tour: { place: string, text: string }? = nil -- обучение: пока идёт, метка ведёт по его шагам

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

local GATES: { [string]: string } = { gloomwood = "GloomwoodGate", frostveil = "FrostveilGate", ember = "EmberGate", everwinter = "EverwinterGate" }
local function gatePosition(zone: string): Vector3?
	local world = workspace:FindFirstChild("World")
	local gate = GATES[zone] and world and world:FindFirstChild(GATES[zone]) :: BasePart?
	return gate and gate.Position
end

-- Ближайшее дикое существо, которое можно поймать нынешним пылесосом. skip — виды, которых искать не нужно.
local function nearestWild(data: any, origin: Vector3, skip: { [string]: any }?): Vector3?
	local runtime = workspace:FindFirstChild("Runtime")
	local creatures = runtime and runtime:FindFirstChild("Creatures")
	if creatures == nil then
		return nil
	end
	local power = Vacuums.get(data.vacuums and data.vacuums.equipped).power
	local best, bestDistance = nil, MAX_CREATURE_SEARCH
	for _, model in creatures:GetChildren() do
		local speciesId = model:GetAttribute("SpeciesId") :: string?
		if speciesId and model:IsA("Model") and model:GetAttribute("State") == "Wild" and model:GetAttribute("Aggressive") ~= true and not (skip and skip[speciesId]) then
			local variant = model:GetAttribute("Variant") :: string?
			if Suction.canCatch(power, speciesId, variant) then
				local position = model:GetPivot().Position
				local distance = (position - origin).Magnitude
				if distance < bestDistance then
					best, bestDistance = position, distance
				end
			end
		end
	end
	return best
end

local function nearestHostile(origin: Vector3): Vector3?
	local best, bestDistance = nil, math.huge
	for _, model in CollectionService:GetTagged("CombatTarget") do
		if model:IsA("Model") and model:GetAttribute("Aggressive") == true then
			local position = model:GetPivot().Position
			local distance = (position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = position, distance
			end
		end
	end
	return best
end

-- Ближайший сундук, который можно открыть: не скрытый, без условий, в открытой зоне, ещё не тронутый.
local function nearestChest(data: any, origin: Vector3): Vector3?
	local best, bestDistance = nil, math.huge
	for _, def in Exploration.CHESTS do
		if def.requires == nil and not def.veiled and data.exploration.chests[def.id] == nil and data.unlockedZones[def.zone] then
			local flat = Vector3.new(def.at.X - origin.X, 0, def.at.Z - origin.Z).Magnitude
			if flat < bestDistance then
				best, bestDistance = Vector3.new(def.at.X, origin.Y, def.at.Z), flat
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

-- Место обучения (Config/Tutorial.place) для гида Button.
function GuideController.PlacePosition(_self, place: string): Vector3?
	if place == "corral" then
		return corralPosition()
	elseif place == "sell" then
		return binPosition()
	elseif place == "market" then
		return marketPosition()
	elseif place == "wild" then
		local data = DataController:Get()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		return if data and root then nearestWild(data, root.Position) else nil
	end
	return nil
end

local function mark(position: Vector3?, text: string): Goal?
	return if position then { position = position, text = text } else nil
end

-- Куда вести по текущему шагу пути (Config/Goals.guide).
local function stepGoal(data: any, origin: Vector3, step: any): Goal?
	local guide = step.guide
	if guide == "wild" then
		return mark(nearestWild(data, origin), "Catch a Mellow")
	elseif guide == "newkind" then
		local caught = {}
		for id, entry in data.mellowdex do
			if entry.caught then
				caught[id] = true
			end
		end
		return mark(nearestWild(data, origin, caught), "A new kind of Mellow")
	elseif guide == "corral" then
		return if #(data.slimeBag or {}) > 0 then mark(corralPosition(), "Your corral") else mark(nearestWild(data, origin), "Catch a Mellow")
	elseif guide == "sell" then
		return if hasResource(data) then mark(binPosition(), "Sell here") else mark(corralPosition(), "Feed & collect drops")
	elseif guide == "market" then
		-- Не хватает Sparks — вести на рынок незачем: сначала продать то, что есть, потом копить.
		local missing = Goals.missingSparks(data, step)
		if missing and missing > 0 then
			return if hasResource(data) then mark(binPosition(), "Sell drops") else nil
		end
		return mark(marketPosition(), "Market")
	elseif guide == "chest" then
		return mark(nearestChest(data, origin), "Something shiny")
	elseif guide == "hostile" then
		return mark(nearestHostile(origin), "Aggressive Mellow")
	end
	local areaId = guide and string.match(guide, "^area:([%w_]+)$")
	local area = areaId and WorldAreas.byId[areaId]
	if area then
		-- Врата ближе к цели, чем игрок, — значит, он ещё снаружи: сначала к вратам.
		local gate = gatePosition(area.zone)
		if area.zone == "everwinter" and origin.X > -470 then
			-- Пешком далеко и через Frostveil: после перерождения ближе камень-портал на площади.
			local world = workspace:FindFirstChild("World")
			local stone = world and world:FindFirstChild("Waystone_hub") :: BasePart?
			return mark(stone and stone.Position, "Waystone")
		end
		if gate then
			local center = Vector3.new(area.center.X, 0, area.center.Z)
			local fromGate = (Vector3.new(gate.X, 0, gate.Z) - center).Magnitude
			if (Vector3.new(origin.X, 0, origin.Z) - center).Magnitude > fromGate + 15 then
				return { position = gate, text = `{area.displayName}: through the gate` }
			end
		end
		return { position = Vector3.new(area.center.X, origin.Y, area.center.Z), text = area.displayName }
	end
	return nil
end

-- Куда ведёт метка сейчас (для компаса).
function GuideController.GetTarget(_self): Goal?
	return current
end

-- Шаг обучения с местом: метка показывает туда же, куда и гид. nil — обычный путь.
function GuideController.SetTour(_self, place: string?, text: string?)
	tour = if place then { place = place, text = text or "" } else nil
end

local function goal(data: any, origin: Vector3): Goal?
	if tour then
		return mark(GuideController:PlacePosition(tour.place), tour.text)
	end
	local step = Goals.currentStep(data)
	if step then
		return stepGoal(data, origin, step)
	end
	return if canBuySomething(data) then mark(marketPosition(), "Market: upgrade!") else nil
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
			current = nil
			billboard.Enabled = false
			return
		end
		local target = goal(data, root.Position)
		current = target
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
