--!strict
--[[
	RanchService — участки ранчо, загоны и всё, что в них происходит (FARMING.md).

	• Участок выдаётся при загрузке данных (атрибут игрока PlotIndex), освобождается при выходе.
	• Загоны строятся по data.ranch.corrals; существа из данных появляются внутри (state Penned).
	• Дикое/сбежавшее существо, оказавшееся внутри загона, становится Penned владельца загона.
	• Гармония пересчитывается каждые RECALC_INTERVAL; множитель настроения применяется к производству (хук CreatureAI).
	• Chord Gems: шанс CHORD_CHANCE на производство в Happy-загоне с подходящей парой видов.
	• Grumpy-загон без High Walls: шанс побега; сбежавший бродит у участка ESCAPED_LIFETIME и исчезает.
	• Auto-Feeder: выдаёт еду голодным из запаса (заполняется из пузырей через ProximityPrompt).
	• Auto-Collector: ресурсы загона складываются в data.drops (до DROPS_LIMIT), промпт «Collect» — в пузыри.
	  Вместе с полной кормушкой работает и без игрока: доход за отсутствие считает Logic/Offline при входе.
	• Чужие и агрессивные существа в загон не принимаются (их выносит за забор).
	• Промпт «Manage» у загона открывает окно на клиенте (RanchController). Действия — Remote CorralAction:
	  ("take", загон, вид, вариант?) — слайма в сумку; ("collect", загон); ("fill", загон).
	• Продажа — только на Sell Station в хабе (MapService/ShopService); на участке бака нет.
	Состав загона сохраняется в данных при каждом изменении (не каждый тик).

	API:
		RanchService:AddCorral(player)                 -- после покупки corral_2/3
		RanchService:RebuildCorral(player, index)      -- после улучшения загона
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Gameplay = require(Shared.Config.Gameplay)
local HarmonyConfig = require(Shared.Config.Harmony)
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)
local Harmony = require(Shared.Logic.Harmony)
local Diet = require(Shared.Logic.Diet)
local Bubbles = require(Shared.Logic.Bubbles)
local Capacity = require(Shared.Logic.Capacity)
local Offline = require(Shared.Logic.Offline)
local Guard = require(Shared.Util.Guard)
local Species = require(Shared.Config.Species)

local DataService = require(script.Parent.DataService)
local WeatherService = require(script.Parent.WeatherService)
local CreatureService = require(script.Parent.CreatureService)
local CreatureAI = require(script.Parent.CreatureAI)
local ItemService = require(script.Parent.ItemService)
local MapService = require(script.Parent.MapService)
local CaptureService = require(script.Parent.CaptureService)
local PhysicsService = game:GetService("PhysicsService")

local FENCE_GROUP = "CorralFence"
local PLAYER_GROUP = "Players"
local LOB_RANGE = 45 -- studs: бросок существа в свой загон с такого расстояния идёт по дуге
local LOB_ANGLE = math.rad(35)

local C = Gameplay.Corral
local CORRAL_INNER = 24 -- внутренний размер загона (studs)
local HALF = CORRAL_INNER / 2
local WALL_HEIGHT = 7
local HIGH_WALL_HEIGHT = 13
local PENNED_WANDER = 7
local ESCAPED_WANDER = 30
local TICK = 1
local FULL_NOTIFY_INTERVAL = 10
local COLLECTOR_NOTIFY_INTERVAL = 120
local ACTION_RANGE = 60 -- studs от центра загона: дальше действия окна загона не работают

local COLORS = {
	fence = Color3.fromHex("E0A866"),
	highFence = Color3.fromHex("B87A45"),
	floor = Color3.fromHex("C9A36B"),
	feeder = Color3.fromHex("F2B94B"),
	bin = Color3.fromHex("4A7DB8"),
	binDark = Color3.fromHex("34598A"),
	post = Color3.fromHex("A8693A"),
}
-- Таблички в стиле UI «Jelly Pop»: кремовая плашка, контур в цвет настроения загона.
local MOOD_COLORS = {
	Grumpy = Color3.fromHex("FF6262"),
	Content = Color3.fromHex("5FD68C"),
	Happy = Color3.fromHex("FFC93C"),
}
local PLATE_COLOR = Color3.fromHex("FFF6E5")
local INK = Color3.fromHex("3B2A4D")

type CorralRuntime = {
	index: number,
	center: Vector3,
	folder: Folder,
	label: TextLabel,
	feederPart: BasePart?,
	feederLabel: TextLabel?,
	collectorLabel: TextLabel?,
	collectorNotified: number,
	members: { [string]: boolean }, -- creatureId
	harmony: number,
	mood: Harmony.Mood,
	nextEscapeCheck: number,
	feederFood: { [string]: boolean }, -- uid еды, выданной кормушкой
}

type Ranch = {
	plot: MapService.PlotLayout,
	corrals: { CorralRuntime },
	folder: Folder, -- постройки игрока на участке
	sign: TextLabel,
	leaving: boolean,
	lastFullNotify: number,
	starters: { string }, -- слаймы новичка: не пойманные уходят вместе с ним
}

local RanchService = {
	Name = "RanchService",
}

local ranches: { [Player]: Ranch } = {}
local plotOwners: { [number]: Player } = {}
local creatureHome: { [string]: { player: Player, corral: CorralRuntime } } = {}
local produceProgress: { [string]: number } = {}
local random = Random.new()

local function notify(player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function billboard(parent: BasePart, height: number, size: Vector2): TextLabel
	local gui = Instance.new("BillboardGui")
	-- Размер в studs (Scale): вдали подписи уменьшаются вместе с миром и не наслаиваются друг на друга.
	gui.Size = UDim2.fromScale(size.X / 26, size.Y / 26)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	-- Кремовая плашка с тёмным контуром (контур перекрашивается по настроению загона).
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = PLATE_COLOR
	plate.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.3, 0)
	round.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Edge"
	stroke.Thickness = 3
	stroke.Color = INK
	stroke.Parent = plate
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.Parent = plate
	plate.Parent = gui
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = INK
	label.Parent = plate
	gui.Parent = parent
	return label
end

local function prompt(parent: BasePart, action: string, objectText: string, handler: (player: Player) -> ())
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.HoldDuration = 0
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(handler)
end

local function members(corral: CorralRuntime): { Harmony.Member }
	local list = {}
	for id in corral.members do
		local creature = CreatureService:Get(id)
		if creature then
			table.insert(list, { speciesId = creature.speciesId, hunger = creature.hunger })
		end
	end
	return list
end

local function memberCount(corral: CorralRuntime): number
	local n = 0
	for _ in corral.members do
		n += 1
	end
	return n
end

local function corralData(player: Player, index: number): any?
	local data = DataService:Get(player)
	return data and data.ranch.corrals[index]
end

local function persist(player: Player, corral: CorralRuntime)
	local ranch = ranches[player]
	if ranch == nil or ranch.leaving then
		return
	end
	local list = {}
	for id in corral.members do
		local creature = CreatureService:Get(id)
		if creature then
			table.insert(list, { speciesId = creature.speciesId, hunger = math.floor(creature.hunger), variant = creature.variant })
		end
	end
	DataService:Update(player, { "ranch", "corrals", tostring(corral.index), "creatures" }, function()
		return list
	end)
end

local function inside(corral: CorralRuntime, position: Vector3, margin: number): boolean
	local offset = position - corral.center
	return math.abs(offset.X) <= HALF + margin and math.abs(offset.Z) <= HALF + margin and offset.Y > -4 and offset.Y < 10
end

local function randomInside(corral: CorralRuntime): Vector3
	return corral.center + Vector3.new(random:NextNumber(-HALF + 3, HALF - 3), 2.5, random:NextNumber(-HALF + 3, HALF - 3))
end

local function refreshLabel(corral: CorralRuntime, comfort: number)
	local count = memberCount(corral)
	corral.label.Text = `Harmony {corral.harmony} · {corral.mood}\n{count}/{comfort} Mellows`
	local edge = (corral.label.Parent :: Instance):FindFirstChild("Edge") :: UIStroke?
	if edge then
		edge.Color = MOOD_COLORS[corral.mood] or INK
		edge.Thickness = 4
	end
end

-- Надписи на кормушке и сборнике: «Sunberry 12/30», «Drops 8/50».
local function refreshStores(player: Player, corral: CorralRuntime)
	local data = corralData(player, corral.index)
	if data == nil then
		return
	end
	if corral.feederLabel then
		local stock = data.feederStock
		local food = stock.itemId and Items[stock.itemId]
		corral.feederLabel.Text = if food and stock.count > 0 then `{food.displayName} {stock.count}/{C.FEEDER_CAPACITY}` else "Feeder empty"
	end
	if corral.collectorLabel then
		corral.collectorLabel.Text = `Drops {Offline.total(data.drops or {})}/{C.DROPS_LIMIT}`
	end
end

-- ===== Члены загона =====

local function addMember(player: Player, corral: CorralRuntime, creature: CreatureService.Creature)
	CreatureService:SetState(creature, "Penned", player.UserId)
	creature.home = corral.center
	creature.wanderRadius = PENNED_WANDER
	creature.zoneId = nil
	creature.escapeAt = nil
	corral.members[creature.id] = true
	creature.model:SetAttribute("Corral", `{player.UserId}_{corral.index}`) -- окно загона считает сытых по живым моделям
	creatureHome[creature.id] = { player = player, corral = corral }
end

local function spawnMember(player: Player, corral: CorralRuntime, speciesId: string, hunger: number, variant: string?)
	local position = randomInside(corral)
	local creature = CreatureService:Spawn(speciesId, CFrame.new(position), {
		state = "Penned",
		ownerUserId = player.UserId,
		hunger = hunger,
		wanderRadius = PENNED_WANDER,
		variant = variant,
	})
	if creature then
		addMember(player, corral, creature)
	end
end

local function escape(player: Player, corral: CorralRuntime, creature: CreatureService.Creature, plotCenter: Vector3)
	corral.members[creature.id] = nil
	creatureHome[creature.id] = nil
	produceProgress[creature.id] = nil
	creature.model:SetAttribute("Corral", nil)
	CreatureService:SetState(creature, "Escaped", nil)
	creature.home = plotCenter
	creature.wanderRadius = ESCAPED_WANDER
	creature.escapeAt = os.clock() + HarmonyConfig.ESCAPED_LIFETIME
	local away = Vector3.new(creature.root.Position.X - corral.center.X, 0, creature.root.Position.Z - corral.center.Z)
	local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
	creature.root.CFrame = CFrame.new(corral.center + direction * (HALF + 4) + Vector3.new(0, 4, 0))
	creature.root.AssemblyLinearVelocity = direction * 10 + Vector3.new(0, 10, 0)
	notify(player, "warning", `A grumpy {creature.species.displayName} escaped! Catch it back within 5 minutes.`)
end

-- ===== Постройки =====

local function buildCorral(player: Player, index: number, existing: CorralRuntime?): CorralRuntime?
	local ranch = ranches[player]
	local data = corralData(player, index)
	if ranch == nil or data == nil then
		return nil
	end
	local center = ranch.plot.corralCenters[index]
	if existing then
		existing.folder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = `Corral{index}`
	folder.Parent = ranch.folder

	local height = if data.highWalls then HIGH_WALL_HEIGHT else WALL_HEIGHT
	local color = if data.highWalls then COLORS.highFence else COLORS.fence
	part({ Name = "Floor", Size = Vector3.new(CORRAL_INNER, 0.2, CORRAL_INNER), Position = center + Vector3.new(0, 0.1, 0), Color = COLORS.floor, Material = Enum.Material.Ground, CanCollide = false, CanQuery = false }, folder)
	local span = CORRAL_INNER + 1
	-- Коллизия — невидимые стены; видимая часть — столбики и перекладины (без коллизии и лучей).
	local rails = if data.highWalls then { 0.3, 0.6, 0.92 } else { 0.35, 0.85 }
	for _, wall in {
		{ Vector3.new(0, 0, HALF + 0.5), Vector3.new(span, height, 1), Vector3.xAxis },
		{ Vector3.new(0, 0, -HALF - 0.5), Vector3.new(span, height, 1), Vector3.xAxis },
		{ Vector3.new(HALF + 0.5, 0, 0), Vector3.new(1, height, span), Vector3.zAxis },
		{ Vector3.new(-HALF - 0.5, 0, 0), Vector3.new(1, height, span), Vector3.zAxis },
	} do
		local base = center + wall[1]
		part({ Name = "FenceCollider", Size = wall[2], Position = base + Vector3.new(0, height / 2, 0), Transparency = 1, CanQuery = false, CollisionGroup = FENCE_GROUP }, folder)
		local along: Vector3 = wall[3]
		for _, fraction in rails do
			part({
				Name = "Rail",
				Size = if along == Vector3.xAxis then Vector3.new(span, 0.5, 0.4) else Vector3.new(0.4, 0.5, span),
				Position = base + Vector3.new(0, height * fraction, 0),
				Color = color,
				Material = Enum.Material.Wood,
				CanCollide = false,
				CanQuery = false,
			}, folder)
		end
		for i = 0, 6 do
			local offset = along * (-span / 2 + span * i / 6)
			part({ Name = "FencePost", Size = Vector3.new(0.8, height + 0.4, 0.8), Position = base + offset + Vector3.new(0, (height + 0.4) / 2, 0), Color = COLORS.post, Material = Enum.Material.Wood, CanCollide = false, CanQuery = false }, folder)
		end
	end
	local post = part({ Name = "Post", Size = Vector3.new(1, 1, 1), Position = center + Vector3.new(0, height + 1, -HALF - 0.5), Transparency = 1, CanCollide = false, CanQuery = false }, folder)
	local label = billboard(post, 2, Vector2.new(220, 56))

	-- Табличка «Manage» у передней стороны: окно загона (кто живёт, почему такое настроение, забрать в сумку).
	local signAt = center + Vector3.new(HALF - 3, 0, HALF + 2)
	part({ Name = "ManagePole", Size = Vector3.new(0.5, 3, 0.5), Position = signAt + Vector3.new(0, 1.5, 0), Color = COLORS.post, Material = Enum.Material.Wood, CanCollide = false, CanQuery = false }, folder)
	local board = part({ Name = "ManageBoard", Size = Vector3.new(3.4, 2, 0.3), CFrame = CFrame.new(signAt + Vector3.new(0, 3.4, 0.2)) * CFrame.Angles(math.rad(-12), 0, 0), Color = COLORS.fence, Material = Enum.Material.WoodPlanks, CanCollide = false, CanQuery = false }, folder)
	part({ Name = "ManagePaper", Size = Vector3.new(2.4, 1.5, 0.1), CFrame = board.CFrame * CFrame.new(0, 0, 0.18), Color = PLATE_COLOR, Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false }, folder)
	for line = 1, 3 do
		part({ Name = "ManageLine", Size = Vector3.new(if line == 3 then 1 else 1.7, 0.14, 0.06), CFrame = board.CFrame * CFrame.new(if line == 3 then -0.35 else 0, 0.75 - line * 0.38, 0.25), Color = INK, Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false }, folder)
	end
	local manage = Instance.new("ProximityPrompt")
	manage.Name = "CorralPrompt" -- ловит клиентский RanchController
	manage.ActionText = "Manage"
	manage.ObjectText = `Corral {index}`
	manage.MaxActivationDistance = 9
	manage.RequiresLineOfSight = false
	manage:SetAttribute("CorralIndex", index)
	manage:SetAttribute("OwnerUserId", player.UserId)
	manage.Parent = board

	local collectorLabel: TextLabel? = nil
	if data.collector then
		local at = center + Vector3.new(-HALF - 3, 0, 0)
		local silo = part({ Name = "AutoCollector", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.6, 4, 4), CFrame = CFrame.new(at + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.bin, Material = Enum.Material.Metal }, folder)
		for _, y in { 0.25, 3.45 } do
			part({ Name = "CollectorRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 4.4, 4.4), CFrame = CFrame.new(at + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.binDark, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
		end
		local glass = part({ Name = "CollectorDome", Shape = Enum.PartType.Ball, Size = Vector3.one * 3.6, Position = at + Vector3.new(0, 3.8, 0), Color = Color3.fromHex("BFEFFF"), Material = Enum.Material.Glass, Transparency = 0.45, CanCollide = false, CanQuery = false }, folder)
		-- Раструб смотрит в загон.
		part({ Name = "CollectorPipe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 1.4, 1.4), CFrame = CFrame.new(at + Vector3.new(2, 4.6, 0)) * CFrame.Angles(0, 0, math.rad(-18)), Color = COLORS.feeder, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
		part({ Name = "CollectorHorn", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 2.4, 2.4), CFrame = CFrame.new(at + Vector3.new(3.6, 4.1, 0)) * CFrame.Angles(0, 0, math.rad(-18)), Color = COLORS.feeder, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
		collectorLabel = billboard(glass, 3, Vector2.new(120, 30))
		prompt(silo, "Collect drops", `Corral {index}`, function(who)
			RanchService:Collect(who, player, index)
		end)
	end

	local feederPart: BasePart? = nil
	local feederLabel: TextLabel? = nil
	if data.feeder then
		feederPart = part({ Name = "AutoFeeder", Size = Vector3.new(4, 3, 4), Position = center + Vector3.new(HALF + 3, 1.5, 0), Color = COLORS.feeder, Material = Enum.Material.WoodPlanks }, folder)
		part({ Name = "FeederRoof", Size = Vector3.new(5, 0.4, 5), Position = center + Vector3.new(HALF + 3, 4.6, 0), Color = COLORS.post, Material = Enum.Material.WoodPlanks, CanCollide = false, CanQuery = false }, folder)
		for _, dz in { -2.2, 2.2 } do
			part({ Name = "FeederPost", Size = Vector3.new(0.4, 1.6, 0.4), Position = center + Vector3.new(HALF + 3, 3.8, dz), Color = COLORS.post, Material = Enum.Material.Wood, CanCollide = false, CanQuery = false }, folder)
		end
		feederLabel = billboard(feederPart :: BasePart, 5, Vector2.new(150, 30))
		prompt(feederPart :: BasePart, "Fill Feeder", `Corral {index}`, function(who)
			RanchService:FillFeeder(who, player, index)
		end)
	end

	local corral: CorralRuntime = existing or {
		index = index,
		center = center,
		folder = folder,
		label = label,
		feederPart = feederPart,
		feederLabel = feederLabel,
		collectorLabel = collectorLabel,
		collectorNotified = -math.huge,
		members = {},
		harmony = HarmonyConfig.BASE,
		mood = "Content",
		nextEscapeCheck = os.clock() + HarmonyConfig.ESCAPE_CHECK_INTERVAL,
		feederFood = {},
	}
	corral.folder = folder
	corral.label = label
	corral.feederPart = feederPart
	corral.feederLabel = feederLabel
	corral.collectorLabel = collectorLabel
	refreshStores(player, corral)
	refreshLabel(corral, C.COMFORT_CAPACITY[data.level] or C.COMFORT_CAPACITY[1])
	return corral
end

local function buildPlotStructures(player: Player, ranch: Ranch)
	local plot = ranch.plot
	local folder = ranch.folder

	local signPart = part({ Name = "OwnerSign", Size = Vector3.new(10, 4, 0.6), Position = plot.signPosition + Vector3.new(0, 4, 0), Color = COLORS.fence, Material = Enum.Material.WoodPlanks }, folder)
	ranch.sign = billboard(signPart, 3, Vector2.new(260, 50))
	ranch.sign.Text = `{player.DisplayName}'s Ranch`

end

-- ===== Жизненный цикл игрока =====

local function teleportHome(player: Player)
	local ranch = ranches[player]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if ranch == nil or character == nil or root == nil then
		return
	end
	character:SetAttribute("SpeedExempt", true)
	character:PivotTo(CFrame.lookAt(ranch.plot.spawnPosition, ranch.plot.center + Vector3.new(0, 3, 0)))
	task.delay(1, function()
		if character.Parent then
			character:SetAttribute("SpeedExempt", nil)
		end
	end)
end

-- Пока игрока не было: кормушка кормила, сборник собирал (Logic/Offline).
local function applyOffline(player: Player, data: any)
	local lastSeen = data.lastSeen or 0
	local away = os.time() - lastSeen
	if lastSeen <= 0 or away < Offline.MIN_SECONDS then
		return
	end
	local gained = 0
	for index, corral in data.ranch.corrals do
		local _, mood = Harmony.compute(corral.creatures, C.COMFORT_CAPACITY[corral.level] or C.COMFORT_CAPACITY[1])
		local result = Offline.simulate(corral, away, mood)
		if result.eaten > 0 then
			gained += result.gained
			DataService:Update(player, { "ranch", "corrals", tostring(index), "feederStock" }, function()
				return result.stock
			end)
			DataService:Update(player, { "ranch", "corrals", tostring(index), "drops" }, function()
				return result.drops
			end)
		end
	end
	if gained > 0 then
		-- Клиенту нужно время построить HUD, иначе тост никто не увидит.
		task.delay(6, function()
			if player.Parent then
				notify(player, "discovery", `While you were away your ranch gathered {gained} drops. Check the collectors!`)
			end
		end)
	end
end

local function onLoaded(player: Player, data: any)
	if ranches[player] then
		return
	end
	applyOffline(player, data)
	local plotIndex: number? = nil
	for index = 1, MapService.PLOT_COUNT do
		if plotOwners[index] == nil then
			plotIndex = index
			break
		end
	end
	if plotIndex == nil then
		-- Участок выдадим, как только кто-нибудь уйдёт (см. PlayerRemoving в Start).
		notify(player, "warning", "All ranch plots are taken. You will get one as soon as it frees up.")
		return
	end
	plotOwners[plotIndex] = player
	player:SetAttribute("PlotIndex", plotIndex)

	local plot = MapService:GetPlot(plotIndex)
	local folder = Instance.new("Folder")
	folder.Name = `Ranch_{player.UserId}`
	folder.Parent = plot.folder
	local ranch: Ranch = {
		plot = plot,
		corrals = {},
		folder = folder,
		sign = nil :: any,
		leaving = false,
		lastFullNotify = -math.huge,
		starters = {},
	}
	ranches[player] = ranch
	buildPlotStructures(player, ranch)

	for index, saved in data.ranch.corrals do
		local corral = buildCorral(player, index, nil)
		if corral then
			ranch.corrals[index] = corral
			for _, entry in saved.creatures do
				spawnMember(player, corral, entry.speciesId, entry.hunger, entry.variant)
			end
		end
	end
	print(`[SlimeWorld][RanchService] plot {plotIndex} → {player.Name}, corrals {#ranch.corrals}`)
	teleportHome(player)
end

local function onRemoving(player: Player)
	local ranch = ranches[player]
	if ranch == nil then
		return
	end
	ranch.leaving = true
	for _, id in ranch.starters do
		local creature = CreatureService:Get(id)
		if creature and creature.state == "Wild" then
			CreatureService:Despawn(id)
		end
	end
	for _, corral in ranch.corrals do
		for id in corral.members do
			creatureHome[id] = nil
			produceProgress[id] = nil
			CreatureService:Despawn(id)
		end
		for uid in corral.feederFood do
			ItemService:Despawn(uid)
		end
	end
	ranch.folder:Destroy()
	ranches[player] = nil
	local index = player:GetAttribute("PlotIndex")
	if type(index) == "number" and plotOwners[index] == player then
		plotOwners[index] = nil
	end
end

-- ===== Тик =====

-- Вынести существо за забор (чужое или агрессивное): к передней стороне загона.
local function pushOut(corral: CorralRuntime, creature: CreatureService.Creature)
	creature.root.CFrame = CFrame.new(corral.center + Vector3.new(random:NextNumber(-8, 8), 4, HALF + 6))
	creature.root.AssemblyLinearVelocity = Vector3.new(0, 10, 14)
	creature.home = corral.center + Vector3.new(0, 0, HALF + 14)
end

local function tryPen(creature: CreatureService.Creature, now: number)
	for player, ranch in ranches do
		for _, corral in ranch.corrals do
			if inside(corral, creature.root.Position, -0.5) then
				-- Чужой слайм в загоне портил бы гармонию хозяину, а агрессивный — кусал бы его на ферме.
				local foreign = creature.releasedBy ~= nil and creature.releasedBy ~= player.UserId
				if foreign or creature.species.hostile then
					pushOut(corral, creature)
					return
				end
				local data = corralData(player, corral.index)
				if data == nil then
					return
				end
				if memberCount(corral) >= C.HARD_LIMIT then
					if now - ranch.lastFullNotify > FULL_NOTIFY_INTERVAL then
						ranch.lastFullNotify = now
						notify(player, "warning", `Corral {corral.index} is full ({C.HARD_LIMIT})`)
					end
					return
				end
				addMember(player, corral, creature)
				persist(player, corral)
				notify(player, "info", `{creature.species.displayName} joined Corral {corral.index}`)
				return
			end
		end
	end
end

local function feed(player: Player, corral: CorralRuntime, data: any)
	if not data.feeder or data.feederStock.count <= 0 or data.feederStock.itemId == nil then
		return
	end
	for uid in corral.feederFood do
		if ItemService:Get(uid) == nil then
			corral.feederFood[uid] = nil
		end
	end
	local pending = 0
	for _ in corral.feederFood do
		pending += 1
	end
	local food = Items[data.feederStock.itemId]
	local hungry = 0
	for id in corral.members do
		local creature = CreatureService:Get(id)
		if creature and creature.hunger >= Gameplay.Creature.HUNGRY_FROM and creature.produceAt == nil and Diet.evaluate(creature.species, food) then
			hungry += 1
		end
	end
	local toSpawn = math.min(hungry - pending, data.feederStock.count)
	if toSpawn <= 0 then
		return
	end
	local spawned = 0
	for _ = 1, toSpawn do
		local item = ItemService:Spawn(food.id, CFrame.new(corral.center + Vector3.new(random:NextNumber(-3, 3), 2, random:NextNumber(-3, 3))))
		if item then
			item.part:SetAttribute("NoAutoUntil", workspace:GetServerTimeNow() + 60) -- автопылесос хозяина не крадёт корм
			corral.feederFood[item.uid] = true
			spawned += 1
		end
	end
	if spawned == 0 then
		return -- предел предметов на сервере: еда остаётся в кормушке
	end
	DataService:Update(player, { "ranch", "corrals", tostring(corral.index), "feederStock" }, function(old)
		local count = old.count - spawned
		return { itemId = if count > 0 then old.itemId else nil, count = count }
	end)
	refreshStores(player, corral)
end

local function updateCorral(player: Player, ranch: Ranch, corral: CorralRuntime, now: number, recalc: boolean)
	local data = corralData(player, corral.index)
	if data == nil then
		return
	end
	-- Удержание: перепрыгнувшие забор возвращаются в центр.
	for id in corral.members do
		local creature = CreatureService:Get(id)
		if creature and not inside(corral, creature.root.Position, 3) then
			creature.root.CFrame = CFrame.new(randomInside(corral))
			creature.root.AssemblyLinearVelocity = Vector3.zero
		end
	end

	if recalc then
		local comfort = C.COMFORT_CAPACITY[data.level] or C.COMFORT_CAPACITY[1]
		corral.harmony, corral.mood = Harmony.compute(members(corral), comfort)
		refreshLabel(corral, comfort)
	end

	feed(player, corral, data)

	if now >= corral.nextEscapeCheck then
		corral.nextEscapeCheck = now + HarmonyConfig.ESCAPE_CHECK_INTERVAL
		if corral.mood == "Grumpy" and not data.highWalls then
			local escaped = false
			for id in table.clone(corral.members) do
				local creature = CreatureService:Get(id)
				if creature and random:NextNumber() < HarmonyConfig.ESCAPE_CHANCE then
					escape(player, corral, creature, ranch.plot.center)
					escaped = true
				end
			end
			if escaped then
				persist(player, corral)
			end
		end
	end
end

local function tick(recalc: boolean)
	local now = os.clock()
	for _, creature in CreatureService:All() do
		if creature.state == "Escaped" then
			if creature.escapeAt and now >= creature.escapeAt then
				CreatureService:Despawn(creature.id)
				continue
			end
		end
		if creature.state ~= "Penned" then
			tryPen(creature, now)
		end
	end
	for player, ranch in ranches do
		for _, corral in ranch.corrals do
			updateCorral(player, ranch, corral, now, recalc)
		end
	end
end

-- Хук производства: множитель настроения (с дробным накоплением) и Chord Gems.
local function produceHook(creature: any, resourceId: string, count: number): { [string]: number }
	local home = creatureHome[creature.id]
	if home == nil then
		return { [resourceId] = count }
	end
	local corral = home.corral
	local multiplier = HarmonyConfig.MULTIPLIER[corral.mood]
		* WeatherService:Get("meadow").produceMult -- погода над ранчо (дождь +25%)
	local progress = (produceProgress[creature.id] or 0) + count * multiplier
	local whole = math.floor(progress)
	produceProgress[creature.id] = progress - whole
	local outputs: { [string]: number } = {}
	if whole > 0 then
		outputs[resourceId] = whole
	end
	local chord = Harmony.chordFor(members(corral), corral.mood)
	if chord and random:NextNumber() < HarmonyConfig.CHORD_CHANCE then
		outputs[chord] = 1
		notify(home.player, "discovery", `Chord Gem! {Items[chord].displayName}`)
	end

	-- Auto-Collector: что влезло — в сборник, остальное падает на землю как обычно.
	local data = corralData(home.player, corral.index)
	if data and data.collector and next(outputs) then
		local drops = table.clone(data.drops or {})
		local space = C.DROPS_LIMIT - Offline.total(drops)
		local stored = 0
		for itemId, n in table.clone(outputs) do
			local take = math.min(n, space)
			if take > 0 then
				drops[itemId] = (drops[itemId] or 0) + take
				outputs[itemId] = if n > take then n - take else nil
				space -= take
				stored += take
			end
		end
		if stored > 0 then
			DataService:Update(home.player, { "ranch", "corrals", tostring(corral.index), "drops" }, function()
				return drops
			end)
			refreshStores(home.player, corral)
			Net.fireAllClients("FxEvent", "produce", creature.root.Position, creature.species.color)
		end
		if space <= 0 and os.clock() - corral.collectorNotified > COLLECTOR_NOTIFY_INTERVAL then
			corral.collectorNotified = os.clock()
			notify(home.player, "info", `Corral {corral.index}: the collector is full`)
		end
	end
	return outputs
end

-- ===== API =====

-- Перерождение: снести участок и собрать заново по текущим данным (загоны уже сброшены в профиле).
function RanchService.Rebuild(_self, player: Player)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	onRemoving(player)
	onLoaded(player, data)
end

-- Новичку: первые слаймы прямо на ферме, а не в полутора сотнях метров (GoalsService, первый шаг пути).
function RanchService.StarterMellows(_self, player: Player)
	local ranch = ranches[player]
	if ranch == nil then
		return
	end
	for i, offset in { Vector3.new(6, 4, 14), Vector3.new(18, 4, 8), Vector3.new(10, 4, 2) } do
		local creature = CreatureService:Spawn(if i == 2 then "sproutling" else "mossbun", CFrame.new(ranch.plot.center + offset), { wanderRadius = 7, hunger = 50, force = true })
		if creature then
			table.insert(ranch.starters, creature.id)
		end
	end
end

-- Первая еда рядом с загоном 1: любимый корнеплод Mossbun.
function RanchService.StarterFood(_self, player: Player)
	local ranch = ranches[player]
	local corral = ranch and ranch.corrals[1]
	if corral == nil then
		return
	end
	for i = 1, 4 do
		ItemService:Spawn("rootbulb", CFrame.new(corral.center + Vector3.new(-6 + i * 3, 3, HALF + 6)), { protectFor = player.UserId, protectSeconds = 60 })
	end
end

function RanchService.TeleportHome(_self, player: Player)
	teleportHome(player)
end

function RanchService.AddCorral(_self, player: Player)
	local ranch = ranches[player]
	local data = DataService:Get(player)
	if ranch == nil or data == nil then
		return
	end
	local index = #data.ranch.corrals
	if ranch.corrals[index] == nil then
		ranch.corrals[index] = buildCorral(player, index, nil) :: CorralRuntime
	end
end

function RanchService.RebuildCorral(_self, player: Player, index: number)
	local ranch = ranches[player]
	if ranch == nil or ranch.corrals[index] == nil then
		return
	end
	buildCorral(player, index, ranch.corrals[index])
end

-- Переносит еду одного вида из пузырей в кормушку (только владелец).
function RanchService.FillFeeder(_self, who: Player, owner: Player, index: number)
	if who ~= owner then
		notify(who, "warning", "This is not your ranch")
		return
	end
	local data = DataService:Get(owner)
	local corral = corralData(owner, index)
	if data == nil or corral == nil then
		return
	end
	local stock = corral.feederStock
	local space = C.FEEDER_CAPACITY - stock.count
	if space <= 0 then
		notify(owner, "warning", "Feeder is full")
		return
	end
	local newBubbles = table.clone(data.bubbles)
	local itemId: string? = stock.itemId
	local moved = 0
	for slot, bubble in data.bubbles do
		local b = bubble :: any
		if b.kind == "item" and Items[b.itemId] and Items[b.itemId].kind == "Food" and (itemId == nil or b.itemId == itemId) then
			itemId = b.itemId
			local take = math.min(b.count, space - moved)
			moved += take
			newBubbles[slot] = if take >= b.count then { kind = "empty" } else { kind = "item", itemId = b.itemId, count = b.count - take }
			if moved >= space then
				break
			end
		end
	end
	if moved == 0 or itemId == nil then
		notify(owner, "warning", if stock.itemId then `Bring {Items[stock.itemId].displayName} to refill` else "Catch some food first")
		return
	end
	DataService:Update(owner, { "bubbles" }, function()
		return newBubbles
	end)
	if owner.Character then
		owner.Character:SetAttribute("Bubbles", Bubbles.encode(newBubbles))
	end
	DataService:Update(owner, { "ranch", "corrals", tostring(index), "feederStock" }, function(old)
		return { itemId = itemId, count = old.count + moved }
	end)
	local ranch = ranches[owner]
	if ranch and ranch.corrals[index] then
		refreshStores(owner, ranch.corrals[index])
	end
	notify(owner, "info", `Feeder: +{moved} {Items[itemId :: string].displayName}`)
end

-- Содержимое Auto-Collector → пузыри (сколько влезет). Возвращает, сколько забрано.
function RanchService.Collect(_self, who: Player, owner: Player, index: number): number
	if who ~= owner then
		notify(who, "warning", "This is not your ranch")
		return 0
	end
	local data = DataService:Get(owner)
	local corral = corralData(owner, index)
	if data == nil or corral == nil then
		return 0
	end
	local drops = table.clone(corral.drops or {})
	if next(drops) == nil then
		notify(owner, "info", "The collector is empty")
		return 0
	end
	local bubbles = data.bubbles
	local stackMax = Capacity.stackMax(data)
	local moved = 0
	for itemId, n in table.clone(drops) do
		for _ = 1, n do
			local nextBubbles = Bubbles.withInserted(bubbles, data.wandCapacity, { kind = "item", itemId = itemId }, stackMax)
			if nextBubbles == nil then
				break
			end
			bubbles = nextBubbles
			moved += 1
			drops[itemId] = if drops[itemId] > 1 then drops[itemId] - 1 else nil
		end
	end
	if moved == 0 then
		notify(owner, "warning", "Your tank is full: sell something first")
		return 0
	end
	DataService:Update(owner, { "ranch", "corrals", tostring(index), "drops" }, function()
		return drops
	end)
	DataService:Update(owner, { "bubbles" }, function()
		return bubbles
	end)
	if owner.Character then
		owner.Character:SetAttribute("Bubbles", Bubbles.encode(bubbles))
	end
	local ranch = ranches[owner]
	if ranch and ranch.corrals[index] then
		refreshStores(owner, ranch.corrals[index])
	end
	notify(owner, "sale", `Collected {moved} drops{if next(drops) then " (tank is full)" else ""}`)
	return moved
end

-- Забрать существо из своего загона в сумку. Пылесосом загоны не трогаются намеренно (автоприцел
-- высасывал ферму), поэтому достать слайма можно только через окно загона.
function RanchService.TakeCreature(_self, player: Player, index: number, speciesId: string, variant: string?): (boolean, string?)
	local ranch = ranches[player]
	local data = DataService:Get(player)
	local corral = ranch and ranch.corrals[index]
	if ranch == nil or data == nil or corral == nil or ranch.leaving then
		return false, "No such corral"
	end
	local found: CreatureService.Creature? = nil
	for id in corral.members do
		local creature = CreatureService:Get(id)
		if creature and creature.speciesId == speciesId and creature.variant == variant then
			found = creature
			break
		end
	end
	if found == nil then
		return false, "It is not here any more"
	end
	local newBag = Bubbles.bagInserted(data.slimeBag or {}, Capacity.bag(data, os.time()), {
		kind = "creature",
		speciesId = found.speciesId,
		hunger = math.floor(found.hunger),
		variant = found.variant,
	})
	if newBag == nil then
		return false, "Your slime bag is full"
	end
	Net.fireAllClients("FxEvent", "suck", player.UserId, found.id, found.root.Position)
	CreatureService:Despawn(found.id) -- слушатель Despawned убирает из загона и сохраняет состав
	DataService:Update(player, { "slimeBag" }, function()
		return newBag
	end)
	return true, nil
end

local function onCorralAction(player: Player, action: string, index: number, speciesId: string?, variant: string?): any
	local ranch = ranches[player]
	local corral = ranch and ranch.corrals[index]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if corral == nil or root == nil then
		return { ok = false, reason = "No such corral" }
	end
	if (root.Position - corral.center).Magnitude > ACTION_RANGE then
		return { ok = false, reason = "Come closer to the corral" }
	end
	if action == "take" then
		if speciesId == nil then
			return { ok = false, reason = "Choose a Mellow" }
		end
		local ok, reason = RanchService:TakeCreature(player, index, speciesId, variant)
		return { ok = ok, reason = reason }
	elseif action == "collect" then
		return { ok = RanchService:Collect(player, player, index) > 0 }
	end
	RanchService:FillFeeder(player, player, index)
	return { ok = true }
end

-- Игроки проходят сквозь забор загона, существа — нет.
local function setupCollisionGroups()
	PhysicsService:RegisterCollisionGroup(FENCE_GROUP)
	PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(FENCE_GROUP, PLAYER_GROUP, false)
end

local function tagCharacter(character: Model)
	local function apply(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = PLAYER_GROUP
		end
	end
	for _, descendant in character:GetDescendants() do
		apply(descendant)
	end
	character.DescendantAdded:Connect(apply)
end

-- Бросок существа в сторону своего загона — по дуге в центр загона.
local function lobTarget(player: Player, origin: Vector3, direction: Vector3): CaptureService.LobTarget?
	local ranch = ranches[player]
	if ranch == nil then
		return nil
	end
	local flatDir = Vector3.new(direction.X, 0, direction.Z)
	if flatDir.Magnitude < 1e-3 then
		return nil
	end
	flatDir = flatDir.Unit
	local best: CaptureService.LobTarget? = nil
	local bestDistance = math.huge
	for _, corral in ranch.corrals do
		local offset = Vector3.new(corral.center.X - origin.X, 0, corral.center.Z - origin.Z)
		local distance = offset.Magnitude
		if inside(corral, origin, 0) then
			continue -- стоишь внутри — обычный бросок
		end
		if distance <= LOB_RANGE and distance < bestDistance and math.acos(math.clamp(flatDir:Dot(offset.Unit), -1, 1)) <= LOB_ANGLE then
			local data = corralData(player, corral.index)
			local height = if data and data.highWalls then HIGH_WALL_HEIGHT else WALL_HEIGHT
			bestDistance = distance
			best = { position = corral.center + Vector3.new(0, 1.5, 0), clearHeight = height + 4 }
		end
	end
	return best
end

function RanchService.Start(_self)
	CreatureAI:SetProduceHook(produceHook)
	setupCollisionGroups()
	CaptureService:SetLobResolver(lobTarget)
	local function watchBody(player: Player)
		if player.Character then
			tagCharacter(player.Character)
		end
		player.CharacterAdded:Connect(tagCharacter)
	end
	Players.PlayerAdded:Connect(watchBody)
	for _, player in Players:GetPlayers() do
		watchBody(player)
	end

	DataService.PlayerLoaded:Connect(onLoaded)
	Players.PlayerRemoving:Connect(function(player)
		local had = ranches[player] ~= nil
		onRemoving(player)
		if not had then
			return
		end
		-- Участок освободился: отдать тому, кому не хватило при входе.
		for _, waiting in Players:GetPlayers() do
			local data = DataService:Get(waiting)
			if waiting ~= player and data and ranches[waiting] == nil then
				onLoaded(waiting, data)
				notify(waiting, "discovery", "A ranch plot is free: welcome home!")
				break
			end
		end
	end)

	Net.onServerInvoke("CorralAction", {
		function(value)
			return value == "take" or value == "collect" or value == "fill"
		end,
		function(value)
			return Guard.integer(value, 1, C.MAX_CORRALS)
		end,
		function(value)
			return value == nil or (Guard.string(value, 24) and Species[value :: string] ~= nil)
		end,
		function(value)
			return value == nil or Guard.string(value, 16)
		end,
	}, { perSecond = 4, burst = 8 }, onCorralAction)
	local function watchCharacter(player: Player)
		player.CharacterAdded:Connect(function()
			task.wait(0.2)
			teleportHome(player)
		end)
	end
	Players.PlayerAdded:Connect(watchCharacter)
	for _, player in Players:GetPlayers() do
		watchCharacter(player)
	end

	-- Существо загона исчезло (поймано владельцем, упало) — убрать из состава.
	CreatureService.Despawned:Connect(function(creature)
		local home = creatureHome[creature.id]
		if home == nil then
			return
		end
		creatureHome[creature.id] = nil
		produceProgress[creature.id] = nil
		home.corral.members[creature.id] = nil
		persist(home.player, home.corral)
	end)

	task.spawn(function()
		local elapsed = 0
		while true do
			task.wait(TICK)
			elapsed += TICK
			local recalc = elapsed >= HarmonyConfig.RECALC_INTERVAL
			if recalc then
				elapsed = 0
			end
			tick(recalc)
		end
	end)
end

return RanchService
