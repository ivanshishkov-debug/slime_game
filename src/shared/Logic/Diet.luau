--!strict
-- Может ли вид съесть предмет и любимая ли это еда.

local Types = require(script.Parent.Parent.Types)

local Diet = {}

function Diet.evaluate(species: Types.SpeciesDef, item: Types.ItemDef): (boolean, boolean)
	if item.kind ~= "Food" then
		return false, false
	end
	local favorite = item.id == species.favoriteFood
	local edible = favorite or species.diet == "Omnivore" or item.foodCategory == species.diet
	return edible, favorite
end

return Diet
