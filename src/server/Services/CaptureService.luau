--!strict
--[[
	CaptureService — серверная часть Bubble Wand (CAPTURE_SYSTEM.md).

	WandCapture(targetId)       targetId = CreatureId ("c…") или ItemUid ("i…")
	WandRelease(slot, aimDir)   выпуск одного существа/предмета из слота с броском

	Сервер проверяет: загруженные данные, живой персонаж, кулдаун, существование цели,
	дальность от СЕРВЕРНОЙ позиции персонажа, чужой загон, защиту выпущенного предмета, место в пузырях.
	Персонажу ставится атрибут Bubbles (Bubbles.encode) — по нему клиенты рисуют чужие пузыри.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Gameplay = require(Shared.Config.Gameplay)
local Vacuums = require(Shared.Config.Vacuums)
local Suction = require(Shared.Logic.Suction)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Signal = require(Shared.Util.Signal)
local Bubbles = require(Shared.Logic.Bubbles)
local Capacity = require(Shared.Logic.Capacity)

local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)
local ItemService = require(script.Parent.ItemService)
local ZoneGuardService = require(script.Parent.ZoneGuardService)

local W = Gameplay.Wand
local MAX_ID_LENGTH = 16
local MAX_SLOTS = 8
local FIRST_CATCH_BONUS = 25 -- награда за самого первого пойманного Меллоу (онбординг)
local NO_AUTO_SECONDS = 6 -- выпущенное не подхватывается автопылесосом (WandController)

local CaptureService = {
	Name = "CaptureService",
	-- Ферма (Ф6) подписывается, чтобы зарегистрировать существо, выпущенное в загон.
	CreatureReleased = Signal.new() :: Signal.Signal<Player, any>,
	CreatureCaptured = Signal.new() :: Signal.Signal<Player, string>,
	-- Выстрел из пылесоса (CombatService: попадания по агрессивным и боссам): kind "item"|"creature", деталь, id.
	Released = Signal.new() :: Signal.Signal<Player, string, BasePart, string>,
}

-- Ферма может вернуть точку загона, куда бросок «перекидывает» существо по дуге через забор.
export type LobTarget = { position: Vector3, clearHeight: number }
local lobResolver: ((player: Player, origin: Vector3, direction: Vector3) -> LobTarget?)? = nil

function CaptureService.SetLobResolver(_self, resolver: (player: Player, origin: Vector3, direction: Vector3) -> LobTarget?)
	lobResolver = resolver
end

-- Баллистика: вершина на clearHeight над точкой старта, приземление в target.
local function lobVelocity(from: Vector3, target: Vector3, clearHeight: number): Vector3
	local g = workspace.Gravity
	local apex = math.max(clearHeight, target.Y - from.Y + 2, 2)
	local vy = math.sqrt(2 * g * apex)
	local drop = from.Y - target.Y
	local t = (vy + math.sqrt(math.max(vy * vy + 2 * g * drop, 0))) / g
	local flat = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	return flat / t + Vector3.new(0, vy, 0)
end

local lastCapture: { [Player]: number } = {}

local function notify(player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

-- «Пузыри полны» — не чаще раза в 3 с (удержание ЛКМ повторяет попытки).
local lastFull: { [Player]: number } = {}
local function notifyFull(player: Player)
	local now = os.clock()
	if now - (lastFull[player] or -math.huge) > 3 then
		lastFull[player] = now
		notify(player, "warning", "Bubbles are full")
	end
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function vacuumOf(data: any): Vacuums.VacuumDef
	return Vacuums.get(data.vacuums and data.vacuums.equipped)
end

local function wandRange(data: any): number
	return vacuumOf(data).range + W.RANGE_TOLERANCE
end

local lastTooStrong: { [Player]: number } = {}

local function syncAttribute(player: Player)
	local data = DataService:Get(player)
	if data and player.Character then
		player.Character:SetAttribute("Bubbles", Bubbles.encode(data.bubbles))
	end
end

local function store(player: Player, newBubbles: { any })
	DataService:Update(player, { "bubbles" }, function()
		return newBubbles
	end)
	syncAttribute(player)
end

local function storeBag(player: Player, newBag: { any })
	DataService:Update(player, { "slimeBag" }, function()
		return newBag
	end)
end

local function onCapture(player: Player, targetId: string)
	local data = DataService:Get(player)
	local root = getRoot(player)
	if data == nil or root == nil then
		return
	end
	local now = os.clock()
	local vacuum = vacuumOf(data)
	-- Не чаще, чем позволяет скорость всасывания модели (с запасом на сетевой разброс).
	if now - (lastCapture[player] or -math.huge) < math.max(W.CAPTURE_COOLDOWN, vacuum.hold * 0.6) then
		return
	end
	local range = wandRange(data)

	local creature = CreatureService:Get(targetId)
	if creature then
		if creature.state == "Penned" then -- слаймы в загоне пылесосом не берутся (ни свои, ни чужие)
			return
		end
		-- Агрессивных не ловят: их побеждают высасыванием здоровья (CombatService, PROMPT 04).
		if creature.species.hostile and creature.state == "Wild" then
			if now - (lastTooStrong[player] or -math.huge) > 2 then
				lastTooStrong[player] = now
				notify(player, "warning", "It fights back! Hold attack to drain its health.")
			end
			return
		end
		if (creature.root.Position - root.Position).Magnitude > range then
			return
		end
		if not ZoneGuardService:CanAct(player, creature.root.Position) then
			return -- зона не открыта (античит: врата открываются только у клиента)
		end
		-- Сила пылесоса против сопротивления (свои существа из загона берутся всегда).
		if not Suction.canCatch(vacuum.power, creature.speciesId, creature.variant) then
			if now - (lastTooStrong[player] or -math.huge) > 2 then
				lastTooStrong[player] = now
				local need = Suction.resist(creature.speciesId, creature.variant)
				local needed = Vacuums.list[math.min(need, #Vacuums.list)]
				notify(player, "warning", `Too strong! {creature.species.displayName} needs {needed.displayName} (power {need})`)
			end
			return
		end
		-- Слаймы — в сумку (PROMPT 05c), пузыри остаются для еды и ресурсов.
		local bagCapacity = Capacity.bag(data, os.time())
		local newBag = Bubbles.bagInserted(data.slimeBag or {}, bagCapacity, {
			kind = "creature",
			speciesId = creature.speciesId,
			hunger = math.floor(creature.hunger),
			variant = creature.variant,
		})
		if newBag == nil then
			if now - (lastTooStrong[player] or -math.huge) > 2 then
				lastTooStrong[player] = now
				notify(player, "warning", `Slime bag full ({bagCapacity}) — release Mellows into a corral or the wild`)
			end
			return
		end
		lastCapture[player] = now
		local speciesId = creature.speciesId
		local variant = creature.variant
		Net.fireAllClients("FxEvent", "suck", player.UserId, creature.id, creature.root.Position)
		CreatureService:Despawn(creature.id)
		storeBag(player, newBag)

		local entry = data.mellowdex[speciesId]
		local isNew = entry == nil or not entry.caught
		local newRare = variant ~= nil and not (entry and entry.shimmer)
		DataService:Update(player, { "mellowdex", speciesId }, function(old: any)
			return {
				seen = true,
				caught = true,
				shimmer = (old and old.shimmer) or variant ~= nil or nil,
				count = ((old and old.count) or 0) + 1,
				variants = if variant then (function()
					local found = table.clone((old and old.variants) or {})
					found[variant] = true
					return found
				end)() else (old and old.variants),
			}
		end)
		-- Окно поимки на клиенте (CatchShowcaseController): новый вид, высокая редкость или редкий вариант.
		Net.fireClient("Caught", player, speciesId, variant, isNew, newRare, creature.id)
		local firstEver = data.stats.caught == 0
		DataService:Update(player, { "stats", "caught" }, function(old: number)
			return old + 1
		end)
		if firstEver then
			DataService:Update(player, { "sparks" }, function(old: number)
				return old + FIRST_CATCH_BONUS
			end)
			notify(player, "discovery", `First Mellow caught! +{FIRST_CATCH_BONUS} Sparks`)
		end
		CaptureService.CreatureCaptured:Fire(player, speciesId)
		return
	end

	local item = ItemService:Get(targetId)
	if item then
		if item.protectedUserId and item.protectedUserId ~= player.UserId and now < item.protectedUntil then
			return
		end
		if (item.part.Position - root.Position).Magnitude > range then
			return
		end
		if not ZoneGuardService:CanAct(player, item.part.Position) then
			return
		end
		local newBubbles = Bubbles.withInserted(data.bubbles, data.wandCapacity, { kind = "item", itemId = item.itemId }, Capacity.stackMax(data))
		if newBubbles == nil then
			notifyFull(player)
			return
		end
		lastCapture[player] = now
		Net.fireAllClients("FxEvent", "suck", player.UserId, item.uid, item.part.Position)
		ItemService:Despawn(item.uid)
		store(player, newBubbles)
	end
end

local function releasePoint(root: BasePart, direction: Vector3): Vector3
	local desired = root.Position + direction * W.RELEASE_SPAWN_DISTANCE + Vector3.new(0, 1, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	local hit = workspace:Raycast(root.Position, desired - root.Position, params)
	return if hit then root.Position + Vector3.new(0, 2, 0) else desired
end

local function onRelease(player: Player, slot: number, aimDirection: Vector3)
	local data = DataService:Get(player)
	local root = getRoot(player)
	if data == nil or root == nil then
		return
	end
	local fromBag = slot > W.BAG_OFFSET
	if not fromBag and slot > data.wandCapacity then
		return
	end
	local newBubbles: { any }?, taken
	if fromBag then
		newBubbles, taken = Bubbles.bagTaken(data.slimeBag or {}, slot - W.BAG_OFFSET)
	else
		newBubbles, taken = Bubbles.withTaken(data.bubbles, slot)
	end
	if newBubbles == nil or taken == nil then
		return
	end
	local function commit()
		if fromBag then
			storeBag(player, newBubbles :: any)
		else
			store(player, newBubbles :: any)
		end
	end

	local direction = if aimDirection.Magnitude > 1e-3 then aimDirection.Unit else root.CFrame.LookVector
	local position = releasePoint(root, direction)
	local velocity = direction * W.THROW_SPEED + Vector3.new(0, W.THROW_UP, 0)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local facing = if flat.Magnitude > 1e-3 then CFrame.lookAt(position, position + flat) else CFrame.new(position)

	if taken.kind == "creature" then
		local lob = if lobResolver then lobResolver(player, root.Position, direction) else nil
		if lob then
			velocity = lobVelocity(position, lob.position, lob.clearHeight - (position.Y - lob.position.Y))
		end
		local creature = CreatureService:Spawn(taken.speciesId, facing, {
			hunger = taken.hunger,
			state = "Wild",
			variant = taken.variant,
			releasedBy = player.UserId,
			force = lob ~= nil, -- бросок в свой загон проходит и на полном сервере
		})
		if creature == nil then
			notify(player, "warning", "Too many Mellows here")
			return
		end
		creature.root.AssemblyLinearVelocity = velocity
		-- Автопылесос (клиент) не втягивает только что выпущенное обратно.
		creature.model:SetAttribute("NoAutoUntil", workspace:GetServerTimeNow() + NO_AUTO_SECONDS)
		CaptureService.Released:Fire(player, "creature", creature.root, creature.id)
		creature.lastHopAt = os.clock() + 1 -- дать приземлиться до первого прыжка
		Net.fireAllClients("FxEvent", "release", position, creature.species.color)
		commit()
		CaptureService.CreatureReleased:Fire(player, creature)
	else
		local item = ItemService:Spawn(taken.itemId, CFrame.new(position), {
			velocity = velocity,
			protectFor = player.UserId,
			protectSeconds = W.RELEASE_PROTECTION,
		})
		if item == nil then
			return
		end
		item.part:SetAttribute("NoAutoUntil", workspace:GetServerTimeNow() + NO_AUTO_SECONDS)
		CaptureService.Released:Fire(player, "item", item.part, item.uid)
		commit()
		Net.fireAllClients("FxEvent", "release", position, item.part.Color)
	end
end

local function isTargetId(value: unknown): boolean
	return Guard.string(value, MAX_ID_LENGTH) and string.match(value :: string, "^[ci]%d+$") ~= nil
end

local function isSlot(value: unknown): boolean
	return Guard.integer(value, 1, MAX_SLOTS) or Guard.integer(value, W.BAG_OFFSET + 1, W.BAG_OFFSET + Capacity.bagCeiling())
end

local function isAim(value: unknown): boolean
	return Guard.vector3(value, 2)
end

function CaptureService.Start(_self)
	Net.onServerEvent("WandCapture", { isTargetId }, { perSecond = 8, burst = 8 }, onCapture)
	Net.onServerEvent("WandRelease", { isSlot, isAim }, { perSecond = 8, burst = 8 }, onRelease)

	DataService.PlayerLoaded:Connect(function(player)
		syncAttribute(player)
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			syncAttribute(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			syncAttribute(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastCapture[player] = nil
		lastFull[player] = nil
		lastTooStrong[player] = nil
	end)
end


return CaptureService
