--!strict
--[[
	Звуки игры (AUDIO.md). Все ID — из лицензионных библиотек Roblox: APMOfficial (музыка и SFX APM,
	разрешены в играх Roblox) и аккаунт Roblox (UI-звуки, SFX). Встроенные rbxasset:// — звуки клиента.
	Для длинных клипов задан region {start, length} (PlaybackRegion) или regions — случайный из списка.

	Категории (SoundGroup): Music, Ambient, Creature, SFX, UI — все под Master (настройки громкости).
]]

export type SoundDef = {
	id: string,
	volume: number,
	pitch: { number }, -- {min, max}
	group: string,
	looped: boolean?,
	rolloff: number?, -- RollOffMaxDistance для звуков в мире
	region: { number }?, -- {start, length}, с
	regions: { { number } }?, -- случайный отрезок
	maxInstances: number?, -- одновременно (по умолчанию 3)
}

local function rbx(id: number): string
	return `rbxassetid://{id}`
end

local CREATURES = rbx(1847371027) -- APM «Cute Little Creatures C» (63 с) — нарезка на писки
local CREATURES_B = rbx(1847370971) -- «Cute Little Creatures B» (22 с)

-- Creator Store: официальные звуки Roblox (автор Roblox) и лицензированная музыка (автор DistrokidOfficial) —
-- публичные, разрешены в любом опыте. Подбор — AUDIO.md.
local function asset(id: number): string
	return `rbxassetid://{id}`
end

local Sounds: { [string]: SoundDef } = {
	-- ===== Пылесос =====
	vacuum_on = { id = rbx(1837465514), volume = 0.4, pitch = { 1.05, 1.1 }, group = "SFX", rolloff = 70, region = { 0, 0.9 } },
	vacuum_loop = { id = rbx(1842359866), volume = 0, pitch = { 1.3, 1.3 }, group = "SFX", looped = true, rolloff = 60 },
	vacuum_strain = { id = rbx(1842359866), volume = 0, pitch = { 0.7, 0.7 }, group = "SFX", looped = true, rolloff = 60 },
	vacuum_off = { id = rbx(1841310199), volume = 0.3, pitch = { 1.2, 1.25 }, group = "SFX", rolloff = 60, region = { 0, 1.2 } },
	suck_item = { id = rbx(15675055424), volume = 0.5, pitch = { 1.4, 1.6 }, group = "SFX", rolloff = 70 },
	suck_small = { id = rbx(17208204604), volume = 0.6, pitch = { 1.0, 1.2 }, group = "SFX", rolloff = 80 },
	suck_big = { id = rbx(17208204604), volume = 0.7, pitch = { 0.6, 0.72 }, group = "SFX", rolloff = 90 },
	capture_pop = { id = rbx(15675055424), volume = 0.45, pitch = { 1.0, 1.15 }, group = "SFX", rolloff = 70 },
	release = { id = rbx(12222152), volume = 0.45, pitch = { 1.1, 1.3 }, group = "SFX", rolloff = 70 },
	tank_full = { id = rbx(1847237754), volume = 0.5, pitch = { 1, 1 }, group = "SFX", region = { 0, 0.9 } },
	too_strong = { id = rbx(1846547376), volume = 0.45, pitch = { 1, 1.05 }, group = "SFX", region = { 0, 1.2 } },
	equip = { id = rbx(15674975792), volume = 0.35, pitch = { 1.1, 1.2 }, group = "SFX" },
	pickup = { id = rbx(17208319162), volume = 0.45, pitch = { 0.95, 1.1 }, group = "SFX" },
	jump = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.25, pitch = { 1.1, 1.25 }, group = "SFX" },

	-- ===== Интерфейс =====
	ui_hover = { id = rbx(10066931761), volume = 0.25, pitch = { 1, 1.05 }, group = "UI", maxInstances = 1 },
	ui_click = { id = rbx(15675059323), volume = 0.5, pitch = { 1, 1.05 }, group = "UI", maxInstances = 2 },
	ui_tab = { id = rbx(15675032796), volume = 0.45, pitch = { 1, 1.08 }, group = "UI", maxInstances = 2 },
	ui_open = { id = rbx(15675028888), volume = 0.35, pitch = { 1.05, 1.1 }, group = "UI", maxInstances = 1 },
	ui_close = { id = rbx(15675081158), volume = 0.35, pitch = { 1, 1.05 }, group = "UI", maxInstances = 1 },
	ui_error = { id = rbx(1846547376), volume = 0.4, pitch = { 1.3, 1.3 }, group = "UI", region = { 0, 0.7 }, maxInstances = 1 },
	purchase = { id = rbx(10066947742), volume = 0.55, pitch = { 1, 1 }, group = "UI" },
	not_enough = { id = rbx(1846547376), volume = 0.4, pitch = { 1.5, 1.5 }, group = "UI", region = { 0, 0.6 } },
	reward = { id = rbx(1839901345), volume = 0.5, pitch = { 1, 1 }, group = "UI", region = { 0, 3 } },
	unlock = { id = rbx(1840525342), volume = 0.45, pitch = { 1, 1 }, group = "UI", region = { 0, 3.5 } },
	code_ok = { id = rbx(1844584698), volume = 0.5, pitch = { 1, 1 }, group = "UI" },

	-- ===== Получение и редкость (по уровню выразительности) =====
	rarity_common = { id = rbx(15675055424), volume = 0.5, pitch = { 1.1, 1.1 }, group = "UI" },
	rarity_uncommon = { id = rbx(1839901345), volume = 0.4, pitch = { 1.1, 1.1 }, group = "UI", region = { 0, 1.6 } },
	rarity_rare = { id = rbx(1840525342), volume = 0.45, pitch = { 1, 1 }, group = "UI", region = { 0, 3 } },
	rarity_epic = { id = rbx(1845411858), volume = 0.5, pitch = { 1, 1 }, group = "UI" },
	rarity_legendary = { id = rbx(1836473422), volume = 0.5, pitch = { 1, 1 }, group = "UI" },
	rarity_mythic = { id = rbx(1836473398), volume = 0.55, pitch = { 1, 1 }, group = "UI" },
	rare_nearby = { id = rbx(9038559150), volume = 0.4, pitch = { 1, 1 }, group = "UI", region = { 0, 4 } },
	zone_unlock = { id = rbx(9044820101), volume = 0.5, pitch = { 1, 1 }, group = "UI" },

	-- ===== Голоса существ (отрезки APM «Cute Little Creatures»; высота — по размеру вида) =====
	voice_idle = { id = CREATURES, volume = 0.45, pitch = { 0.95, 1.05 }, group = "Creature", rolloff = 55, regions = { { 2.1, 0.7 }, { 9.4, 0.6 }, { 17.8, 0.8 }, { 26.2, 0.7 } }, maxInstances = 4 },
	voice_happy = { id = CREATURES, volume = 0.5, pitch = { 1.1, 1.2 }, group = "Creature", rolloff = 55, regions = { { 33.5, 0.9 }, { 41.2, 0.8 } }, maxInstances = 3 },
	voice_scared = { id = CREATURES_B, volume = 0.5, pitch = { 1.25, 1.35 }, group = "Creature", rolloff = 55, regions = { { 3.2, 0.5 }, { 11.6, 0.5 } }, maxInstances = 3 },
	voice_angry = { id = CREATURES_B, volume = 0.5, pitch = { 0.7, 0.8 }, group = "Creature", rolloff = 55, regions = { { 6.4, 0.7 }, { 15.1, 0.7 } }, maxInstances = 2 },
	voice_eat = { id = rbx(1841185923), volume = 0.4, pitch = { 1.1, 1.3 }, group = "Creature", rolloff = 45, region = { 0, 1.1 }, maxInstances = 3 },
	voice_attracted = { id = CREATURES_B, volume = 0.5, pitch = { 1.4, 1.5 }, group = "Creature", rolloff = 50, regions = { { 18.3, 0.6 } }, maxInstances = 2 },
	voice_sleep = { id = CREATURES, volume = 0.3, pitch = { 0.6, 0.65 }, group = "Creature", rolloff = 35, regions = { { 48.5, 1.2 } }, maxInstances = 2 },
	guide_talk = { id = CREATURES, volume = 0.22, pitch = { 1.5, 1.75 }, group = "UI", regions = { { 2.1, 0.12 }, { 9.4, 0.12 }, { 17.8, 0.13 }, { 26.2, 0.12 }, { 33.5, 0.12 } }, maxInstances = 3 },
	guide_pop = { id = rbx(15675055424), volume = 0.4, pitch = { 1.2, 1.3 }, group = "UI", maxInstances = 2 },
	guide_cheer = { id = CREATURES, volume = 0.5, pitch = { 1.35, 1.45 }, group = "UI", regions = { { 33.5, 0.9 }, { 41.2, 0.8 } }, maxInstances = 1 },
	creature_hop = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.18, pitch = { 1.4, 1.8 }, group = "Creature", rolloff = 40, maxInstances = 4 },

	-- ===== Из ui-v3-jelly (выстрел пылесоса, монеты, уведомления) =====
	shoot = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.55, pitch = { 1.05, 1.15 }, group = "SFX", rolloff = 70 },
	shoot_pop = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.5, pitch = { 0.7, 0.8 }, group = "SFX", rolloff = 70 },
	coin = { id = asset(127645268874265), volume = 0.45, pitch = { 1.0, 1.1 }, group = "UI" }, -- CoinTransfer_01 (Roblox)
	notify = { id = asset(17208361335), volume = 0.3, pitch = { 1.0, 1.0 }, group = "UI", maxInstances = 2 }, -- Notification High (Roblox)
	warning = { id = asset(17208372272), volume = 0.35, pitch = { 1.0, 1.0 }, group = "UI", maxInstances = 2 }, -- Notification Low (Roblox)
	first_catch = { id = asset(15675043410), volume = 0.55, pitch = { 1.0, 1.0 }, group = "UI" }, -- Tonal Stinger (Roblox)

	-- ===== Погода (WeatherController; громкость — группа Ambient) =====
	weather_rain = { id = rbx(1516791621), volume = 0.5, pitch = { 1, 1 }, group = "Ambient", looped = true }, -- Rain Effect (Roblox)
	weather_wind = { id = rbx(116565742544806), volume = 0.4, pitch = { 1, 1 }, group = "Ambient", looped = true }, -- APM The Wind (Ambience Version)
	weather_rainbow = { id = rbx(1841782931), volume = 0.5, pitch = { 1, 1 }, group = "UI" }, -- APM Forecast Rain or Shine (sting a)

	-- ===== Исследование и бои (PROMPT 03): APM / Roblox, лицензия Creator Store =====
	chest_open = { id = rbx(9040172794), volume = 0.6, pitch = { 0.98, 1.04 }, group = "SFX" }, -- APM Small Discoveries (sting a)
	chest_rare = { id = rbx(9044827506), volume = 0.6, pitch = { 1, 1 }, group = "SFX" }, -- APM Disappearance and Discovery (sting)
	secret_found = { id = rbx(1837765739), volume = 0.6, pitch = { 1, 1 }, group = "UI" }, -- APM New Discovery (sting)
	rite_step = { id = rbx(108306323478967), volume = 0.5, pitch = { 0.95, 1.08 }, group = "SFX" }, -- APM Whoosh Magic Spell
	boss_intro = { id = rbx(1841227716), volume = 0.6, pitch = { 1, 1 }, group = "SFX" }, -- APM Jungle Tension Sting (c)
	boss_hit = { id = rbx(9047207931), volume = 0.55, pitch = { 0.9, 1.1 }, group = "SFX" }, -- APM Outrunning - Hit
	boss_slam = { id = rbx(1843023670), volume = 0.55, pitch = { 0.9, 1 }, group = "SFX" }, -- APM Rumble Slam
	boss_defeat = { id = rbx(9041815872), volume = 0.6, pitch = { 1, 1 }, group = "UI" }, -- APM The Heroes Return
	player_hit = { id = rbx(9047207931), volume = 0.5, pitch = { 0.7, 0.8 }, group = "SFX" }, -- APM Outrunning - Hit (ниже)
	gnash_windup = { id = rbx(1845713466), volume = 0.45, pitch = { 1.2, 1.35 }, group = "SFX", rolloff = 70 }, -- APM Nervous Ghosts F
	geyser = { id = rbx(12222095), volume = 0.5, pitch = { 0.9, 1 }, group = "SFX" }, -- Roblox Rocket whoosh 01
	-- Живой мир (PROMPT 09, LivingWorldController)
	bird_flutter = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.35, pitch = { 1.9, 2.2 }, group = "Ambient", rolloff = 70, maxInstances = 1 },
	fish_splash = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.3, pitch = { 1.2, 1.5 }, group = "Ambient", rolloff = 80, maxInstances = 1 },
	shroom_chime = { id = rbx(17208361335), volume = 0.22, pitch = { 0.95, 1.05 }, group = "Ambient", rolloff = 45, maxInstances = 4 },
	lava_pop = { id = rbx(12222152), volume = 0.25, pitch = { 0.55, 0.7 }, group = "Ambient", rolloff = 60, maxInstances = 2 },
	whale_song = { id = rbx(1845713466), volume = 0.35, pitch = { 0.42, 0.5 }, group = "Ambient", maxInstances = 1 },
	-- Голоса боссов (PROMPT 09): те же лицензированные источники, высота — по характеру босса (BossVisualController.STYLES).
	boss_roar = { id = rbx(1841227716), volume = 0.55, pitch = { 1, 1.04 }, group = "SFX", rolloff = 180, region = { 0, 2.6 }, maxInstances = 2 },
	boss_windup = { id = CREATURES_B, volume = 0.6, pitch = { 0.9, 1 }, group = "SFX", rolloff = 140, regions = { { 6.4, 0.7 }, { 15.1, 0.7 } }, maxInstances = 2 },
	boss_strike = { id = rbx(1843023670), volume = 0.4, pitch = { 1.1, 1.3 }, group = "SFX", rolloff = 150, maxInstances = 2 },
	boss_taunt = { id = CREATURES, volume = 0.6, pitch = { 0.95, 1.05 }, group = "SFX", rolloff = 140, regions = { { 33.5, 0.9 }, { 41.2, 0.8 } }, maxInstances = 1 },
	boss_dazed = { id = CREATURES_B, volume = 0.5, pitch = { 1, 1.1 }, group = "SFX", rolloff = 120, regions = { { 3.2, 0.5 }, { 11.6, 0.5 } }, maxInstances = 1 },
	boss_down = { id = rbx(1845713466), volume = 0.55, pitch = { 0.8, 0.9 }, group = "SFX", rolloff = 180, maxInstances = 1 },
	boss_mumble = { id = CREATURES, volume = 0.4, pitch = { 0.8, 0.95 }, group = "Creature", rolloff = 110, regions = { { 2.1, 0.7 }, { 17.8, 0.8 }, { 48.5, 1.2 } }, maxInstances = 1 },
	boss_step = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.3, pitch = { 0.5, 0.6 }, group = "SFX", rolloff = 80, maxInstances = 2 },
	ice_crack = { id = rbx(9047207931), volume = 0.5, pitch = { 1.5, 1.8 }, group = "SFX", rolloff = 140, maxInstances = 3 },
	ice_beam = { id = rbx(108306323478967), volume = 0.5, pitch = { 0.6, 0.7 }, group = "SFX", rolloff = 140, maxInstances = 1 },
	boss_phase = { id = rbx(9044820101), volume = 0.5, pitch = { 0.85, 0.85 }, group = "SFX", maxInstances = 1 },
	-- PvE-высасывание (PROMPT 04)
	drain_start = { id = rbx(1841185923), volume = 0.45, pitch = { 1.1, 1.2 }, group = "SFX" }, -- APM Slurp and Slap
	enemy_pop = { id = rbx(94467136212002), volume = 0.55, pitch = { 0.95, 1.1 }, group = "SFX" }, -- APM Boom Power Up
	goo_spit = { id = rbx(12222152), volume = 0.5, pitch = { 1.2, 1.4 }, group = "SFX" }, -- Roblox splat.wav
	goo_splat = { id = rbx(12222152), volume = 0.55, pitch = { 0.8, 0.9 }, group = "SFX" }, -- Roblox splat.wav (ниже)
}

-- ===== Музыка: плейлисты по контексту (случайный трек, без повтора подряд, плавный переход) =====
export type Track = { id: string, volume: number }
local function track(id: number, volume: number?): Track
	return { id = rbx(id), volume = volume or 0.35 }
end
local Music: { [string]: { Track } } = {
	menu = { track(9046598930), track(127049229667267) }, -- Watching the Garden Grow, Whimsical Walk
	mossmeadow = { track(9042587470), track(1848349450), track(1845208804), track(130182237855242), track(116727326488399, 0.4) }, -- Spring Meadow(s), Landscape Garden, Pastures Green
	mossmeadow_night = { track(15675069601, 0.35) }, -- ночь на лугу (19:00–6:00): Roblox_UI_Loop_Calm_Music (Roblox), из ui-v3-jelly
	boss = { track(1845205138, 0.4), track(1837824826, 0.4) }, -- бой с боссом: APM Forest Chase, Ultimate Travesty (A) (CombatController)
	gloomwood = { track(1837211641), track(1839883317), track(9039581164, 0.3), track(131046029665764, 0.4) }, -- The Enchanted Forest, Mystical Nature, Forest Light
	ember = { track(1836031777), track(9045937895, 0.3), track(1836855069), track(100585407454746, 0.3) }, -- Volcano, Volcanoes On Mars (underscore), Blue Volcano
	frostveil = { track(1839883317, 0.3), track(15675069601, 0.35), track(9039581164, 0.3) }, -- PROMPT 05: спокойные треки из уже используемых (Mystical Nature, Calm Loop, Forest Light)
	everwinter = { track(15675069601, 0.34), track(9039581164, 0.26) }, -- спокойный цикл Roblox и Forest Light: тишина и холод
	shop = { track(1842071889, 0.3), track(9046599262, 0.3) }, -- Whimsical Carousel, Pizzicato Spritz
}

-- ===== Фон локаций: 2D-подложка + точечные источники в мире (3D) =====
export type AmbientLayer = { id: string, volume: number, pitch: number? }
export type AmbientEmitter = { id: string, volume: number, at: Vector3, range: number }
local Ambient: { [string]: { layers: { AmbientLayer }, emitters: { AmbientEmitter } } } = {
	mossmeadow = {
		layers = { { id = rbx(1840482193), volume = 0.12 } }, -- APM «Rain Forest»: птицы и листва
		emitters = {
			{ id = rbx(1843285048), volume = 0.3, at = Vector3.new(-340, 2, 20), range = 60 }, -- ручей, верх (APM Waterfall)
			{ id = rbx(1843285048), volume = 0.3, at = Vector3.new(-255, 2, 160), range = 60 }, -- ручей, низ
			{ id = rbx(1843285048), volume = 0.3, at = Vector3.new(-280, 2, 264), range = 70 }, -- пруд
			{ id = rbx(1843285048), volume = 0.22, at = Vector3.new(0, 3, 0), range = 40 }, -- фонтан в центре хаба
		},
	},
	gloomwood = {
		layers = { { id = rbx(1837463526), volume = 0.18 } }, -- APM Ethereal Drone
		emitters = {
			{ id = rbx(1843343924), volume = 0.35, at = Vector3.new(70, 2, -520), range = 60 }, -- Лунный пруд
			{ id = rbx(1838853206), volume = 0.15, at = Vector3.new(-95, 6, -465), range = 50 }, -- поляна фонарей (Aquarium Celesta)
		},
	},
	frostveil = {
		layers = { { id = rbx(1837463526), volume = 0.1, pitch = 1.15 } }, -- APM Ethereal Drone (выше, «холоднее»)
		emitters = {
			{ id = rbx(1843285048), volume = 0.25, at = Vector3.new(-538, 2, 304), range = 50 }, -- горячие источники (APM Waterfall)
		},
	},
	everwinter = {
		layers = {
			{ id = rbx(116565742544806), volume = 0.14, pitch = 0.82 }, -- APM The Wind: низкий далёкий ветер
			{ id = rbx(1837463526), volume = 0.1, pitch = 1.4 }, -- Ethereal Drone выше: сияние «гудит»
		},
		emitters = {
			{ id = rbx(1838853206), volume = 0.2, at = Vector3.new(-556, 4, -248), range = 60 }, -- Crystal Garden: стеклянный перезвон (Aquarium Celesta)
			{ id = rbx(1838853206), volume = 0.14, at = Vector3.new(-650, 2, -212), range = 55 }, -- Starglass Lake
			{ id = rbx(1837463526), volume = 0.3, at = Vector3.new(-478, 5, -196), range = 40 }, -- Echo Cavern
		},
	},
	ember = {
		layers = { { id = rbx(1844214992), volume = 0.14, pitch = 0.9 } }, -- APM Molten Lava
		emitters = {
			{ id = rbx(1844214992), volume = 0.4, at = Vector3.new(620, 2, 55), range = 70 }, -- лавовые поля
			{ id = rbx(1844214992), volume = 0.35, at = Vector3.new(682, 60, -95), range = 110 }, -- вулкан
		},
	},
}

return {
	sfx = table.freeze(Sounds),
	music = table.freeze(Music),
	ambient = table.freeze(Ambient),
}
