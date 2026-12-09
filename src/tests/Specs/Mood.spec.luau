--!strict
-- Настроение существ и вес появления по редкости.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mood = require(ReplicatedStorage.Shared.Logic.Mood)
local Rarity = require(ReplicatedStorage.Shared.Config.Rarity)
local Species = require(ReplicatedStorage.Shared.Config.Species)

return function(t)
	local base = { now = 10, hungry = false, night = false, nightOnly = false }
	local function with(patch: { [string]: any }): string
		local input = table.clone(base) :: any
		for k, v in patch do
			input[k] = v
		end
		return Mood.pick(input)
	end
	t.check("mood idle", with({}) == "idle")
	t.check("mood scared beats eat", with({ reaction = "flee", eatUntil = 11 }) == "scared")
	t.check("mood eat", with({ eatUntil = 11 }) == "eat")
	t.check("mood eat expired", with({ eatUntil = 9 }) == "idle")
	t.check("mood happy", with({ happyUntil = 12 }) == "happy")
	t.check("mood curious", with({ reaction = "approach" }) == "curious")
	t.check("mood hungry beats sleep", with({ hungry = true, night = true }) == "hungry")
	t.check("mood sleep at night", with({ night = true }) == "sleep")
	t.check("night species awake", with({ night = true, nightOnly = true }) == "idle")

	-- Вес появления: на лугу Common встречается заметно чаще Epic/Legendary.
	local meadow = {}
	for id, s in Species do
		if s.zoneId == "mossmeadow" then
			table.insert(meadow, id)
		end
	end
	table.sort(meadow)
	local counts: { [string]: number } = {}
	local n = 2000
	for i = 0, n - 1 do
		local id = Rarity.pick(meadow, function(sid)
			return Species[sid].rarity
		end, (i + 0.5) / n) :: string
		local r = Species[id].rarity
		counts[r] = (counts[r] or 0) + 1
	end
	t.check("spawn: Common > Epic", (counts.Common or 0) > (counts.Epic or 0) * 4, `C {counts.Common} E {counts.Epic}`)
	t.check("spawn: Legendary rare", (counts.Legendary or 0) < n * 0.05, `L {counts.Legendary}`)
	t.check("spawn: Legendary exists", (counts.Legendary or 0) > 0)
	t.check("pick empty list", Rarity.pick({}, function()
		return "Common"
	end, 0.5) == nil)
end
