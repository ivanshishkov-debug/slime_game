--!strict
--[[
	Исследование мира (PROMPT 03): сундуки, секреты, реликвии, ритуалы. Дизайн: SlimeWorld/03_WORLD/SECRETS_AND_TREASURES.md.

	Сундук: tier (вид и добыча), zone, at (x, z; высота — по земле, у пещер — пол зала, или явная y),
	  requires — условие открытия: lens (Seeker Lens), rite (выполненный ритуал), relic (найденная реликвия), power (мощность пылесоса);
	  veiled — невидим без Seeker Lens; relic — реликвия внутри (только при первом открытии).
	Уникальные сундуки открываются один раз; Mossy — снова через respawn секунд (у каждого игрока свой таймер).
	Секрет: место, которое засчитывается, когда игрок туда пришёл (сервер проверяет позицию раз в секунду).
	Ритуал: набор интерактивных объектов; выполненный ритуал снимает печать с сундука или открывает проход.
]]

export type Reward = {
	kind: string, -- "sparks" | "material" | "capsule" | "relic" | "skin"
	id: string?,
	min: number?,
	max: number?,
	chance: number?, -- 0..1, по умолчанию 1
}

export type ChestTier = {
	id: string,
	displayName: string,
	unique: boolean,
	respawn: number?, -- секунды (только не уникальные)
	loot: { Reward },
	colors: { body: Color3, trim: Color3, glow: Color3 },
	size: Vector3,
}

export type ChestDef = {
	id: string,
	tier: string,
	zone: string,
	at: Vector3, -- Y = 0 — по земле; иначе явная высота
	cave: string?, -- id участка-пещеры (Config/WorldAreas): ставится на пол зала
	yaw: number?,
	hint: string, -- подсказка в Атласе, пока сундук не найден
	requires: { lens: boolean?, rite: string?, relic: string?, power: number? }?,
	veiled: boolean?,
	relic: string?,
}

export type SecretDef = { id: string, zone: string, displayName: string, at: Vector3, radius: number, cave: string?, lore: string, sparks: number }

-- bonus — реликвия земли за перерождение: не входит в «все реликвии» (скин Cartographer доступен и без неё).
export type RelicDef = { id: string, zone: string, displayName: string, description: string, color: Color3, bonus: boolean? }

export type RiteDef = {
	id: string,
	zone: string,
	displayName: string,
	kind: string, -- "any" — в любом порядке, сохраняется; "ordered" — по порядку за timeLimit секунд
	timeLimit: number?,
	requires: { relic: string? }?,
	steps: { { id: string, at: Vector3, cave: string?, label: string, marks: number? } },
	done: string, -- текст по завершении
}

local TIERS: { [string]: ChestTier } = {
	mossy = {
		id = "mossy",
		displayName = "Mossy Chest",
		unique = false,
		respawn = 25 * 60,
		size = Vector3.new(3, 2.2, 2.2),
		colors = { body = Color3.fromHex("8A6A45"), trim = Color3.fromHex("6E8F4A"), glow = Color3.fromHex("C9F28A") },
		loot = {
			{ kind = "sparks", min = 40, max = 90 },
			{ kind = "material", id = "glimmer_ore", min = 1, max = 1, chance = 0.4 },
		},
	},
	bronze = {
		id = "bronze",
		displayName = "Bronzebound Chest",
		unique = true,
		size = Vector3.new(3.4, 2.5, 2.4),
		colors = { body = Color3.fromHex("6B4A33"), trim = Color3.fromHex("C08A4E"), glow = Color3.fromHex("FFC77A") },
		loot = {
			{ kind = "sparks", min = 140, max = 240 },
			{ kind = "material", id = "glimmer_ore", min = 1, max = 2 },
			{ kind = "capsule", chance = 0.25 },
		},
	},
	gilded = {
		id = "gilded",
		displayName = "Gilded Reliquary",
		unique = true,
		size = Vector3.new(3.8, 2.8, 2.6),
		colors = { body = Color3.fromHex("3B5C7A"), trim = Color3.fromHex("E8B53A"), glow = Color3.fromHex("FFE38A") },
		loot = {
			{ kind = "sparks", min = 320, max = 480 },
			{ kind = "material", id = "ancient_gear", min = 1, max = 1 },
			{ kind = "material", id = "glimmer_ore", min = 2, max = 3 },
		},
	},
	starlit = {
		id = "starlit",
		displayName = "Starlit Coffer",
		unique = true,
		size = Vector3.new(4, 3, 2.8),
		colors = { body = Color3.fromHex("1E1E3F"), trim = Color3.fromHex("BFD7FF"), glow = Color3.fromHex("9FE7FF") },
		loot = {
			{ kind = "sparks", min = 650, max = 800 },
			{ kind = "material", id = "ancient_gear", min = 2, max = 2 },
			{ kind = "capsule" },
		},
	},
}

local CHESTS: { ChestDef } = {
	-- ===== Mossmeadow =====
	{ id = "m_stream_bank", tier = "mossy", zone = "mossmeadow", at = Vector3.new(-232, 0, 178), hint = "Where the stream bends toward the pond." },
	{ id = "m_picnic", tier = "mossy", zone = "mossmeadow", at = Vector3.new(-248, 0, -276), yaw = 30, hint = "Someone left lunch by the picnic glade." },
	{ id = "m_flower_glade", tier = "mossy", zone = "mossmeadow", at = Vector3.new(266, 0, 272), hint = "Among the brightest flowers." },
	{ id = "m_east_log", tier = "mossy", zone = "mossmeadow", at = Vector3.new(362, 0, 58), yaw = 90, hint = "Inside a hollow log in the eastern woods." },
	{ id = "m_bluffs_top", tier = "bronze", zone = "mossmeadow", at = Vector3.new(322, 0, -318), hint = "On top of the Windy Bluffs. Climb the ledges." },
	{ id = "m_wreck", tier = "bronze", zone = "mossmeadow", at = Vector3.new(-84, 0, 476), yaw = -20, hint = "In a wrecked skiff on a hidden beach." },
	{ id = "m_bramble", tier = "bronze", zone = "mossmeadow", at = Vector3.new(-338, 0, -166), hint = "At the edge of the thorn clearing." },
	{ id = "m_grotto", tier = "gilded", zone = "mossmeadow", at = Vector3.new(-456, 0, -48), cave = "mossy_grotto", relic = "sunstone_acorn", hint = "Behind falling water, where the stream begins." },
	{ id = "m_veiled_foothill", tier = "bronze", zone = "mossmeadow", at = Vector3.new(150, 0, -356), veiled = true, requires = { lens = true }, hint = "Something invisible hums in the northern foothills." },
	{ id = "m_signal", tier = "starlit", zone = "mossmeadow", at = Vector3.new(-126, 0, 448), requires = { rite = "signal_fires" }, relic = "ranger_spyglass", hint = "Sealed until every signal fire burns." },
	-- ===== Gloomwood =====
	{ id = "g_glowcaps", tier = "mossy", zone = "gloomwood", at = Vector3.new(-28, 0, -622), hint = "Under the tallest glowcaps." },
	{ id = "g_lanterns", tier = "mossy", zone = "gloomwood", at = Vector3.new(-78, 0, -448), hint = "Beside the lantern posts." },
	{ id = "g_moonpool", tier = "mossy", zone = "gloomwood", at = Vector3.new(94, 0, -500), hint = "On the shore of the Moonpool." },
	{ id = "g_bog_gate", tier = "mossy", zone = "gloomwood", at = Vector3.new(-174, 0, -548), hint = "Behind a curtain of vines." },
	{ id = "g_bog_island", tier = "bronze", zone = "gloomwood", at = Vector3.new(-292, 0, -644), hint = "On a dry island deep in Whisperbog." },
	{ id = "g_hollow_ring", tier = "bronze", zone = "gloomwood", at = Vector3.new(52, 0, -806), hint = "Among the old stones of Lantern Hollow." },
	{ id = "g_root_den", tier = "gilded", zone = "gloomwood", at = Vector3.new(-132, 0, -704), cave = "root_den", relic = "moonlit_bell", hint = "Beneath the Elder Roots." },
	{ id = "g_veiled_crystal", tier = "gilded", zone = "gloomwood", at = Vector3.new(132, 0, -712), veiled = true, requires = { lens = true }, hint = "Crystal Hollow keeps an unseen treasure." },
	{ id = "g_echo", tier = "starlit", zone = "gloomwood", at = Vector3.new(-306, 0, -506), requires = { rite = "echo_stones" }, relic = "bog_lantern", hint = "The echo stones guard it. Low to high." },
	-- ===== Frostveil (PROMPT 05) =====
	{ id = "f_drift", tier = "mossy", zone = "frostveil", at = Vector3.new(-548, 0, 86), hint = "Half buried in the Drift Fields." },
	{ id = "f_pines", tier = "mossy", zone = "frostveil", at = Vector3.new(-722, 0, 140), hint = "Under the snowiest pine in Whitepine Wood." },
	{ id = "f_springs", tier = "mossy", zone = "frostveil", at = Vector3.new(-512, 0, 318), hint = "Warm and steamy by the springs." },
	{ id = "f_glassmere", tier = "bronze", zone = "frostveil", at = Vector3.new(-640, 0, 222), hint = "In the middle of the frozen lake." },
	{ id = "f_spires", tier = "bronze", zone = "frostveil", at = Vector3.new(-612, 0, 342), hint = "Between the Icicle Spires." },
	{ id = "f_veiled_ridge", tier = "bronze", zone = "frostveil", at = Vector3.new(-752, 0, 312), veiled = true, requires = { lens = true }, hint = "The aurora shows what the eye cannot." },
	{ id = "f_peak", tier = "gilded", zone = "frostveil", at = Vector3.new(-745, 0, 62), relic = "aurora_bell", hint = "On top of Polar Peak. Climb the icy steps." },
	-- ===== Everwinter (PROMPT 09) =====
	{ id = "w_pines", tier = "mossy", zone = "everwinter", at = Vector3.new(-540, 0, -104), hint = "Where the Hush Pines grow so thick that snow never lands." },
	{ id = "w_rib", tier = "mossy", zone = "everwinter", at = Vector3.new(-762, 0, -132), hint = "Between the ribs of something very large." },
	{ id = "w_shore", tier = "mossy", zone = "everwinter", at = Vector3.new(-612, 0, -250), hint = "On the far shore of Starglass Lake." },
	{ id = "w_garden", tier = "bronze", zone = "everwinter", at = Vector3.new(-528, 0, -276), hint = "Deep in the Crystal Garden, where the ferns curl." },
	{ id = "w_skywatch", tier = "bronze", zone = "everwinter", at = Vector3.new(-540, 0, -352), hint = "Someone watched the sky from a high terrace." },
	{ id = "w_echo", tier = "gilded", zone = "everwinter", at = Vector3.new(-474, 0, -199), cave = "echo_cavern", relic = "frozen_hourglass", hint = "The eastern ice wall sounds hollow." },
	{ id = "w_hearths", tier = "starlit", zone = "everwinter", at = Vector3.new(-650, 0, -212), requires = { rite = "cold_hearths" }, hint = "Frozen into the heart of the lake. Wake the three cold hearths." },
	-- ===== Ember Reach =====
	{ id = "e_ash_forest", tier = "mossy", zone = "ember", at = Vector3.new(498, 0, 122), hint = "Between the ash trees." },
	{ id = "e_cinder_flats", tier = "mossy", zone = "ember", at = Vector3.new(542, 0, -112), hint = "On the cinder flats." },
	{ id = "e_terraces", tier = "mossy", zone = "ember", at = Vector3.new(722, 0, 124), hint = "On the highest basalt terrace." },
	{ id = "e_forge", tier = "mossy", zone = "ember", at = Vector3.new(516, 0, -232), hint = "By the abandoned forge." },
	{ id = "e_lava_island", tier = "bronze", zone = "ember", at = Vector3.new(642, 0, 40), hint = "On an island in the lava fields." },
	{ id = "e_geyser_ledge", tier = "bronze", zone = "ember", at = Vector3.new(686, 0, -272), hint = "Where the geysers roar on the Obsidian Shelf." },
	{ id = "e_kiln_outer", tier = "bronze", zone = "ember", at = Vector3.new(522, 0, 272), hint = "Outside the fire ring of Kiln Crown." },
	{ id = "e_lava_tube", tier = "gilded", zone = "ember", at = Vector3.new(538, 0, -340), cave = "lava_tube", relic = "obsidian_feather", hint = "Deep in a cooled lava tube." },
	{ id = "e_veiled_caldera", tier = "gilded", zone = "ember", at = Vector3.new(735, 0, -150), veiled = true, requires = { lens = true }, hint = "The caldera ledge hides more than crystals." },
	{ id = "e_spire", tier = "starlit", zone = "ember", at = Vector3.new(652, 40.5, -246), relic = "phoenix_pebble", hint = "Atop the Ember Spire. Ride the geyser." },
}

local SECRETS: { SecretDef } = {
	-- Mossmeadow
	{ id = "s_grotto", zone = "mossmeadow", displayName = "Mossy Grotto", at = Vector3.new(-452, 0, -44), cave = "mossy_grotto", radius = 14, sparks = 80, lore = "The stream is born in the dark, under glowing moss." },
	{ id = "s_bluffs", zone = "mossmeadow", displayName = "Skyward Cairn", at = Vector3.new(318, 0, -312), radius = 18, sparks = 70, lore = "Rangers stacked these stones to watch the whole meadow." },
	{ id = "s_cove", zone = "mossmeadow", displayName = "Sunset Cove", at = Vector3.new(-45, 0, 460), radius = 30, sparks = 80, lore = "A beach nobody told you about." },
	{ id = "s_wreck", zone = "mossmeadow", displayName = "Wreck of the Puddlejumper", at = Vector3.new(-84, 0, 476), radius = 10, sparks = 40, lore = "Its captain swore Puddlepuffs could row." },
	{ id = "s_bramble", zone = "mossmeadow", displayName = "Bramble Hollow", at = Vector3.new(-312, 0, -190), radius = 24, sparks = 50, lore = "Something big snores among the thorns." },
	{ id = "s_fairy_ring", zone = "mossmeadow", displayName = "Fairy Ring", at = Vector3.new(378, 0, -118), radius = 8, sparks = 60, lore = "A perfect circle of mushrooms. Stand inside and make a wish." },
	-- Gloomwood
	{ id = "s_bog", zone = "gloomwood", displayName = "Whisperbog", at = Vector3.new(-256, 0, -580), radius = 40, sparks = 90, lore = "The fog here repeats everything you say, a little later." },
	{ id = "s_root_den", zone = "gloomwood", displayName = "Root Den", at = Vector3.new(-128, 0, -700), cave = "root_den", radius = 10, sparks = 80, lore = "The Elder Tree keeps its secrets underground." },
	{ id = "s_hollow", zone = "gloomwood", displayName = "Lantern Hollow", at = Vector3.new(0, 0, -784), radius = 34, sparks = 90, lore = "Every stone here once held a lantern." },
	{ id = "s_shrine", zone = "gloomwood", displayName = "Sunken Shrine", at = Vector3.new(-300, 0, -664), radius = 10, sparks = 70, lore = "Half swallowed by the bog, still glowing." },
	{ id = "s_crystal_heart", zone = "gloomwood", displayName = "Crystal Heart", at = Vector3.new(135, 0, -700), radius = 7, sparks = 60, lore = "The crystals hum the same note as the Moonpool." },
	-- Frostveil
	{ id = "s_glassmere", zone = "frostveil", displayName = "Glassmere", at = Vector3.new(-635, 0, 225), radius = 30, sparks = 80, lore = "The lake froze so clear you can see fish napping." },
	{ id = "s_springs", zone = "frostveil", displayName = "Steamwell Springs", at = Vector3.new(-535, 0, 300), radius = 20, sparks = 70, lore = "Warm water in the coldest valley. Brrbbles love it." },
	{ id = "s_peak", zone = "frostveil", displayName = "Polar Peak", at = Vector3.new(-745, 0, 62), radius = 8, sparks = 110, lore = "On a clear night the aurora touches the summit." },
	-- Everwinter
	{ id = "s_giant", zone = "everwinter", displayName = "Giant's Rest", at = Vector3.new(-748, 0, -150), radius = 20, sparks = 140, lore = "It lay down to wait for spring. Moss grew, then snow, then stories." },
	{ id = "s_garden", zone = "everwinter", displayName = "Crystal Garden", at = Vector3.new(-556, 0, -248), radius = 20, sparks = 130, lore = "Every fern here grew in a single night." },
	{ id = "s_skywatch", zone = "everwinter", displayName = "Skywatch Terrace", at = Vector3.new(-546, 0, -346), radius = 14, sparks = 160, lore = "The telescope still points at a star that has since moved into the valley." },
	{ id = "s_echo", zone = "everwinter", displayName = "Echo Cavern", at = Vector3.new(-478, 0, -196), cave = "echo_cavern", radius = 12, sparks = 150, lore = "Say hello. It will answer in spring." },
	-- Ember Reach
	{ id = "s_shelf", zone = "ember", displayName = "Obsidian Shelf", at = Vector3.new(595, 0, -245), radius = 40, sparks = 90, lore = "Glass fields, still warm underfoot." },
	{ id = "s_lava_tube", zone = "ember", displayName = "Lava Tube", at = Vector3.new(540, 0, -336), cave = "lava_tube", radius = 12, sparks = 90, lore = "Lava once ran here. Now only crystals glow." },
	{ id = "s_kiln", zone = "ember", displayName = "Kiln Crown", at = Vector3.new(600, 0, 248), radius = 34, sparks = 100, lore = "The ground is hot enough to bake clay." },
	{ id = "s_spire", zone = "ember", displayName = "Ember Spire", at = Vector3.new(652, 40, -246), radius = 7, sparks = 120, lore = "From up here you can see all three lands." },
	{ id = "s_forge", zone = "ember", displayName = "Old Forge", at = Vector3.new(516, 0, -238), radius = 14, sparks = 50, lore = "Someone built vacuums here, long ago." },
}

local RELICS: { RelicDef } = {
	{ id = "sunstone_acorn", zone = "mossmeadow", displayName = "Sunstone Acorn", color = Color3.fromHex("FFC94A"), description = "Warm as noon even in the dark grotto." },
	{ id = "ranger_spyglass", zone = "mossmeadow", displayName = "Ranger's Spyglass", color = Color3.fromHex("C08A4E"), description = "Its lens still shows the old signal fires." },
	{ id = "thistle_crown", zone = "mossmeadow", displayName = "Thistle Crown", color = Color3.fromHex("9CCB5A"), description = "Shed by Old Thistlehide. Surprisingly soft." },
	{ id = "moonlit_bell", zone = "gloomwood", displayName = "Moonlit Bell", color = Color3.fromHex("BFD7FF"), description = "Rings by itself when the Moonpool is still." },
	{ id = "bog_lantern", zone = "gloomwood", displayName = "Bog Lantern", color = Color3.fromHex("9FFFD0"), description = "A lantern that only lights in fog." },
	{ id = "matriarch_veil", zone = "gloomwood", displayName = "Matriarch's Veil", color = Color3.fromHex("FFD58A"), description = "A thread of the Lantern Matriarch's glow." },
	{ id = "aurora_bell", zone = "frostveil", displayName = "Aurora Bell", color = Color3.fromHex("8FFFD6"), description = "Rings in colours instead of notes." },
	{ id = "frozen_hourglass", zone = "everwinter", bonus = true, displayName = "Frozen Hourglass", color = Color3.fromHex("A8ECFF"), description = "The sand stopped at the moment the long night began." },
	{ id = "winter_crown", zone = "everwinter", bonus = true, displayName = "Winter Crown", color = Color3.fromHex("DFF8FF"), description = "A tine from Hoarhorn's crown. It hums when snow is near." },
	{ id = "obsidian_feather", zone = "ember", displayName = "Obsidian Feather", color = Color3.fromHex("3E3550"), description = "Glass, yet light as a real feather." },
	{ id = "kiln_key", zone = "ember", displayName = "Kiln Key", color = Color3.fromHex("FF8A3D"), description = "Slagback swallowed it. It opens the Kiln Seals." },
	{ id = "phoenix_pebble", zone = "ember", displayName = "Phoenix Pebble", color = Color3.fromHex("FF5A2A"), description = "Hatches into nothing. Glows forever." },
}

local RITES: { RiteDef } = {
	{
		id = "signal_fires",
		zone = "mossmeadow",
		displayName = "Ranger's Signal",
		kind = "any",
		steps = {
			{ id = "fire_grotto", at = Vector3.new(-446, 0, -38), cave = "mossy_grotto", label = "Light the signal fire" },
			{ id = "fire_bluffs", at = Vector3.new(312, 0, -306), label = "Light the signal fire" },
			{ id = "fire_cove", at = Vector3.new(-20, 0, 452), label = "Light the signal fire" },
		},
		done = "All signal fires burn! The Starlit Coffer at Sunset Cove is unsealed.",
	},
	{
		id = "echo_stones",
		zone = "gloomwood",
		displayName = "Echo Stones",
		kind = "ordered",
		timeLimit = 60,
		steps = {
			{ id = "echo_1", at = Vector3.new(-226, 0, -506), label = "Ring the stone", marks = 1 },
			{ id = "echo_2", at = Vector3.new(-312, 0, -560), label = "Ring the stone", marks = 2 },
			{ id = "echo_3", at = Vector3.new(-236, 0, -650), label = "Ring the stone", marks = 3 },
			{ id = "echo_4", at = Vector3.new(-282, 0, -610), label = "Ring the stone", marks = 4 },
		},
		done = "The bog answers your song. The Starlit Coffer is unsealed.",
	},
	{
		id = "cold_hearths",
		zone = "everwinter",
		displayName = "Cold Hearths",
		kind = "any",
		steps = {
			{ id = "hearth_pines", at = Vector3.new(-590, 0, -108), label = "Wake the hearth" },
			{ id = "hearth_giant", at = Vector3.new(-734, 0, -176), label = "Wake the hearth" },
			{ id = "hearth_sky", at = Vector3.new(-560, 0, -334), label = "Wake the hearth" },
		},
		done = "Three hearths burn! The ice over the Starlit Coffer on Starglass Lake lets go.",
	},
	{
		id = "kiln_seals",
		zone = "ember",
		displayName = "Kiln Seals",
		kind = "any",
		requires = { relic = "kiln_key" },
		steps = {
			{ id = "seal_forge", at = Vector3.new(526, 0, -246), label = "Unlock the seal" },
			{ id = "seal_tube", at = Vector3.new(546, 0, -332), cave = "lava_tube", label = "Unlock the seal" },
			{ id = "seal_terrace", at = Vector3.new(708, 0, 96), label = "Unlock the seal" },
		},
		done = "The Kiln Seals are open. The path to Kilnmother awaits north.",
	},
}

local chestsById: { [string]: ChestDef } = {}
for _, def in CHESTS do
	chestsById[def.id] = table.freeze(def)
end
local secretsById: { [string]: SecretDef } = {}
for _, def in SECRETS do
	secretsById[def.id] = table.freeze(def)
end
local relicsById: { [string]: RelicDef } = {}
for _, def in RELICS do
	relicsById[def.id] = table.freeze(def)
end
local ritesById: { [string]: RiteDef } = {}
for _, def in RITES do
	ritesById[def.id] = table.freeze(def)
end

return table.freeze({
	TIERS = table.freeze(TIERS),
	CHESTS = table.freeze(CHESTS),
	SECRETS = table.freeze(SECRETS),
	RELICS = table.freeze(RELICS),
	RITES = table.freeze(RITES),
	chests = table.freeze(chestsById),
	secrets = table.freeze(secretsById),
	relics = table.freeze(relicsById),
	rites = table.freeze(ritesById),
	ZONE_ORDER = { "mossmeadow", "gloomwood", "frostveil", "everwinter", "ember" },
	-- Все реликвии зоны → бонус; все 9 → эксклюзивный скин.
	ZONE_RELIC_BONUS = 750,
	ALL_RELICS_SKIN = "cartographer",
	OPEN_DISTANCE = 12, -- сервер: игрок должен стоять рядом
})
