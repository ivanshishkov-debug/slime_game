--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Diet = require(ReplicatedStorage.Shared.Logic.Diet)
local Species = require(Config.Species)
local Items = require(Config.Items)

return function(t)
	local edible, favorite = Diet.evaluate(Species.mossbun, Items.rootbulb)
	t.check("mossbun eats favorite rootbulb", edible and favorite)
	edible, favorite = Diet.evaluate(Species.mossbun, Items.crunchcap)
	t.check("mossbun eats other veggie (not favorite)", edible and not favorite)
	t.check("mossbun refuses fruit", not (Diet.evaluate(Species.mossbun, Items.sunberry)))
	t.check("fizzpip eats sunberry", (Diet.evaluate(Species.fizzpip, Items.sunberry)))
	t.check("puddlepuff eats glowmite", (Diet.evaluate(Species.puddlepuff, Items.glowmite)))
	t.check("thornback omnivore eats fruit", (Diet.evaluate(Species.thornback, Items.sunberry)))
	t.check("resources are not food", not (Diet.evaluate(Species.thornback, Items.moss_dew)))
end
