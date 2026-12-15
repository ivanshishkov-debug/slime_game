--!strict
--[[
	Боссы и мини-боссы (PROMPT 03). Дизайн и тактика: SlimeWorld/03_WORLD/BOSSES.md.
	Урон боссу — высасывание: игрок зажимает атаку рядом с боссом, пылесос тянет из него здоровье (CombatService, PROMPT 04).
	Атаки видны заранее: на земле загорается метка (круг / линия / кольцо), через telegraph секунд — удар.
	Удар по игроку: урон по здоровью (Config/Combat) и отбрасывание; на нуле — нокаут: игрока выносит к входу арены (без смерти и потерь).

	Фазы — по доле здоровья (from: 1 → 0). В фазе — набор атак (по кругу со случайностью) и темп.
	shieldCores > 0 — на входе в фазу босс закрывается щитом, пока игроки не разобьют ядра вокруг арены.
	summon — сколько агрессивных Gnashling позвать при входе в фазу.
]]

export type Attack = {
	-- "slam" | "ring" | "rain" | "charge" — общие; "roll" (катится шаром, отскакивает от края арены),
	-- "dive" (ныряет и выныривает под игроком), "darkness" (гасит свет и сыплет фонарями),
	-- "flood" (лава заливает арену, кроме островков) — свои у боссов;
	-- "spokes" (трещины-лучи от босса в две волны, между лучами безопасно), "sweep" (низкий луч по кругу — перепрыгнуть),
	-- "hide" (прячется в сугроб среди обманок: высоси тот, что дышит паром) — Hoarhorn.
	kind: string,
	telegraph: number, -- секунды предупреждения
	radius: number?, -- slam: радиус круга; rain: радиус каждой капли
	count: number?, -- rain: сколько меток
	projectile: string?, -- rain: чем «стреляет» босс (клиент рисует полёт к меткам), напр. "quill"
	speed: number?, -- ring: скорость кольца; charge: скорость рывка
	width: number?, -- charge: ширина полосы
	duration: number?, -- roll: сколько катится; darkness: сколько длится темнота
	islands: number?, -- flood: сколько безопасных островков
	spokes: number?, -- spokes: сколько лучей в волне
	mounds: number?, -- hide: сколько сугробов
	turns: number?, -- sweep: сколько оборотов луча
	-- После атаки босс открыт: столько секунд стоит оглушённый, слабое место светится, урон ×OPEN_MULT.
	opening: number?,
}

export type Phase = { from: number, attacks: { string }, interval: number, shieldCores: number?, summon: number?, line: string? }

export type BossDef = {
	id: string,
	displayName: string,
	title: string,
	kind: string, -- "mini" | "boss"
	zone: string,
	area: string, -- Config/WorldAreas: арена
	access: string, -- как дойти обычным путём (Атлас, BOSSES.md)
	arenaRadius: number,
	summon: string, -- "auto" — просыпается, когда игрок входит в арену; "altar" — по алтарю
	hp: number,
	minPower: number,
	armor: number?, -- урон высасыванием вне окна уязвимости ×armor (Slagback: каменная броня) -- сила пылесоса (Config/Vacuums.power), ниже которой урон по боссу ×0.3
	hpPerExtraPlayer: number, -- доля hp за каждого дополнительного игрока на арене
	size: number,
	-- moss…bloomAlt — дополнительные цвета моделей из Blender-мешей (server/Assets/BossModels).
	colors: { body: Color3, accent: Color3, eye: Color3, glow: Color3, moss: Color3?, quill: Color3?, quillTip: Color3?, brow: Color3?, bloom: Color3?, bloomAlt: Color3? },
	respawn: number, -- секунд после победы до нового появления
	attacks: { [string]: Attack },
	phases: { Phase },
	firstRewards: { { kind: string, id: string?, min: number?, max: number?, chance: number? } },
	repeatRewards: { { kind: string, id: string?, min: number?, max: number?, chance: number? } },
	repeatCooldown: number, -- секунд между повторными наградами одному игроку
	intro: string,
}

local list: { BossDef } = {
	{
		id = "thistlehide",
		displayName = "Old Thistlehide",
		title = "Grumpy Guardian of Bramble Hollow",
		kind = "mini",
		zone = "mossmeadow",
		area = "bramble_hollow",
		access = "Mossmeadow, west woods: walk into the thorn ring of Bramble Hollow to wake it.",
		arenaRadius = 34,
		summon = "auto",
		hp = 480,
		minPower = 2,
		hpPerExtraPlayer = 0.6,
		size = 11,
		colors = {
			body = Color3.fromHex("9CC25A"),
			accent = Color3.fromHex("5E4A32"),
			eye = Color3.fromHex("2A1E14"),
			glow = Color3.fromHex("D7F27A"),
			moss = Color3.fromHex("5F8F3A"),
			quill = Color3.fromHex("C9A46A"),
			quillTip = Color3.fromHex("F4E6BC"),
			brow = Color3.fromHex("3E2C1C"),
			bloom = Color3.fromHex("FF9EC4"),
			bloomAlt = Color3.fromHex("FFE27A"),
		},
		respawn = 300,
		attacks = {
			charge = { kind = "charge", telegraph = 1.05, speed = 55, width = 8, opening = 1.6 }, -- иглы застревают в земле
			roll = { kind = "roll", telegraph = 1.0, speed = 34, duration = 4.5, opening = 2.6 }, -- шар из игл; после — кружится голова
			quills = { kind = "slam", telegraph = 1.15, radius = 14 },
			volley = { kind = "rain", telegraph = 1.35, radius = 5, count = 6, projectile = "quill" },
		},
		phases = {
			{ from = 1, attacks = { "charge", "volley", "roll", "quills" }, interval = 2.6 },
			{ from = 0.5, attacks = { "volley", "roll", "charge", "quills", "charge" }, interval = 1.9, line = "Thistlehide flies into a rage!" },
		},
		firstRewards = {
			{ kind = "relic", id = "thistle_crown" },
			{ kind = "skin", id = "bramble_knight" },
			{ kind = "material", id = "thistle_heart", min = 1, max = 1 },
			{ kind = "sparks", min = 300, max = 300 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 110, max = 160 },
			{ kind = "material", id = "thistle_heart", min = 1, max = 1, chance = 0.35 },
			{ kind = "material", id = "glimmer_ore", min = 1, max = 2 },
		},
		repeatCooldown = 20 * 60,
		intro = "Old Thistlehide wakes up!",
	},
	{
		id = "mirebell",
		displayName = "Mirebell",
		title = "Toad Queen of Whisperbog",
		kind = "mini",
		zone = "gloomwood",
		area = "whisperbog",
		access = "Gloomwood gate, then west through the vine curtain into Whisperbog. Wakes when you come close.",
		arenaRadius = 30,
		summon = "auto",
		hp = 650,
		minPower = 5,
		hpPerExtraPlayer = 0.6,
		size = 10,
		colors = { body = Color3.fromHex("6A5AA8"), accent = Color3.fromHex("9FE8B8"), eye = Color3.fromHex("FFE38A"), glow = Color3.fromHex("9FFFD0") },
		respawn = 360,
		attacks = {
			spit = { kind = "rain", telegraph = 1.25, radius = 6, count = 6, projectile = "glob" },
			belly = { kind = "ring", telegraph = 0.9, speed = 24 },
			dive = { kind = "dive", telegraph = 1.2, radius = 9, opening = 1.8 }, -- ныряет, выныривает под игроком, потом отдувается
		},
		phases = {
			{ from = 1, attacks = { "spit", "dive", "belly" }, interval = 2.7 },
			{ from = 0.5, attacks = { "spit", "dive", "belly", "dive" }, interval = 2.2, summon = 2, line = "Mirebell croaks for help!" },
		},
		firstRewards = {
			{ kind = "material", id = "mire_pearl", min = 1, max = 1 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 1 },
			{ kind = "sparks", min = 450, max = 450 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 160, max = 220 },
			{ kind = "material", id = "mire_pearl", min = 1, max = 1, chance = 0.35 },
			{ kind = "material", id = "glimmer_ore", min = 1, max = 2 },
		},
		repeatCooldown = 20 * 60,
		intro = "Mirebell rises from the bog!",
	},
	{
		id = "matriarch",
		displayName = "The Lantern Matriarch",
		title = "Keeper of Lantern Hollow",
		kind = "boss",
		zone = "gloomwood",
		area = "matriarch_hollow",
		access = "Gloomwood, far north past the Elder Roots: follow the Lantern Hollow sign. Beat Mirebell first, then use the altar.",
		arenaRadius = 40,
		summon = "altar",
		hp = 1300,
		minPower = 6,
		hpPerExtraPlayer = 0.7,
		size = 16,
		colors = { body = Color3.fromHex("B9A8FF"), accent = Color3.fromHex("FFD58A"), eye = Color3.fromHex("2C2247"), glow = Color3.fromHex("FFE7B8") },
		respawn = 480,
		attacks = {
			lanterns = { kind = "rain", telegraph = 1.35, radius = 7, count = 7, projectile = "lantern" },
			pulse = { kind = "ring", telegraph = 0.95, speed = 28 },
			hush = { kind = "slam", telegraph = 1.45, radius = 16, opening = 1.6 },
			darkness = { kind = "darkness", telegraph = 0.9, duration = 7, opening = 2.4 }, -- свет гаснет, сыплются фонари; потом ядро тускнеет
		},
		phases = {
			{ from = 1, attacks = { "lanterns", "darkness", "pulse", "hush" }, interval = 2.6 },
			{ from = 0.6, attacks = { "lanterns", "hush", "pulse" }, interval = 2.2, shieldCores = 3, summon = 2, line = "The Matriarch hides behind her crystals! Drain them!" },
			{ from = 0.25, attacks = { "darkness", "lanterns", "pulse", "hush" }, interval = 1.7, line = "The Lantern Matriarch blazes!" },
		},
		firstRewards = {
			{ kind = "relic", id = "matriarch_veil" },
			{ kind = "skin", id = "lanternlight" },
			{ kind = "material", id = "matriarch_glass", min = 1, max = 1 },
			{ kind = "material", id = "ancient_gear", min = 2, max = 2 },
			{ kind = "sparks", min = 1200, max = 1200 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 380, max = 480 },
			{ kind = "material", id = "matriarch_glass", min = 1, max = 1, chance = 0.3 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 1, chance = 0.5 },
		},
		repeatCooldown = 30 * 60,
		intro = "The Lantern Matriarch answers the altar...",
	},
	{
		id = "slagback",
		displayName = "Slagback",
		title = "Forge-Eater of the Obsidian Shelf",
		kind = "mini",
		zone = "ember",
		area = "obsidian_shelf",
		access = "Ember Reach gate, then south under the obsidian arch onto the Obsidian Shelf. Wakes when you come close.",
		arenaRadius = 30,
		summon = "auto",
		hp = 950,
		minPower = 6,
		armor = 0.3,
		hpPerExtraPlayer = 0.6,
		size = 10,
		colors = { body = Color3.fromHex("4A3A36"), accent = Color3.fromHex("FF7A2A"), eye = Color3.fromHex("FFD36B"), glow = Color3.fromHex("FF8A3D") },
		respawn = 360,
		attacks = {
			charge = { kind = "charge", telegraph = 0.95, speed = 60, width = 8, opening = 3 }, -- перегрев: щели брони открыты
			quake = { kind = "ring", telegraph = 0.9, speed = 30 },
			slag = { kind = "rain", telegraph = 1.15, radius = 6, count = 6, projectile = "slag" },
		},
		phases = {
			{ from = 1, attacks = { "charge", "quake" }, interval = 2.6 },
			{ from = 0.5, attacks = { "charge", "slag", "quake" }, interval = 2.1, summon = 2, line = "Slagback's back glows white-hot!" },
		},
		firstRewards = {
			{ kind = "relic", id = "kiln_key" },
			{ kind = "material", id = "slag_core", min = 1, max = 1 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 1 },
			{ kind = "sparks", min = 600, max = 600 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 200, max = 280 },
			{ kind = "material", id = "slag_core", min = 1, max = 1, chance = 0.35 },
			{ kind = "material", id = "glimmer_ore", min = 1, max = 2 },
		},
		repeatCooldown = 20 * 60,
		intro = "Slagback crawls out of the forge!",
	},
	{
		id = "kilnmother",
		displayName = "Kilnmother",
		title = "Heart of the Kiln Crown",
		kind = "boss",
		zone = "ember",
		area = "kiln_crown",
		access = "Ember Reach, north pass. Beat Slagback for the Kiln Key, light 3 Kiln Seals, the gate opens; use the altar.",
		arenaRadius = 30,
		summon = "altar",
		hp = 1700,
		minPower = 7,
		hpPerExtraPlayer = 0.7,
		size = 18,
		colors = { body = Color3.fromHex("A8552E"), accent = Color3.fromHex("FFB347"), eye = Color3.fromHex("2B140C"), glow = Color3.fromHex("FFC266") },
		respawn = 600,
		attacks = {
			magma = { kind = "rain", telegraph = 1.25, radius = 7, count = 8, projectile = "ember" },
			shock = { kind = "ring", telegraph = 0.9, speed = 32 },
			press = { kind = "slam", telegraph = 1.35, radius = 15, opening = 1.8 },
			flood = { kind = "flood", telegraph = 2.2, radius = 7, islands = 3, opening = 2.2 }, -- лава везде, кроме островков
			roll = { kind = "charge", telegraph = 1.15, speed = 50, width = 10, opening = 1.5 },
		},
		phases = {
			{ from = 1, attacks = { "magma", "flood", "shock", "press" }, interval = 2.4 },
			{ from = 0.6, attacks = { "magma", "roll", "flood", "shock" }, interval = 2.1, shieldCores = 3, summon = 3, line = "Kilnmother seals herself in clay! Break the vents!" },
			{ from = 0.25, attacks = { "magma", "flood", "roll", "magma", "press" }, interval = 1.6, line = "Kilnmother boils over!" },
		},
		firstRewards = {
			{ kind = "skin", id = "kilnforged" },
			{ kind = "material", id = "kiln_ember", min = 1, max = 1 },
			{ kind = "material", id = "ancient_gear", min = 3, max = 3 },
			{ kind = "sparks", min = 2000, max = 2000 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 600, max = 750 },
			{ kind = "material", id = "kiln_ember", min = 1, max = 1, chance = 0.25 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 2 },
		},
		repeatCooldown = 30 * 60,
		intro = "The Kiln Crown trembles. Kilnmother awakens!",
	},
	{
		id = "hoarhorn",
		displayName = "Hoarhorn",
		title = "The Winter Crown",
		kind = "boss",
		zone = "everwinter",
		area = "winter_throne",
		access = "Everwinter opens after your first Rebirth: pass through Frostveil or use the Waystone in the Market square. Ring the ice altar at the Winter Throne.",
		arenaRadius = 34,
		summon = "altar",
		hp = 2200,
		minPower = 7,
		hpPerExtraPlayer = 0.7,
		size = 17,
		colors = { body = Color3.fromHex("8FB8E8"), accent = Color3.fromHex("9FF5FF"), eye = Color3.fromHex("1B2450"), glow = Color3.fromHex("A8F4FF") },
		respawn = 600,
		attacks = {
			icicles = { kind = "rain", telegraph = 1.25, radius = 6, count = 8, projectile = "icicle" },
			crack = { kind = "spokes", telegraph = 1.25, spokes = 6, width = 6 },
			sweep = { kind = "sweep", telegraph = 1.1, duration = 4.2, turns = 1.5, opening = 1.8 },
			gallop = { kind = "charge", telegraph = 1.05, speed = 62, width = 9, opening = 1.6 },
			snowdrift = { kind = "hide", telegraph = 1.0, duration = 9, mounds = 4, radius = 12, opening = 4 },
		},
		phases = {
			{ from = 1, attacks = { "crack", "icicles", "gallop", "snowdrift" }, interval = 2.5 },
			{ from = 0.65, attacks = { "sweep", "crack", "snowdrift", "icicles", "gallop" }, interval = 2.1, shieldCores = 4, line = "Hoarhorn calls the long night! Drain the ice cores!" },
			{ from = 0.3, attacks = { "sweep", "gallop", "crack", "icicles", "snowdrift" }, interval = 1.6, summon = 2, line = "The Winter Crown burns blue. He is almost proud of you." },
		},
		firstRewards = {
			{ kind = "relic", id = "winter_crown" },
			{ kind = "backpack", id = "frost_lantern" },
			{ kind = "material", id = "winter_heart", min = 1, max = 1 },
			{ kind = "material", id = "ancient_gear", min = 3, max = 3 },
			{ kind = "sparks", min = 3000, max = 3000 },
		},
		repeatRewards = {
			{ kind = "sparks", min = 800, max = 1000 },
			{ kind = "material", id = "winter_heart", min = 1, max = 1, chance = 0.25 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 2 },
		},
		repeatCooldown = 30 * 60,
		intro = "The ice rings. Hoarhorn lifts his crown...",
	},
}

local byId: { [string]: BossDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	-- Урон по боссу от выстрела: Меллоу тяжелее предмета.
	CORE_HP = 40, -- здоровье одного ядра щита (высасывается так же, как босс)
	HIT_DAMAGE = table.freeze({ slam = 38, ring = 28, rain = 24, charge = 42, roll = 34, dive = 40, flood = 40, spokes = 30, sweep = 26, hide = 34 }),
	OPEN_MULT = 2.5, -- урон высасыванием, пока босс открыт (после ошибки или оглушения)
	-- Снаряды залпа остаются на земле: втяни (зажми атаку на «патроне») и брось обратно (E).
	AMMO = table.freeze({ life = 9, maxOnGround = 5, carry = 3, suck = 4, damage = 0.045, stun = 1.4, range = 50 }), -- урон атак по здоровью игрока (из 100)
	LEASH = 1.6, -- босс не уходит дальше arenaRadius * LEASH от центра
	DISENGAGE = 25, -- секунд без игроков на арене → босс восстанавливается и засыпает
})
