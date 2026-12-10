--!strict
--[[
	CreatureAI — единый серверный цикл поведения (ADR-004), AI_TICK_HZ раз в секунду:
	  голод растёт → голодный ищет подходящую еду в радиусе → прыгает к ней → ест →
	  через PRODUCE_DELAY производит ресурс (любимая еда — FAVORITE_FOOD_DROPS шт.);
	  остальное время — блуждание прыжками вокруг точки появления.
	В Studio раз в 30 с пишет среднее время тика.

	CreatureAI.Produced: Signal<Creature, itemId, count> — ферма (Ф6) перехватит производство в загонах.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Gameplay = require(Shared.Config.Gameplay)
local Items = require(Shared.Config.Items)
local Signal = require(Shared.Util.Signal)
local Diet = require(Shared.Logic.Diet)
local Hop = require(Shared.Logic.Hop)
local Variants = require(Shared.Config.Variants)
local Behavior = require(Shared.Logic.Behavior)
local Mood = require(Shared.Logic.Mood)
local Players = game:GetService("Players")
local Net = require(Shared.Net)

local CreatureService = require(script.Parent.CreatureService)
local ItemService = require(script.Parent.ItemService)

local C = Gameplay.Creature
local TICK = 1 / C.AI_TICK_HZ
local STATS_INTERVAL = 30
local FOOD_APPROACH_SPEED_FACTOR = 0.8

local CreatureAI = {
	Name = "CreatureAI",
	Produced = Signal.new() :: Signal.Signal<any, string, number>,
}

-- Хук фермы: превращает базовое производство в итоговый набор { [itemId]: count } (гармония, Chord Gems).
export type ProduceHook = (creature: any, resourceId: string, count: number) -> { [string]: number }
local produceHook: ProduceHook? = nil

function CreatureAI.SetProduceHook(_self, hook: ProduceHook?)
	produceHook = hook
end

-- Особое поведение (HostileService: агрессивные). Вернул true — обычное поведение в этот тик пропускается.
export type BehaviorOverride = (creature: any, now: number, players: { Vector3 }) -> boolean
local behaviorOverride: BehaviorOverride? = nil

function CreatureAI.SetBehaviorOverride(_self, override: BehaviorOverride?)
	behaviorOverride = override
end

local random = Random.new()
local statsTotal, statsTicks, statsMax = 0, 0, 0

local function isGrounded(creature: CreatureService.Creature, now: number): boolean
	return now - creature.lastHopAt > 0.4 and math.abs(creature.root.AssemblyLinearVelocity.Y) < C.GROUNDED_VELOCITY
end

local function findFood(creature: CreatureService.Creature): ItemService.WorldItem?
	local best: ItemService.WorldItem? = nil
	local bestScore = math.huge
	local position = creature.root.Position
	ItemService:ForEachFood(function(item)
		local distance = (item.part.Position - position).Magnitude
		if distance <= C.FOOD_SEARCH_RADIUS then
			local edible, favorite = Diet.evaluate(creature.species, Items[item.itemId])
			if edible then
				local score = if favorite then distance * 0.5 else distance -- любимую еду выбирают охотнее
				if score < bestScore then
					bestScore = score
					best = item
				end
			end
		end
	end)
	return best
end

local function hop(creature: CreatureService.Creature, direction: Vector3, speedFactor: number, now: number)
	local hopDef = creature.species.hop
	local variant = Variants.get(creature.variant)
	local speedMul = if variant then variant.hopSpeed else 1
	local rateMul = if variant then variant.hopRate else 1
	creature.root.AssemblyLinearVelocity = Hop.velocity(direction, hopDef.speed * speedFactor * speedMul, hopDef.height, workspace.Gravity)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 1e-3 then
		creature.align.CFrame = CFrame.lookAt(Vector3.zero, flat)
	end
	creature.lastHopAt = now
	local jitter = 1 + random:NextNumber(-C.HOP_JITTER, C.HOP_JITTER)
	creature.nextHopAt = now + hopDef.interval / rateMul * jitter
end

local function eat(creature: CreatureService.Creature, item: ItemService.WorldItem, now: number)
	local _, favorite = Diet.evaluate(creature.species, Items[item.itemId])
	ItemService:Despawn(item.uid)
	CreatureService:SetHunger(creature, 0)
	creature.foodTargetUid = nil
	creature.produceAt = now + C.PRODUCE_DELAY
	creature.eatUntil = now + Mood.EAT_TIME
	creature.produceCount = (if favorite then C.FAVORITE_FOOD_DROPS else 1) * (if Variants.get(creature.variant) then (Variants.get(creature.variant) :: any).produce else 1)
end

local function produce(creature: CreatureService.Creature)
	local resourceId = creature.species.resourceId
	local countToMake = creature.produceCount
	creature.produceAt = nil
	creature.produceCount = 0
	creature.happyUntil = os.clock() + Mood.HAPPY_TIME
	CreatureAI.Produced:Fire(creature, resourceId, countToMake)
	local outputs = if produceHook then produceHook(creature, resourceId, countToMake) else { [resourceId] = countToMake }
	if next(outputs) then
		local first = next(outputs)
		local def = Items[first :: string]
		Net.fireAllClients("FxEvent", "produce", creature.root.Position, if def then def.color else nil)
	end
	for itemId, n in outputs do
		for _ = 1, n do
			local spread = Vector3.new(random:NextNumber(-4, 4), 18, random:NextNumber(-4, 4))
			ItemService:Spawn(itemId, CFrame.new(creature.root.Position + Vector3.new(0, 2, 0)), { velocity = spread })
		end
	end
end

-- Позиции игроков — один раз за тик.
local playerPositions: { Vector3 } = {}
local night = false

local function nearestPlayer(position: Vector3): (Vector3?, number)
	local best, bestDistance = nil, math.huge
	for _, p in playerPositions do
		local d = (p - position).Magnitude
		if d < bestDistance then
			best, bestDistance = p, d
		end
	end
	return best, bestDistance
end

-- Дикое существо реагирует на игрока (Logic/Behavior). true — прыжок сделан.
local function reactToPlayer(creature: CreatureService.Creature, now: number): boolean
	creature.reaction = nil
	if creature.state ~= "Wild" or #playerPositions == 0 then
		return false
	end
	local threat, distance = nearestPlayer(creature.root.Position)
	if threat == nil then
		return false
	end
	local reaction, speed = Behavior.react(creature.species, creature.variant, distance)
	creature.reaction = reaction
	if reaction == "flee" then
		if isGrounded(creature, now) and now >= creature.lastHopAt + 0.5 then
			hop(creature, Behavior.fleeDirection(creature.root.Position, threat, random:NextNumber(-0.6, 0.6)), speed, now)
			creature.nextHopAt = now + creature.species.hop.interval * 0.4
		end
		return true
	elseif reaction == "approach" and now >= creature.nextHopAt and isGrounded(creature, now) then
		hop(creature, threat - creature.root.Position, speed, now)
		return true
	end
	return false
end

local function isSleeping(creature: CreatureService.Creature): boolean
	return night and not creature.species.nightOnly and creature.hunger < C.HUNGRY_FROM and creature.reaction ~= "flee"
end

local function updateCreature(creature: CreatureService.Creature, dt: number, now: number)
	creature.reaction = nil
	if not creature.root:IsDescendantOf(workspace) then
		CreatureService:Despawn(creature.id)
		return
	end

	CreatureService:SetHunger(creature, creature.hunger + creature.species.hungerPerSecond * dt)

	if creature.produceAt and now >= creature.produceAt then
		produce(creature)
	end

	if behaviorOverride and behaviorOverride(creature, now, playerPositions) then
		return
	end

	-- Еда: цель ищется не чаще FOOD_SEARCH_INTERVAL.
	local target: ItemService.WorldItem? = nil
	if creature.hunger >= C.HUNGRY_FROM and creature.produceAt == nil then
		if creature.foodTargetUid then
			target = ItemService:Get(creature.foodTargetUid)
		end
		if target == nil and now >= creature.nextFoodSearchAt then
			creature.nextFoodSearchAt = now + C.FOOD_SEARCH_INTERVAL
			target = findFood(creature)
		end
		creature.foodTargetUid = if target then target.uid else nil
	else
		creature.foodTargetUid = nil
	end

	if target then
		local toFood = target.part.Position - creature.root.Position
		if Vector3.new(toFood.X, 0, toFood.Z).Magnitude <= C.EAT_DISTANCE then
			eat(creature, target, now)
			return
		end
		if now >= creature.nextHopAt and isGrounded(creature, now) then
			hop(creature, toFood, FOOD_APPROACH_SPEED_FACTOR, now)
			creature.nextHopAt = now + creature.species.hop.interval * 0.5 -- к еде прыгают чаще
		end
		return
	end

	if reactToPlayer(creature, now) then
		return
	end
	-- Ночью сытые дневные существа спят на месте.
	if isSleeping(creature) then
		return
	end
	if now >= creature.nextHopAt and isGrounded(creature, now) then
		local direction = Hop.wanderDirection(creature.root.Position, creature.home, creature.wanderRadius, random)
		hop(creature, direction, 1, now)
	end
end

local function tick(dt: number)
	local started = os.clock()
	table.clear(playerPositions)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			table.insert(playerPositions, root.Position)
		end
	end
	night = workspace:GetAttribute("IsNight") == true
	for _, creature in CreatureService:All() do
		updateCreature(creature, dt, started)
		if creature.root.Parent then
			local mood = Mood.pick({
				now = started,
				reaction = creature.reaction,
				eatUntil = creature.eatUntil,
				happyUntil = creature.happyUntil,
				hungry = creature.hunger >= C.HUNGRY_FROM,
				night = night,
				nightOnly = creature.species.nightOnly == true,
			})
			if mood ~= creature.mood then
				creature.mood = mood
				creature.model:SetAttribute("Mood", mood)
			end
		end
	end
	local elapsedMs = (os.clock() - started) * 1000
	statsTotal += elapsedMs
	statsTicks += 1
	statsMax = math.max(statsMax, elapsedMs)
end

-- Прыжок существа в направлении (для HostileService: та же физика, что у обычных).
function CreatureAI.Hop(_self, creature: any, direction: Vector3, speedFactor: number)
	hop(creature, direction, speedFactor, os.clock())
end

function CreatureAI.Start(_self)
	task.spawn(function()
		while true do
			local dt = task.wait(TICK)
			tick(dt)
		end
	end)

	if RunService:IsStudio() then
		task.spawn(function()
			while true do
				task.wait(STATS_INTERVAL)
				if statsTicks > 0 then
					print(string.format(
						"[SlimeWorld][CreatureAI] creatures=%d items=%d tick avg=%.3fms max=%.3fms (budget %dms)",
						CreatureService:Count(), ItemService:Count(), statsTotal / statsTicks, statsMax, C.AI_BUDGET_MS
					))
				end
				statsTotal, statsTicks, statsMax = 0, 0, 0
			end
		end)
	end
end

return CreatureAI
