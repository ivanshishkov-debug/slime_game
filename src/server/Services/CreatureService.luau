--!strict
--[[
	CreatureService — реестр существ (id → состояние) и их модели в мире.
	Поведение — в CreatureAI; здесь только создание, удаление, сериализация и синхронизация атрибутов.

	API:
		CreatureService:Spawn(speciesId, cframe, options?) -> Creature?   -- options.zoneId, hunger, state, ownerUserId
		CreatureService:Despawn(id)
		CreatureService:Get(id) / :All() / :Count() / :CountWild(zoneId)
		CreatureService:Serialize(id) -> { speciesId, hunger, variant? }?
		CreatureService:SetHunger(creature, value)
		CreatureService.Spawned / .Despawned: Signal<Creature>
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Species = require(Shared.Config.Species)
local Gameplay = require(Shared.Config.Gameplay)
local Types = require(Shared.Types)
local Tags = require(Shared.Tags)
local Signal = require(Shared.Util.Signal)

local CreatureModels = require(game:GetService("ReplicatedStorage").Shared.Visual.CreatureModels)
local RuntimeFolders = require(script.Parent.Parent.Util.RuntimeFolders)

export type CreatureState = "Wild" | "Penned" | "Escaped"

export type Creature = {
	id: string,
	speciesId: string,
	species: Types.SpeciesDef,
	model: Model,
	root: BasePart,
	align: AlignOrientation,
	state: CreatureState,
	zoneId: string?,
	ownerUserId: number?,
	releasedBy: number?, -- UserId того, кто выпустил существо из сумки (чужое в загон не принимается)
	home: Vector3,
	wanderRadius: number,
	hunger: number,
	escapeAt: number?, -- Escaped: время, когда существо исчезнет
	variant: string?, -- редкий вариант ("shimmer") или nil
	-- поля AI
	nextHopAt: number,
	lastHopAt: number,
	nextFoodSearchAt: number,
	foodTargetUid: string?,
	produceAt: number?,
	produceCount: number,
	-- настроение (Logic/Mood)
	reaction: string?,
	eatUntil: number?,
	happyUntil: number?,
	mood: string?,
}

export type SpawnOptions = {
	zoneId: string?,
	hunger: number?,
	state: CreatureState?,
	ownerUserId: number?,
	wanderRadius: number?,
	variant: string?,
	releasedBy: number?,
	force: boolean?, -- не учитывать бюджет MAX_TOTAL (существа игрока важнее диких)
}

local CreatureService = {
	Name = "CreatureService",
	Spawned = Signal.new() :: Signal.Signal<Creature>,
	Despawned = Signal.new() :: Signal.Signal<Creature>,
}

local creatures: { [string]: Creature } = {}
local count = 0
local nextId = 0
local folder: Folder

function CreatureService.Init(_self)
	folder = RuntimeFolders.get("Creatures")
end

function CreatureService.Spawn(_self, speciesId: string, cframe: CFrame, options: SpawnOptions?): Creature?
	local species = Species[speciesId]
	if species == nil then
		warn(`[SlimeWorld][CreatureService] unknown species {speciesId}`)
		return nil
	end
	local opts: SpawnOptions = options or {}
	-- Бюджет ограничивает только диких. Существа из загонов появляются всегда: иначе на полном сервере
	-- часть загона не загрузилась бы, а следующее сохранение состава стёрло бы её из профиля.
	if count >= Gameplay.Creature.MAX_TOTAL and not opts.force and opts.state ~= "Penned" then
		return nil
	end

	nextId += 1
	local id = `c{nextId}`
	local model = CreatureModels.get(speciesId)
	local root = model.PrimaryPart :: BasePart
	local align = root:FindFirstChild("Upright") :: AlignOrientation
	model:PivotTo(cframe)
	align.CFrame = cframe.Rotation

	local hunger = math.clamp(opts.hunger or 0, 0, Gameplay.Creature.HUNGER_MAX)
	local state: CreatureState = opts.state or "Wild"
	model:SetAttribute("CreatureId", id)
	model:SetAttribute("SpeciesId", speciesId)
	model:SetAttribute("Hunger", math.floor(hunger))
	model:SetAttribute("State", state)
	if opts.variant then
		CreatureModels.applyVariant(model, opts.variant)
		model:SetAttribute("Variant", opts.variant)
	end
	CollectionService:AddTag(model, Tags.CREATURE)
	CollectionService:AddTag(model, Tags.WAND_TARGET)
	model.Parent = folder
	root:SetNetworkOwner(nil)

	local now = os.clock()
	local creature: Creature = {
		id = id,
		speciesId = speciesId,
		species = species,
		model = model,
		root = root,
		align = align,
		state = state,
		zoneId = opts.zoneId,
		ownerUserId = opts.ownerUserId,
		releasedBy = opts.releasedBy,
		home = cframe.Position,
		wanderRadius = opts.wanderRadius or Gameplay.Creature.WANDER_RADIUS,
		escapeAt = nil,
		variant = opts.variant,
		hunger = hunger,
		nextHopAt = now + math.random() * species.hop.interval,
		lastHopAt = now,
		nextFoodSearchAt = now,
		foodTargetUid = nil,
		produceAt = nil,
		produceCount = 0,
	}
	creatures[id] = creature
	count += 1
	CreatureService.Spawned:Fire(creature)
	return creature
end

function CreatureService.Despawn(_self, id: string)
	local creature = creatures[id]
	if creature == nil then
		return
	end
	creatures[id] = nil
	count -= 1
	creature.model:Destroy()
	CreatureService.Despawned:Fire(creature)
end

function CreatureService.Get(_self, id: string): Creature?
	return creatures[id]
end

function CreatureService.All(_self): { [string]: Creature }
	return creatures
end

function CreatureService.Count(_self): number
	return count
end

function CreatureService.CountWild(_self, zoneId: string): number
	local n = 0
	for _, creature in creatures do
		if creature.state == "Wild" and creature.zoneId == zoneId then
			n += 1
		end
	end
	return n
end

function CreatureService.Serialize(_self, id: string): { speciesId: string, hunger: number, variant: string? }?
	local creature = creatures[id]
	if creature == nil then
		return nil
	end
	return { speciesId = creature.speciesId, hunger = math.floor(creature.hunger), variant = creature.variant }
end

-- Обновляет голод и атрибут модели (атрибут — только при изменении целой части, чтобы не спамить репликацию).
-- Смена состояния (Wild/Penned/Escaped) с синхронизацией атрибута модели.
function CreatureService.SetState(_self, creature: Creature, state: CreatureState, ownerUserId: number?)
	creature.state = state
	creature.ownerUserId = ownerUserId
	creature.model:SetAttribute("State", state)
end

function CreatureService.SetHunger(_self, creature: Creature, value: number)
	local clamped = math.clamp(value, 0, Gameplay.Creature.HUNGER_MAX)
	local rounded = math.floor(clamped)
	creature.hunger = clamped
	if creature.model:GetAttribute("Hunger") ~= rounded then
		creature.model:SetAttribute("Hunger", rounded)
	end
end

return CreatureService
