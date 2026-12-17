--!strict
--[[
	Bearing — углы компаса в градусах: 0 — север (−Z), 90 — восток (+X), 180 — юг, 270 — запад.
	Те же стороны света в подсказках Атласа и описаниях земель.

	Bearing.of(direction) -> number          -- азимут вектора (0..360)
	Bearing.delta(from, to) -> number        -- кратчайший поворот, −180..180 (плюс — вправо)
	Bearing.approach(from, to, alpha)        -- плавно к цели по кратчайшей дуге, без скачка через 0/360
]]

local Bearing = {}

function Bearing.of(direction: Vector3): number
	return math.deg(math.atan2(direction.X, -direction.Z)) % 360
end

function Bearing.delta(from: number, to: number): number
	return (to - from + 180) % 360 - 180
end

function Bearing.approach(from: number, to: number, alpha: number): number
	return (from + Bearing.delta(from, to) * math.clamp(alpha, 0, 1)) % 360
end

return Bearing
