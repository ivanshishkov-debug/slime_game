--!strict
--[[
	Новые участки мира (PROMPT 03, SlimeWorld/03_WORLD/WORLD_EXPANSION.md).
	Общие для генератора карты (MapService), сундуков/секретов (Exploration), боссов и агрессивных слаймов.

	rect     — игровой прямоугольник участка {minX, maxX, minZ, maxZ} (между ним и основной зоной — горы);
	corridor — узкий проход к нему (иногда скрыт листвой/лианами);
	floor    — ровный пол на этой высоте (nil — обычный рельеф);
	cave     — пещера в толще горы: туннель по точкам и зал (Terrain вырезается после записи).
]]

export type Cave = { path: { Vector3 }, tunnelRadius: number, hall: Vector3, hallRadius: number }
export type Area = {
	id: string,
	zone: string,
	displayName: string,
	rect: { number }?,
	corridor: { number }?,
	center: Vector3,
	radius: number,
	floor: number?,
	cave: Cave?,
	description: string,
}

local areas: { [string]: Area } = {
	-- ===== Mossmeadow =====
	sunset_cove = {
		id = "sunset_cove",
		zone = "mossmeadow",
		displayName = "Sunset Cove",
		rect = { -150, 60, 428, 548 }, -- на юге пляж уходит в море (стенка на z = 548)
		corridor = { -62, -48, 392, 434 }, -- щель в южных скалах за кустами
		center = Vector3.new(-45, 0, 452),
		radius = 80,
		description = "A hidden beach behind the southern cliffs: tide pools, a wrecked skiff and a sea cave.",
	},
	windy_bluffs = {
		id = "windy_bluffs",
		zone = "mossmeadow",
		displayName = "Windy Bluffs",
		center = Vector3.new(318, 0, -312),
		radius = 44,
		description = "A tall mesa in the north-east. Its south-west face is cut into climbable ledges.",
	},
	bramble_hollow = {
		id = "bramble_hollow",
		zone = "mossmeadow",
		displayName = "Bramble Hollow",
		center = Vector3.new(-312, 0, -190),
		radius = 36,
		description = "A sunken thorn clearing. Old Thistlehide sleeps here.",
	},
	mossy_grotto = {
		id = "mossy_grotto",
		zone = "mossmeadow",
		displayName = "Mossy Grotto",
		center = Vector3.new(-452, 0, -44),
		radius = 15,
		cave = {
			path = { Vector3.new(-400, 1, -40), Vector3.new(-420, 2, -42), Vector3.new(-438, 3, -44) },
			tunnelRadius = 7,
			hall = Vector3.new(-452, 6, -44),
			hallRadius = 14,
		},
		description = "A glowing cave behind the waterfall where the stream is born.",
	},
	-- ===== Gloomwood =====
	whisperbog = {
		id = "whisperbog",
		zone = "gloomwood",
		displayName = "Whisperbog",
		rect = { -330, -182, -690, -470 },
		corridor = { -194, -150, -567, -553 }, -- за завесой лиан у западного склона
		center = Vector3.new(-256, 0, -580),
		radius = 90,
		description = "A misty marsh west of Gloomwood. Bog lights, echo stones and the toad-slime Mirebell.",
	},
	matriarch_hollow = {
		id = "matriarch_hollow",
		zone = "gloomwood",
		displayName = "Lantern Hollow",
		rect = { -72, 72, -822, -744 },
		corridor = { -9, 9, -750, -712 },
		center = Vector3.new(0, 0, -784),
		radius = 64,
		floor = 2,
		description = "A ring of old stones north of Gloomwood. The Lantern Matriarch answers the altar here.",
	},
	root_den = {
		id = "root_den",
		zone = "gloomwood",
		displayName = "Root Den",
		center = Vector3.new(-128, 0, -700),
		radius = 12,
		cave = {
			path = { Vector3.new(-104, 2, -660), Vector3.new(-112, -3, -676), Vector3.new(-120, -7, -690) },
			tunnelRadius = 6,
			hall = Vector3.new(-128, -8, -700),
			hallRadius = 11,
		},
		description = "A burrow under the Elder Roots.",
	},
	-- ===== Everwinter (PROMPT 09) =====
	everwinter_vale = {
		id = "everwinter_vale",
		zone = "everwinter",
		displayName = "Everwinter",
		rect = { -800, -500, -398, -70 },
		corridor = { -660, -632, -80, -14 }, -- ущелье из Frostveil; ворота на z = -10
		center = Vector3.new(-650, 0, -235),
		radius = 150,
		description = "A valley where night never ended. The aurora is close enough to hum.",
	},
	winter_throne = {
		id = "winter_throne",
		zone = "everwinter",
		displayName = "The Winter Throne",
		center = Vector3.new(-724, 0, -320),
		radius = 40,
		description = "A frozen amphitheatre under the aurora. Hoarhorn wakes when someone rings the ice.",
	},
	echo_cavern = {
		id = "echo_cavern",
		zone = "everwinter",
		displayName = "Echo Cavern",
		center = Vector3.new(-478, 0, -196),
		radius = 14,
		cave = {
			path = { Vector3.new(-510, 4, -190), Vector3.new(-499, 4, -192), Vector3.new(-489, 5, -194) },
			tunnelRadius = 7,
			hall = Vector3.new(-478, 7, -196),
			hallRadius = 13,
		},
		description = "Blue ice that remembers voices. Someone lived here once.",
	},
	-- ===== Ember Reach =====
	obsidian_shelf = {
		id = "obsidian_shelf",
		zone = "ember",
		displayName = "Obsidian Shelf",
		rect = { 470, 720, -292, -198 },
		corridor = { 600, 616, -206, -150 }, -- под обсидиановой аркой
		center = Vector3.new(595, 0, -245),
		radius = 110,
		description = "Glassy black flats with steam geysers. Slagback guards the old forge.",
	},
	kiln_crown = {
		id = "kiln_crown",
		zone = "ember",
		displayName = "Kiln Crown",
		rect = { 500, 700, 198, 292 },
		corridor = { 588, 604, 150, 206 },
		center = Vector3.new(600, 0, 248),
		radius = 80,
		floor = 4,
		description = "A molten plateau ringed by lava. Three Kiln Seals bar the way to Kilnmother.",
	},
	lava_tube = {
		id = "lava_tube",
		zone = "ember",
		displayName = "Lava Tube",
		center = Vector3.new(540, 0, -336),
		radius = 13,
		cave = {
			path = { Vector3.new(552, 6, -290), Vector3.new(548, 7, -306), Vector3.new(544, 8, -322) },
			tunnelRadius = 7,
			hall = Vector3.new(540, 9, -336),
			hallRadius = 13,
		},
		description = "A cooled lava tube under the northern ridge, lit by sun crystals.",
	},
}

local list: { Area } = {}
for _, area in areas do
	table.insert(list, area)
end
table.sort(list, function(a, b)
	return a.id < b.id
end)

-- Участок по точке (для подсказок «вы нашли…»): ближайший, в радиусе которого точка.
local function areaAt(point: Vector3): Area?
	for _, area in list do
		local flat = Vector3.new(point.X - area.center.X, 0, point.Z - area.center.Z)
		if flat.Magnitude <= area.radius then
			return area
		end
	end
	return nil
end

return table.freeze({
	byId = table.freeze(areas),
	list = table.freeze(list),
	areaAt = areaAt,
})
