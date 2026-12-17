--!strict
--[[
	Dev-команды для ручной проверки в Studio (в опубликованной игре не работают).
	Command Bar живёт в отдельном кэше модулей, поэтому команды передаются через атрибут:
		workspace:SetAttribute("DevCommand", "sparks 25")   -- +25 Sparks первому игроку
		workspace:SetAttribute("DevCommand", "time 22")      -- перемотать время суток (ночь)
		workspace:SetAttribute("DevCommand", "targets")     -- тестовые цели палочки перед игроком
		workspace:SetAttribute("DevCommand", "zone mossmeadow") -- тестовая зона 140×140 вокруг игрока (спавн существ и еды)
		workspace:SetAttribute("DevCommand", "hungry")      -- всем существам голод = 100
		workspace:SetAttribute("DevCommand", "food sunberry 5") -- еда перед игроком
		workspace:SetAttribute("DevCommand", "shelf mossbun") -- полки 0..8 studs с существом/предметом (цель в прицеле)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

if not RunService:IsStudio() then
	return
end

local Services = ServerScriptService.Server.Services
local DataService = require(Services.DataService) :: any
local BackpackService = require(Services.BackpackService) :: any
local TutorialService = require(Services.TutorialService) :: any
local CreatureService = require(Services.CreatureService) :: any
local ItemService = require(Services.ItemService) :: any
local DayNightService = require(Services.DayNightService) :: any
local WeatherService = require(Services.WeatherService) :: any
local BossService = require(Services.BossService) :: any
local HostileService = require(Services.HostileService) :: any
local DevBossService = require(Services.DevBossService) :: any
local CombatService = require(Services.CombatService) :: any
local BossesConfig = require(ReplicatedStorage.Shared.Config.Bosses)
local MapService = require(Services.MapService) :: any
local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)
local MaterialsConfig = require(ReplicatedStorage.Shared.Config.Materials)
local RebirthService = require(Services.RebirthService) :: any
local PurchaseService = require(Services.PurchaseService) :: any
local StoreConfig = require(ReplicatedStorage.Shared.Config.Store)
local CapacityLogic = require(ReplicatedStorage.Shared.Logic.Capacity)
local Tags = require(ReplicatedStorage.Shared.Tags)

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local storeSnapshot: any = nil -- store snapshot/restore: тестовые покупки не остаются в сохранении

local COMMANDS: { [string]: (player: Player, arg: string?) -> boolean } = {
	-- rebirth — перерождение первого игрока (проверки как у Remote).
	rebirth = function(player)
		local result = RebirthService:Request(player)
		print(`[Dev] rebirth: {result.ok} {result.reason or ""}`)
		return result.ok
	end,
	-- gate — открыть Gloomwood без покупки; gate frostveil — другую зону.
	gate = function(player, arg)
		return DataService:Update(player, { "unlockedZones", if arg and arg ~= "" then arg else "gloomwood" }, function()
			return true
		end)
	end,
	-- time 22 — перемотать время суток (часы 0..24).
	time = function(_player, arg)
		local hours = tonumber(arg)
		if hours == nil then
			return false
		end
		DayNightService:SetClock(hours)
		return true
	end,
	-- weather meadow rain | weather gloomwood fog | weather ember emberstorm — включить погоду (Logic/Weather).
	weather = function(_player, arg)
		local region, id = string.match(arg or "", "^(%S+)%s+(%S+)$")
		if region == nil then
			return false
		end
		return WeatherService:Set(region, id)
	end,
	-- tp sunset_cove | tp mossy_grotto — к участку (Config/WorldAreas), в пещере — в зал.
	tp = function(player, arg)
		local area: any = WorldAreas.byId[arg or ""]
		local character = player.Character
		if area == nil then
			-- tp ice_lake | tp frost_peak — места обитания видов (Config/Zones.habitats).
			for _, zone in require(game:GetService("ReplicatedStorage").Shared.Config.Zones) do
				if zone.habitats and zone.habitats[arg or ""] then
					area = { id = arg, center = zone.habitats[arg or ""].center }
				end
			end
		end
		if area == nil or character == nil then
			return false
		end
		local at = area.center
		local y = if area.cave then MapService:CaveFloor(area.id) else MapService:GroundAt(at.X, at.Z)
		character:PivotTo(CFrame.new(at.X, (y or 0) + 5, at.Z))
		return true
	end,
	-- progress — открытые зоны и победы над боссами (печать в Output).
	progress = function(player)
		local data = DataService:Get(player)
		if data == nil then
			return false
		end
		local zones = {}
		for id, open in data.unlockedZones or {} do
			if open then
				table.insert(zones, id)
			end
		end
		local bosses = {}
		for id, entry in data.exploration.bosses or {} do
			table.insert(bosses, `{id}:{entry.wins or 0}`)
		end
		table.sort(zones)
		table.sort(bosses)
		print(`[Dev] progress zones=[{table.concat(zones, ",")}] bosses=[{table.concat(bosses, ",")}] sparks={data.sparks} rebirths={data.rebirths or 0}`)
		return true
	end,
	-- tpxz 0 -690 0 -784 — встать в точку (x z) на землю и смотреть на (x2 z2).
	tpxz = function(player, arg)
		local nums = {}
		for n in string.gmatch(arg or "", "%-?%d+%.?%d*") do
			table.insert(nums, tonumber(n))
		end
		local character = player.Character
		if #nums < 2 or character == nil then
			return false
		end
		local y = MapService:GroundAt(nums[1], nums[2]) + 4
		local look = if #nums >= 4 then Vector3.new(nums[3], y, nums[4]) else Vector3.new(nums[1], y, nums[2] - 10)
		character:PivotTo(CFrame.lookAt(Vector3.new(nums[1], y, nums[2]), look))
		print(`[Dev] tpxz ground {y - 4}`)
		return true
	end,
	-- walkto matriarch_hollow — персонаж сам идёт пешком (PathfindingService + Humanoid:MoveTo), врата как есть.
	-- Печатает, где застрял, если не дошёл.
	walkto = function(player, arg)
		local area: any = WorldAreas.byId[arg or ""]
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if area == nil or humanoid == nil or root == nil then
			return false
		end
		task.spawn(function()
			local PFS = game:GetService("PathfindingService")
			local goal = Vector3.new(area.center.X, MapService:GroundAt(area.center.X, area.center.Z) + 2, area.center.Z)
			local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })
			local ok = pcall(function()
				path:ComputeAsync(root.Position, goal)
			end)
			if not ok or path.Status ~= Enum.PathStatus.Success then
				print(`[Walk] {arg}: no path ({if ok then path.Status.Name else "error"}) from {root.Position}`)
				return
			end
			local points = path:GetWaypoints()
			print(`[Walk] {arg}: {#points} waypoints`)
			for index, point in points do
				if point.Action == Enum.PathWaypointAction.Jump then
					humanoid.Jump = true
				end
				humanoid:MoveTo(point.Position)
				local reached = humanoid.MoveToFinished:Wait()
				if not reached then
					print(`[Walk] {arg}: stuck at waypoint {index}/{#points} near {root.Position} (wanted {point.Position})`)
					return
				end
			end
			print(`[Walk] {arg}: arrived, {math.floor((root.Position - goal).Magnitude)} studs from center`)
		end)
		return true
	end,
	-- lockzone gloomwood — закрыть себе зону (проверка античита ZoneGuard); открыть обратно — gate gloomwood.
	lockzone = function(player, arg)
		return DataService:Update(player, { "unlockedZones", arg or "" }, function()
			return nil
		end)
	end,
	-- zonecheck — где стою и выпустит ли сервер (ZoneGuardService).
	zonecheck = function(player)
		local ZoneGuardService = require(Services.ZoneGuardService) :: any
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root == nil then
			return false
		end
		local ok = ZoneGuardService:CanAct(player, root.Position)
		print(`[Dev] zonecheck at {math.floor(root.Position.X)},{math.floor(root.Position.Z)} zone={ZoneGuardService:ZoneAt(root.Position)} canAct={ok} violations={ZoneGuardService:Violations(player)}`)
		return true
	end,
	-- goalsui Journey | goalsui — окно целей; ranchui 1 | ranchui — окно загона.
	goalsui = function(player, arg)
		player:SetAttribute("DevOpenGoals", arg or "")
		return true
	end,
	ranchui = function(player, arg)
		player:SetAttribute("DevOpenRanch", tonumber(arg or "") or 0)
		return true
	end,
	-- ranchcheck — Auto-Collector, забор слайма в сумку и возврат, чужой слайм за забор. Профиль возвращается как был.
	ranchcheck = function(player)
		task.spawn(function()
			local RanchService = require(Services.RanchService) :: any
			local function clone(value: any): any
				if type(value) ~= "table" then
					return value
				end
				local copy = {}
				for k, v in value do
					copy[k] = clone(v)
				end
				return copy
			end
			local data = DataService:Get(player)
			if data == nil then
				return
			end
			local saved = clone({ ranch = data.ranch, slimeBag = data.slimeBag, bubbles = data.bubbles })
			local function set(path, value)
				DataService:Update(player, path, function()
					return value
				end)
			end
			local corral = data.ranch.corrals[1]
			local before = #corral.creatures
			set({ "slimeBag" }, {})
			set({ "ranch", "corrals", "1", "collector" }, true)
			set({ "ranch", "corrals", "1", "feeder" }, true)
			set({ "ranch", "corrals", "1", "feederStock" }, { itemId = "rootbulb", count = 20 })
			set({ "ranch", "corrals", "1", "drops" }, {})
			RanchService:RebuildCorral(player, 1)
			local folder = workspace.World:FindFirstChild(`Plot{player:GetAttribute("PlotIndex")}`):FindFirstChild(`Ranch_{player.UserId}`).Corral1
			print(`[RanchCheck] collector built={folder:FindFirstChild("AutoCollector") ~= nil} sign={folder:FindFirstChild("ManageBoard") ~= nil} creatures={before}`)
			if before > 0 then
				local first = data.ranch.corrals[1].creatures[1]
				local ok, reason = RanchService:TakeCreature(player, 1, first.speciesId, (first :: any).variant)
				print(`[RanchCheck] take {first.speciesId}: ok={ok} {reason or ""} bag={#data.slimeBag} corral={#data.ranch.corrals[1].creatures} (was {before})`)
			end
			-- Своё и чужое существо бросаем прямо в загон.
			local floor = folder.Floor.Position
			local mine = CreatureService:Spawn("mossbun", CFrame.new(floor + Vector3.new(2, 3, 2)), { releasedBy = player.UserId, force = true })
			local alien = CreatureService:Spawn("mossbun", CFrame.new(floor + Vector3.new(-2, 3, -2)), { releasedBy = 1, force = true })
			task.wait(2.5)
			print(`[RanchCheck] mine state={mine.state} (want Penned) · foreign state={alien.state} (want Wild), outside={math.abs(alien.root.Position.Z - floor.Z) > 12 or math.abs(alien.root.Position.X - floor.X) > 12}`)
			CreatureService:Despawn(alien.id)
			-- Покормить и ждать, пока ресурсы лягут в сборник.
			for _, creature in CreatureService:All() do
				if creature.ownerUserId == player.UserId then
					CreatureService:SetHunger(creature, 95)
				end
			end
			task.wait(25)
			local total = 0
			for _, n in data.ranch.corrals[1].drops do
				total += n
			end
			print(`[RanchCheck] collector drops={total} feeder left={data.ranch.corrals[1].feederStock.count}`)
			set({ "bubbles" }, (function()
				local empty = {}
				for i = 1, data.wandCapacity do
					empty[i] = { kind = "empty" }
				end
				return empty
			end)())
			print(`[RanchCheck] collected={RanchService:Collect(player, player, 1)}`)
			for key, value in saved do
				set({ key }, value)
			end
			RanchService:Rebuild(player)
			print(`[RanchCheck] restored corrals={#data.ranch.corrals} creatures={#data.ranch.corrals[1].creatures} bag={#data.slimeBag}`)
		end)
		return true
	end,
	-- goalcheck — забрать одну готовую ступень достижения дважды: второй раз должен быть отказ; затем состояние после rebirth.
	goalcheck = function(player)
		local GoalsConfig = require(ReplicatedStorage.Shared.Config.Goals)
		local Goals = require(ReplicatedStorage.Shared.Logic.Goals)
		local GoalsService = require(Services.GoalsService) :: any
		local data = DataService:Get(player)
		for _, def in GoalsConfig.ACHIEVEMENTS do
			if Goals.canClaim(data, def) then
				local before, tier = data.sparks, Goals.nextTier(data, def)
				local first = GoalsService:Claim(player, def.id)
				local after = data.sparks
				local again = GoalsService:Claim(player, def.id)
				print(`[GoalCheck] {def.id}: ok={first.ok} +{after - before} (want {tier and tier.sparks}) next={again.ok} {again.reason or ""} pending={Goals.pendingCount(data)}`)
				break
			end
		end
		local function count(map)
			local n = 0
			for _ in map do
				n += 1
			end
			return n
		end
		print(`[GoalCheck] chests={count(data.exploration.chests)} relics={count(data.exploration.relics)} bosses={count(data.exploration.bosses)} materials={count(data.materials)} streak={data.daily.streak} rebirths={data.rebirths} sparks={data.sparks} bag={#data.slimeBag} vacuum={data.vacuums.equipped} step={data.guideStep}`)
		return true
	end,
	-- profile fresh | profile live — чистый тестовый профиль / копия живого (действует со следующего Play).
	profile = function(player, arg)
		return DataService:ResetStudioProfile(player, if arg == "live" then "live" else "fresh")
	end,
	-- parade slimes 1 | parade vacuums | parade skins 1 — модели в ряд на площадке в небе, камера перед ними
	-- (страница — по 8 видов / 6 скинов). Камеру вернуть: devcam off.
	parade = function(_player, arg)
		local kind, pageText = string.match(arg or "", "^(%a+)%s*(%d*)$")
		local page = math.max(tonumber(pageText or "") or 1, 1)
		local old = workspace:FindFirstChild("DevParade")
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "DevParade"
		folder.Parent = workspace
		local origin = Vector3.new(0, 320, 0)
		local floor = Instance.new("Part")
		floor.Anchored = true
		floor.Size = Vector3.new(70, 1, 40)
		floor.Position = origin - Vector3.new(0, 0.5, 0)
		floor.Color = Color3.fromHex("8FCB6B")
		floor.Material = Enum.Material.Grass
		floor.Parent = folder
		local models: { Model } = {}
		local perPage, perRow, gap = 8, 4, 8
		local Visual = ReplicatedStorage.Shared.Visual
		if kind == "slimes" then
			local ids = {}
			for id in require(ReplicatedStorage.Shared.Config.Species) :: any do
				table.insert(ids, id)
			end
			table.sort(ids)
			for i = (page - 1) * perPage + 1, math.min(page * perPage, #ids) do
				table.insert(models, require(Visual.CreatureModels).get(ids[i]))
			end
			print(`[Dev] parade: {table.concat(ids, " ", (page - 1) * perPage + 1, math.min(page * perPage, #ids))}`)
		else
			local VacuumModels = require(Visual.VacuumModels) :: any
			local Vacuums = require(ReplicatedStorage.Shared.Config.Vacuums)
			if kind == "vacuums" then
				for _, def in Vacuums.list do
					local model = VacuumModels.build(def.style)
					VacuumModels.applySkin(model, "graphite")
					table.insert(models, model)
				end
			else
				local skins = require(ReplicatedStorage.Shared.Config.VacuumSkins).list
				for i = (page - 1) * perPage + 1, math.min(page * perPage, #skins) do
					local model = VacuumModels.build("cosmic")
					VacuumModels.applySkin(model, skins[i].id)
					table.insert(models, model)
				end
			end
		end
		for i, model in models do
			local row = (i - 1) // perRow
			local column = (i - 1) % perRow
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			model.Parent = folder
			if kind ~= "slimes" then
				model:ScaleTo(2.2)
			end
			local at = origin + Vector3.new((column - 1.5) * gap, 3 + row * 7, row * 6)
			-- Слаймы — мордочкой к камере (−Z), пылесосы — боком.
			model:PivotTo(CFrame.new(at) * CFrame.Angles(0, if kind == "slimes" then math.rad(-18) else math.rad(70), 0))
		end
		workspace:SetAttribute("DevCamera", `{origin.X} {origin.Y + 9} {origin.Z - 25} {origin.X} {origin.Y + 5.5} {origin.Z + 3}`)
		return true
	end,
	-- boss thistlehide — разбудить босса; bossdmg thistlehide 999 — нанести урон (щит снимается).
	boss = function(_player, arg)
		return BossService:Wake(arg or "")
	end,
	bossdmg = function(player, arg)
		local id, amount = string.match(arg or "", "^(%S+)%s+(%d+)$")
		return id ~= nil and BossService:Damage(id, player, tonumber(amount))
	end,
	-- pathaudit — путь пешком от спавна до каждой арены/участка (врата условно открыты, только Terrain под целью).
	pathaudit = function()
		task.spawn(function()
			local PFS = game:GetService("PathfindingService")
			local gates = {}
			for _, tag in { "Gate", "RiteGate" } do
				for _, g in CollectionService:GetTagged(tag) do
					if g:IsA("BasePart") and g.CanCollide then
						g.CanCollide = false
						table.insert(gates, g)
					end
				end
			end
			local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true) :: SpawnLocation
			local start = spawn.Position + Vector3.new(0, 3, 0)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { workspace.Terrain }
			params.IgnoreWater = true
			local out = {}
			for _, id in { "bramble_hollow", "whisperbog", "matriarch_hollow", "obsidian_shelf", "kiln_crown", "sunset_cove", "windy_bluffs", "mossy_grotto", "root_den", "lava_tube", "everwinter_vale", "winter_throne", "echo_cavern" } do
				local area: any = WorldAreas.byId[id]
				local c = area.center
				local hit = workspace:Raycast(Vector3.new(c.X, 250, c.Z), Vector3.new(0, -500, 0), params)
				local goal = if area.cave then area.cave.hall - Vector3.new(0, area.cave.hallRadius * 0.45 - 2, 0) else (if hit then hit.Position else c) + Vector3.new(0, 2, 0)
				local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 12 })
				local ok = pcall(function()
					path:ComputeAsync(start, goal)
				end)
				table.insert(out, `{id}={if ok then path.Status.Name else "err"}`)
			end
			for _, g in gates do
				g.CanCollide = true
			end
			print(`[PathAudit] {table.concat(out, " ")}`)
		end)
		return true
	end,
	-- member yes|no|error|off — имитировать ответ проверки сообщества; codesui <код>|open — окно кодов (без аргумента закрыть).
	member = function(player, arg)
		player:SetAttribute("DevMember", if arg == "off" then nil else arg)
		return true
	end,
	codesui = function(player, arg)
		if arg and arg ~= "" and arg ~= "open" then
			DataService:Update(player, { "redeemedCodes", string.upper(arg) }, function()
				return nil -- чтобы одно и то же окно можно было посмотреть снова
			end)
		end
		player:SetAttribute("DevOpenCodes", arg or "")
		return true
	end,
	-- codecheck — промокоды по всем веткам; отметки и Sparks после проверки возвращаются.
	codecheck = function(player)
		task.spawn(function()
			local ProfileService = require(Services.ProfileService) :: any
			local data = DataService:Get(player)
			local before = table.clone(data.redeemedCodes)
			local sparks = data.sparks
			local simulated = player:GetAttribute("DevMember")
			DataService:Update(player, { "redeemedCodes" }, function()
				return {}
			end)
			local function try(label: string, member: string?, code: string)
				player:SetAttribute("DevMember", member)
				local result = ProfileService:Redeem(player, code)
				local texts = {}
				for _, reward in result.rewards or {} do
					table.insert(texts, reward.text)
				end
				print(`[CodeCheck] {label}: ok={result.ok} {result.reason or ""} {table.concat(texts, ", ")} | marked={DataService:Get(player).redeemedCodes[string.upper(code)] == true}`)
			end
			try("community not set", nil, "SLIMEWORLD")
			try("not a member", "no", "WELCOME")
			try("roblox down", "error", "WELCOME")
			try("member", "yes", "welcome")
			try("twice", "yes", "WELCOME")
			-- Два запроса в один кадр: награда только одна.
			local start = DataService:Get(player).sparks
			for _ = 1, 2 do
				task.spawn(try, "parallel", "yes", "GLOOMWOOD")
			end
			task.wait(0.5)
			print(`[CodeCheck] parallel sparks +{DataService:Get(player).sparks - start} (want 1500)`)
			for _ = 1, 7 do
				try("guess", "yes", "NOPE")
			end
			try("locked out", "yes", "EVERWINTER")
			player:SetAttribute("DevMember", simulated)
			DataService:Update(player, { "redeemedCodes" }, function()
				return before
			end)
			DataService:Update(player, { "sparks" }, function()
				return sparks
			end)
			print("[CodeCheck] done")
		end)
		return true
	end,
	-- thawcheck — растопить три вмёрзшие находки Everwinter через Drain; затем то же без перерождения (должен быть отказ).
	thawcheck = function(player)
		task.spawn(function()
			local rebirths = DataService:Get(player).rebirths
			local function setAccess(n: number)
				DataService:Update(player, { "rebirths" }, function()
					return n
				end)
				DataService:Update(player, { "unlockedZones", "everwinter" }, function()
					return if n >= 1 then true else nil
				end)
			end
			local function melt(limit: number): string
				for _, part in workspace.FrozenFinds:GetChildren() do
					local kind = part:GetAttribute("Thaw")
					local at = part.Position
					local id = part:GetAttribute("CombatTarget")
					local before = ItemService:Count() + CreatureService:Count()
					local t0 = os.clock()
					while part.Parent and os.clock() - t0 < limit do
						if player.Character then
							player.Character:PivotTo(CFrame.lookAt(at + Vector3.new(8, 3, 0), at))
						end
						CombatService:StartDrain(player, id)
						task.wait(0.4)
					end
					local after = ItemService:Count() + CreatureService:Count()
					CombatService:StartDrain(player, nil)
					return `{kind} melted={part.Parent == nil} in {string.format("%.1f", os.clock() - t0)}s spawned={after - before}`
				end
				return "no finds"
			end
			setAccess(1)
			task.wait(0.6)
			for _ = 1, 3 do
				print(`[ThawCheck] open: {melt(10)}`)
			end
			setAccess(0)
			print(`[ThawCheck] locked: {melt(5)} (want melted=false)`)
			setAccess(rebirths)
			print(`[ThawCheck] done, rebirths={DataService:Get(player).rebirths}`)
		end)
		return true
	end,
	-- caveprobe <id> — профиль туннеля пещеры: высота пола/потолка, препятствия и путь из зала до каждой точки.
	caveprobe = function(_player, arg)
		task.spawn(function()
			local area: any = WorldAreas.byId[arg or ""]
			if area == nil or area.cave == nil then
				return
			end
			local PFS = game:GetService("PathfindingService")
			local points = table.clone(area.cave.path)
			table.insert(points, 1, points[1] + (points[1] - points[2]).Unit * 14)
			table.insert(points, area.cave.hall)
			local hall = area.cave.hall - Vector3.new(0, area.cave.hallRadius * 0.45 - 2, 0)
			for i = 1, #points - 1 do
				for s = 0, 3 do
					local p = points[i]:Lerp(points[i + 1], s / 4)
					local down = workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -60, 0))
					local up = workspace:Raycast(p, Vector3.new(0, 60, 0))
					local blockers = {}
					for _, other in workspace:GetPartBoundsInRadius(p, 3) do
						if other.CanCollide and not other:IsA("Terrain") then
							table.insert(blockers, other.Name)
						end
					end
					local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
					local goal = if down then down.Position + Vector3.new(0, 2, 0) else p
					pcall(function()
						path:ComputeAsync(hall, goal)
					end)
					print(`[CaveProbe] ({math.floor(p.X)},{math.floor(p.Z)}) floor={if down then math.floor(down.Position.Y * 10) / 10 else "-"} {if down then down.Instance.Name else ""} ceil={if up then math.floor(up.Position.Y * 10) / 10 else "-"} path={path.Status.Name} {table.concat(blockers, ",")}`)
				end
			end
		end)
		return true
	end,
	-- pvecheck — каждый агрессивный вид: удар по игроку (Vigor), затем удержание Drain до победы (время, награда).
	pvecheck = function(player, arg)
		task.spawn(function()
			local HostilesConfig = require(ReplicatedStorage.Shared.Config.Hostiles) :: any
			local ids = {}
			for id in HostilesConfig.SPECIES do
				table.insert(ids, id)
			end
			table.sort(ids)
			if arg and arg ~= "" then
				ids = { arg }
			end
			for _, speciesId in ids do
				local character = player.Character
				if character == nil then
					break
				end
				character:PivotTo(CFrame.new(160, MapService:GroundAt(160, 160) + 5, 160))
				CombatService:Heal(player)
				task.wait(0.5)
				HostileService:SpawnNear(player, speciesId)
				task.wait(0.3)
				local root = rootOf(player) :: BasePart
				local best: Model? = nil
				for _, model in CollectionService:GetTagged("CombatTarget") do
					if model:IsA("Model") and model:GetAttribute("Aggressive") and (best == nil or (model:GetPivot().Position - root.Position).Magnitude < ((best :: Model):GetPivot().Position - root.Position).Magnitude) then
						best = model
					end
				end
				if best == nil then
					print(`[PvECheck] {speciesId}: no target spawned`)
					continue
				end
				local target = best :: Model
				local targetId = target:GetAttribute("CombatTarget") :: string
				local t0 = os.clock()
				while os.clock() - t0 < 20 and (player:GetAttribute("Vigor") or 100) >= 100 do
					task.wait(0.2)
				end
				local hitAfter = os.clock() - t0
				local vigor = player:GetAttribute("Vigor")
				local data = DataService:Get(player)
				local sparksBefore = data and data.sparks or 0
				local hp0 = target:GetAttribute("Hp")
				local started = os.clock()
				while target.Parent ~= nil and (target:GetAttribute("Hp") or 0) > 0 and os.clock() - started < 25 do
					-- держим атаку: подходим на 10 studs (как игрок) и повторяем запрос раз в 0.5 с
					local at = target:GetPivot().Position
					local r = rootOf(player)
					if r and (r.Position - at).Magnitude > 14 then
						(player.Character :: Model):PivotTo(CFrame.lookAt(at + (r.Position - at).Unit * 10 + Vector3.new(0, 2, 0), at))
					end
					CombatService:StartDrain(player, targetId)
					task.wait(0.5)
				end
				CombatService:StartDrain(player, nil)
				local took = os.clock() - started
				data = DataService:Get(player)
				print(`[PvECheck] {speciesId}: hit after {string.format("%.1f", hitAfter)}s vigor 100->{vigor} | hp {hp0} drained in {string.format("%.1f", took)}s defeated={target.Parent == nil or (target:GetAttribute("Hp") or 0) <= 0} sparks +{(data and data.sparks or 0) - sparksBefore}`)
				task.wait(1)
			end
			CombatService:Heal(player)
			print("[PvECheck] done")
		end)
		return true
	end,
	-- store <sub> — магазин за Robux в песочнице Studio (PurchaseService):
	--   store buy <itemId>             — как кнопка в магазине (StoreAction "buy")
	--   store replay <itemId> <id>     — прислать чек product с PurchaseId <id> (повтор — проверка защиты)
	--   store offline <itemId>         — чек для игрока, которого нет на сервере (ждём NotProcessedYet)
	--   store state | store reset      — показать / сбросить data.store
	store = function(player, arg)
		local sub, rest = string.match(arg or "", "^(%S+)%s*(.*)$")
		local data = DataService:Get(player)
		if data == nil then
			return false
		end
		if sub == "buy" then
			local result = PurchaseService._onStoreAction(player, "buy", rest)
			print(`[Dev] store buy {rest}: ok={result.ok} state={result.state} reason={result.reason}`)
			return result.ok
		elseif sub == "replay" or sub == "offline" then
			local itemId, purchaseId = string.match(rest, "^(%S+)%s*(%S*)$")
			local item = itemId and StoreConfig.byId[itemId]
			if item == nil then
				return false
			end
			local before = data.sparks
			local decision = PurchaseService._handleReceipt({
				PlayerId = if sub == "offline" then 1 else player.UserId,
				ProductId = 0,
				PurchaseId = if purchaseId ~= "" then purchaseId else "dev-receipt",
			}, item)
			local after = (DataService:Get(player) :: any).sparks
			print(`[Dev] store {sub} {itemId} {purchaseId}: {decision.Name} sparks {before} -> {after}`)
			return true
		elseif sub == "state" then
			local s = data.store
			local passes, bought = {}, {}
			for id in s.passes do
				table.insert(passes, id)
			end
			for id, n in s.bought do
				table.insert(bought, `{id}x{n}`)
			end
			local now = os.time()
			print(`[Dev] store state sparks={data.sparks} passes=[{table.concat(passes, ",")}] bought=[{table.concat(bought, ",")}] receipts={#s.receiptOrder} bag={#data.slimeBag}/{CapacityLogic.bag(data, now)} stack={CapacityLogic.stackMax(data)} loadouts={CapacityLogic.loadouts(data)} boost={CapacityLogic.tempBagLeft(data, now)}s donated={s.donated} VIP={player:GetAttribute("VIP")} Collector={player:GetAttribute("Collector")} skins.royal_gilt={data.skins.owned.royal_gilt}`)
			return true
		elseif sub == "snapshot" then
			storeSnapshot = { sparks = data.sparks, skin = data.skins.equipped, bag = table.clone(data.slimeBag) }
			return true
		elseif sub == "restore" and storeSnapshot then
			local snap = storeSnapshot :: any
			DataService:Update(player, { "sparks" }, function()
				return snap.sparks
			end)
			DataService:Update(player, { "skins", "equipped" }, function()
				return snap.skin
			end)
			DataService:Update(player, { "slimeBag" }, function()
				return snap.bag
			end)
			sub = "reset"
		end
		if sub == "reset" then
			DataService:Update(player, { "store" }, function()
				return { passes = {}, receipts = {}, receiptOrder = {}, bought = {}, tempBagUntil = 0, donated = 0 }
			end)
			for _, item in StoreConfig.ITEMS do
				if item.reward.skin then
					DataService:Update(player, { "skins", "owned", item.reward.skin }, function()
						return nil
					end)
				end
			end
			player:SetAttribute("VIP", false)
			player:SetAttribute("Collector", false)
			return true
		end
		return false
	end,
	-- purchasefx <itemId> — показать анимацию покупки без покупки (клиент, PurchaseFxController)
	purchasefx = function(player, arg)
		player:SetAttribute("DevPurchaseFx", "")
		task.wait()
		player:SetAttribute("DevPurchaseFx", arg)
		return true
	end,
	-- bossaudit — через 5 с перечислить все модели в радиусе 60 от каждого босса (поиск дублей).
	bossaudit = function()
		task.delay(5, function()
			for _, boss in workspace:GetDescendants() do
				if boss:IsA("Model") and boss:GetAttribute("BossId") then
					local at = boss:GetPivot().Position
					local near = {}
					for _, m in workspace:GetDescendants() do
						if m:IsA("Model") and m ~= boss and not m:IsDescendantOf(boss) and m.Parent and m.Parent.Name ~= "Decor" then
							local ok, pivot = pcall(m.GetPivot, m)
							if ok and (pivot.Position - at).Magnitude < 60 then
								table.insert(near, m:GetFullName())
							end
						end
					end
					print(`[Dev] bossaudit {boss:GetAttribute("BossId")} {boss:GetFullName()} near: {table.concat(near, ", ")}`)
				end
			end
		end)
		return true
	end,
	-- devcam x y z tx ty tz — обзорная камера клиента (DevCameraController), devcam off — выключить.
	devcam = function(_player, arg)
		workspace:SetAttribute("DevCamera", arg or "off")
		return true
	end,
	-- shopui <tab> — открыть окно Market на вкладке (проверка UI без мыши); shopui — закрыть.
	shopui = function(player, arg)
		player:SetAttribute("DevOpenShop", arg or "")
		return true
	end,
	-- lab <action> <boss> [arg] — то же, что окно Boss Lab (DevBossService).
	lab = function(player, arg)
		local action, bossId, extra = string.match(arg or "", "^(%S+)%s*(%S*)%s*(%S*)$")
		if action == nil then
			return false
		end
		local value: any = if extra ~= "" then (tonumber(extra) or extra) else nil
		DevBossService:Run(player, action, bossId or "", value)
		return true
	end,
	-- labcheck — прогон всех боссов: вход → бой → все атаки → 50% → победа → награда → сброс → повторный бой.
	labcheck = function(player)
		task.spawn(function()
			DevBossService:Run(player, "unlock", "", nil)
			for _, def in BossesConfig.list do
				local id = def.id
				local notes = {}
				DevBossService:Run(player, "reset", id, nil)
				DevBossService:Run(player, "rewards", id, nil)
				DevBossService:Run(player, "go", id, nil)
				task.wait(1)
				local vigorBefore = player:GetAttribute("Vigor")
				local woke = BossService:Wake(id)
				local area = WorldAreas.byId[def.area]
				if area and player.Character then
					local at = area.center + Vector3.new(8, 0, 8)
					local body = player.Character :: Model
					body:PivotTo(CFrame.new(at.X, MapService:GroundAt(at.X, at.Z) + 4, at.Z))
				end
				table.insert(notes, `wake={woke}`)
				task.wait(0.5)
				local attacks = {}
				for name in def.attacks do
					table.insert(attacks, name)
				end
				table.sort(attacks)
				local low = 100
				for _, name in attacks do
					local done = BossService:ForceAttack(id, name)
					table.insert(notes, `{name}={done ~= nil}`)
					local waitUntil = os.clock() + 2.5
					while os.clock() < waitUntil do
						low = math.min(low, player:GetAttribute("Vigor") or 100)
						task.wait(0.1)
					end
				end
				table.insert(notes, `lowestVigor={low}`)
				table.insert(notes, `vigor {vigorBefore}->{player:GetAttribute("Vigor")}`)
				BossService:SetHpFraction(id, 0.5)
				local state, hp, maxHp = BossService:State(id)
				table.insert(notes, `half={state}:{math.floor(hp or 0)}/{maxHp}`)
				local data = DataService:Get(player)
				local winsBefore = data and data.exploration.bosses[id] and data.exploration.bosses[id].wins or 0
				local sparksBefore = data and data.sparks or 0
				BossService:Damage(id, player, 1e6)
				task.wait(1.5)
				state = BossService:State(id)
				data = DataService:Get(player)
				local winsAfter = data and data.exploration.bosses[id] and data.exploration.bosses[id].wins or 0
				table.insert(notes, `after={state} wins {winsBefore}->{winsAfter} sparks +{(data and data.sparks or 0) - sparksBefore}`)
				BossService:Reset(id)
				local again = BossService:Wake(id)
				table.insert(notes, `refight={again}`)
				BossService:Reset(id)
				CombatService:Heal(player)
				print(`[LabCheck] {id}: {table.concat(notes, " ")}`)
			end
			print("[LabCheck] done")
		end)
		return true
	end,
	-- hostile [gnashling|thudmaw|zipling|gloopert] — агрессивный в 20 studs перед игроком.
	hostile = function(player, arg)
		return HostileService:SpawnNear(player, if arg ~= "" then arg else nil)
	end,
	-- pack <id> — выдать и надеть рюкзак; packall — все рюкзаки.
	pack = function(player, arg)
		DataService:Update(player, { "backpacks", "owned", arg or "explorer" }, function()
			return true
		end)
		return BackpackService:Action(player, "equip", arg or "explorer").ok
	end,
	-- bagfill — пять разных слаймов в сумку (проверить рюкзак).
	bagfill = function(player, arg)
		local list = if arg and arg ~= "" then string.split(arg, ",") else { "mossbun", "petalpuff", "flurrkin", "mittlet", "globelin" }
		return DataService:Update(player, { "slimeBag" }, function()
			local bag = {}
			for _, id in list do
				table.insert(bag, { kind = "creature", speciesId = id, hunger = 10 })
			end
			return bag
		end)
	end,
	-- rebirthset <n> — число перерождений без сброса (открывает Everwinter).
	rebirthset = function(player, arg)
		DataService:Update(player, { "rebirths" }, function()
			return tonumber(arg) or 1
		end)
		return DataService:Update(player, { "unlockedZones", "everwinter" }, function()
			return if (tonumber(arg) or 1) >= 1 then true else nil
		end)
	end,
	-- collectionui Backpacks [id] — окно коллекции; без аргумента закрыть.
	collectionui = function(player, arg)
		player:SetAttribute("DevOpenCollection", arg or "")
		return true
	end,
	-- event <star|flock|fish> — мелкое событие мира прямо сейчас.
	event = function(player, arg)
		player:SetAttribute("DevEvent", `{arg or ""}:{os.clock()}`)
		return true
	end,
	-- tour <skip|restart> — обучение с гидом.
	-- jumpcheck — измерить прыжок на клиенте (DevCameraController).
	jumpcheck = function(player)
		player:SetAttribute("DevJump", os.clock())
		return true
	end,
	-- aimcheck — выпуск к курсору и ловля курсором (клиент); слаймы из сумки.
	aimcheck = function(player)
		player:SetAttribute("DevAim", os.clock())
		return true
	end,
	jumpwatch = function(player)
		DataService:Update(player, { "upgrades", "puffer_pack" }, function()
			return 1
		end)
		player:SetAttribute("DevJumpWatch", os.clock())
		return true
	end,
	-- tour step <n> — сразу к шагу n; photo on|off — спрятать весь интерфейс для снимков страницы игры.
	photo = function(player, arg)
		player:SetAttribute("DevPhoto", arg ~= "off")
		return true
	end,
	tour = function(player, arg)
		local step = tonumber(string.match(arg or "", "^step (%d+)$") or "")
		if step then
			return DataService:Update(player, { "tutorial" }, function(old)
				return { step = step, done = false, rewarded = old.rewarded }
			end)
		end
		TutorialService:Action(player, if arg == "restart" then "restart" else "skip", 1)
		return true
	end,
	-- mats — по 10 каждого материала.
	mats = function(player)
		for _, def in MaterialsConfig.list do
			DataService:Update(player, { "materials", def.id }, function(old)
				return (old or 0) + 10
			end)
		end
		return true
	end,
	-- explore_reset — забыть сундуки, секреты, реликвии, ритуалы и победы над боссами.
	explore_reset = function(player)
		return DataService:Update(player, { "exploration" }, function()
			return { chests = {}, secrets = {}, relics = {}, rites = {}, ritesDone = {}, bosses = {}, zoneBonus = {} }
		end)
	end,
	zone = function(player, arg)
		local root = rootOf(player)
		if root == nil or arg == nil or arg == "" then
			return false
		end
		local volume = Instance.new("Part")
		volume.Name = `DevZone_{arg}`
		volume.Anchored = true
		volume.CanCollide = false
		volume.CanQuery = false
		volume.CanTouch = false
		volume.Transparency = 1
		volume.Size = Vector3.new(140, 40, 140)
		volume.CFrame = CFrame.new(root.Position + Vector3.new(0, 15, 0))
		volume:SetAttribute("ZoneId", arg)
		CollectionService:AddTag(volume, Tags.ZONE_VOLUME)
		volume.Parent = workspace
		return true
	end,

	-- Полки на высотах 0..8 studs в 14 studs перед игроком, на каждой — предмет или существо (id из Items/Species).
	-- Нужны, чтобы цель гарантированно попала в центр прицела без вращения камеры.
	shelf = function(player, arg)
		local root = rootOf(player)
		if root == nil or arg == nil or arg == "" then
			return false
		end
		local old = workspace:FindFirstChild("DevShelves")
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "DevShelves"
		folder.Parent = workspace
		local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
		for index, height in { 0, 2, 4, 6, 8 } do
			local base = root.Position + flatLook * 14 + root.CFrame.RightVector * (index - 3) * 0.6 + Vector3.new(0, height, 0)
			local shelf = Instance.new("Part")
			shelf.Anchored = true
			shelf.Size = Vector3.new(4, 0.4, 4)
			shelf.CFrame = CFrame.new(base)
			shelf.Color = Color3.fromHex("C98B5A")
			shelf.Parent = folder
			local spot = CFrame.new(base + Vector3.new(0, 1, 0)) -- ниже следующей полки (шаг 2 studs), иначе физика выталкивает предмет
			local isSpecies = require(ReplicatedStorage.Shared.Config.Species)[arg] ~= nil
			local ok = if isSpecies then CreatureService:Spawn(arg, spot) ~= nil else ItemService:Spawn(arg, spot) ~= nil
			if not ok then
				return false
			end
		end
		return true
	end,

	hungry = function()
		for _, creature in CreatureService:All() do
			CreatureService:SetHunger(creature, 100)
		end
		return true
	end,

	food = function(player, arg)
		local root = rootOf(player)
		local itemId, countText = string.match(arg or "", "^(%S+)%s*(%d*)$")
		if root == nil or itemId == nil then
			return false
		end
		local n = tonumber(countText) or 1
		for i = 1, n do
			local offset = root.CFrame * CFrame.new((i - (n + 1) / 2) * 3, 0, -10)
			if ItemService:Spawn(itemId, CFrame.new(offset.Position)) == nil then
				return false
			end
		end
		return true
	end,

	sparks = function(player, arg)
		local amount = tonumber(arg)
		if amount == nil or amount ~= math.floor(amount) then
			return false
		end
		return DataService:Update(player, { "sparks" }, function(old: number)
			return math.max(0, old + amount)
		end)
	end,

	-- 5 тестовых целей палочки перед игроком: 3 в ряд, 1 далеко (вне дальности), 1 за стеной.
	targets = function(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root == nil then
			return false
		end
		local old = workspace:FindFirstChild("DevTargets")
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "DevTargets"

		local base = root.CFrame
		local function sphere(name: string, offset: Vector3, tagged: boolean, size: number)
			local part = Instance.new("Part")
			part.Name = name
			part.Shape = if tagged then Enum.PartType.Ball else Enum.PartType.Block
			part.Size = Vector3.one * size
			part.Anchored = true
			part.Color = if tagged then Color3.fromHex("8BD17C") else Color3.fromHex("777777")
			part.CFrame = base * CFrame.new(offset)
			if tagged then
				CollectionService:AddTag(part, Tags.WAND_TARGET)
			end
			part.Parent = folder
		end
		sphere("Near_Left", Vector3.new(-6, 0, -12), true, 3)
		sphere("Near_Center", Vector3.new(0, 0, -15), true, 3)
		sphere("Near_Right", Vector3.new(6, 0, -12), true, 3)
		sphere("Far_OutOfRange", Vector3.new(0, 0, -45), true, 3)
		sphere("Hidden_Behind", Vector3.new(14, 0, -18), true, 3)
		sphere("Wall", Vector3.new(14, 0, -12), false, 6)
		folder.Parent = workspace
		return true
	end,
}

-- Из клиентского Command Bar: game.ReplicatedStorage.Remotes.DevCommand:FireServer("sparks 300")
local Net = require(ReplicatedStorage.Shared.Net)
Net.onServerEvent("DevCommand", {
	function(value)
		return type(value) == "string" and #value < 120
	end,
}, { perSecond = 5, burst = 5 }, function(player, raw: string)
	local name, arg = string.match(raw, "^(%S+)%s*(.*)$")
	local command = name and COMMANDS[name]
	if command == nil then
		warn(`[Dev] unknown command: {raw}`)
		return
	end
	print(`[Dev] {raw} -> {command(player, arg)}`)
end)

workspace:GetAttributeChangedSignal("DevCommand"):Connect(function()
	local raw = workspace:GetAttribute("DevCommand")
	if type(raw) ~= "string" or raw == "" then
		return
	end
	workspace:SetAttribute("DevCommand", nil)

	local name, arg = string.match(raw, "^(%S+)%s*(.*)$")
	local command = name and COMMANDS[name]
	local player = Players:GetPlayers()[1]
	local worldOnly = name == "time" or name == "weather" or name == "pathaudit" -- не нужен игрок (работает и в режиме Run)
	if command == nil or (player == nil and not worldOnly) then
		warn(`[Dev] unknown command or no player: {raw}`)
		return
	end
	print(`[Dev] {raw} -> {command(player :: any, arg)}`)
end)

-- Автозапуск для проверок: строка команд в src/tests/AutorunScript.luau (приходит через Rojo), затем Play —
-- команды выполнятся по очереди после входа первого игрока. После проверки строку оставить пустой.
task.spawn(function()
	local script = require(ServerScriptService.Tests.AutorunScript) :: any
	if type(script) ~= "string" or script == "" then
		return
	end
	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	while DataService:Get(player) == nil do
		task.wait(0.5)
	end
	task.wait(3)
	for line in string.gmatch(script, "[^;]+") do
		local pause = tonumber(string.match(line, "^%s*wait%s+([%d%.]+)%s*$"))
		if pause then
			task.wait(pause) -- «wait N» в автозапуске — пауза между командами
			continue
		end
		workspace:SetAttribute("DevCommand", line)
		task.wait(1.5)
	end
	print("[Dev] autorun done")
end)
