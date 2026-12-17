--!strict
--[[
	Новости (окно News). Добавить новость — новая запись сверху с бо́льшим id; интерфейс не меняется.
	banner — что показать вместо картинки: { kind = "creature", id } | { kind = "vacuum", id, skin } | { kind = "color", color }.
	Пока нет онлайн-ленты, записи хранятся здесь (локально).
]]

export type NewsItem = {
	id: number,
	date: string, -- "YYYY-MM-DD"
	category: string, -- "Update" | "Creatures" | "Event" | "Tips"
	title: string,
	summary: string,
	body: string,
	banner: { kind: string, id: string?, skin: string?, color: Color3? },
}

local News: { NewsItem } = {
	{
		id = 9,
		date = "2026-12-17",
		category = "Update",
		title = "A freer camera",
		summary = "Right mouse turns the camera, the wheel zooms, jumps feel right again.",
		body = "On a computer the mouse is free now. Point at a Mellow and hold the left button to catch it.\n\nHold the right button to turn the camera and use the wheel to zoom. Pick slots with the keys 1 to 8, release with G.\n\nPrefer the old view over the shoulder? Press Ctrl.\n\nJumps are back to normal. To glide with the Puffer Pack, press jump a second time in the air and hold it.",
		banner = { kind = "creature", id = "hopskip" },
	},
	{
		id = 8,
		date = "2026-12-17",
		category = "Update",
		title = "A compass, codes and a better tour",
		summary = "Find your way, redeem codes and see every capsule chance.",
		body = "There is a compass at the top of the screen now. It shows your goal, your ranch, the Market, the gates and the guardians nearby. Look at a mark to see how far it is.\n\nCodes live in the main menu. Try WELCOME to begin with.\n\nButton moved his tour to the top of the screen and learned to talk about Goals.\n\nPlaying on a phone? The action buttons have pictures now.\n\nOpen Details on the Skin Capsule to see the exact chance of every skin.",
		banner = { kind = "creature", id = "mossbun" },
	},
	{
		id = 7,
		date = "2026-12-16",
		category = "Update",
		title = "Everwinter: a valley that opens after a Rebirth",
		summary = "Six new Mellows, Hoarhorn, eleven backpacks and a guide named Button.",
		body = "Rebirth once and the frozen gate in Frostveil lets you through. The sun never comes up in Everwinter. Walk across Starglass Lake, look for the cave in the eastern wall, and hold Drain on a block of ice to free whatever sleeps inside.\n\nHoarhorn waits on the Winter Throne. He hides in the snow, and only one mound is breathing.\n\nYour Mellows now ride in a backpack everyone can see: a picnic basket, a fishbowl, a snail shell... Find them in Collection, Backpacks. Looks only, the bag size stays the same.\n\nNew here? Button will show you around. You can replay the tour from Settings.",
		banner = { kind = "creature", id = "frostfawn" },
	},
	{
		id = 6,
		date = "2026-12-16",
		category = "Update",
		title = "Goals, smarter corrals and vacuum skins with character",
		summary = "A journey of 25 goals, achievements, Auto-Collectors and a new look for every skin.",
		body = "Open Goals to follow your Journey: 25 steps from your very first Mellow to Kilnmother, each with a reward. Achievements keep counting forever and pay out in Sparks and skin capsules.\n\nEvery corral now has a Manage sign. See who gets along, why the mood drops, and send a Mellow back to your bag. The new Auto-Collector gathers drops for you. With a stocked Auto-Feeder your ranch even works while you are away.\n\nEvery vacuum skin got its own parts: crowns, lanterns, coral, wings, a tiny volcano...\n\nRebirth now keeps your relics, chests, boss wins, materials and daily streak.",
		banner = { kind = "vacuum", id = "nova", skin = "royal_gilt" },
	},
	{
		id = 5,
		date = "2026-12-10",
		category = "Update",
		title = "Frostveil: a snowy valley opens in the west",
		summary = "A new land, 10 new Mellows, painted menus and a fresh Market.",
		body = "Past the western pass lies Frostveil: drift fields, a pine wood, the frozen Glassmere, warm Steamwell Springs and the Aurora Ridge. Seven Mellows live there, each in its own spot — from fluffy Drifflets to Polaris, asleep on top of Polar Peak.\n\nThe older lands got new neighbours too: lucky Cloverkins in Mossmeadow, candle-lit Lumiwicks in Gloomwood and hiccuping Geyserlings in Ember Reach.\n\nBuy the Frostveil Pass in the Market after you open Gloomwood. Watch for Snowfall and the rare Aurora weather!",
		banner = { kind = "creature", id = "polaris" },
	},
	{
		id = 4,
		date = "2026-12-09",
		category = "Update",
		title = "Gloomwood & Ember Reach come alive",
		summary = "13 new Mellows, hidden habitats and a Mythic in each land.",
		body = "Gloomwood now hosts eight species: from sleepy Duskmotes on the forest floor to the shy Veilshade that rises from the Moonpool at night. Somewhere behind a wall of crystals sleeps Aurelith, the living geode.\n\nEmber Reach has its own ecosystem too: Cinderpups on the flats, Ashlings in the ash forest, Magmallows by the lava pools and Scorchwings gliding around the volcano. Look behind the volcano for the Caldera Ledge.\n\nEach Mellow lives in its own habitat — check the Mellowdex to see where.",
		banner = { kind = "creature", id = "aurelith" },
	},
	{
		id = 3,
		date = "2026-12-09",
		category = "Update",
		title = "Vacuums are here",
		summary = "Seven vacuum models replace the wand. Stronger models catch tougher Mellows.",
		body = "Every model has its own power, tank size, suction speed and range. Jumpy and fast Mellows need a stronger vacuum: the Aether Relic catches everything in Mossmeadow and opens the way to Gloomwood.\n\nThe aim locks onto the closest Mellow you can actually catch. Red outline means it is too strong for your vacuum.",
		banner = { kind = "vacuum", id = "aether", skin = "golden_relic" },
	},
	{
		id = 2,
		date = "2026-12-09",
		category = "Event",
		title = "Skin Capsules",
		summary = "19 vacuum skins from Common to Mythic. Duplicates give Sparks back.",
		body = "Open capsules in the Shop to unlock skins. Any skin fits any vacuum. Browse your Skin Collection to compare looks on every model before equipping.",
		banner = { kind = "vacuum", id = "singularity", skin = "cosmic_void" },
	},
	{
		id = 1,
		date = "2026-12-08",
		category = "Tips",
		title = "Moods of a Mellow",
		summary = "Watch the little icons: scared, curious, hungry, happy, sleepy.",
		body = "Mellows react to you and to their surroundings. Hungry ones droop and look for food, fed ones get happy and drop resources, and at night most of them fall asleep. Sneak up quietly — a scared Mellow runs away.",
		banner = { kind = "creature", id = "mossbun" },
	},
}

return News
