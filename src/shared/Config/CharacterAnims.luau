--!strict
--[[
	CharacterAnims — наборы анимаций персонажа (R15) из официальных пакетов Roblox (создатель — Roblox,
	можно использовать в любой игре; ID проверены через economy.roblox.com/v2/assets/<id>/details).
	Поле, которого нет в наборе, остаётся стандартным. PACK — набор в игре; "default" — стандартные анимации Roblox.
	В Studio клавиша B перебирает наборы (CharacterAnimController), чтобы выбрать вживую.
]]

export type Pack = {
	title: string,
	idle: { number }?,
	walk: number?,
	run: number?,
	jump: number?,
	fall: number?,
	climb: number?,
	swim: number?,
	swimidle: number?,
}

local ORDER = { "default", "cartoony", "bubbly", "toy", "stylish", "rthro", "levitation", "superhero", "ninja", "mage", "astronaut" }

local PACKS: { [string]: Pack } = {
	default = { title = "Roblox (standard)" },
	cartoony = {
		title = "Cartoony",
		idle = { 742637544, 742638445 },
		walk = 742640026,
		run = 742638842,
		jump = 742637942,
		fall = 742637151,
		climb = 742636889,
		swim = 742639220,
		swimidle = 742639812,
	},
	bubbly = {
		title = "Bubbly",
		idle = { 910004836, 910009958 },
		walk = 910034870,
		run = 910025107,
		jump = 910016857,
		fall = 910001910,
		climb = 909997997,
		swim = 910028158,
		swimidle = 910030921,
	},
	toy = {
		title = "Toy",
		idle = { 782841498, 782845736 },
		walk = 782843345,
		run = 782842708,
		jump = 782847020,
		fall = 782846423,
	},
	stylish = {
		title = "Stylish",
		idle = { 616136790, 616138447 },
		walk = 616146177,
		run = 616140816,
		jump = 616139451,
		fall = 616134815,
		climb = 616133594,
	},
	rthro = {
		title = "Rthro",
		idle = { 2510196951, 2510197257 },
		walk = 2510202577,
		run = 2510198475,
		jump = 2510197830,
		fall = 2510195892,
		climb = 2510192778,
	},
	levitation = {
		title = "Levitation",
		idle = { 616006778 },
		walk = 616013216,
		run = 616010382,
		jump = 616008936,
		fall = 616005863,
		climb = 616003713,
	},
	superhero = {
		title = "Superhero",
		idle = { 616111295, 616113536 },
		walk = 616122287,
		run = 616117076,
		jump = 616115533,
		climb = 616104706,
	},
	ninja = {
		title = "Ninja",
		idle = { 656117400 },
		walk = 656121766,
		run = 656118852,
		jump = 656117878,
		fall = 656115606,
		climb = 656114359,
	},
	mage = {
		title = "Mage",
		idle = { 707742142 },
		walk = 707897309,
		run = 707861613,
		jump = 707853694,
		fall = 707829716,
		climb = 707826056,
	},
	astronaut = {
		title = "Astronaut",
		idle = { 891621366 },
		walk = 891667138,
		run = 891636393,
		jump = 891627522,
		climb = 891609353,
	},
}

return table.freeze({
	PACK = "default",
	ORDER = ORDER,
	PACKS = PACKS,
})
