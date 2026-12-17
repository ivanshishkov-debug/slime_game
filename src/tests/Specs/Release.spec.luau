--!strict
-- PROMPT 10: компас, промокоды, обучение. Чистая логика и целостность конфигов.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Bearing = require(Shared.Logic.Bearing)
local Community = require(Shared.Config.Community)
local Tutorial = require(Shared.Config.Tutorial)
local Items = require(Shared.Config.Items)
local Materials = require(Shared.Config.Materials)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local BackpackSkins = require(Shared.Config.BackpackSkins)
local Bosses = require(Shared.Config.Bosses)
local WorldAreas = require(Shared.Config.WorldAreas)
local Codes = require(ServerScriptService.Server.Config.Codes)

return function(t: any)
	t.check("north is -Z", Bearing.of(Vector3.new(0, 0, -1)) == 0)
	t.check("east is +X", math.abs(Bearing.of(Vector3.new(1, 0, 0)) - 90) < 1e-4)
	t.check("south is +Z", math.abs(Bearing.of(Vector3.new(0, 0, 1)) - 180) < 1e-4)
	t.check("west is -X", math.abs(Bearing.of(Vector3.new(-1, 0, 0)) - 270) < 1e-4)
	t.check("height does not change bearing", math.abs(Bearing.of(Vector3.new(1, 50, 0)) - 90) < 1e-4)
	t.check("short way across north", Bearing.delta(350, 10) == 20 and Bearing.delta(10, 350) == -20)
	-- Полный круг шагами: компас не прыгает и всегда доворачивает до цели.
	local heading, jumped = 0, false
	for target = 0, 720, 5 do
		for _ = 1, 40 do
			local before = heading
			heading = Bearing.approach(heading, target % 360, 0.2)
			if math.abs(Bearing.delta(before, heading)) > 5 then
				jumped = true
			end
		end
		if math.abs(Bearing.delta(heading, target % 360)) > 0.1 then
			jumped = true
		end
	end
	t.check("compass turns smoothly through a full circle", not jumped)

	-- Награды всех промокодов существуют в игре.
	for _, def in Codes.list do
		local problem = if #def.rewards == 0 then "no rewards" else ""
		for _, reward in def.rewards do
			local id = reward.id or ""
			local ok = (reward.kind == "sparks" and (reward.amount or 0) > 0)
				or (reward.kind == "material" and Materials.byId[id] ~= nil and (reward.amount or 0) > 0)
				or (reward.kind == "skin" and VacuumSkins.byId[id] ~= nil)
				or (reward.kind == "backpack" and BackpackSkins.byId[id] ~= nil)
				or (reward.kind == "food" and Items[id] ~= nil)
				or (reward.kind == "capsule" and (reward.count or 0) > 0)
			if not ok then
				problem = `{reward.kind} {id}`
			end
		end
		t.check(`code {def.id} rewards exist`, problem == "", problem)
	end
	t.check("community config", Community.GROUP_ID >= 0 and Community.NAME ~= "")

	local titles, goals = true, false
	for _, step in Tutorial.STEPS do
		titles = titles and step.title ~= "" and #step.title <= 22
		goals = goals or step.id == "goals"
	end
	t.check("every tour step has a short title", titles)
	t.check("tour explains goals", goals)
	for _, boss in Bosses.list do
		t.check(`boss {boss.id} has an area for the compass`, WorldAreas.byId[boss.area] ~= nil)
	end

	-- Окно шансов капсулы: все исходы, сумма 100 %, и выпадает только то, что показано.
	local Capsule = require(Shared.Logic.Capsule)
	local sum, shown = 0, {}
	for _, entry in Capsule.list() do
		sum += entry.percent
		shown[entry.id] = true
	end
	t.check("capsule odds sum to 100", math.abs(sum - 100) < 1e-6, tostring(sum))
	local unlisted = false
	for i = 0, 60 do
		for k = 0, 20 do
			unlisted = unlisted or not shown[Capsule.roll(i / 60.001, k / 20.001)]
		end
	end
	t.check("capsule gives only listed skins", not unlisted)
end
