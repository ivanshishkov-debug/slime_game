--!strict
-- Невидимые стены по краям зон не должны перекрывать коридоры к участкам (Lantern Hollow, Whisperbog, Obsidian Shelf…).
-- Раньше сплошные стены Gloomwood и Ember закрывали проходы, и до Lantern Matriarch нельзя было дойти пешком.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)

return function(t)
	-- Карта строится при старте сервера: ждём стены (до 30 с).
	local started = os.clock()
	local walls: { BasePart } = {}
	repeat
		table.clear(walls)
		for _, d in workspace:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "BoundaryWall" then
				table.insert(walls, d)
			end
		end
		if #walls == 0 then
			task.wait(0.5)
		end
	until #walls > 0 or os.clock() - started > 30
	t.check("boundary walls built", #walls > 0)

	for _, area in WorldAreas.list do
		local c = area.corridor
		if c then
			local minX, maxX = c[1], c[2]
			local minZ, maxZ = math.min(c[3], c[4]), math.max(c[3], c[4])
			-- Средняя полоса коридора (по ширине — середина, по длине — весь коридор).
			local midX, midZ = (minX + maxX) / 2, (minZ + maxZ) / 2
			local alongZ = (maxZ - minZ) >= (maxX - minX)
			local blockers = {}
			for _, w in walls do
				local half = w.Size / 2
				local p = w.Position
				local hitX, hitZ
				if alongZ then
					hitX = math.abs(p.X - midX) < half.X - 0.01
					hitZ = p.Z + half.Z > minZ and p.Z - half.Z < maxZ
				else
					hitZ = math.abs(p.Z - midZ) < half.Z - 0.01
					hitX = p.X + half.X > minX and p.X - half.X < maxX
				end
				if hitX and hitZ then
					table.insert(blockers, `{math.floor(p.X)},{math.floor(p.Z)}`)
				end
			end
			t.check(`corridor to {area.id} not walled off {table.concat(blockers, " ")}`, #blockers == 0)
		end
	end
end
