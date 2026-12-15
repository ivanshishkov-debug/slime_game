--!strict
-- Исследование (PROMPT 03): целостность конфигов сундуков/секретов/реликвий/боссов, логика добычи, агрессивные, капсулы.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Exploration = require(Config.Exploration)
local WorldAreas = require(Config.WorldAreas)
local Materials = require(Config.Materials)
local Bosses = require(Config.Bosses)
local Hostiles = require(Config.Hostiles)
local Combat = require(Config.Combat)
local Species = require(Config.Species)
local Zones = require(Config.Zones)
local VacuumSkins = require(Config.VacuumSkins)
local Upgrades = require(Config.Upgrades)
local BackpackSkins = require(Config.BackpackSkins)
local Loot = require(ReplicatedStorage.Shared.Logic.Loot)
local Capsule = require(ReplicatedStorage.Shared.Logic.Capsule)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)

return function(t)
	local problems: { string } = {}
	local function expect(condition: boolean, message: string)
		if not condition then
			table.insert(problems, message)
		end
	end
	local function rewardOk(reward: any, where: string)
		if reward.kind == "material" then
			expect(Materials.byId[reward.id] ~= nil, `{where}: unknown material {reward.id}`)
		elseif reward.kind == "skin" then
			local skin = VacuumSkins.byId[reward.id]
			expect(skin ~= nil and skin.exclusive == true, `{where}: skin {reward.id} must exist and be exclusive`)
		elseif reward.kind == "backpack" then
			local pack = BackpackSkins.byId[reward.id]
			expect(pack ~= nil and pack.cost == nil, `{where}: backpack {reward.id} must exist and not be for sale`)
		elseif reward.kind == "relic" then
			expect(Exploration.relics[reward.id] ~= nil, `{where}: unknown relic {reward.id}`)
		else
			expect(reward.kind == "sparks" or reward.kind == "capsule", `{where}: unknown reward kind {reward.kind}`)
		end
		expect((reward.min or 1) <= (reward.max or reward.min or 1), `{where}: min > max`)
	end

	-- Участки
	for id, area in WorldAreas.byId do
		expect(area.id == id, `area key/id mismatch {id}`)
		expect(Zones[area.zone] ~= nil, `area {id}: unknown zone`)
		for _, rect in { area.rect, area.corridor } do
			if rect then
				expect(rect[1] < rect[2] and rect[3] < rect[4], `area {id}: bad rect`)
			end
		end
	end

	-- Сундуки
	local relicSources: { [string]: number } = {}
	local chestIds: { [string]: boolean } = {}
	for _, chest in Exploration.CHESTS do
		expect(not chestIds[chest.id], `duplicate chest {chest.id}`)
		chestIds[chest.id] = true
		expect(Exploration.TIERS[chest.tier] ~= nil, `chest {chest.id}: unknown tier`)
		expect(Zones[chest.zone] ~= nil, `chest {chest.id}: unknown zone`)
		if chest.cave then
			expect(WorldAreas.byId[chest.cave] ~= nil and WorldAreas.byId[chest.cave].cave ~= nil, `chest {chest.id}: bad cave`)
		end
		if chest.relic then
			relicSources[chest.relic] = (relicSources[chest.relic] or 0) + 1
			expect(Exploration.TIERS[chest.tier].unique, `chest {chest.id}: relic in a refilling chest`)
		end
		if chest.requires and chest.requires.rite then
			expect(Exploration.rites[chest.requires.rite] ~= nil, `chest {chest.id}: unknown rite`)
		end
		if chest.veiled then
			expect(chest.requires ~= nil and chest.requires.lens == true, `chest {chest.id}: veiled must require the lens`)
		end
		expect(chest.hint ~= "", `chest {chest.id}: needs a hint`)
	end
	for id, tier in Exploration.TIERS do
		expect(tier.unique or (tier.respawn or 0) > 0, `tier {id}: refilling tier needs respawn`)
		for _, reward in tier.loot do
			rewardOk(reward, `tier {id}`)
		end
	end
	-- Секреты и ритуалы
	for _, secret in Exploration.SECRETS do
		expect(Zones[secret.zone] ~= nil, `secret {secret.id}: unknown zone`)
		expect(secret.radius > 0 and secret.sparks > 0, `secret {secret.id}: radius/sparks`)
		if secret.cave then
			expect(WorldAreas.byId[secret.cave] ~= nil, `secret {secret.id}: bad cave`)
		end
	end
	for _, rite in Exploration.RITES do
		expect(#rite.steps >= 2, `rite {rite.id}: too few steps`)
		if rite.requires and rite.requires.relic then
			expect(Exploration.relics[rite.requires.relic] ~= nil, `rite {rite.id}: unknown relic`)
		end
	end
	-- Боссы
	for _, boss in Bosses.list do
		expect(WorldAreas.byId[boss.area] ~= nil, `boss {boss.id}: unknown area`)
		expect(boss.phases[1].from == 1, `boss {boss.id}: first phase must start at 1`)
		for i = 2, #boss.phases do
			expect(boss.phases[i].from < boss.phases[i - 1].from, `boss {boss.id}: phases must go down`)
		end
		for _, phase in boss.phases do
			for _, name in phase.attacks do
				expect(boss.attacks[name] ~= nil, `boss {boss.id}: unknown attack {name}`)
			end
		end
		for _, attackDef in boss.attacks do
			expect(attackDef.telegraph >= 0.9, `boss {boss.id}: telegraph too short to react`)
		end
		for _, reward in boss.firstRewards do
			rewardOk(reward, `boss {boss.id} first`)
			if reward.kind == "relic" then
				relicSources[reward.id :: string] = (relicSources[reward.id :: string] or 0) + 1
			end
		end
		for _, reward in boss.repeatRewards do
			rewardOk(reward, `boss {boss.id} repeat`)
			expect(reward.kind ~= "relic" and reward.kind ~= "skin", `boss {boss.id}: repeat rewards must not give unique items`)
		end
	end
	for _, relic in Exploration.RELICS do
		expect(relicSources[relic.id] == 1, `relic {relic.id}: must have exactly one source (has {relicSources[relic.id] or 0})`)
	end
	-- Улучшения за материалы
	for id, upgrade in Upgrades do
		for materialId in upgrade.materials or {} do
			expect(Materials.byId[materialId] ~= nil, `upgrade {id}: unknown material {materialId}`)
		end
	end
	t.check("exploration configs consistent", #problems == 0, table.concat(problems, "; "))

	-- Добыча
	local zero = function()
		return 0
	end
	local rolled = Loot.roll({ { kind = "sparks", min = 10, max = 20 }, { kind = "material", id = "glimmer_ore", min = 1, max = 2, chance = 0.5 } }, zero)
	t.check("roll: min amounts, chance passes at 0", #rolled == 2 and rolled[1].amount == 10 and rolled[2].amount == 1)
	local high = Loot.roll({ { kind = "sparks", min = 10, max = 20 }, { kind = "capsule", chance = 0.5 } }, function()
		return 0.999
	end)
	t.check("roll: max amount, chance fails near 1", #high == 1 and high[1].amount == 20)

	local function state(): Loot.PlayerExploration
		return { chests = {}, secrets = {}, relics = {}, rites = {}, ritesDone = {}, bosses = {} }
	end
	local mossy = Exploration.chests.m_stream_bank
	local s = state()
	t.check("chest: closed opens", (Loot.chestStatus(mossy, s, false, 1, 1000)))
	s.chests[mossy.id] = 1000
	t.check("chest: mossy waits for refill", not (Loot.chestStatus(mossy, s, false, 1, 1000 + 60)))
	t.check("chest: mossy refills", (Loot.chestStatus(mossy, s, false, 1, 1000 + (Exploration.TIERS.mossy.respawn :: number) + 1)))
	local unique = Exploration.chests.m_wreck
	s.chests[unique.id] = 1000
	t.check("chest: unique never twice", not (Loot.chestStatus(unique, s, false, 1, 10 ^ 9)))
	local veiled = Exploration.chests.m_veiled_foothill
	t.check("chest: veiled needs lens", not (Loot.chestStatus(veiled, state(), false, 7, 0)) and (Loot.chestStatus(veiled, state(), true, 1, 0)))
	local sealed = Exploration.chests.m_signal
	local withRite = state()
	withRite.ritesDone.signal_fires = true
	t.check("chest: rite seal", not (Loot.chestStatus(sealed, state(), true, 7, 0)) and (Loot.chestStatus(sealed, withRite, false, 1, 0)))
	local grotto = Exploration.chests.m_grotto
	local hasRelic = state()
	hasRelic.relics.sunstone_acorn = true
	t.check("relic only once", Loot.relicFor(grotto, state()) == "sunstone_acorn" and Loot.relicFor(grotto, hasRelic) == nil)
	t.check("zone relic set", not Loot.zoneRelicsComplete("mossmeadow", { sunstone_acorn = true }) and Loot.zoneRelicsComplete("mossmeadow", { sunstone_acorn = true, ranger_spyglass = true, thistle_crown = true }))

	-- Боссы
	local matriarch = Bosses.byId.matriarch
	t.check("phase index", Loot.phaseIndex(matriarch.phases, 1) == 1 and Loot.phaseIndex(matriarch.phases, 0.6) == 2 and Loot.phaseIndex(matriarch.phases, 0.1) == 3)
	t.check("hp scales with players", Loot.scaledHp(100, 0.5, 1) == 100 and Loot.scaledHp(100, 0.5, 3) == 200)
	t.check("first reward", Loot.bossRewardKind(nil, 60, 0) == "first")
	t.check("repeat reward cooldown", Loot.bossRewardKind({ wins = 1, last = 0 }, 60, 30) == nil and Loot.bossRewardKind({ wins = 1, last = 0 }, 60, 61) == "repeat")

	-- Агрессивные: чаще к дальним землям, не больше разумного.
	local m, g, e = Hostiles.ZONES.mossmeadow, Hostiles.ZONES.gloomwood, Hostiles.ZONES.ember
	t.check("hostiles: rarer in the first land", m.chance < g.chance and g.chance < e.chance and m.cap < g.cap and g.cap < e.cap)
	t.check("hostiles: never spawn in your face", Hostiles.MIN_SPAWN_DISTANCE >= 40 and Hostiles.MAX_SPAWN_DISTANCE > Hostiles.MIN_SPAWN_DISTANCE)
	-- Каждый вид: есть в Species как агрессивный, свой стиль, честный замах, урон не ваншотит, время победы разумное.
	local styles: { [string]: boolean } = {}
	local hostileProblems: { string } = {}
	for id, def in Hostiles.SPECIES do
		local species = Species[id]
		if species == nil or species.hostile ~= true then
			table.insert(hostileProblems, `{id}: not a hostile species`)
		end
		styles[def.style] = true
		if def.style ~= "dart" and def.windup < 0.6 then
			table.insert(hostileProblems, `{id}: windup too short`)
		end
		if def.damage >= Combat.PLAYER.maxHp * 0.5 then
			table.insert(hostileProblems, `{id}: hits too hard`)
		end
		local seconds = def.hp / Combat.DRAIN.dps
		if seconds < 2 or seconds > 12 then
			table.insert(hostileProblems, `{id}: {seconds}s to drain`)
		end
		if def.material and Materials.byId[def.material.id] == nil then
			table.insert(hostileProblems, `{id}: unknown material`)
		end
	end
	for zoneId, zone in Hostiles.ZONES do
		for id in zone.mix do
			if Hostiles.SPECIES[id] == nil then
				table.insert(hostileProblems, `{zoneId}: unknown hostile {id}`)
			end
		end
	end
	t.check("hostiles: species consistent", #hostileProblems == 0, table.concat(hostileProblems, "; "))
	t.check("hostiles: four different styles", styles.lunge and styles.slam and styles.dart and styles.spit or false)
	-- Время победы: обычные быстро, мини-боссы дольше, боссы дольше всех.
	local function drainSeconds(hp: number): number
		return hp / Combat.DRAIN.dps
	end
	local slowestHostile = 0
	for _, def in Hostiles.SPECIES do
		slowestHostile = math.max(slowestHostile, drainSeconds(def.hp))
	end
	local fastestMini, slowestMini, fastestBoss = math.huge, 0, math.huge
	for _, boss in Bosses.list do
		-- С рекомендуемым пылесосом (урон по боссам растёт с силой: Combat.DRAIN.bossPowerBonus).
		local s = drainSeconds(boss.hp) / (1 + Combat.DRAIN.bossPowerBonus * (boss.minPower - 1))
		if boss.kind == "mini" then
			fastestMini = math.min(fastestMini, s)
			slowestMini = math.max(slowestMini, s)
		else
			fastestBoss = math.min(fastestBoss, s)
		end
	end
	t.check("pve pacing: foes < minis < bosses", slowestHostile < fastestMini and slowestMini < fastestBoss and fastestBoss <= 120, `{slowestHostile} {fastestMini}-{slowestMini} {fastestBoss}`)
	t.check("pve: boss hits never one-shot", (function()
		for _, dmg in Bosses.HIT_DAMAGE do
			if dmg >= Combat.PLAYER.maxHp * 0.5 then
				return false
			end
		end
		return true
	end)())

	-- Эксклюзивные скины не выпадают из капсул.
	local leaked = false
	for i = 0, 40 do
		for k = 0, 10 do
			local id = Capsule.roll(i / 41, k / 11)
			if VacuumSkins.byId[id].exclusive then
				leaked = true
			end
		end
	end
	t.check("capsules never give exclusive skins", not leaked)

	-- Покупка за материалы.
	local data = {
		sparks = 10000,
		upgrades = {},
		materials = { glimmer_ore = 3 },
		ranch = { corrals = { {} } },
		unlockedZones = {},
		mellowdex = {},
		vacuums = { owned = {} },
	}
	local ok, reason = Shop.check(data, "seeker_lens", 0)
	t.check("shop: materials required", not ok and reason ~= nil and string.find(reason, "Glimmer") ~= nil, tostring(reason))
	data.materials.glimmer_ore = 4
	t.check("shop: materials enough", (Shop.check(data, "seeker_lens", 0)))
end
