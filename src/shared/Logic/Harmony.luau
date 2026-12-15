--!strict
--[[
	Гармония загона (FARMING.md) — чистая функция, без состояния.

	Harmony.compute(members, comfortCapacity, species?, config?) -> (value 0..100, mood)
	  members: { { speciesId, hunger } }
	Harmony.chordFor(members, mood, species?, config?) -> resourceId?  -- какой Chord Gem возможен в загоне
]]

local Shared = script.Parent.Parent
local SpeciesConfig = require(Shared.Config.Species)
local HarmonyConfig = require(Shared.Config.Harmony)
local Gameplay = require(Shared.Config.Gameplay)

export type Member = { speciesId: string, hunger: number }
export type Mood = "Grumpy" | "Content" | "Happy"

local Harmony = {}

local function countBySpecies(members: { Member }): ({ [string]: number }, { string })
	local counts: { [string]: number } = {}
	local ids: { string } = {}
	for _, member in members do
		if counts[member.speciesId] == nil then
			counts[member.speciesId] = 0
			table.insert(ids, member.speciesId)
		end
		counts[member.speciesId] += 1
	end
	table.sort(ids)
	return counts, ids
end

local function likes(def: any, otherId: string): boolean
	return def ~= nil and table.find(def.likes, otherId) ~= nil
end

local function dislikes(def: any, otherId: string): boolean
	return def ~= nil and table.find(def.dislikes, otherId) ~= nil
end

function Harmony.moodFor(value: number, config: any?): Mood
	local cfg = config or HarmonyConfig
	if value < cfg.GRUMPY_BELOW then
		return "Grumpy"
	elseif value >= cfg.HAPPY_FROM then
		return "Happy"
	end
	return "Content"
end

export type Part = { kind: string, delta: number, a: string?, b: string? }

-- Из чего складывается гармония (для окна загона): список слагаемых к BASE.
--   kind: "like" | "dislike" (a, b — виды), "fed", "crowded", "loner", "loner_many"
function Harmony.breakdown(members: { Member }, comfortCapacity: number, species: any?, config: any?): { Part }
	local defs = species or SpeciesConfig
	local cfg = config or HarmonyConfig
	local parts: { Part } = {}
	if #members == 0 then
		return parts
	end
	local counts, ids = countBySpecies(members)

	-- Пары видов: «любит» — если хотя бы один из пары любит другого; свой вид считается парой, если его ≥ 2 и он любит себя.
	for i = 1, #ids do
		local a = ids[i]
		if counts[a] >= 2 and likes(defs[a], a) then
			table.insert(parts, { kind = "like", delta = cfg.LIKE_PAIR_BONUS, a = a, b = a })
		end
		for j = i + 1, #ids do
			local b = ids[j]
			if dislikes(defs[a], b) or dislikes(defs[b], a) then
				table.insert(parts, { kind = "dislike", delta = -cfg.DISLIKE_PAIR_PENALTY, a = a, b = b })
			elseif likes(defs[a], b) or likes(defs[b], a) then
				table.insert(parts, { kind = "like", delta = cfg.LIKE_PAIR_BONUS, a = a, b = b })
			end
		end
	end

	local fed = 0
	for _, member in members do
		if member.hunger < Gameplay.Creature.HUNGRY_FROM then
			fed += 1
		end
	end
	table.insert(parts, { kind = "fed", delta = cfg.FED_BONUS * (fed / #members) })

	local extraMembers = math.max(0, #members - comfortCapacity)
	if extraMembers > 0 then
		table.insert(parts, { kind = "crowded", delta = -cfg.CROWDING_PENALTY * extraMembers })
	end

	-- Одиночки: бонус, если в загоне только их вид и не больше лимита.
	for _, id in ids do
		local def = defs[id]
		if def and def.loner and #ids == 1 then
			local extra = counts[id] - cfg.LONER_LIMIT
			table.insert(parts, {
				kind = if extra <= 0 then "loner" else "loner_many",
				delta = if extra <= 0 then cfg.LONER_BONUS else -cfg.LONER_EXTRA_PENALTY * extra,
				a = id,
			})
		end
	end
	return parts
end

function Harmony.compute(members: { Member }, comfortCapacity: number, species: any?, config: any?): (number, Mood)
	local cfg = config or HarmonyConfig
	local value = cfg.BASE
	for _, part in Harmony.breakdown(members, comfortCapacity, species, config) do
		value += part.delta
	end
	value = math.clamp(math.floor(value + 0.5), 0, 100)
	return value, Harmony.moodFor(value, cfg)
end

function Harmony.chordFor(members: { Member }, mood: Mood, species: any?, config: any?): string?
	local defs = species or SpeciesConfig
	local cfg = config or HarmonyConfig
	if mood ~= "Happy" then
		return nil
	end
	local counts, ids = countBySpecies(members)
	if #ids ~= 2 or counts[ids[1]] < cfg.CHORD_MIN_EACH or counts[ids[2]] < cfg.CHORD_MIN_EACH then
		return nil
	end
	local a, b = ids[1], ids[2]
	if not (likes(defs[a], b) or likes(defs[b], a)) then
		return nil
	end
	for _, chord in cfg.CHORDS do
		if (chord.speciesA == a and chord.speciesB == b) or (chord.speciesA == b and chord.speciesB == a) then
			return chord.resourceId
		end
	end
	return nil
end

return Harmony
