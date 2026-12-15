--!strict
--[[
	Погода (чистая логика и конфиг; сервер — WeatherService, клиент — WeatherController).
	Погодные регионы: meadow (хаб, участки ранчо, Mossmeadow), gloomwood, ember, frostveil, everwinter.
	У каждого — набор состояний с весом выбора и длительностью; «ясно» возвращается между событиями.

	Влияние на игру (сервер):
	  produceMult — множитель производства ресурсов на ранчо (в регионе meadow);
	  rareMult    — множитель веса появления Rare+ видов (чем реже, тем сильнее: Rare ×m^0.5, Epic ×m^0.75, Legendary/Mythic ×m);
	  rainbowMult — множитель шанса варианта Rainbow у новых диких (после дождя — радуга).
	Вид (клиент): частицы, плотность тумана, оттенок, звук — WeatherController.
]]

export type WeatherDef = {
	id: string,
	displayName: string,
	region: string,
	weight: number,
	duration: { number }, -- {min, max}, секунды
	produceMult: number,
	rareMult: number,
	rainbowMult: number,
	description: string, -- для уведомления игроку
	next: string?, -- принудительное следующее состояние (дождь → радуга)
}

local Weather = {}

Weather.REGIONS = { "meadow", "gloomwood", "ember", "frostveil", "everwinter" }

local list: { WeatherDef } = {
	-- Луг и ранчо
	{ id = "clear", region = "meadow", displayName = "Clear", weight = 5, duration = { 240, 420 }, produceMult = 1, rareMult = 1, rainbowMult = 1, description = "" },
	{ id = "rain", region = "meadow", displayName = "Rain", weight = 3, duration = { 150, 240 }, produceMult = 1.25, rareMult = 1, rainbowMult = 1, description = "Rain! Ranch Mellows produce +25%.", next = "rainbow" },
	{ id = "rainbow", region = "meadow", displayName = "Rainbow", weight = 0, duration = { 75, 105 }, produceMult = 1.1, rareMult = 1.5, rainbowMult = 6, description = "A rainbow! Rainbow Mellows appear much more often." },
	{ id = "breeze", region = "meadow", displayName = "Petal Breeze", weight = 2, duration = { 120, 180 }, produceMult = 1, rareMult = 1.6, rainbowMult = 1, description = "Petal Breeze: rarer Mellows wander out." },
	-- Gloomwood
	{ id = "clear", region = "gloomwood", displayName = "Calm", weight = 4, duration = { 240, 420 }, produceMult = 1, rareMult = 1, rainbowMult = 1, description = "" },
	{ id = "fog", region = "gloomwood", displayName = "Deep Fog", weight = 3, duration = { 150, 240 }, produceMult = 1, rareMult = 2, rainbowMult = 1, description = "Deep Fog in Gloomwood: shy rare Mellows come out." },
	{ id = "spores", region = "gloomwood", displayName = "Spore Bloom", weight = 2, duration = { 120, 180 }, produceMult = 1, rareMult = 1.4, rainbowMult = 2, description = "Spore Bloom: glowing spores fill the air." },
	-- Ember Reach
	{ id = "clear", region = "ember", displayName = "Calm", weight = 4, duration = { 240, 420 }, produceMult = 1, rareMult = 1, rainbowMult = 1, description = "" },
	{ id = "ashfall", region = "ember", displayName = "Ashfall", weight = 3, duration = { 150, 240 }, produceMult = 1, rareMult = 1.6, rainbowMult = 1, description = "Ashfall over Ember Reach." },
	{ id = "emberstorm", region = "ember", displayName = "Ember Storm", weight = 1, duration = { 90, 150 }, produceMult = 1, rareMult = 2.5, rainbowMult = 1, description = "Ember Storm! The rarest fire Mellows are stirring." },
	-- Frostveil (PROMPT 05)
	{ id = "clear", region = "frostveil", displayName = "Crisp", weight = 4, duration = { 240, 420 }, produceMult = 1, rareMult = 1, rainbowMult = 1, description = "" },
	{ id = "snowfall", region = "frostveil", displayName = "Snowfall", weight = 3, duration = { 150, 240 }, produceMult = 1, rareMult = 1.5, rainbowMult = 1, description = "Snowfall in Frostveil: fluffy Mellows come out to play." },
	{ id = "aurora", region = "frostveil", displayName = "Aurora", weight = 1, duration = { 90, 150 }, produceMult = 1, rareMult = 2.5, rainbowMult = 3, description = "Aurora over Frostveil! The rarest frost Mellows glow." },
	-- Everwinter (PROMPT 09)
	{ id = "clear", region = "everwinter", displayName = "Polar Night", weight = 4, duration = { 240, 420 }, produceMult = 1, rareMult = 1, rainbowMult = 1, description = "" },
	{ id = "snowfall", region = "everwinter", displayName = "Soft Snow", weight = 3, duration = { 120, 200 }, produceMult = 1, rareMult = 1.3, rainbowMult = 1, description = "Soft snow in Everwinter. Listen: even your steps go quiet." },
	{ id = "blizzard", region = "everwinter", displayName = "Blizzard", weight = 2, duration = { 80, 130 }, produceMult = 1, rareMult = 2, rainbowMult = 1, description = "A blizzard rolls in! Shy rare Mellows use the cover." },
	{ id = "starfall", region = "everwinter", displayName = "Starfall", weight = 1, duration = { 80, 120 }, produceMult = 1, rareMult = 2.8, rainbowMult = 3, description = "Starfall! Wishmallows wake up for this." },
}

local byRegion: { [string]: { [string]: WeatherDef } } = {}
for _, def in list do
	byRegion[def.region] = byRegion[def.region] or {}
	byRegion[def.region][def.id] = table.freeze(def)
end
Weather.list = list
Weather.byRegion = byRegion

-- Регион погоды по зоне (Config/Zones id или клиентское имя зоны AmbienceController).
local ZONE_REGION: { [string]: string } = {
	hub = "meadow",
	plots = "meadow",
	meadow = "meadow",
	mossmeadow = "meadow",
	gloomwood = "gloomwood",
	ember = "ember",
	frostveil = "frostveil",
	everwinter = "everwinter",
}
function Weather.regionOf(zoneId: string?): string
	return ZONE_REGION[zoneId or ""] or "meadow"
end

function Weather.get(region: string, id: string?): WeatherDef
	local defs = byRegion[region] or byRegion.meadow
	return defs[id or "clear"] or defs.clear
end

-- Следующее состояние: после события — либо принудительное (next), либо «ясно»; после «ясно» — случайное событие по весу.
-- r — случайное число [0, 1).
function Weather.nextState(region: string, currentId: string, r: number): string
	local current = Weather.get(region, currentId)
	if current.next then
		return current.next
	end
	if currentId ~= "clear" then
		return "clear"
	end
	local total = 0
	for _, def in list do
		if def.region == region and def.id ~= "clear" then
			total += def.weight
		end
	end
	if total <= 0 then
		return "clear"
	end
	local x = r * total
	for _, def in list do
		if def.region == region and def.id ~= "clear" and def.weight > 0 then
			x -= def.weight
			if x < 0 then
				return def.id
			end
		end
	end
	return "clear"
end

function Weather.duration(region: string, id: string, r: number): number
	local def = Weather.get(region, id)
	return def.duration[1] + (def.duration[2] - def.duration[1]) * r
end

-- Множитель веса появления для редкости (order 1..6) при данном rareMult.
function Weather.rarityBoost(order: number, rareMult: number): number
	if rareMult == 1 or order < 3 then
		return 1
	end
	local power = if order == 3 then 0.5 elseif order == 4 then 0.75 else 1
	return rareMult ^ power
end

return Weather
