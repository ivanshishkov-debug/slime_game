--!strict
-- Виды Меллоу (MVP). Дизайн: SlimeWorld/02_GAMEPLAY/CREATURES.md.

local Types = require(script.Parent.Parent.Types)

local BASE_HUNGER_PER_SECOND = 100 / 120 -- от сытости до 100 за 120 с

local Species: { [string]: Types.SpeciesDef } = {
	mossbun = {
		id = "mossbun",
		displayName = "Mossbun",
		zoneId = "mossmeadow",
		diet = "Veggie",
		favoriteFood = "rootbulb",
		resourceId = "moss_dew",
		temperament = "Calm",
		likes = { "mossbun", "fizzpip", "puddlepuff" },
		dislikes = {},
		loner = false,
		jumpsWallsWhenGrumpy = false,
		hungerPerSecond = BASE_HUNGER_PER_SECOND,
		hop = { height = 3, interval = 2.5, speed = 6 },
		wild = { curious = 20 }, -- любопытный: сам подходит к игроку
		color = Color3.fromHex("8BD17C"),
	},
	fizzpip = {
		id = "fizzpip",
		displayName = "Fizzpip",
		zoneId = "mossmeadow",
		diet = "Fruit",
		favoriteFood = "sunberry",
		resourceId = "fizz_crystal",
		temperament = "Energetic",
		likes = { "mossbun" },
		dislikes = { "puddlepuff" },
		loner = false,
		jumpsWallsWhenGrumpy = false,
		hungerPerSecond = BASE_HUNGER_PER_SECOND * 1.15,
		hop = { height = 6, interval = 1.4, speed = 10 },
		wild = { flee = 16, fleeSpeed = 1.5 }, -- пугливый: удирает, приманивается Sunberry
		color = Color3.fromHex("FF8A3D"),
	},
	puddlepuff = {
		id = "puddlepuff",
		displayName = "Puddlepuff",
		zoneId = "mossmeadow",
		diet = "Critter",
		favoriteFood = "glowmite",
		resourceId = "tide_pearl",
		temperament = "Shy",
		likes = { "mossbun" },
		dislikes = { "fizzpip", "thornback" },
		loner = false,
		jumpsWallsWhenGrumpy = false,
		hungerPerSecond = BASE_HUNGER_PER_SECOND,
		hop = { height = 2, interval = 3, speed = 5 },
		wild = { flee = 9, fleeSpeed = 1.1 }, -- стеснительный: медленно отходит
		color = Color3.fromHex("7FD3FF"),
	},
	thornback = {
		id = "thornback",
		displayName = "Thornback",
		zoneId = "gloomwood",
		diet = "Omnivore",
		favoriteFood = "crunchcap",
		resourceId = "thorn_shard",
		temperament = "Grumpy",
		likes = {},
		dislikes = { "fizzpip" },
		loner = true,
		jumpsWallsWhenGrumpy = true,
		hungerPerSecond = BASE_HUNGER_PER_SECOND * 0.9,
		hop = { height = 8, interval = 3.5, speed = 7 },
		wild = { curious = 14 }, -- ворчун: подходит «разобраться»
		color = Color3.fromHex("3E57B8"),
	},
}

return table.freeze(Species)
