--!strict
--[[
	Агрессивные Меллоу (PROMPT 03, SlimeWorld/03_WORLD/AGGRESSIVE_CREATURES.md).
	Gnashling — колючий злой слайм. Пока он «ощетинен», пылесос его не берёт: сначала попади в него выстрелом (ПКМ) —
	он оглушён на DAZE секунд, и тогда его можно втянуть любым пылесосом. Пойманный в загоне успокаивается.

	Частота растёт с продвижением: луг — редко, Gloomwood — чаще, Ember Reach — ещё чаще.
	Появляются только далеко от игроков (MIN_SPAWN_DISTANCE), не больше cap на зону, исчезают, если рядом никого нет.
]]

return table.freeze({
	SPECIES = "gnashling",
	ZONES = table.freeze({
		mossmeadow = table.freeze({ cap = 2, chance = 0.3, tint = Color3.fromHex("5E7A3A"), chase = 20 }),
		gloomwood = table.freeze({ cap = 4, chance = 0.55, tint = Color3.fromHex("5A3E8A"), chase = 24 }),
		ember = table.freeze({ cap = 6, chance = 0.75, tint = Color3.fromHex("8A3A22"), chase = 28 }),
	}),
	CHECK_INTERVAL = 20, -- секунд между попытками появиться
	MIN_SPAWN_DISTANCE = 55, -- от любого игрока (не появляются перед носом)
	MAX_SPAWN_DISTANCE = 140, -- и не слишком далеко от кого-нибудь (иначе их никто не встретит)
	DESPAWN_DISTANCE = 230,
	DESPAWN_AFTER = 60, -- секунд без игроков ближе DESPAWN_DISTANCE
	WINDUP = 0.9, -- подготовка к прыжку-атаке (дрожит и светится)
	LUNGE_RANGE = 9,
	LUNGE_SPEED = 46,
	HIT_RADIUS = 4.5,
	COOLDOWN = 3,
	DAZE = 6,
	KNOCKBACK = 55,
})
