--!strict
-- Целостность конфигов: все ссылки между таблицами указывают на существующие записи.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Species = require(Config.Species)
local Items = require(Config.Items)
local Upgrades = require(Config.Upgrades)
local Zones = require(Config.Zones)
local Harmony = require(Config.Harmony)

return function(t)
	local problems: { string } = {}
	local function expect(condition: boolean, message: string)
		if not condition then
			table.insert(problems, message)
		end
	end

	for id, s in Species do
		expect(s.id == id, `species key/id mismatch: {id}`)
		expect(Zones[s.zoneId] ~= nil, `{id}: unknown zone {s.zoneId}`)
		local food = Items[s.favoriteFood]
		expect(food ~= nil and food.kind == "Food", `{id}: favoriteFood {s.favoriteFood} is not food`)
		if food and s.diet ~= "Omnivore" then
			expect(food.foodCategory == s.diet, `{id}: favorite food not in diet`)
		end
		local res = Items[s.resourceId]
		expect(res ~= nil and res.kind == "Resource", `{id}: resource {s.resourceId} invalid`)
		for _, other in s.likes do
			expect(Species[other] ~= nil, `{id}: likes unknown {other}`)
		end
		for _, other in s.dislikes do
			expect(Species[other] ~= nil, `{id}: dislikes unknown {other}`)
			expect(table.find(s.likes, other) == nil, `{id}: both likes and dislikes {other}`)
		end
	end

	for id, item in Items do
		expect(item.id == id, `item key/id mismatch: {id}`)
		if item.kind == "Food" then
			expect(item.foodCategory ~= nil and item.basePrice == nil, `{id}: food must have category and no price`)
		else
			expect((item.basePrice or 0) > 0, `{id}: sellable item needs basePrice`)
		end
	end

	for id, u in Upgrades do
		expect(u.id == id, `upgrade key/id mismatch: {id}`)
		expect(u.cost > 0 and math.floor(u.cost) == u.cost, `{id}: cost must be positive integer`)
		local req = u.requires
		if req and req.upgrades then
			for _, dep in req.upgrades do
				expect(Upgrades[dep] ~= nil, `{id}: requires unknown {dep}`)
			end
		end
	end

	for id, z in Zones do
		if z.gateUpgrade then
			expect(Upgrades[z.gateUpgrade] ~= nil, `zone {id}: unknown gate upgrade`)
		end
	end

	for _, chord in Harmony.CHORDS do
		local a, b = Species[chord.speciesA], Species[chord.speciesB]
		expect(a ~= nil and b ~= nil, `chord: unknown species`)
		if a and b then
			expect(table.find(a.likes, b.id) ~= nil or table.find(b.likes, a.id) ~= nil, `chord {a.id}+{b.id}: pair must like each other`)
		end
		local gem = Items[chord.resourceId]
		expect(gem ~= nil and gem.kind == "ChordGem", `chord: {chord.resourceId} is not a ChordGem`)
	end

	t.check("config integrity", #problems == 0, table.concat(problems, "; "))
	t.check("configs frozen", table.isfrozen(Species) and table.isfrozen(Items) and table.isfrozen(Upgrades))
end
