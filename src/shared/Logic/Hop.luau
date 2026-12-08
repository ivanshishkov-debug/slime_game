--!strict
-- Начальная скорость прыжка: горизонталь по направлению + вертикаль для заданной высоты.

local Hop = {}

function Hop.velocity(direction: Vector3, horizontalSpeed: number, height: number, gravity: number): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local horizontal = if flat.Magnitude > 1e-3 then flat.Unit * horizontalSpeed else Vector3.zero
	local vertical = math.sqrt(2 * gravity * math.max(height, 0))
	return horizontal + Vector3.new(0, vertical, 0)
end

-- Направление блуждания: случайное, но при удалении от дома > radius·0.7 — смещённое к дому.
function Hop.wanderDirection(position: Vector3, home: Vector3, radius: number, random: Random): Vector3
	local angle = random:NextNumber(0, math.pi * 2)
	local randomDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local toHome = Vector3.new(home.X - position.X, 0, home.Z - position.Z)
	local distance = toHome.Magnitude
	if distance > radius * 0.7 and distance > 1e-3 then
		local pull = math.clamp((distance - radius * 0.7) / (radius * 0.3), 0, 1)
		local blended = randomDir:Lerp(toHome.Unit, 0.5 + 0.5 * pull)
		return if blended.Magnitude > 1e-3 then blended.Unit else toHome.Unit
	end
	return randomDir
end

return Hop
