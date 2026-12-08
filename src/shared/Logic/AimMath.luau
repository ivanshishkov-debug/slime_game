--!strict
--[[
	Выбор цели палочки (чистая математика). Кандидаты сортируются по углу от луча прицела;
	отбрасываются вне конуса и дальше range от игрока. Проверку прямой видимости делает вызывающий.
]]

export type Candidate = { position: Vector3, ref: any }

local AimMath = {}

function AimMath.rank(
	origin: Vector3,
	direction: Vector3,
	playerPosition: Vector3,
	candidates: { Candidate },
	coneDegrees: number,
	range: number
): { Candidate }
	local unitDirection = direction.Unit
	local minDot = math.cos(math.rad(coneDegrees))
	local scored: { { candidate: Candidate, dot: number } } = {}

	for _, candidate in candidates do
		if (candidate.position - playerPosition).Magnitude <= range then
			local toTarget = candidate.position - origin
			if toTarget.Magnitude > 1e-3 then
				local dot = unitDirection:Dot(toTarget.Unit)
				if dot >= minDot then
					table.insert(scored, { candidate = candidate, dot = dot })
				end
			end
		end
	end

	table.sort(scored, function(a, b)
		return a.dot > b.dot
	end)

	local result: { Candidate } = {}
	for index, entry in scored do
		result[index] = entry.candidate
	end
	return result
end

return AimMath
