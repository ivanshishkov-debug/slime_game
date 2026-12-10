--!strict
-- Общие числовые параметры геймплея (игрок, палочка, существа, загоны, рынок).

return table.freeze({
	Player = table.freeze({
		WALK_SPEED = 18,
		SPRINT_SPEED = 28,
		STAMINA_MAX = 100,
		STAMINA_MAX_UPGRADED = 150,
		STAMINA_DRAIN = 20,
		STAMINA_REGEN = 15,
		STAMINA_REGEN_DELAY = 1,
		GLIDE_FALL_SPEED = 6,
		STAMINA_RESUME_FRACTION = 0.25, -- после полного истощения бег снова доступен с этой доли
		SPEED_TOLERANCE = 1.3,
		SPEED_CHECK_INTERVAL = 0.5,
		SPEED_STRIKES = 3, -- подряд превышений до записи в лог
		SPEED_LOG_INTERVAL = 10,
	}),

	Wand = table.freeze({
		BASE_CAPACITY = 4,
		RANGE = 28,
		RANGE_TOLERANCE = 4, -- запас на сетевую задержку при серверной проверке дальности
		RANGE_UPGRADE_MULTIPLIER = 1.25,
		STACK_MAX = 20,
		-- Сумка для слаймов (PROMPT 05c): пойманные Меллоу идут сюда, слоты-пузыри — для еды и ресурсов.
		BAG_CAPACITY = 24,
		BAG_OFFSET = 100, -- номер «слота» сумки в WandRelease: BAG_OFFSET + индекс в сумке
		CAPTURE_COOLDOWN = 0.2, -- меньше CAPTURE_HOLD, чтобы сетевой разброс не отклонял честные захваты
		RELEASE_SPAWN_DISTANCE = 3,
		RELEASE_PROTECTION = 1, -- сек, пока выпущенный предмет нельзя перехватить
		AIM_CONE_DEGREES = table.freeze({ Mouse = 6, Gamepad = 12, Touch = 25 }),
		AIM_UPDATE_HZ = 20,
		AIM_MAX_LOS_CHECKS = 5,
		SHOULDER_OFFSET = Vector3.new(1.75, 0.5, 0),
		CAPTURE_HOLD = 0.4, -- сек удержания на цели до захвата
		THROW_SPEED = 45,
		THROW_UP = 12,
		BUBBLE_SIZE = 1.6,
		BUBBLE_SPACING = 2.2,
		BUBBLE_OTHERS_RADIUS = 120, -- пузыри других игроков рисуются ближе этого
	}),

	Creature = table.freeze({
		HUNGER_MAX = 100,
		HUNGRY_FROM = 60,
		FOOD_SEARCH_RADIUS = 12,
		PRODUCE_DELAY = 5,
		FAVORITE_FOOD_DROPS = 2,
		AI_TICK_HZ = 5,
		AI_BUDGET_MS = 2, -- целевое время одного тика AI
		FOOD_SEARCH_INTERVAL = 1,
		EAT_DISTANCE = 3.5,
		WANDER_RADIUS = 25, -- от точки появления
		HOP_JITTER = 0.3, -- ± доля интервала прыжка
		GROUNDED_VELOCITY = 2,
		MAX_TOTAL = 260, -- бюджет существ на сервер (PERFORMANCE.md)
		VISUAL_RADIUS = 80, -- клиентская анимация только ближе этого
	}),

	Item = table.freeze({
		MAX_TOTAL = 400,
		WILD_LIFETIME = 600, -- сек до исчезновения ничейного предмета
		FOOD_SIZE = 1.3,
		RESOURCE_SIZE = 1.1,
		CHORD_SIZE = 1.5,
	}),

	Spawn = table.freeze({
		CHECK_INTERVAL = 5,
		RESPAWN_THRESHOLD = 0.7, -- существа досоздаются, когда их меньше этой доли бюджета
		MAX_PER_CHECK = 3,
		FOOD_RESPAWN_MIN = 45,
		FOOD_RESPAWN_MAX = 90,
	}),

	Corral = table.freeze({
		MAX_CORRALS = 3,
		COMFORT_CAPACITY = table.freeze({ 6, 10 }), -- по уровню загона
		HARD_LIMIT = 12,
		FEEDER_CAPACITY = 30,
		DROPS_LIMIT = 50,
		PRODUCTION_TICK_HZ = 1,
	}),

	Market = table.freeze({
		DEMAND_MIN = 0.4,
		DEMAND_MAX = 1.2,
		DEMAND_START = 1.0,
		DEMAND_DROP_PER_SALE = 0.006,
		RECOVERY_INTERVAL = 10,
		RECOVERY_RATE = 0.05,
		DAILY_MOD_MIN = 0.85,
		DAILY_MOD_MAX = 1.15,
		BROADCAST_INTERVAL = 10,
	}),

	Economy = table.freeze({
		STARTING_SPARKS = 0,
		SELL_MULT = 1.3, -- PROMPT 05c: продажа ресурсов со слаймов +30% (MarketService.PriceOf)
	}),
})
