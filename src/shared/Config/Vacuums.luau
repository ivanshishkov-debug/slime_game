--!strict
--[[
	Модели пылесосов (VACUUM_SYSTEM.md). Модель = форма + характеристики; внешний вид — отдельно (VacuumSkins).
	  power    — сила всасывания: ловит существ с resist ≤ power (Species.resist + бонус варианта, см. Logic/Suction);
	  capacity — число пузырей (слотов);
	  hold     — секунд удержания до захвата (скорость всасывания);
	  range    — дальность, studs; lockCone — угол автоприцела, градусы;
	  style    — силуэт модели (shared/Visual/VacuumModels).
	Покупаются по порядку (order): каждая следующая сильнее. Пятая (Aether Relic) берёт всех на лугу.
]]

export type VacuumDef = {
	id: string,
	order: number,
	displayName: string,
	tagline: string,
	style: string,
	cost: number,
	power: number,
	capacity: number,
	hold: number,
	range: number,
	lockCone: number,
	requiresZone: string?, -- открыта ли зона (ворота куплены)
}

local list: { VacuumDef } = {
	{ id = "breeze", order = 1, displayName = "Breeze Compact", tagline = "Light starter vacuum. Calm Mellows only.", style = "compact", cost = 0, power = 1, capacity = 4, hold = 0.75, range = 24, lockCone = 10 },
	{ id = "gust", order = 2, displayName = "Gust Hauler", tagline = "Heavy body, big tank: +2 bubbles.", style = "heavy", cost = 500, power = 2, capacity = 6, hold = 0.7, range = 26, lockCone = 12 },
	{ id = "cyclone", order = 3, displayName = "Cyclone Pro", tagline = "Twin turbines, much faster suction.", style = "advanced", cost = 1500, power = 3, capacity = 6, hold = 0.45, range = 30, lockCone = 14 },
	{ id = "tempest", order = 4, displayName = "Tempest X-7", tagline = "Experimental storm core. Catches jumpers.", style = "experimental", cost = 3500, power = 4, capacity = 7, hold = 0.35, range = 33, lockCone = 16 },
	{ id = "aether", order = 5, displayName = "Aether Relic", tagline = "Ancient engine. Every Mossmeadow Mellow.", style = "ancient", cost = 7500, power = 5, capacity = 8, hold = 0.3, range = 36, lockCone = 18 },
	{ id = "nova", order = 6, displayName = "Nova Core", tagline = "Star-forged. Tames Gloomwood.", style = "cosmic", cost = 12000, power = 6, capacity = 8, hold = 0.25, range = 38, lockCone = 20, requiresZone = "gloomwood" },
	{ id = "singularity", order = 7, displayName = "Singularity Engine", tagline = "A pocket black hole. Nothing escapes.", style = "singularity", cost = 24000, power = 7, capacity = 8, hold = 0.2, range = 42, lockCone = 22, requiresZone = "ember" },
}

local byId: { [string]: VacuumDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	STARTER = "breeze",
	list = table.freeze(list),
	byId = table.freeze(byId),
	get = function(id: string?): VacuumDef
		return byId[id or "breeze"] or byId.breeze
	end,
})
