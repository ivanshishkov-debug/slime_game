--!strict
--[[
	Добыча (чистая логика): броски наград сундуков и боссов, доступность сундука, фазы боссов.
	Сервер (ExplorationService, BossService) вызывает с серверным Random; тесты — с фиксированными числами.
]]

local Exploration = require(script.Parent.Parent.Config.Exploration)

export type Grant = { kind: string, id: string?, amount: number }

local Loot = {}

-- rewards → список конкретных наград. rand() → [0, 1).
function Loot.roll(rewards: { any }, rand: () -> number): { Grant }
	local out: { Grant } = {}
	for _, reward in rewards do
		local chance = reward.chance or 1
		if chance >= 1 or rand() < chance then
			local min = reward.min or 1
			local max = reward.max or min
			local amount = min + math.floor(rand() * (max - min + 1))
			amount = math.clamp(amount, min, max)
			table.insert(out, { kind = reward.kind, id = reward.id, amount = amount })
		end
	end
	return out
end

export type PlayerExploration = {
	chests: { [string]: number }, -- id → os.time() открытия
	secrets: { [string]: boolean },
	relics: { [string]: boolean },
	rites: { [string]: { [string]: boolean } }, -- ритуал → шаги
	ritesDone: { [string]: boolean },
	bosses: { [string]: { wins: number, last: number } },
}

-- Можно ли открыть сундук сейчас: (ok, причина для игрока).
function Loot.chestStatus(def: Exploration.ChestDef, state: PlayerExploration, hasLens: boolean, power: number, now: number): (boolean, string?)
	local tier = Exploration.TIERS[def.tier]
	local openedAt = state.chests[def.id]
	if openedAt then
		if tier.unique then
			return false, "Already opened"
		end
		local left = (openedAt + (tier.respawn or 0)) - now
		if left > 0 then
			return false, string.format("Refills in %d:%02d", left // 60, left % 60)
		end
	end
	local req = def.requires
	if req then
		if req.lens and not hasLens then
			return false, "Needs the Seeker Lens"
		end
		if req.rite and not state.ritesDone[req.rite] then
			return false, "Sealed by an old ritual"
		end
		if req.relic and not state.relics[req.relic] then
			return false, "Needs a relic"
		end
		if req.power and power < req.power then
			return false, `Needs vacuum power {req.power}`
		end
	end
	return true, nil
end

-- Награда за реликвию в этом сундуке — только если её ещё нет.
function Loot.relicFor(def: Exploration.ChestDef, state: PlayerExploration): string?
	if def.relic and not state.relics[def.relic] then
		return def.relic
	end
	return nil
end

-- Все реликвии зоны собраны?
function Loot.zoneRelicsComplete(zone: string, relics: { [string]: boolean }): boolean
	for _, relic in Exploration.RELICS do
		if relic.zone == zone and not relics[relic.id] then
			return false
		end
	end
	return true
end

function Loot.allRelics(relics: { [string]: boolean }): boolean
	for _, relic in Exploration.RELICS do
		if not relic.bonus and not relics[relic.id] then
			return false
		end
	end
	return true
end

-- Упорядоченный ритуал: следующий ожидаемый шаг (индекс) после progress.
function Loot.nextRiteStep(rite: Exploration.RiteDef, progress: { [string]: boolean }): number
	for index, step in rite.steps do
		if not progress[step.id] then
			return index
		end
	end
	return #rite.steps + 1
end

-- ===== Боссы =====

-- Индекс фазы по доле здоровья (phases отсортированы по from убыванию).
function Loot.phaseIndex(phases: { { from: number } }, hpFraction: number): number
	local index = 1
	for i, phase in phases do
		if hpFraction <= phase.from then
			index = i
		end
	end
	return index
end

function Loot.scaledHp(baseHp: number, perExtra: number, players: number): number
	return math.floor(baseHp * (1 + perExtra * math.max(players - 1, 0)) + 0.5)
end

-- Первая победа — полная награда; повтор — после cooldown; иначе ничего.
function Loot.bossRewardKind(record: { wins: number, last: number }?, cooldown: number, now: number): string?
	if record == nil or record.wins == 0 then
		return "first"
	end
	if now - record.last >= cooldown then
		return "repeat"
	end
	return nil
end

return Loot
