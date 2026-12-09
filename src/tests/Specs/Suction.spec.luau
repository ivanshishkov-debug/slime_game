--!strict
-- Пылесосы: прогрессия характеристик, сила против сопротивления существ, потолок зоны.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vacuums = require(ReplicatedStorage.Shared.Config.Vacuums)
local VacuumSkins = require(ReplicatedStorage.Shared.Config.VacuumSkins)
local Rarity = require(ReplicatedStorage.Shared.Config.Rarity)
local Species = require(ReplicatedStorage.Shared.Config.Species)
local Suction = require(ReplicatedStorage.Shared.Logic.Suction)

return function(t)
	local previous = nil
	for index, def in Vacuums.list do
		t.check(`vacuum {def.id} order`, def.order == index)
		if previous then
			t.check(`{def.id}: more power`, def.power > previous.power)
			t.check(`{def.id}: not less capacity`, def.capacity >= previous.capacity)
			t.check(`{def.id}: faster suction`, def.hold < previous.hold)
			t.check(`{def.id}: costs more`, def.cost > previous.cost)
		end
		t.check(`{def.id}: capacity <= 8`, def.capacity <= 8)
		previous = def
	end

	-- 5-й пылесос ловит всех на лугу, включая редкие варианты; 1-й — только спокойных.
	local fifth = Vacuums.list[5]
	for id, s in Species do
		if s.zoneId == "mossmeadow" then
			for _, variant in { nil, "giant", "swift", "rainbow", "shimmer" } :: { string? } do
				t.check(`{fifth.id} catches {id} {variant or ""}`, Suction.canCatch(fifth.power, id, variant))
			end
		end
		t.check(`{id}: rarity known`, Rarity.defs[s.rarity] ~= nil)
	end
	t.check("starter catches mossbun", Suction.canCatch(1, "mossbun", nil))
	t.check("starter cannot catch buzzlet", not Suction.canCatch(1, "buzzlet", nil))
	t.check("swift variant is harder", Suction.resist("mossbun", "swift") > Suction.resist("mossbun", nil))
	t.check("gloomwood needs more than tier 5", not Suction.canCatch(5, "thornback", nil))

	for _, skin in VacuumSkins.list do
		t.check(`skin {skin.id} rarity`, Rarity.defs[skin.rarity] ~= nil)
	end
	local rarities = {}
	for _, skin in VacuumSkins.list do
		rarities[skin.rarity] = true
	end
	for _, id in Rarity.ORDER do
		t.check(`skins exist for {id}`, rarities[id] == true)
	end

	-- Капсула
	local Capsule = require(ReplicatedStorage.Shared.Logic.Capsule)
	t.check("capsule r=0 is Common", Capsule.rollRarity(0) == "Common")
	t.check("capsule r~1 is Mythic", Capsule.rollRarity(0.99999) == "Mythic")
	t.check("capsule never gives default", Capsule.roll(0, 0) ~= VacuumSkins.DEFAULT)
	local sum = 0
	for _, p in Capsule.odds() do
		sum += p
	end
	t.check("capsule odds sum 100", math.abs(sum - 100) < 0.01)
end
