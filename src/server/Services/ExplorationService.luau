--!strict
--[[
	ExplorationService — сундуки, секреты, ритуалы (Config/Exploration, Logic/Loot). Всё решает сервер.

	Сундук: модель с ProximityPrompt «Open». Проверки: данные загружены, игрок рядом (по серверной позиции),
	  Loot.chestStatus (уже открыт / таймер / линза / печать ритуала / мощность). Отметка открытия — ДО выдачи награды
	  (двойное нажатие или повтор запроса награду не удвоят). Состояние у каждого игрока своё: открытые уникальные
	  сундуки клиент показывает открытыми (ExplorationController), остальным они видны закрытыми.
	Секреты: раз в секунду позиция каждого игрока сверяется с ненайденными секретами его зоны.
	Ритуалы: «any» — шаги в любом порядке, прогресс сохраняется; «ordered» — по порядку за timeLimit (прогресс в сессии).
	Клиенту: ExploreEvent("chest", id, given) / ("secret", id, sparks) / ("rite", riteId, stepId, done) / ("denied", id, reason).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Exploration = require(Shared.Config.Exploration)
local Vacuums = require(Shared.Config.Vacuums)
local Loot = require(Shared.Logic.Loot)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local RewardService = require(script.Parent.RewardService)
local ZoneGuardService = require(script.Parent.ZoneGuardService)

local ExplorationService = {
	Name = "ExplorationService",
}

local SECRET_TICK = 1
local random = Random.new()
local folder: Folder
local chestModels: { [string]: Model } = {}
local orderedProgress: { [Player]: { [string]: { step: number, started: number } } } = {}

local function rand(): number
	return random:NextNumber()
end

-- Точка на земле для объекта конфига (пещера → пол зала, явная Y → как есть).
local function placeAt(at: Vector3, cave: string?): Vector3
	if cave then
		local floor = MapService:CaveFloor(cave)
		if floor then
			return Vector3.new(at.X, floor, at.Z)
		end
	end
	if at.Y ~= 0 then
		return at
	end
	return Vector3.new(at.X, MapService:GroundAt(at.X, at.Z), at.Z)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function stateOf(data: any): Loot.PlayerExploration
	return data.exploration
end

local function hasLens(data: any): boolean
	return data.upgrades.seeker_lens ~= nil
end

local function power(data: any): number
	return Vacuums.get(data.vacuums.equipped).power
end

-- ===== Модели =====

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Сундук: корпус, крышка (отдельная модель «Lid» с шарниром по задней кромке), обвязка по виду, замок и свет.
-- Сундуки разных видов отличаются материалом, обвязкой и деталями, а не только цветом.
local function buildChest(def: Exploration.ChestDef): Model
	local tier = Exploration.TIERS[def.tier]
	local size = tier.size
	local c = tier.colors
	local base = placeAt(def.at, def.cave)
	local origin = CFrame.new(base) * CFrame.Angles(0, math.rad(def.yaw or random:NextNumber(0, 360)), 0)

	local model = Instance.new("Model")
	model.Name = `Chest_{def.id}`
	local bodyHeight = size.Y * 0.62
	local bodyMaterial = if def.tier == "starlit" then Enum.Material.Marble elseif def.tier == "gilded" then Enum.Material.WoodPlanks else Enum.Material.Wood
	local body = block(model, "Body", Vector3.new(size.X, bodyHeight, size.Z), origin * CFrame.new(0, bodyHeight / 2, 0), c.body, bodyMaterial)
	body.CanCollide = true
	body.CanQuery = true
	model.PrimaryPart = body
	-- Обвязка: полосы по корпусу (у Mossy — мох поверх дерева, у Bronze — металл, у Gilded — золото, у Starlit — светлое серебро).
	local trimMaterial = if def.tier == "mossy" then Enum.Material.Grass else Enum.Material.Metal
	for _, x in { -size.X * 0.32, size.X * 0.32 } do
		block(model, "Band", Vector3.new(0.28, bodyHeight + 0.06, size.Z + 0.08), origin * CFrame.new(x, bodyHeight / 2, 0), c.trim, trimMaterial)
	end
	block(model, "Rim", Vector3.new(size.X + 0.1, 0.22, size.Z + 0.1), origin * CFrame.new(0, bodyHeight - 0.1, 0), c.trim, trimMaterial)
	if def.tier == "mossy" then
		-- Мох и травинки на крышке будут на крышке; на корпусе — пара листьев у основания.
		block(model, "Moss", Vector3.new(size.X * 0.7, 0.18, 0.5), origin * CFrame.new(0, 0.09, size.Z / 2 - 0.1), Color3.fromHex("6E9F4A"), Enum.Material.Grass)
	elseif def.tier == "gilded" or def.tier == "starlit" then
		-- Ножки-лапки по углам.
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				block(model, "Foot", Vector3.new(0.45, 0.3, 0.45), origin * CFrame.new(sx * (size.X / 2 - 0.25), 0.1, sz * (size.Z / 2 - 0.25)), c.trim, Enum.Material.Metal)
			end
		end
	end

	-- Крышка: свой набор деталей, шарнир — задняя верхняя кромка корпуса (клиент поворачивает модель «Lid» вокруг Hinge).
	local lid = Instance.new("Model")
	lid.Name = "Lid"
	local lidHeight = size.Y - bodyHeight
	local hinge = block(lid, "Hinge", Vector3.new(size.X, 0.1, 0.1), origin * CFrame.new(0, bodyHeight, -size.Z / 2), c.trim, Enum.Material.Metal)
	hinge.Transparency = 1
	lid.PrimaryPart = hinge
	local lidTop = block(lid, "LidTop", Vector3.new(size.X + 0.06, lidHeight, size.Z + 0.06), origin * CFrame.new(0, bodyHeight + lidHeight / 2, 0), c.body, bodyMaterial)
	if def.tier ~= "mossy" then
		-- Скруглённый верх (цилиндр вдоль крышки).
		local arch = block(lid, "Arch", Vector3.new(size.X + 0.04, size.Z * 0.98, size.Z * 0.98), origin * CFrame.new(0, bodyHeight + lidHeight * 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), c.body, bodyMaterial)
		arch.Shape = Enum.PartType.Cylinder
		arch.Size = Vector3.new(size.X + 0.04, size.Z * 0.9, size.Z * 0.9)
		arch.CFrame = origin * CFrame.new(0, bodyHeight + lidHeight * 0.4, 0)
		lidTop.Size = Vector3.new(size.X + 0.06, lidHeight * 0.5, size.Z + 0.06)
		lidTop.CFrame = origin * CFrame.new(0, bodyHeight + lidHeight * 0.25, 0)
	else
		block(lid, "MossTop", Vector3.new(size.X * 0.85, 0.2, size.Z * 0.7), origin * CFrame.new(0.2, size.Y + 0.05, 0.1), Color3.fromHex("6E9F4A"), Enum.Material.Grass)
	end
	for _, x in { -size.X * 0.32, size.X * 0.32 } do
		block(lid, "LidBand", Vector3.new(0.3, lidHeight + 0.08, size.Z + 0.12), origin * CFrame.new(x, bodyHeight + lidHeight / 2, 0), c.trim, trimMaterial)
	end
	-- Замок спереди.
	block(lid, "Lock", Vector3.new(0.5, 0.6, 0.18), origin * CFrame.new(0, bodyHeight + 0.05, size.Z / 2 + 0.08), c.trim, Enum.Material.Metal)
	if def.tier == "starlit" then
		-- Звёздочка на крышке и тонкий светящийся шов.
		block(lid, "Star", Vector3.new(0.6, 0.6, 0.12), origin * CFrame.new(0, size.Y - 0.1, size.Z / 2 - 0.2) * CFrame.Angles(0, 0, math.rad(45)), c.glow, Enum.Material.Neon)
		block(model, "Seam", Vector3.new(size.X + 0.02, 0.08, size.Z + 0.02), origin * CFrame.new(0, bodyHeight + 0.02, 0), c.glow, Enum.Material.Neon)
	end
	lid.Parent = model

	-- Мягкий свет изнутри (клиент разгорает его при открытии).
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow.Color = c.glow
	glow.Range = 0
	glow.Brightness = 2
	glow.Shadows = false
	glow.Parent = body

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChestPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = tier.displayName
	prompt.HoldDuration = if tier.unique then 0.6 else 0.3
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model:SetAttribute("ChestId", def.id)
	model:SetAttribute("Tier", def.tier)
	if def.veiled then
		-- Невидим, пока у игрока нет Seeker Lens (клиент проявляет его локально).
		model:SetAttribute("Veiled", true)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d:SetAttribute("BaseTransparency", d.Transparency)
				d.Transparency = 1
				d.CanCollide = false
			end
		end
		-- Подсказку «Open» клиент прячет локально, пока нет линзы; сервер всё равно проверяет линзу при открытии.
	end
	CollectionService:AddTag(model, "Chest")
	model.Parent = folder
	return model
end

local RITE_LOOK: { [string]: { color: Color3, glow: Color3 } } = {
	signal_fires = { color = Color3.fromHex("6B5B4A"), glow = Color3.fromHex("FFB347") },
	echo_stones = { color = Color3.fromHex("6E6A8C"), glow = Color3.fromHex("9FFFD0") },
	cold_hearths = { color = Color3.fromHex("5E6C9C"), glow = Color3.fromHex("8FF3FF") },
	kiln_seals = { color = Color3.fromHex("4A3A36"), glow = Color3.fromHex("FF8A3D") },
}

-- Объект ритуала: жаровня (огни), стоячий камень с зарубками (эхо) или каменная печать (Kiln).
local function buildRiteStep(rite: Exploration.RiteDef, step: any): Model
	local look = RITE_LOOK[rite.id]
	local base = placeAt(step.at, step.cave)
	local origin = CFrame.new(base)
	local model = Instance.new("Model")
	model.Name = `Rite_{step.id}`
	local core: Part
	local flame: Part
	if rite.id == "signal_fires" or rite.id == "cold_hearths" then
		block(model, "Stand", Vector3.new(1.2, 3.2, 1.2), origin * CFrame.new(0, 1.6, 0), look.color, Enum.Material.Cobblestone).CanCollide = true
		core = block(model, "Bowl", Vector3.new(3, 0.8, 3), origin * CFrame.new(0, 3.4, 0), Color3.fromHex("3E3A36"), Enum.Material.Metal)
		core.Shape = Enum.PartType.Cylinder
		core.CFrame = origin * CFrame.new(0, 3.4, 0) * CFrame.Angles(0, 0, math.rad(90))
		core.Size = Vector3.new(0.8, 3, 3)
		flame = block(model, "Flame", Vector3.new(1.4, 1.8, 1.4), origin * CFrame.new(0, 4.6, 0), look.glow, Enum.Material.Neon)
		flame.Shape = Enum.PartType.Ball
	elseif rite.id == "echo_stones" then
		core = block(model, "Stone", Vector3.new(2.6, 6, 1.6), origin * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(4)), look.color, Enum.Material.Slate)
		core.CanCollide = true
		for i = 1, step.marks or 1 do
			block(model, "Mark", Vector3.new(0.25, 1.1, 0.1), origin * CFrame.new(-0.9 + i * 0.4, 3.6, 0.82), look.glow, Enum.Material.Neon)
		end
		flame = block(model, "Glow", Vector3.new(2.7, 0.2, 1.7), origin * CFrame.new(0, 0.2, 0), look.glow, Enum.Material.Neon)
	else
		core = block(model, "Seal", Vector3.new(4, 4, 0.8), origin * CFrame.new(0, 2.4, 0), look.color, Enum.Material.Basalt)
		core.Shape = Enum.PartType.Cylinder
		core.Size = Vector3.new(0.8, 4.2, 4.2)
		core.CFrame = origin * CFrame.new(0, 2.4, 0) * CFrame.Angles(0, math.rad(90), 0)
		core.CanCollide = true
		flame = block(model, "Rune", Vector3.new(0.4, 1.6, 1.6), origin * CFrame.new(0, 2.4, 0.42) * CFrame.Angles(0, math.rad(90), math.rad(45)), look.glow, Enum.Material.Neon)
	end
	flame.Transparency = 0.6
	local light = Instance.new("PointLight")
	light.Name = "RiteLight"
	light.Color = look.glow
	light.Range = 0
	light.Shadows = false
	light.Parent = flame
	model.PrimaryPart = core
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RitePrompt"
	prompt.ActionText = step.label
	prompt.ObjectText = rite.displayName
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = core
	model:SetAttribute("RiteId", rite.id)
	model:SetAttribute("StepId", step.id)
	CollectionService:AddTag(model, "RiteStep")
	model.Parent = folder
	return model
end

-- ===== Действия =====

local function deny(player: Player, id: string, reason: string)
	Net.fireClient("ExploreEvent", player, "denied", id, reason)
end

local function openChest(player: Player, def: Exploration.ChestDef)
	local data = DataService:Get(player)
	local root = rootOf(player)
	local model = chestModels[def.id]
	if data == nil or root == nil or model == nil or model.PrimaryPart == nil then
		return
	end
	if (root.Position - (model.PrimaryPart :: BasePart).Position).Magnitude > Exploration.OPEN_DISTANCE then
		return
	end
	if not ZoneGuardService:CanAct(player, (model.PrimaryPart :: BasePart).Position) then
		return
	end
	local now = os.time()
	local ok, reason = Loot.chestStatus(def, stateOf(data), hasLens(data), power(data), now)
	if not ok then
		deny(player, def.id, reason or "Locked")
		return
	end
	local relic = Loot.relicFor(def, stateOf(data))
	-- Сначала отметка, потом награда (защита от дублирования).
	DataService:Update(player, { "exploration", "chests", def.id }, function()
		return now
	end)
	DataService:Update(player, { "stats", "chests" }, function(old: number?)
		return (old or 0) + 1
	end)
	local grants = Loot.roll(Exploration.TIERS[def.tier].loot, rand)
	if relic then
		table.insert(grants, { kind = "relic", id = relic, amount = 1 })
	end
	local given = RewardService:Grant(player, grants)
	Net.fireClient("ExploreEvent", player, "chest", def.id, given)
end

local function completeRite(player: Player, rite: Exploration.RiteDef)
	DataService:Update(player, { "exploration", "ritesDone", rite.id }, function()
		return true
	end)
	RewardService:Grant(player, { { kind = "sparks", amount = 150 } })
	Net.fireClient("Notify", player, "discovery", rite.done)
end

local function useRiteStep(player: Player, rite: Exploration.RiteDef, stepIndex: number, model: Model)
	local data = DataService:Get(player)
	local root = rootOf(player)
	if data == nil or root == nil or model.PrimaryPart == nil then
		return
	end
	if (root.Position - (model.PrimaryPart :: BasePart).Position).Magnitude > Exploration.OPEN_DISTANCE then
		return
	end
	if not ZoneGuardService:CanAct(player, (model.PrimaryPart :: BasePart).Position) then
		return
	end
	local step = rite.steps[stepIndex]
	local state = stateOf(data)
	if state.ritesDone[rite.id] then
		deny(player, step.id, "Already done")
		return
	end
	if rite.requires and rite.requires.relic and not state.relics[rite.requires.relic] then
		local relic = Exploration.relics[rite.requires.relic]
		deny(player, step.id, `Needs the {if relic then relic.displayName else "relic"}`)
		return
	end
	if rite.kind == "ordered" then
		local byRite = orderedProgress[player] or {}
		orderedProgress[player] = byRite
		local progress = byRite[rite.id]
		local now = os.clock()
		if progress and now - progress.started > (rite.timeLimit or 60) then
			progress = nil
		end
		local expected = if progress then progress.step + 1 else 1
		if stepIndex ~= expected then
			byRite[rite.id] = nil
			Net.fireClient("ExploreEvent", player, "rite", rite.id, step.id, false, true)
			Net.fireClient("Notify", player, "warning", "The stones fall silent. Try another order.")
			return
		end
		byRite[rite.id] = { step = stepIndex, started = if progress then progress.started else now }
		local done = stepIndex == #rite.steps
		Net.fireClient("ExploreEvent", player, "rite", rite.id, step.id, done)
		if done then
			byRite[rite.id] = nil
			completeRite(player, rite)
		end
		return
	end
	if (state.rites[rite.id] or {})[step.id] then
		deny(player, step.id, "Already lit")
		return
	end
	DataService:Update(player, { "exploration", "rites", rite.id }, function(old: any)
		local copy = table.clone(old or {})
		copy[step.id] = true
		return copy
	end)
	local fresh = DataService:Get(player)
	local doneCount = 0
	for _, s in rite.steps do
		if fresh and (fresh.exploration.rites[rite.id] or {})[s.id] then
			doneCount += 1
		end
	end
	local done = doneCount == #rite.steps
	Net.fireClient("ExploreEvent", player, "rite", rite.id, step.id, done)
	if done then
		completeRite(player, rite)
	else
		Net.fireClient("Notify", player, "info", `{rite.displayName}: {doneCount} / {#rite.steps}`)
	end
end

-- Секреты: позиция игрока против ненайденных секретов.
local secretPoints: { [string]: Vector3 } = {}
local function checkSecrets()
	for _, player in Players:GetPlayers() do
		local data = DataService:Get(player)
		local root = rootOf(player)
		if data and root then
			local position = root.Position
			for _, secret in Exploration.SECRETS do
				if not data.exploration.secrets[secret.id] then
					local point = secretPoints[secret.id]
					local flat = Vector3.new(position.X - point.X, 0, position.Z - point.Z).Magnitude
					if flat <= secret.radius and math.abs(position.Y - point.Y) <= math.max(secret.radius, 14) then
						DataService:Update(player, { "exploration", "secrets", secret.id }, function()
							return true
						end)
						RewardService:Grant(player, { { kind = "sparks", amount = secret.sparks } })
						Net.fireClient("ExploreEvent", player, "secret", secret.id, secret.sparks)
					end
				end
			end
		end
	end
end

function ExplorationService.Start(_self)
	folder = Instance.new("Folder")
	folder.Name = "Exploration"
	folder.Parent = workspace

	for _, def in Exploration.CHESTS do
		local model = buildChest(def)
		chestModels[def.id] = model
		local prompt = (model.PrimaryPart :: BasePart):FindFirstChild("ChestPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(player)
			openChest(player, def)
		end)
	end
	for _, rite in Exploration.RITES do
		for index, step in rite.steps do
			local model = buildRiteStep(rite, step)
			local prompt = (model.PrimaryPart :: BasePart):FindFirstChild("RitePrompt") :: ProximityPrompt
			prompt.Triggered:Connect(function(player)
				useRiteStep(player, rite, index, model)
			end)
		end
	end
	for _, secret in Exploration.SECRETS do
		secretPoints[secret.id] = placeAt(secret.at, secret.cave)
	end

	Players.PlayerRemoving:Connect(function(player)
		orderedProgress[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(SECRET_TICK)
			checkSecrets()
		end
	end)
end

-- Для dev-команд и тестов.
function ExplorationService.GetChestModel(_self, id: string): Model?
	return chestModels[id]
end

return ExplorationService
