--!strict
-- Погода: цикл состояний, длительности, влияние на редкость и варианты.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weather = require(ReplicatedStorage.Shared.Logic.Weather)
local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local Rarity = require(ReplicatedStorage.Shared.Config.Rarity)

return function(t)
	for _, region in Weather.REGIONS do
		t.check(`{region} has clear`, Weather.byRegion[region] and Weather.byRegion[region].clear ~= nil)
		t.check(`{region} clear is neutral`, Weather.get(region, "clear").produceMult == 1 and Weather.get(region, "clear").rareMult == 1)
		t.check(`{region} event after clear`, Weather.nextState(region, "clear", 0) ~= "clear")
	end
	for _, def in Weather.list do
		t.check(`{def.region}/{def.id} duration ok`, def.duration[1] > 0 and def.duration[2] >= def.duration[1])
		t.check(`{def.region}/{def.id} mults >= 1`, def.produceMult >= 1 and def.rareMult >= 1 and def.rainbowMult >= 1)
		if def.next then
			t.check(`{def.region}/{def.id} next exists`, Weather.byRegion[def.region][def.next] ~= nil)
		end
		if def.id ~= "clear" and def.next == nil then
			t.check(`{def.region}/{def.id} returns to clear`, Weather.nextState(def.region, def.id, 0.5) == "clear")
		end
	end
	t.check("rain is followed by rainbow", Weather.nextState("meadow", "rain", 0.9) == "rainbow")
	t.check("rainbow never rolled directly", Weather.nextState("meadow", "clear", 0.999) ~= "rainbow")
	t.check("unknown id falls back to clear", Weather.get("meadow", "nope").id == "clear")
	t.check("zone mapping", Weather.regionOf("hub") == "meadow" and Weather.regionOf("gloomwood") == "gloomwood" and Weather.regionOf(nil) == "meadow")
	t.check("duration in range", Weather.duration("meadow", "rain", 0) == 150 and Weather.duration("meadow", "rain", 1) == 240)

	t.check("boost: common unchanged", Weather.rarityBoost(1, 2) == 1)
	t.check("boost: grows with rarity", Weather.rarityBoost(3, 2) < Weather.rarityBoost(4, 2) and Weather.rarityBoost(4, 2) < Weather.rarityBoost(5, 2))
	t.check("boost: neutral at 1", Weather.rarityBoost(6, 1) == 1)

	-- Rarity.pick с бустом: доля редкого растёт, без буста — как раньше.
	local function share(boost)
		local hits = 0
		for i = 0, 999 do
			if Rarity.pick({ "a", "b" }, function(id)
				return if id == "a" then "Common" else "Epic"
			end, i / 1000, boost) == "b" then
				hits += 1
			end
		end
		return hits
	end
	local plain, boosted = share(nil), share(function(order)
		return Weather.rarityBoost(order, 2.5)
	end)
	t.check("weather boosts rare share", boosted > plain, `{plain} -> {boosted}`)

	-- Радуга: шанс варианта Rainbow растёт с множителем.
	local base = Variants.defs.rainbow.chance
	t.check("rainbowMult raises Rainbow chance", Variants.roll(base * 3, 6) == "rainbow" and Variants.roll(base * 3) ~= "rainbow")
end
