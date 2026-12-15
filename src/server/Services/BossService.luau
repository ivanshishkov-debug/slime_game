--!strict
--[[
	BossService — боссы и мини-боссы (Config/Bosses, Logic/Loot). Всё решает сервер; клиент рисует.

	Жизненный цикл: спит на арене → просыпается (auto — игрок вошёл в арену; altar — у алтаря, с условием) →
	  бой по фазам → победа (награды участникам, отметка в data.exploration.bosses) → пропадает до respawn.
	  Нет игроков на арене DISENGAGE секунд — восстанавливает здоровье и засыпает.
	Урон: высасывание (CombatService-цель «boss_<id>»), в фазе щита — только ядра (CORE_HP каждое).
	Атаки: сервер выбирает следующую атаку фазы, шлёт клиентам CombatFx("tele", …) с формой и временем,
	  через telegraph секунд проверяет, кого задело (CombatService:HitPlayer, при нокауте — к входу арены).
	  slam — круг вокруг босса (прыжок не спасает); ring — расходящееся кольцо (перепрыгнуть);
	  rain — метки у игроков; charge — линия рывка к игроку (отойти вбок).
	Свои атаки: roll — катится шаром и отскакивает от края арены; dive — ныряет и выныривает под игроком;
	  darkness — гасит свет у игроков и сыплет фонарями; flood — лава по всей арене, кроме островков.
	Окно уязвимости: после атак с opening босс стоит оглушённый (атрибут OpenUntil), урон ×OPEN_MULT.
	  Slagback в броне (armor): вне окна урон высасыванием ×0.3.
	Патроны: снаряды залпа (rain с projectile) остаются на земле (Bosses.AMMO). Игрок втягивает их потоком
	  (это обычные цели CombatService), носит до carry штук (атрибуты BossAmmo / BossAmmoKind) и бросает в босса
	  (Remote BossShoot): урон AMMO.damage от maxHp и оглушение; по щиту — разбивает ближайшее ядро.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Bosses = require(Shared.Config.Bosses)
local WorldAreas = require(Shared.Config.WorldAreas)
local Loot = require(Shared.Logic.Loot)
local Net = require(Shared.Net)

local BossModels = require(script.Parent.Parent.Assets.BossModels)
local CreatureModels = require(ReplicatedStorage.Shared.Visual.CreatureModels)

local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local CombatService = require(script.Parent.CombatService)
local RewardService = require(script.Parent.RewardService)
local HostileService = require(script.Parent.HostileService)
local ZoneGuardService = require(script.Parent.ZoneGuardService)

type Fight = {
	def: Bosses.BossDef,
	center: Vector3,
	floorY: number,
	safePoint: Vector3,
	model: Model,
	body: BasePart,
	position: Vector3, -- текущая точка босса на полу (XZ + floorY)
	goal: Vector3,
	state: string, -- "asleep" | "fighting" | "gone"
	hp: number,
	maxHp: number,
	phase: number,
	nextAttackAt: number,
	attackCursor: number,
	busyUntil: number,
	cores: { [string]: { part: BasePart, hp: number } },
	damage: { [Player]: number },
	audience: { [Player]: boolean }, -- кому показан бой (полоса босса, режим боя на клиенте)
	nextAudienceAt: number,
	lastPresence: number,
	respawnAt: number,
	bob: number,
	altar: BasePart?,
	openUntil: number, -- os.clock(): до этого момента босс открыт (урон ×OPEN_MULT)
	hidden: boolean, -- нырнул (dive): не цель
	scripted: boolean, -- рывок/качение/нырок сами ставят модель — цикл не трогает
	posed: boolean?, -- детали расставлены в позу покоя
	mounds: { [string]: BasePart }, -- сугробы-обманки (hide)
	faceDir: Vector3?, -- куда смотрит, когда цели нет
	ammo: { [string]: BasePart }, -- патроны на земле
	ammoSeq: number,
	lastArmorNotice: { [Player]: number },
}

type Carried = { fight: string, kind: string, count: number }

local BossService = {
	Name = "BossService",
}

local random = Random.new()
local fights: { [string]: Fight } = {}
local carried: { [Player]: Carried } = {}
local ZONE_HEART: { [string]: Vector3 } = {
	mossmeadow = Vector3.new(0, 0, 0),
	gloomwood = Vector3.new(0, 0, -560),
	ember = Vector3.new(592, 0, 0),
	everwinter = Vector3.new(-650, 0, -290), -- вход в амфитеатр со стороны озера
}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function playersNear(center: Vector3, radius: number): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and flatDistance(root.Position, center) <= radius then
			table.insert(list, player)
		end
	end
	return list
end

-- ===== Модель =====

-- Модель — server/Assets/BossModels: видимые детали и невидимая точка Root (её одну двигает сервер).
local function buildModel(def: Bosses.BossDef): (Model, BasePart)
	local model, root = BossModels.build(def)
	assert(model and root, `no model for boss {def.id}`)
	CreatureModels.toyMaterials(model)
	-- Клиент сам двигает детали, поэтому модель обязана быть у него целиком: без выгрузки стримингом.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local count = 0
	for _, child in model:GetChildren() do
		count += if child:IsA("BasePart") then 1 else 0
	end
	model:SetAttribute("PartCount", count)
	return model, root
end

-- Высота пола под телом: максимум по центру и четырём точкам под лапами, чтобы на склоне босс не уходил в холм.
local function groundUnder(position: Vector3, size: number): number
	local r = size * 0.32
	local y = MapService:GroundAt(position.X, position.Z)
	for _, d in { Vector3.new(r, 0, 0), Vector3.new(-r, 0, 0), Vector3.new(0, 0, r), Vector3.new(0, 0, -r) } do
		y = math.max(y, MapService:GroundAt(position.X + d.X, position.Z + d.Z))
	end
	return y
end

local function placeModel(fight: Fight, bobY: number, faceTo: Vector3?, spin: CFrame?)
	local floor = groundUnder(fight.position, fight.def.size)
	local origin = Vector3.new(fight.position.X, floor + fight.def.size * 0.42 + bobY, fight.position.Z)
	local flat = if faceTo then Vector3.new(faceTo.X - origin.X, 0, faceTo.Z - origin.Z) else (fight.faceDir or Vector3.new(0, 0, -1))
	if flat.Magnitude > 1e-3 then
		fight.faceDir = flat.Unit
	end
	local frame = if flat.Magnitude > 1e-3 then CFrame.lookAt(origin, origin + flat) else CFrame.new(origin)
	if spin then
		frame *= spin
	end
	-- Остальные детали ставит клиент. При первом показе (и для тех, кто далеко) они стоят в позе покоя.
	fight.body.CFrame = frame
	if not fight.posed then
		fight.posed = true
		for _, d in fight.model:GetChildren() do
			local offset = d:GetAttribute("Offset")
			if d:IsA("BasePart") and typeof(offset) == "CFrame" then
				d.CFrame = frame * offset
			end
		end
	end
end

local damageBossRef: (Fight, Player, number) -> ()

local function setVisible(fight: Fight, visible: boolean)
	for _, d in fight.model:GetChildren() do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseTransparency") == nil then
				d:SetAttribute("BaseTransparency", d.Transparency)
			end
			d.Transparency = if visible then d:GetAttribute("BaseTransparency") :: number else 1
			local shown = d:GetAttribute("BaseShadow")
			if shown == nil then
				d:SetAttribute("BaseShadow", d.CastShadow)
				shown = d.CastShadow
			end
			d.CastShadow = visible and shown == true
		end
	end
	local light = fight.model:FindFirstChildWhichIsA("PointLight", true)
	if light then
		light.Enabled = visible
	end
end

-- ===== Бой =====

-- Анимация для клиента (BossVisualController): имя, момент начала по серверным часам, длительность.
-- kind — вид атаки: у каждого свой замах и удар.
local function anim(fight: Fight, name: string, duration: number?, kind: string?)
	fight.model:SetAttribute("AnimKind", kind or "")
	fight.model:SetAttribute("Anim", name)
	fight.model:SetAttribute("AnimAt", workspace:GetServerTimeNow())
	fight.model:SetAttribute("AnimDur", duration or 0.7)
end

local function broadcast(fight: Fight, ...: any)
	for player in fight.audience do
		Net.fireClient("CombatEvent", player, ...)
	end
end

-- Кто видит бой. Вошёл в JOIN — получает полосу босса, ушёл за LEAVE — обязательно «конец боя»:
-- раньше события слались только стоящим рядом, и у убежавшего полоса и спрятанное меню оставались навсегда.
local AUDIENCE_JOIN, AUDIENCE_LEAVE = 1.8, 3
local function syncAudience(fight: Fight)
	local def = fight.def
	local near = {}
	for _, player in playersNear(fight.center, def.arenaRadius * AUDIENCE_LEAVE) do
		near[player] = true
	end
	for player in table.clone(fight.audience) do
		if not near[player] then
			fight.audience[player] = nil
			if player.Parent then
				Net.fireClient("CombatEvent", player, "bossEnd", def.id, "left")
			end
		end
	end
	for _, player in playersNear(fight.center, def.arenaRadius * AUDIENCE_JOIN) do
		if not fight.audience[player] then
			fight.audience[player] = true
			Net.fireClient("CombatEvent", player, "boss", def.id, def.displayName, def.title, fight.maxHp, def.kind)
			Net.fireClient("CombatEvent", player, "bossHp", def.id, fight.hp, fight.maxHp, fight.phase, next(fight.cores) ~= nil)
		end
	end
end

local function sendHp(fight: Fight)
	broadcast(fight, "bossHp", fight.def.id, fight.hp, fight.maxHp, fight.phase, next(fight.cores) ~= nil)
end

local function clearCores(fight: Fight)
	for coreId, core in fight.cores do
		CombatService:RemoveTarget(coreId)
		core.part:Destroy()
	end
	table.clear(fight.cores)
end

local function clearMounds(fight: Fight)
	for id, mound in fight.mounds do
		CombatService:RemoveTarget(id)
		mound:Destroy()
	end
	table.clear(fight.mounds)
end

local function hitCore(fight: Fight, coreId: string, player: Player, amount: number)
	local entry = fight.cores[coreId]
	if entry == nil then
		return
	end
	local core = entry.part
	fight.damage[player] = (fight.damage[player] or 0) + amount
	entry.hp = math.max(entry.hp - amount, 0)
	core:SetAttribute("Hp", math.ceil(entry.hp))
	core.Transparency = 0.15 + (1 - entry.hp / Bosses.CORE_HP) * 0.6
	if entry.hp <= 0 then
		CombatService:RemoveTarget(coreId)
		fight.cores[coreId] = nil
		Net.fireAllClients("CombatFx", "shatter", core.Position, fight.def.colors.glow)
		core:Destroy()
		if next(fight.cores) == nil then
			broadcast(fight, "bossLine", fight.def.id, "The shield breaks!")
		end
	end
	sendHp(fight)
end

local function spawnCores(fight: Fight, count: number)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + random:NextNumber(-0.3, 0.3)
		local r = fight.def.arenaRadius * 0.7
		local x, z = fight.center.X + math.cos(angle) * r, fight.center.Z + math.sin(angle) * r
		local y = MapService:GroundAt(x, z)
		local core = Instance.new("Part")
		core.Name = "ShieldCore"
		core.Anchored = true
		core.CanCollide = true
		core.Size = Vector3.new(3, 6, 3)
		core.CFrame = CFrame.new(x, y + 3, z) * CFrame.Angles(0, angle, math.rad(8))
		core.Color = fight.def.colors.glow
		core.Material = Enum.Material.Neon
		core.Transparency = 0.15
		local light = Instance.new("PointLight")
		light.Color = fight.def.colors.glow
		light.Range = 14
		light.Parent = core
		core.Parent = fight.model
		local coreId = `core_{fight.def.id}_{i}`
		fight.cores[coreId] = { part = core, hp = Bosses.CORE_HP }
		core:SetAttribute("Hp", Bosses.CORE_HP)
		core:SetAttribute("MaxHp", Bosses.CORE_HP)
		CombatService:AddTarget(coreId, {
			model = core,
			radius = 3.5,
			position = function()
				return if core.Parent then core.Position else nil
			end,
			drain = function(player, amount)
				hitCore(fight, coreId, player, amount)
			end,
		})
	end
end

-- ===== Окно уязвимости =====

local function open(fight: Fight, seconds: number, reason: string?)
	if fight.state ~= "fighting" then
		return
	end
	local now = os.clock()
	fight.openUntil = math.max(fight.openUntil, now + seconds)
	local left = fight.openUntil - now
	fight.busyUntil = math.max(fight.busyUntil, fight.openUntil + 0.2)
	fight.nextAttackAt = math.max(fight.nextAttackAt, fight.openUntil + 0.6)
	fight.model:SetAttribute("OpenUntil", workspace:GetServerTimeNow() + left)
	anim(fight, "dazed", left)
	broadcast(fight, "bossOpen", fight.def.id, left, reason)
end

-- ===== Патроны: снаряды залпа на земле =====

local function setCarried(player: Player, entry: Carried?)
	carried[player] = entry
	player:SetAttribute("BossAmmo", if entry then entry.count else nil)
	player:SetAttribute("BossAmmoKind", if entry then entry.kind else nil)
end

local function clearAmmo(fight: Fight)
	for ammoId, piece in fight.ammo do
		CombatService:RemoveTarget(ammoId)
		piece:Destroy()
	end
	table.clear(fight.ammo)
	for player, entry in carried do
		if entry.fight == fight.def.id then
			setCarried(player, nil)
		end
	end
end

local function dropAmmo(fight: Fight, spot: Vector3, kind: string)
	local A = Bosses.AMMO
	local alive = 0
	for _ in fight.ammo do
		alive += 1
	end
	if alive >= A.maxOnGround then
		return
	end
	fight.ammoSeq += 1
	local ammoId = `ammo_{fight.def.id}_{fight.ammoSeq}`
	local color = (fight.model:GetAttribute("ProjectileColor") :: Color3?) or fight.def.colors.accent
	local piece = Instance.new("Part")
	piece.Name = "BossAmmo"
	piece.Shape = Enum.PartType.Ball
	piece.Size = Vector3.new(2.4, 2.4, 2.4)
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanTouch = false
	piece.Material = Enum.Material.Neon
	piece.Color = color
	piece.Transparency = 0.15
	piece.CFrame = CFrame.new(spot + Vector3.new(0, 1.4, 0))
	piece:SetAttribute("AmmoKind", kind)
	piece:SetAttribute("BossId", nil)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 9
	light.Brightness = 1.5
	light.Parent = piece
	piece.Parent = fight.model.Parent
	fight.ammo[ammoId] = piece
	local sucked = 0
	local function remove()
		if fight.ammo[ammoId] then
			fight.ammo[ammoId] = nil
			CombatService:RemoveTarget(ammoId)
			piece:Destroy()
		end
	end
	CombatService:AddTarget(ammoId, {
		model = piece,
		radius = 1.4,
		position = function()
			return if piece.Parent then piece.Position else nil
		end,
		drain = function(player, amount)
			sucked += amount
			piece.Size = Vector3.one * (2.4 * (1 - 0.4 * math.min(sucked / A.suck, 1)))
			if sucked < A.suck or fight.ammo[ammoId] == nil then
				return
			end
			local entry = carried[player]
			if entry == nil or entry.fight ~= fight.def.id then
				entry = { fight = fight.def.id, kind = kind, count = 0 }
			end
			if entry.count >= A.carry then
				return
			end
			entry.kind = kind
			entry.count += 1
			setCarried(player, entry)
			Net.fireAllClients("CombatFx", "pickup", player.UserId, piece.Position, color)
			remove()
		end,
	})
	task.delay(A.life, remove)
end

local function onShoot(player: Player)
	local entry = carried[player]
	local fight = entry and fights[entry.fight]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if entry == nil or fight == nil or root == nil or entry.count <= 0 or fight.state ~= "fighting" or fight.hidden then
		return
	end
	local target = fight.body.Position
	local distance = (target - root.Position).Magnitude
	if distance > Bosses.AMMO.range + fight.def.size * 0.5 then
		Net.fireClient("CombatEvent", player, "bossLine", fight.def.id, "Too far! Get closer to throw.")
		return
	end
	entry.count -= 1
	setCarried(player, if entry.count > 0 then entry else nil)
	local color = (fight.model:GetAttribute("ProjectileColor") :: Color3?) or fight.def.colors.accent
	local flight = math.clamp(distance / 110, 0.18, 0.5)
	local from = root.Position + Vector3.new(0, 1.5, 0)
	Net.fireAllClients("CombatFx", "reflect", player.UserId, from, fight.def.id, entry.kind, color, flight)
	task.delay(flight, function()
		if fight.state ~= "fighting" then
			return
		end
		Net.fireAllClients("CombatFx", "reflectHit", fight.body.Position, color)
		if next(fight.cores) ~= nil then
			-- Щит: бросок разбивает ближайшее к игроку ядро.
			local best, bestDistance = nil, math.huge
			for coreId, core in fight.cores do
				local d = (core.part.Position - root.Position).Magnitude
				if d < bestDistance then
					best, bestDistance = coreId, d
				end
			end
			if best then
				hitCore(fight, best, player, Bosses.CORE_HP)
			end
			return
		end
		damageBossRef(fight, player, fight.maxHp * Bosses.AMMO.damage)
		if os.clock() >= fight.openUntil then
			open(fight, Bosses.AMMO.stun, "hit")
		end
	end)
end

local function enterPhase(fight: Fight, index: number)
	fight.phase = index
	-- Ярость — последняя фаза (у двухфазных — вторая).
	fight.model:SetAttribute("Rage", index >= 2 and index == #fight.def.phases)
	if index >= 2 and fight.model:GetAttribute("Animated") then
		anim(fight, "roar", 1.4)
		fight.busyUntil = os.clock() + 1.4
	end
	local phase = fight.def.phases[index]
	if phase.line then
		broadcast(fight, "bossLine", fight.def.id, phase.line)
	end
	if phase.shieldCores and phase.shieldCores > 0 then
		spawnCores(fight, phase.shieldCores)
	end
	for _ = 1, phase.summon or 0 do
		local angle = random:NextNumber(0, math.pi * 2)
		HostileService:SpawnAt(fight.center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * fight.def.arenaRadius * 0.6, fight.def.zone)
	end
	fight.nextAttackAt = os.clock() + 2
	sendHp(fight)
end

local function wake(fight: Fight)
	if fight.state ~= "asleep" then
		return
	end
	local present = playersNear(fight.center, fight.def.arenaRadius * 1.2)
	fight.maxHp = Loot.scaledHp(fight.def.hp, fight.def.hpPerExtraPlayer, math.max(#present, 1))
	fight.hp = fight.maxHp
	fight.model:SetAttribute("HpFrac", 1)
	fight.openUntil = 0
	fight.hidden = false
	fight.model:SetAttribute("OpenUntil", 0)
	fight.state = "fighting"
	HostileService:ClearArea(fight.center, fight.def.arenaRadius * 1.6)
	fight.damage = {}
	fight.attackCursor = 0
	fight.lastPresence = os.clock()
	table.clear(fight.audience)
	syncAudience(fight)
	broadcast(fight, "bossLine", fight.def.id, fight.def.intro)
	enterPhase(fight, 1)
	if fight.model:GetAttribute("Animated") then
		anim(fight, "roar", 1.6)
		fight.busyUntil = os.clock() + 1.6
		fight.nextAttackAt = os.clock() + 2.6
	end
end

local function sleep(fight: Fight)
	fight.state = "asleep"
	fight.model:SetAttribute("Rage", false)
	fight.model:SetAttribute("HpFrac", 1)
	fight.model:SetAttribute("OpenUntil", 0)
	fight.hidden = false
	fight.scripted = false
	clearCores(fight)
	clearAmmo(fight)
	clearMounds(fight)
	fight.position = Vector3.new(fight.center.X, fight.floorY, fight.center.Z)
	fight.goal = fight.position
	broadcast(fight, "bossEnd", fight.def.id, "reset")
	table.clear(fight.audience)
end

local function defeat(fight: Fight)
	fight.state = "gone"
	fight.respawnAt = os.clock() + fight.def.respawn
	fight.hidden = false
	fight.scripted = false
	clearCores(fight)
	clearAmmo(fight)
	clearMounds(fight)
	Net.fireAllClients("CombatFx", "bossDown", fight.body.Position, fight.def.colors.glow)
	if fight.model:GetAttribute("Animated") then
		anim(fight, "down", 2.2)
		task.delay(2.4, function()
			if fight.state == "gone" then
				setVisible(fight, false)
			end
		end)
	else
		setVisible(fight, false)
	end
	broadcast(fight, "bossEnd", fight.def.id, "win")
	table.clear(fight.audience)
	local now = os.time()
	for player, hits in fight.damage do
		if hits > 0 and player.Parent and ZoneGuardService:CanAct(player, fight.body.Position) then
			local data = DataService:Get(player)
			if data then
				local record = data.exploration.bosses[fight.def.id]
				local kind = Loot.bossRewardKind(record, fight.def.repeatCooldown, now)
				-- Победа засчитывается всегда; награда — первая или повторная (по кулдауну). Отметка — до выдачи.
				DataService:Update(player, { "exploration", "bosses", fight.def.id }, function(old: any)
					return { wins = ((old and old.wins) or 0) + 1, last = if kind then now else ((old and old.last) or now) }
				end)
				DataService:Update(player, { "stats", "bosses" }, function(old: number?)
					return (old or 0) + 1
				end)
				if kind then
					local rewards = if kind == "first" then fight.def.firstRewards else fight.def.repeatRewards
					local given = RewardService:Grant(player, Loot.roll(rewards, function()
						return random:NextNumber()
					end))
					Net.fireClient("ExploreEvent", player, "boss", fight.def.id, given, kind)
				else
					Net.fireClient("Notify", player, "info", `{fight.def.displayName} defeated! Rewards refresh soon.`)
				end
			end
		end
	end
end

local function damageBoss(fight: Fight, player: Player, amount: number)
	if fight.state ~= "fighting" then
		return
	end
	if next(fight.cores) ~= nil then
		return -- щит: CombatService сам подсказывает игроку
	end
	if not ZoneGuardService:CanAct(player, fight.body.Position) then
		return
	end
	fight.damage[player] = (fight.damage[player] or 0) + amount
	fight.hp = math.max(fight.hp - amount, 0)
	local now = workspace:GetServerTimeNow()
	if now - ((fight.model:GetAttribute("HurtAt") :: number?) or 0) > 0.2 then
		fight.model:SetAttribute("HurtAt", now)
	end
	fight.model:SetAttribute("HpFrac", fight.hp / fight.maxHp)
	if fight.hp <= 0 then
		sendHp(fight)
		defeat(fight)
		return
	end
	local index = Loot.phaseIndex(fight.def.phases, fight.hp / fight.maxHp)
	if index ~= fight.phase then
		enterPhase(fight, index)
	else
		sendHp(fight)
	end
end

damageBossRef = damageBoss

-- ===== Атаки =====

local function grounded(root: BasePart, floorY: number): boolean
	return root.Position.Y - floorY < 5.5
end

local function telegraph(fight: Fight, shape: string, a: any, b: any, duration: number)
	for _, player in playersNear(fight.center, fight.def.arenaRadius * 3) do
		Net.fireClient("CombatFx", player, "tele", shape, a, b, duration, fight.def.colors.glow)
	end
end

local function hitPlayer(fight: Fight, player: Player, from: Vector3, strength: number, kind: string)
	local knockedOut = CombatService:HitPlayer(player, from, Bosses.HIT_DAMAGE[kind] or 20, strength, fight.def.id, fight.safePoint)
	if knockedOut then
		-- Радуется победе: короткая передышка и для остальных игроков.
		task.delay(0.9, function()
			if fight.state == "fighting" and not fight.scripted and os.clock() >= fight.openUntil then
				anim(fight, "taunt", 1.5)
				fight.busyUntil = math.max(fight.busyUntil, os.clock() + 1.6)
				fight.nextAttackAt = math.max(fight.nextAttackAt, os.clock() + 2.2)
			end
		end)
	end
end



local function attack(fight: Fight, name: string)
	local def = fight.def
	local a = def.attacks[name]
	local now = os.clock()
	local targets = playersNear(fight.center, def.arenaRadius * Bosses.LEASH)
	if #targets == 0 then
		return
	end
	fight.busyUntil = now + a.telegraph + 0.8
	anim(fight, "windup", a.telegraph, a.kind)
	if a.kind == "slam" then
		local center = fight.position
		local radius = a.radius or 12
		telegraph(fight, "circle", center, radius, a.telegraph)
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "slam")
			Net.fireAllClients("CombatFx", "slam", center, radius, def.colors.glow)
			for _, player in playersNear(center, radius) do
				hitPlayer(fight, player, center, 70, "slam")
			end
			if a.opening then
				open(fight, a.opening)
			end
		end)
	elseif a.kind == "ring" then
		local center = fight.position
		local maxRadius = def.arenaRadius * 1.3
		local speed = a.speed or 25
		telegraph(fight, "ring", center, { speed = speed, max = maxRadius }, a.telegraph)
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "ring")
			local started = os.clock()
			local hitOnce: { [Player]: boolean } = {}
			while os.clock() - started < maxRadius / speed and fight.state == "fighting" do
				local r = (os.clock() - started) * speed
				for _, player in Players:GetPlayers() do
					local root = rootOf(player)
					if root and not hitOnce[player] and math.abs(flatDistance(root.Position, center) - r) < 2.5 and grounded(root, fight.floorY) then
						hitOnce[player] = true
						hitPlayer(fight, player, center, 55, "ring")
					end
				end
				task.wait(0.05)
			end
		end)
	elseif a.kind == "rain" then
		local spots = {}
		for i = 1, a.count or 3 do
			local base = (rootOf(targets[((i - 1) % #targets) + 1]) :: BasePart).Position
			local jitter = if i <= #targets then 0 else 9
			local x = base.X + random:NextNumber(-jitter, jitter)
			local z = base.Z + random:NextNumber(-jitter, jitter)
			table.insert(spots, Vector3.new(x, MapService:GroundAt(x, z), z))
		end
		local radius = a.radius or 6
		telegraph(fight, "rain", spots, radius, a.telegraph)
		if a.projectile then
			Net.fireAllClients("CombatFx", "volley", fight.def.id, spots, a.telegraph, a.projectile)
		end
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "rain")
			for _, spot in spots do
				Net.fireAllClients("CombatFx", "drop", spot, radius, def.colors.glow)
				for _, player in playersNear(spot, radius) do
					hitPlayer(fight, player, spot, 45, "rain")
				end
				if a.projectile and random:NextNumber() < 0.6 then
					dropAmmo(fight, spot, a.projectile)
				end
			end
		end)
	elseif a.kind == "charge" then
		local target = targets[random:NextInteger(1, #targets)]
		local from = fight.position
		local to = (rootOf(target) :: BasePart).Position
		local dir = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.xAxis
		local length = math.min(def.arenaRadius * 1.6, flatDistance(from, fight.center + dir * def.arenaRadius * 1.2) + 10)
		local finish = from + dir * length
		local width = a.width or 7
		telegraph(fight, "line", from, { to = finish, width = width }, a.telegraph)
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			local speed = a.speed or 50
			local duration = length / speed
			local started = os.clock()
			fight.busyUntil = started + duration + 0.4 -- пока несётся, обычный цикл босса не двигает
			anim(fight, "charge", duration)
			fight.scripted = true
			local hitOnce: { [Player]: boolean } = {}
			while os.clock() - started < duration and fight.state == "fighting" do
				local t = (os.clock() - started) / duration
				fight.position = from:Lerp(finish, t)
				fight.goal = fight.position
				placeModel(fight, 0, finish)
				for _, player in Players:GetPlayers() do
					local root = rootOf(player)
					if root and not hitOnce[player] and flatDistance(root.Position, fight.position) < def.size * 0.5 + width * 0.3 then
						hitOnce[player] = true
						hitPlayer(fight, player, fight.position, 80, "charge")
					end
				end
				task.wait(1 / 30)
			end
			fight.scripted = false
			fight.position = Vector3.new(finish.X, MapService:GroundAt(finish.X, finish.Z), finish.Z)
			fight.goal = fight.position
			anim(fight, "strike", 0.7, "charge") -- тормозит и колышется
			if a.opening and fight.state == "fighting" then
				task.delay(0.25, function()
					open(fight, a.opening :: number)
				end)
			end
		end)
	elseif a.kind == "roll" then
		-- Сворачивается в шар и катится к игрокам, отскакивая от края арены; потом кружится голова.
		telegraph(fight, "circle", fight.position, def.size * 0.9, a.telegraph)
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			local duration = a.duration or 4
			local speed = a.speed or 32
			local started = os.clock()
			fight.busyUntil = started + duration + 0.5
			anim(fight, "roll", duration)
			local function aim(): Vector3
				local root = rootOf(targets[random:NextInteger(1, #targets)])
				local to = if root then root.Position else fight.center
				local d = (to - fight.position) * Vector3.new(1, 0, 1)
				return if d.Magnitude > 1e-3 then d.Unit else Vector3.xAxis
			end
			local dir = aim()
			local angle = 0
			local lastHit: { [Player]: number } = {}
			local last = os.clock()
			fight.scripted = true
			while os.clock() - started < duration and fight.state == "fighting" do
				local now = os.clock()
				local step = now - last
				last = now
				local nextPos = fight.position + dir * speed * step
				if flatDistance(nextPos, fight.center) > def.arenaRadius * 0.85 then
					-- Отскок: снова к игроку, с разбросом.
					dir = (aim() + Vector3.new(random:NextNumber(-0.35, 0.35), 0, random:NextNumber(-0.35, 0.35))).Unit
					Net.fireAllClients("CombatFx", "drop", fight.position, def.size, def.colors.glow)
					nextPos = fight.position + dir * speed * step
				end
				fight.position = Vector3.new(nextPos.X, fight.position.Y, nextPos.Z)
				fight.goal = fight.position
				angle += speed * step / (def.size * 0.45)
				placeModel(fight, 0, fight.position + dir, CFrame.Angles(-angle, 0, 0))
				for _, player in Players:GetPlayers() do
					local root = rootOf(player)
					if root and now - (lastHit[player] or 0) > 0.8 and flatDistance(root.Position, fight.position) < def.size * 0.5 + 1.5 then
						lastHit[player] = now
						hitPlayer(fight, player, fight.position, 75, "roll")
					end
				end
				task.wait(1 / 30)
			end
			fight.scripted = false
			placeModel(fight, 0, fight.position + dir)
			if fight.state == "fighting" then
				open(fight, a.opening or 2, "dizzy")
			end
		end)
	elseif a.kind == "dive" then
		-- Ныряет (растекается лужей), скользит под землёй к игроку — пузыри и метка — и выныривает с ударом.
		local radius = a.radius or 9
		anim(fight, "dive", 0.6 + a.telegraph + 0.05)
		fight.busyUntil = now + 0.6 + a.telegraph + 0.6
		task.delay(0.6, function()
			if fight.state ~= "fighting" then
				return
			end
			fight.hidden = true
			fight.scripted = true
			local root = rootOf(targets[random:NextInteger(1, #targets)])
			local aimAt = if root then root.Position else fight.center
			if flatDistance(aimAt, fight.center) > def.arenaRadius * 0.9 then
				aimAt = fight.center + ((aimAt - fight.center) * Vector3.new(1, 0, 1)).Unit * def.arenaRadius * 0.9
			end
			local spot = Vector3.new(aimAt.X, MapService:GroundAt(aimAt.X, aimAt.Z), aimAt.Z)
			telegraph(fight, "circle", spot, radius, a.telegraph)
			Net.fireAllClients("CombatFx", "bubbles", spot, radius, a.telegraph)
			local from = fight.position
			local started = os.clock()
			local glide = a.telegraph * 0.75
			while os.clock() - started < glide and fight.state == "fighting" do
				local k = (os.clock() - started) / glide
				fight.position = from:Lerp(spot, k * k * (3 - 2 * k))
				fight.goal = fight.position
				placeModel(fight, 0, spot)
				task.wait(1 / 30)
			end
			fight.position = spot
			fight.goal = spot
			placeModel(fight, 0, nil)
			task.wait(math.max(a.telegraph - (os.clock() - started), 0))
			fight.hidden = false
			fight.scripted = false
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "slam")
			Net.fireAllClients("CombatFx", "slam", spot, radius, def.colors.glow)
			for _, player in playersNear(spot, radius) do
				hitPlayer(fight, player, spot, 80, "dive")
			end
			if a.opening then
				task.delay(0.4, function()
					open(fight, a.opening :: number, "winded")
				end)
			end
		end)
	elseif a.kind == "darkness" then
		-- Гасит свет у всех на арене и сыплет фонарями (первая атака-«дождь» босса); в конце ядро тускнеет.
		local duration = a.duration or 7
		fight.busyUntil = now + a.telegraph + duration + 0.3
		anim(fight, "roar", a.telegraph + 0.4)
		local rainName: string? = nil
		for attackName, other in def.attacks do
			if other.kind == "rain" then
				rainName = attackName
			end
		end
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			for _, player in playersNear(fight.center, def.arenaRadius * 1.8) do
				Net.fireClient("CombatFx", player, "dark", duration, def.colors.glow)
			end
			for _, at in { 0.5, 2.7, 4.9 } do
				task.delay(at, function()
					if fight.state == "fighting" and rainName then
						local keep = fight.busyUntil
						attack(fight, rainName :: string)
						fight.busyUntil = math.max(fight.busyUntil, keep)
					end
				end)
			end
			task.delay(duration, function()
				if a.opening then
					open(fight, a.opening :: number, "dim")
				end
			end)
		end)
	elseif a.kind == "flood" then
		-- Лава заливает арену; спасают только островки (зелёные круги).
		local count = a.islands or 3
		local islandRadius = a.radius or 7
		local islands: { Vector3 } = {}
		local base = random:NextNumber(0, math.pi * 2)
		for i = 1, count do
			local angle = base + (i / count) * math.pi * 2 + random:NextNumber(-0.4, 0.4)
			local r = def.arenaRadius * random:NextNumber(0.35, 0.65)
			local x, z = fight.center.X + math.cos(angle) * r, fight.center.Z + math.sin(angle) * r
			table.insert(islands, Vector3.new(x, MapService:GroundAt(x, z), z))
		end
		anim(fight, "roar", a.telegraph)
		fight.busyUntil = now + a.telegraph + 1.2
		Net.fireAllClients("CombatFx", "flood", fight.center, def.arenaRadius * 1.15, islands, islandRadius, a.telegraph)
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "ring")
			for _, player in playersNear(fight.center, def.arenaRadius * 1.15) do
				local root = rootOf(player)
				local safe = false
				for _, island in islands do
					if root and flatDistance(root.Position, island) <= islandRadius + 1 then
						safe = true
					end
				end
				if root and not safe and grounded(root, fight.floorY) then
					hitPlayer(fight, player, root.Position - Vector3.new(0, 1, 0), 40, "flood")
				end
			end
			if a.opening then
				open(fight, a.opening :: number, "vent")
			end
		end)
	elseif a.kind == "spokes" then
		-- Трещины-лучи в две волны: вторая бьёт в промежутки первой.
		local count = a.spokes or 6
		local width = a.width or 6
		local length = def.arenaRadius * 1.15
		local center = fight.position
		local target = rootOf(targets[random:NextInteger(1, #targets)])
		local first = if target then math.atan2(target.Position.Z - center.Z, target.Position.X - center.X) else 0
		local gap = 0.75
		fight.busyUntil = now + a.telegraph + gap + 0.9
		for wave = 0, 1 do
			local lines = {}
			for i = 0, count - 1 do
				local angle = first + (i + wave * 0.5) / count * math.pi * 2
				table.insert(lines, angle)
			end
			task.delay(wave * gap, function()
				if fight.state ~= "fighting" then
					return
				end
				for _, angle in lines do
					telegraph(fight, "line", center, { to = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * length, width = width }, a.telegraph)
				end
			end)
			task.delay(a.telegraph + wave * gap, function()
				if fight.state ~= "fighting" then
					return
				end
				anim(fight, "strike", 0.7, "spokes")
				Net.fireAllClients("CombatFx", "spokes", center, lines, length, width, def.colors.glow)
				for _, player in playersNear(center, length) do
					local root = rootOf(player) :: BasePart
					local flat = (root.Position - center) * Vector3.new(1, 0, 1)
					for _, angle in lines do
						local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
						local along = flat:Dot(dir)
						if along > 0 and (flat - dir * along).Magnitude < width * 0.5 + 0.6 then
							hitPlayer(fight, player, center, 55, "spokes")
							break
						end
					end
				end
			end)
		end
	elseif a.kind == "sweep" then
		-- Низкий луч света идёт по кругу, как стрелка часов: перепрыгнуть или рывком сквозь него.
		local duration = a.duration or 4
		local turns = (a.turns or 1) * (if random:NextNumber() < 0.5 then 1 else -1)
		local center = fight.position
		local length = def.arenaRadius * 1.2
		local target = rootOf(targets[random:NextInteger(1, #targets)])
		-- Старт напротив игрока: есть время понять направление.
		local start = (if target then math.atan2(target.Position.Z - center.Z, target.Position.X - center.X) else 0) + math.pi * 0.6 * (if turns > 0 then -1 else 1)
		telegraph(fight, "line", center, { to = center + Vector3.new(math.cos(start), 0, math.sin(start)) * length, width = 4 }, a.telegraph)
		fight.busyUntil = now + a.telegraph + duration + 0.3
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "sweep", duration)
			fight.scripted = true
			Net.fireAllClients("CombatFx", "sweep", center, start, turns, duration, length, def.colors.glow)
			local started = os.clock()
			local lastAngle = start
			local lastHit: { [Player]: number } = {}
			while os.clock() - started < duration and fight.state == "fighting" do
				local angle = start + turns * math.pi * 2 * (os.clock() - started) / duration
				local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
				placeModel(fight, 0, center + dir * 20)
				for _, player in playersNear(center, length) do
					local root = rootOf(player) :: BasePart
					local offset = (root.Position - center) * Vector3.new(1, 0, 1)
					local at = math.atan2(offset.Z, offset.X)
					-- Луч прошёл угол игрока за этот шаг?
					local passed = (at - lastAngle + math.pi) % (math.pi * 2) - math.pi
					local step = angle - lastAngle
					local swept = if step >= 0 then passed >= -0.03 and passed <= step + 0.03 else passed <= 0.03 and passed >= step - 0.03
					if swept and grounded(root, fight.floorY) and os.clock() - (lastHit[player] or 0) > 0.8 then
						lastHit[player] = os.clock()
						hitPlayer(fight, player, center, 45, "sweep")
					end
				end
				lastAngle = angle
				task.wait(1 / 30)
			end
			fight.scripted = false
			if a.opening and fight.state == "fighting" then
				open(fight, a.opening, "dizzy")
			end
		end)
	elseif a.kind == "hide" then
		-- Прячется в один из сугробов. Настоящий дышит паром: высоси его — босс откроется надолго.
		-- Ошибся или не успел — он сам выпрыгнет рядом с игроком.
		local duration = a.duration or 8
		local radius = a.radius or 11
		fight.busyUntil = now + a.telegraph + duration + 1
		task.delay(a.telegraph, function()
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "hide", duration + 2)
			Net.fireAllClients("CombatFx", "slam", fight.position, def.size * 0.6, def.colors.glow)
			fight.hidden = true
			fight.scripted = true
			task.wait(0.55)
			local count = a.mounds or 4
			local real = random:NextInteger(1, count)
			local turn = random:NextNumber(0, math.pi * 2)
			local found: Player? = nil
			local spots: { Vector3 } = {}
			for i = 1, count do
				local angle = turn + i / count * math.pi * 2
				local r = def.arenaRadius * random:NextNumber(0.42, 0.72)
				local x, z = fight.center.X + math.cos(angle) * r, fight.center.Z + math.sin(angle) * r
				local spot = Vector3.new(x, MapService:GroundAt(x, z), z)
				spots[i] = spot
				local mound = Instance.new("Part")
				mound.Name = "SnowMound"
				mound.Anchored = true
				mound.CanCollide = false
				mound.CanQuery = false
				mound.CanTouch = false
				mound.Shape = Enum.PartType.Ball
				mound.Size = Vector3.one * 8
				mound.Color = Color3.fromHex("F4F9FF")
				mound.Material = Enum.Material.Snow
				mound.CFrame = CFrame.new(spot + Vector3.new(0, 0.6, 0))
				mound:SetAttribute("Hp", 12)
				mound:SetAttribute("MaxHp", 12)
				if i == real then
					local breath = Instance.new("ParticleEmitter")
					breath.Name = "Breath"
					breath.Texture = "rbxasset://textures/particles/smoke_main.dds"
					breath.Color = ColorSequence.new(Color3.fromHex("DDF6FF"))
					breath.Size = NumberSequence.new(0.8, 2.8)
					breath.Transparency = NumberSequence.new(0.35, 1)
					breath.Lifetime = NumberRange.new(0.9, 1.4)
					breath.Speed = NumberRange.new(4, 6)
					breath.SpreadAngle = Vector2.new(14, 14)
					breath.Rate = 7
					breath.Parent = mound
				end
				mound.Parent = fight.model.Parent
				local id = `mound_{def.id}_{i}`
				local hp = 12
				fight.mounds[id] = mound
				CombatService:AddTarget(id, {
					model = mound,
					radius = 4,
					position = function()
						return if mound.Parent then mound.Position else nil
					end,
					drain = function(player, amount)
						hp -= amount
						mound:SetAttribute("Hp", math.max(math.ceil(hp), 0))
						mound.Size = Vector3.one * (4 + 4 * math.max(hp, 0) / 12)
						if hp > 0 or fight.mounds[id] == nil then
							return
						end
						fight.mounds[id] = nil
						CombatService:RemoveTarget(id)
						mound:Destroy()
						Net.fireAllClients("CombatFx", "shatter", spot, Color3.fromHex("F4F9FF"))
						if i == real then
							found = player
						else
							-- Пустой сугроб взрывается ледяной крошкой.
							Net.fireAllClients("CombatFx", "drop", spot, 7, def.colors.glow)
							for _, other in playersNear(spot, 7) do
								hitPlayer(fight, other, spot, 35, "hide")
							end
						end
					end,
				})
			end
			broadcast(fight, "bossLine", def.id, "Which one is breathing? Drain it!")
			local started = os.clock()
			while os.clock() - started < duration and found == nil and fight.state == "fighting" do
				task.wait(0.1)
			end
			clearMounds(fight)
			local spot = spots[real]
			if found == nil and fight.state == "fighting" then
				-- Не нашли: выныривает под игроком, но с честной меткой.
				local near = playersNear(fight.center, def.arenaRadius * 1.4)
				local root = if #near > 0 then rootOf(near[random:NextInteger(1, #near)]) else nil
				if root then
					local at = root.Position
					if flatDistance(at, fight.center) > def.arenaRadius * 0.85 then
						at = fight.center + ((at - fight.center) * Vector3.new(1, 0, 1)).Unit * def.arenaRadius * 0.85
					end
					spot = Vector3.new(at.X, MapService:GroundAt(at.X, at.Z), at.Z)
				end
				telegraph(fight, "circle", spot, radius, 1.1)
				task.wait(1.1)
			end
			fight.position = spot
			fight.goal = spot
			fight.hidden = false
			fight.scripted = false
			placeModel(fight, 0, nil)
			if fight.state ~= "fighting" then
				return
			end
			anim(fight, "strike", 0.7, "ring")
			Net.fireAllClients("CombatFx", "slam", spot, radius, def.colors.glow)
			if found then
				open(fight, a.opening or 4, "found")
			else
				fight.busyUntil = os.clock() + 1
				for _, player in playersNear(spot, radius) do
					hitPlayer(fight, player, spot, 70, "hide")
				end
			end
		end)
	end
end

-- ===== Цикл =====

local function update(fight: Fight, dt: number)
	local now = os.clock()
	local def = fight.def
	if fight.model:GetAttribute("State") ~= fight.state then
		fight.model:SetAttribute("State", fight.state)
	end
	if fight.state == "gone" then
		if now >= fight.respawnAt then
			fight.state = "asleep"
			fight.position = Vector3.new(fight.center.X, fight.floorY, fight.center.Z)
			setVisible(fight, true)
		end
		return
	end
	fight.bob += dt
	if fight.state == "asleep" then
		placeModel(fight, 0, nil)
		if def.summon == "auto" and #playersNear(fight.center, def.arenaRadius * 0.85) > 0 then
			wake(fight)
		end
		return
	end
	-- Бой.
	if now >= fight.nextAudienceAt then
		fight.nextAudienceAt = now + 0.3
		syncAudience(fight)
	end
	local present = playersNear(fight.center, def.arenaRadius * 1.8)
	if #present > 0 then
		fight.lastPresence = now
	elseif now - fight.lastPresence > Bosses.DISENGAGE then
		sleep(fight)
		return
	end
	local nearest: BasePart? = nil
	local best = math.huge
	for _, player in present do
		local root = rootOf(player)
		if root then
			local d = flatDistance(root.Position, fight.position)
			if d < best then
				best, nearest = d, root
			end
		end
	end
	if now >= fight.busyUntil then
		-- Медленно подползает к ближайшему, не выходя за поводок.
		if nearest and best > def.size * 0.8 then
			local dir = (nearest.Position - fight.position) * Vector3.new(1, 0, 1)
			local step = fight.position + dir.Unit * math.min(dt * 9.5, dir.Magnitude)
			if flatDistance(step, fight.center) <= def.arenaRadius * 0.9 then
				fight.position = Vector3.new(step.X, MapService:GroundAt(step.X, step.Z), step.Z)
			end
		end
		if now >= fight.nextAttackAt then
			local phase = def.phases[fight.phase]
			fight.attackCursor = (fight.attackCursor % #phase.attacks) + 1
			local name = if random:NextNumber() < 0.25 then phase.attacks[random:NextInteger(1, #phase.attacks)] else phase.attacks[fight.attackCursor]
			attack(fight, name)
			fight.nextAttackAt = now + phase.interval + random:NextNumber(-0.3, 0.4)
		end
	end
	if fight.scripted then
		return
	elseif now < fight.openUntil then
		placeModel(fight, 0, nil) -- оглушён: стоит на месте (качается на клиенте)
	elseif now >= fight.busyUntil or fight.busyUntil - now > 0.9 then
		placeModel(fight, 0, if nearest then nearest.Position else nil) -- подскоки и шаги рисует клиент
	end
end

-- ===== Алтари =====

local ALTAR_TEXT: { [string]: string } = { kilnmother = "Wake Kilnmother", matriarch = "Call the Matriarch", hoarhorn = "Ring the ice" }
local function buildAltar(fight: Fight)
	local def = fight.def
	local toHeart = (ZONE_HEART[def.zone] - fight.center) * Vector3.new(1, 0, 1)
	local dir = if toHeart.Magnitude > 1e-3 then toHeart.Unit else Vector3.zAxis
	local at = fight.center + dir * (def.arenaRadius * 0.55)
	at = Vector3.new(at.X, MapService:GroundAt(at.X, at.Z), at.Z)
	local altar = Instance.new("Part")
	altar.Name = `Altar_{def.id}`
	altar.Anchored = true
	altar.Size = Vector3.new(5, 3.4, 5)
	altar.CFrame = CFrame.new(at + Vector3.new(0, 1.7, 0))
	altar.Material = if def.zone == "ember" then Enum.Material.Basalt elseif def.zone == "everwinter" then Enum.Material.Glass else Enum.Material.Slate
	altar.Color = if def.zone == "ember" then Color3.fromHex("3E2E2A") elseif def.zone == "everwinter" then Color3.fromHex("8FC8FF") else Color3.fromHex("4A4466")
	altar.Parent = fight.model.Parent
	local flame = Instance.new("Part")
	flame.Name = "AltarFlame"
	flame.Anchored = true
	flame.CanCollide = false
	flame.Shape = Enum.PartType.Ball
	flame.Size = Vector3.new(2, 2, 2)
	flame.CFrame = altar.CFrame * CFrame.new(0, 2.6, 0)
	flame.Material = Enum.Material.Neon
	flame.Color = def.colors.glow
	flame.Parent = altar
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = ALTAR_TEXT[def.id] or "Wake"
	prompt.ObjectText = def.displayName
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = altar
	prompt.Triggered:Connect(function(player)
		local data = DataService:Get(player)
		if not ZoneGuardService:CanAct(player, altar.Position) then
			return
		end
		if data == nil or fight.state ~= "asleep" then
			if fight.state == "gone" then
				Net.fireClient("Notify", player, "info", `{def.displayName} will return in {math.ceil((fight.respawnAt - os.clock()) / 60)} min`)
			end
			return
		end
		-- Условия: к Матриарх — после Mirebell; к Kilnmother — сняты Kiln Seals.
		if def.id == "matriarch" and not (data.exploration.bosses.mirebell and data.exploration.bosses.mirebell.wins > 0) then
			Net.fireClient("Notify", player, "warning", "The altar stays cold. Defeat Mirebell in Whisperbog first.")
			return
		end
		if def.id == "kilnmother" and not data.exploration.ritesDone.kiln_seals then
			Net.fireClient("Notify", player, "warning", "The Kiln Seals are still closed.")
			return
		end
		wake(fight)
	end)
	fight.altar = altar
end

function BossService.Start(_self)
	local folder = Instance.new("Folder")
	folder.Name = "Bosses"
	folder.Parent = workspace
	for _, def in Bosses.list do
		local area = WorldAreas.byId[def.area]
		local center = area.center
		local floorY = MapService:GroundAt(center.X, center.Z)
		local toHeart = (ZONE_HEART[def.zone] - center) * Vector3.new(1, 0, 1)
		local dir = if toHeart.Magnitude > 1e-3 then toHeart.Unit else Vector3.zAxis
		local safe = center + dir * def.arenaRadius * 1.9
		local model, body = buildModel(def)
		model.Parent = folder
		local fight: Fight = {
			def = def,
			center = Vector3.new(center.X, floorY, center.Z),
			floorY = floorY,
			safePoint = Vector3.new(safe.X, MapService:GroundAt(safe.X, safe.Z), safe.Z),
			model = model,
			body = body,
			position = Vector3.new(center.X, floorY, center.Z),
			goal = Vector3.new(center.X, floorY, center.Z),
			state = "asleep",
			hp = def.hp,
			maxHp = def.hp,
			phase = 1,
			nextAttackAt = 0,
			attackCursor = 0,
			busyUntil = 0,
			cores = {},
			damage = {},
			audience = {},
			nextAudienceAt = 0,
			lastPresence = 0,
			respawnAt = 0,
			bob = random:NextNumber(0, 10),
			openUntil = 0,
			hidden = false,
			scripted = false,
			ammo = {},
			ammoSeq = 0,
			mounds = {},
			lastArmorNotice = {},
		}
		fights[def.id] = fight
		placeModel(fight, 0, nil)
		model:SetAttribute("BossId", def.id)
		if def.summon == "altar" then
			buildAltar(fight)
		end
		CombatService:AddTarget(`boss_{def.id}`, {
			model = model,
			radius = def.size * 0.55,
			minPower = def.minPower,
			position = function()
				return if fight.state == "fighting" and not fight.hidden then fight.body.Position else nil
			end,
			drain = function(player, amount)
				local isOpen = os.clock() < fight.openUntil
				local mult = if isOpen then Bosses.OPEN_MULT else (def.armor or 1)
				if not isOpen and def.armor then
					local now = os.clock()
					if now - (fight.lastArmorNotice[player] or 0) > 6 then
						fight.lastArmorNotice[player] = now
						Net.fireClient("CombatEvent", player, "bossLine", def.id, `{def.displayName}'s armor is too tough! Dodge the charge — he overheats.`)
					end
				end
				damageBoss(fight, player, amount * mult)
			end,
			shielded = function()
				return if next(fight.cores) ~= nil then "Shielded! Drain the glowing cores first." else nil
			end,
		})
	end
	Net.onServerEvent("BossShoot", {}, { perSecond = 4, burst = 4 }, onShoot)
	Players.PlayerRemoving:Connect(function(player)
		carried[player] = nil
		for _, fight in fights do
			fight.lastArmorNotice[player] = nil
			fight.audience[player] = nil
			fight.damage[player] = nil
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 1 / 30 then
			return
		end
		local step = accumulator
		accumulator = 0
		for _, fight in fights do
			update(fight, step)
		end
	end)
end

-- dev-команды
function BossService.Wake(_self, id: string): boolean
	local fight = fights[id]
	if fight == nil then
		return false
	end
	if fight.state == "gone" then
		fight.respawnAt = 0
		update(fight, 0)
	end
	wake(fight)
	return fight.state == "fighting"
end

function BossService.Damage(_self, id: string, player: Player, amount: number): boolean
	local fight = fights[id]
	if fight == nil then
		return false
	end
	clearCores(fight)
	damageBoss(fight, player, amount)
	return true
end

function BossService.GetFight(_self, id: string): any
	return fights[id]
end

-- ===== Boss Lab (DevBossService: только Studio и разработчики) =====

-- Сбросить бой: босс засыпает с полным здоровьем (или возвращается, если был побеждён).
function BossService.Reset(_self, id: string): boolean
	local fight = fights[id]
	if fight == nil then
		return false
	end
	if fight.state == "gone" then
		fight.state = "asleep"
		setVisible(fight, true)
	elseif fight.state == "fighting" then
		sleep(fight)
	end
	fight.position = Vector3.new(fight.center.X, fight.floorY, fight.center.Z)
	fight.goal = fight.position
	fight.respawnAt = 0
	fight.openUntil = 0
	return true
end

-- Установить долю здоровья (0..1) — проверить фазы; щит снимается.
function BossService.SetHpFraction(_self, id: string, fraction: number): boolean
	local fight = fights[id]
	if fight == nil or fight.state ~= "fighting" then
		return false
	end
	clearCores(fight)
	fight.hp = math.clamp(fraction, 0.01, 1) * fight.maxHp
	local index = Loot.phaseIndex(fight.def.phases, fight.hp / fight.maxHp)
	if index ~= fight.phase then
		enterPhase(fight, index)
	else
		sendHp(fight)
	end
	return true
end

-- Выполнить атаку по имени (или следующую по кругу) — проверить метку и урон.
function BossService.ForceAttack(_self, id: string, name: string?): string?
	local fight = fights[id]
	if fight == nil or fight.state ~= "fighting" then
		return nil
	end
	local chosen = name
	if chosen == nil or fight.def.attacks[chosen] == nil then
		local names = {}
		for attackName in fight.def.attacks do
			table.insert(names, attackName)
		end
		table.sort(names)
		fight.attackCursor = (fight.attackCursor % #names) + 1
		chosen = names[fight.attackCursor]
	end
	fight.busyUntil = 0
	attack(fight, chosen :: string)
	fight.nextAttackAt = os.clock() + 3
	return chosen
end

-- Точка входа в арену (куда ведёт «Show the way» и телепорт Boss Lab).
function BossService.EntryPoint(_self, id: string): Vector3?
	local fight = fights[id]
	return fight and fight.safePoint
end

function BossService.State(_self, id: string): (string?, number?, number?)
	local fight = fights[id]
	if fight == nil then
		return nil
	end
	return fight.state, fight.hp, fight.maxHp
end

return BossService
