--!strict
--[[
	Бой PvE (PROMPT 04, SlimeWorld/02_GAMEPLAY/PVE_DRAIN.md): высасывание здоровья пылесосом.
	Игрок зажимает атаку, пока противник в DRAIN.range и в прямой видимости (луч без стен и рельефа) —
	сервер каждые TICK секунд снимает dps × TICK здоровья. Отпустил кнопку / ушёл / спрятался — поток рвётся.

	Здоровье игрока (Vigor): 100. Удары противников снимают его; после REGEN_DELAY без ударов — восстановление.
	На нуле — нокаут: игрока переносит в безопасную точку (у арены — к входу), без смерти и потери вещей.

	Время победы (один игрок, без улучшений, dps 10):
	  Gnashling ~3 с · Zipling ~4 с (но удирает) · Gloopert ~4.5 с · Thudmaw ~9 с
	  мини-боссы ~22–36 с · Матриарх ~62 с + щит · Kilnmother ~82 с.
]]

return table.freeze({
	DRAIN = table.freeze({
		range = 22, -- studs от игрока до края цели
		dps = 10,
		nozzleMultiplier = 1.4, -- Kiln Nozzle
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
	}),
})
