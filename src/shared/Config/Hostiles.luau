--!strict
--[[
	Агрессивные Меллоу (PROMPT 03 → 04, SlimeWorld/03_WORLD/AGGRESSIVE_CREATURES.md).
	Их не ловят: зажми атаку (ЛКМ по цели / F / RT / X / кнопка Drain) — пылесос высасывает здоровье (CombatService).
	Здоровье на нуле → «лопается»: Sparks + материал. Каждый вид со своим характером:
	  • Gnashling — базовый: подбирается и делает бросок после короткого замаха.
	  • Thudmaw   — большой и медленный: высоко прыгает и бьёт по площади; метка приземления видна заранее.
	  • Zipling   — очень шустрый: мечется и удирает, когда его высасывают; кусает слабо. Держи его в луче!
	  • Gloopert  — стрелок: держит дистанцию и плюётся жижей по дуге; лужа замедляет.
	Частота растёт с продвижением: луг — редко, Gloomwood — чаще, Ember Reach — чаще всего.
]]

export type HostileDef = {
	id: string, -- вид в Config/Species
	style: string, -- "lunge" | "slam" | "dart" | "spit"
	hp: number,
	chase: number, -- замечает игрока ближе этого
	hopFactor: number, -- скорость прыжков в погоне (×hop.speed вида)
	hopEvery: number, -- ×hop.interval
	range: number, -- дистанция атаки
	windup: number, -- предупреждение, с
	damage: number, -- урон по здоровью игрока (из 100)
	knockback: number,
	cooldown: number,
	hitRadius: number,
	sparks: { number }, -- {min, max} за победу
	material: { id: string, chance: number }?,
	-- особенности стиля
	slamRadius: number?, -- slam
	jumpHeight: number?, -- slam
	keepAway: number?, -- spit: держится не ближе
	spitSpeed: number?, -- spit: время полёта плевка
	puddleSlow: number?, -- spit: замедление в луже (с)
	fleeSpeed: number?, -- dart: рывок при высасывании
	dartEvery: number?, -- dart: смена направления, с
}

local SPECIES: { [string]: HostileDef } = {
	gnashling = {
		id = "gnashling",
		style = "lunge",
		hp = 30,
		chase = 22,
		hopFactor = 1.35,
		hopEvery = 0.55,
		range = 9,
		windup = 0.9,
		damage = 16,
		knockback = 50,
		cooldown = 2.6,
		hitRadius = 4.5,
		sparks = { 25, 40 },
		material = { id = "glimmer_ore", chance = 0.35 },
	},
	thudmaw = {
		id = "thudmaw",
		style = "slam",
		hp = 90,
		chase = 20,
		hopFactor = 0.8,
		hopEvery = 1.2,
		range = 16,
		windup = 1.4,
		damage = 34,
		knockback = 85,
		cooldown = 3.6,
		hitRadius = 11,
		sparks = { 70, 100 },
		material = { id = "ancient_gear", chance = 0.3 },
		slamRadius = 11,
		jumpHeight = 14,
	},
	zipling = {
		id = "zipling",
		style = "dart",
		hp = 40,
		chase = 26,
		hopFactor = 2.4,
		hopEvery = 0.3,
		range = 4,
		windup = 0.35,
		damage = 7,
		knockback = 25,
		cooldown = 1.4,
		hitRadius = 3.5,
		sparks = { 60, 90 },
		material = { id = "glimmer_ore", chance = 0.7 },
		fleeSpeed = 34,
		dartEvery = 0.7,
	},
	gloopert = {
		id = "gloopert",
		style = "spit",
		hp = 45,
		chase = 30,
		hopFactor = 1,
		hopEvery = 0.8,
		range = 26,
		windup = 1.1,
		damage = 14,
		knockback = 20,
		cooldown = 2.8,
		hitRadius = 5,
		sparks = { 45, 65 },
		material = { id = "mire_pearl", chance = 0.2 },
		keepAway = 13,
		spitSpeed = 0.9,
		puddleSlow = 3,
	},
}

export type ZoneDef = { cap: number, chance: number, tint: Color3, mix: { [string]: number } }

return table.freeze({
	SPECIES = table.freeze(SPECIES),
	ZONES = table.freeze({
		mossmeadow = table.freeze({ cap = 2, chance = 0.3, tint = Color3.fromHex("5E7A3A"), mix = { gnashling = 0.65, zipling = 0.35 } }),
		gloomwood = table.freeze({ cap = 4, chance = 0.55, tint = Color3.fromHex("5A3E8A"), mix = { gnashling = 0.35, gloopert = 0.35, zipling = 0.15, thudmaw = 0.15 } }),
		frostveil = table.freeze({ cap = 4, chance = 0.5, tint = Color3.fromHex("5C7FA8"), mix = { gnashling = 0.35, zipling = 0.35, gloopert = 0.3 } }),
		everwinter = table.freeze({ cap = 4, chance = 0.5, tint = Color3.fromHex("3E5FA8"), mix = { gnashling = 0.35, zipling = 0.35, thudmaw = 0.3 } }),
		ember = table.freeze({ cap = 6, chance = 0.75, tint = Color3.fromHex("8A3A22"), mix = { gnashling = 0.25, thudmaw = 0.3, gloopert = 0.3, zipling = 0.15 } }),
	}) :: { [string]: ZoneDef },
	CHECK_INTERVAL = 20, -- секунд между попытками появиться
	MIN_SPAWN_DISTANCE = 55, -- от любого игрока (не появляются перед носом)
	MAX_SPAWN_DISTANCE = 140,
	DESPAWN_DISTANCE = 230,
	DESPAWN_AFTER = 60, -- секунд без игроков ближе DESPAWN_DISTANCE
	REGEN_AFTER = 5, -- через столько секунд без высасывания здоровье восстанавливается
	REGEN_PER_SECOND = 6,
})
