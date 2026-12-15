--!strict
-- Параметры гармонии загона. Формула: SlimeWorld/02_GAMEPLAY/FARMING.md.

local Types = require(script.Parent.Parent.Types)

local chords: { Types.ChordDef } = {
	{ speciesA = "mossbun", speciesB = "fizzpip", resourceId = "sprout_spark_chord" },
	{ speciesA = "mossbun", speciesB = "puddlepuff", resourceId = "dewdrop_chord" },
	{ speciesA = "flurrkin", speciesB = "mittlet", resourceId = "winter_chord" },
	{ speciesA = "emberkin", speciesB = "boulderbub", resourceId = "hearthstone_chord" },
}

return table.freeze({
	BASE = 50,
	LIKE_PAIR_BONUS = 12,
	DISLIKE_PAIR_PENALTY = 20,
	FED_BONUS = 15, -- × доля сытых
	CROWDING_PENALTY = 5, -- за каждое существо сверх комфортной вместимости
	LONER_BONUS = 20,
	LONER_LIMIT = 3,
	LONER_EXTRA_PENALTY = 10,
	RECALC_INTERVAL = 2,

	GRUMPY_BELOW = 30,
	HAPPY_FROM = 70,
	MULTIPLIER = table.freeze({ Grumpy = 0, Content = 1.0, Happy = 1.25 }),
	STARVING_GRUMPY_AFTER = 30, -- секунд при голоде 100

	ESCAPE_CHANCE = 0.15,
	ESCAPE_CHECK_INTERVAL = 20,
	ESCAPED_LIFETIME = 300,

	CHORD_CHANCE = 0.08,
	CHORD_MIN_EACH = 2,
	CHORDS = table.freeze(chords),
})
