--!strict
-- Игровые зоны и бюджеты спавна. SlimeWorld/02_GAMEPLAY/WORLD.md.

local Types = require(script.Parent.Parent.Types)

local Zones: { [string]: Types.ZoneDef } = {
	hub = { id = "hub", displayName = "Lantern Landing", creatureBudget = 0, foodBudget = 0, foods = {} },
	plots = { id = "plots", displayName = "Ranch Plots", creatureBudget = 0, foodBudget = 0, foods = {} },
	mossmeadow = {
		id = "mossmeadow",
		displayName = "Mossmeadow",
		resistCap = 5, -- 5-й пылесос (Aether Relic) ловит всех на лугу
		creatureBudget = 45, -- 13 видов (PROMPT 05: + Cloverkin)
		foodBudget = 40,
		foods = { "rootbulb", "sunberry", "glowmite" },
	},
	gloomwood = {
		id = "gloomwood",
		displayName = "Gloomwood",
		resistCap = 6,
		habitats = {
			glowcap_grove = { displayName = "Glowcap Grove", center = Vector3.new(-50, 0, -600), radius = 45 },
			moonpool = { displayName = "Moonpool", center = Vector3.new(70, 0, -520), radius = 32 },
			lantern_glade = { displayName = "Lantern Glade", center = Vector3.new(-95, 0, -465), radius = 30 },
			bramble = { displayName = "Bramble Thicket", center = Vector3.new(95, 0, -650), radius = 35 },
			elder_roots = { displayName = "Elder Roots", center = Vector3.new(-115, 0, -675), radius = 30 },
			crystal_hollow = { displayName = "Crystal Hollow", center = Vector3.new(135, 0, -700), radius = 12 },
		},
		gateUpgrade = "gate_gloomwood",
		creatureBudget = 28, -- 9 видов (PROMPT 05: + Lumiwick)
		foodBudget = 20,
		foods = { "crunchcap", "glowmite" },
	},
	ember = {
		id = "ember",
		displayName = "Ember Reach",
		resistCap = 7,
		habitats = {
			ash_forest = { displayName = "Ash Forest", center = Vector3.new(515, 0, 100), radius = 50 },
			cinder_flats = { displayName = "Cinder Flats", center = Vector3.new(520, 0, -95), radius = 50 },
			lava_fields = { displayName = "Lava Fields", center = Vector3.new(620, 0, 55), radius = 45 },
			terraces = { displayName = "Basalt Terraces", center = Vector3.new(705, 0, 105), radius = 38 },
			volcano_slopes = { displayName = "Volcano Slopes", center = Vector3.new(682, 0, -95), radius = 74, minRadius = 54 },
			caldera_ledge = { displayName = "Caldera Ledge", center = Vector3.new(735, 0, -145), radius = 9 },
		},
		gateUpgrade = "gate_ember",
		creatureBudget = 30, -- 9 видов (PROMPT 05: + Geyserling)
		foodBudget = 22,
		foods = { "cinder_plum", "ashmoth" },
	},
	-- Frostveil (PROMPT 05): снежная долина за западным перевалом. Ровные снежные поля, сосновый бор,
	-- замёрзшее озеро, горячие источники, гребень сияния, ледяные шпили и пик. SlimeWorld/03_WORLD/FROSTVEIL.md.
	frostveil = {
		id = "frostveil",
		displayName = "Frostveil",
		resistCap = 5, -- открывается до Nova Core: хватает Aether Relic
		habitats = {
			snowfield = { displayName = "Drift Fields", center = Vector3.new(-560, 0, 110), radius = 50 },
			pinewood = { displayName = "Whitepine Wood", center = Vector3.new(-705, 0, 115), radius = 48 },
			ice_lake = { displayName = "Glassmere", center = Vector3.new(-635, 0, 225), radius = 36 },
			hot_springs = { displayName = "Steamwell Springs", center = Vector3.new(-535, 0, 300), radius = 28 },
			aurora_ridge = { displayName = "Aurora Ridge", center = Vector3.new(-735, 0, 300), radius = 30 },
			ice_spires = { displayName = "Icicle Spires", center = Vector3.new(-625, 0, 330), radius = 22 },
			frost_peak = { displayName = "Polar Peak", center = Vector3.new(-745, 0, 62), radius = 9 },
		},
		gateUpgrade = "gate_frostveil",
		creatureBudget = 26, -- 7 видов
		foodBudget = 20,
		foods = { "snowroot", "frostberry", "glowmite" },
	},
	-- Everwinter (PROMPT 09): долина полярной ночи за Frostveil, награда за первое перерождение.
	-- Слаймы с resist 1..7: со стартовым пылесосом уже есть кого ловить, а ресурсы дороже обычных.
	everwinter = {
		id = "everwinter",
		displayName = "Everwinter",
		resistCap = 7,
		rebirths = 1,
		habitats = {
			hush_pines = { displayName = "Hush Pines", center = Vector3.new(-572, 0, -132), radius = 44 },
			starglass = { displayName = "Starglass Lake", center = Vector3.new(-650, 0, -212), radius = 36 },
			giants_rest = { displayName = "Giant's Rest", center = Vector3.new(-748, 0, -150), radius = 36 },
			crystal_garden = { displayName = "Crystal Garden", center = Vector3.new(-556, 0, -248), radius = 38 },
			skywatch = { displayName = "Skywatch Terrace", center = Vector3.new(-546, 0, -346), radius = 22 },
			throne_edge = { displayName = "Edge of the Throne", center = Vector3.new(-650, 0, -320), radius = 22 },
		},
		creatureBudget = 28, -- 6 видов
		foodBudget = 22,
		foods = { "snowroot", "frostberry", "glowmite" },
	},
}

return table.freeze(Zones)
