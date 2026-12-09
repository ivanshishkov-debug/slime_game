--!strict
--[[
	Suction — может ли пылесос поймать существо (чистая логика, общая для сервера и клиента).
	Сопротивление = resist вида + бонус редкого варианта, но не выше потолка зоны вида (Zones.resistCap):
	так 5-й пылесос гарантированно ловит всех на лугу, включая редких.
]]

local Species = require(script.Parent.Parent.Config.Species)
local Variants = require(script.Parent.Parent.Config.Variants)
local Zones = require(script.Parent.Parent.Config.Zones)

local Suction = {}

function Suction.resist(speciesId: string, variant: string?): number
	local species = Species[speciesId]
	if species == nil then
		return math.huge
	end
	local bonus = 0
	local def = Variants.get(variant)
	if def then
		bonus = def.resistBonus
	end
	local zone = Zones[species.zoneId]
	local cap = if zone and zone.resistCap then zone.resistCap else math.huge
	return math.min(species.resist + bonus, math.max(cap, species.resist))
end

function Suction.canCatch(power: number, speciesId: string, variant: string?): boolean
	return power >= Suction.resist(speciesId, variant)
end

return Suction
