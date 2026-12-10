--!strict
--[[
	Бой PvE (PROMPT 04, SlimeWorld/02_GAMEPLAY/PVE_DRAIN.md): высасывание здоровья пылесосом.
	Игрок зажимает атаку, пока противник в DRAIN.range и в прямой видимости (луч без стен и рельефа) —
	сервер каждые TICK секунд снимает dps × TICK здоровья. Отпустил кнопку / ушёл / спрятался — поток рвётся.

	Здоровье игрока (Vigor): 100. Удары противников снимают его; после REGEN_DELAY без ударов — восстановление.
	На нуле — нокаут: игрока переносит в безопасную точку (у арены — к входу), без смерти и потери вещей.

	Время победы (один игрок, без улучшений, dps 10):
	  Gnashling ~3 с · Zipling ~4 с (но удирает) · Gloopert ~4.5 с · Thudmaw ~9 с.
	По боссам урон растёт с силой пылесоса (+30 % за уровень), а ниже Boss.minPower — ×0.3. С рекомендуемым
	пылесосом: Thistlehide (Gust) ~37 с · Mirebell (Aether) ~30 с · Матриарх (Nova) ~52 с + щит ·
	Slagback (Nova) ~38 с · Kilnmother (Singularity) ~61 с + щит. Стартовым Breeze по Thistlehide — ~2.5 мин.
]]

return table.freeze({
	DRAIN = table.freeze({
		range = 22, -- studs от игрока до края цели
		dps = 10,
		nozzleMultiplier = 1.4, -- Kiln Nozzle
		bossPowerBonus = 0.3, -- по боссам: +30 % урона за каждый уровень силы пылесоса сверх первого
		weakFactor = 0.3, -- пылесос слабее Boss.minPower — урон ×0.3
		tick = 0.1,
	}),
	PLAYER = table.freeze({
		maxHp = 100,
		regenDelay = 4,
		regenPerSecond = 12,
		hitGrace = 0.5, -- после удара столько секунд не бьют повторно
		koInvulnerable = 4,
		guardDamage = 0.65, -- Thistle Guard: урон ×0.65, отбрасывание ×0.5
		slowSeconds = 0.8, -- замедление после удара
		-- Рывок-уворот (Q / B / кнопка Dash): 0.35 с неуязвимости; удар в это окно — идеальный уворот:
		-- поток ×dodgePower на dodgeBuff секунд. Сервер принимает рывок не чаще dashCooldown.
		dashCooldown = 0.9,
		dashInvulnerable = 0.35,
		dodgeBuff = 3,
		dodgePower = 1.5,
	}),
})
