--!strict
--[[
	Guard — проверка значений, пришедших от клиента. Все функции возвращают boolean и никогда не бросают ошибок.
	Используется в обёртке Net перед любой логикой обработчика.
]]

local Guard = {}

local function isFiniteNumber(value: unknown): boolean
	-- NaN ~= NaN; inf отсекается сравнением с math.huge.
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

Guard.isFiniteNumber = isFiniteNumber

function Guard.number(value: unknown, min: number?, max: number?): boolean
	if not isFiniteNumber(value) then
		return false
	end
	local n = value :: number
	if min ~= nil and n < min then
		return false
	end
	if max ~= nil and n > max then
		return false
	end
	return true
end

function Guard.integer(value: unknown, min: number?, max: number?): boolean
	return Guard.number(value, min, max) and math.floor(value :: number) == value
end

function Guard.string(value: unknown, maxLength: number): boolean
	return type(value) == "string" and #value <= maxLength
end

function Guard.boolean(value: unknown): boolean
	return type(value) == "boolean"
end

-- Конечный Vector3; при maxMagnitude — ограничение длины.
function Guard.vector3(value: unknown, maxMagnitude: number?): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local v = value :: Vector3
	if not (isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z)) then
		return false
	end
	return maxMagnitude == nil or v.Magnitude <= maxMagnitude
end

-- Значение входит в набор допустимых (например, id из Config).
function Guard.oneOf(value: unknown, allowed: { [any]: any }): boolean
	return value ~= nil and allowed[value] ~= nil
end

function Guard.instanceOf(value: unknown, className: string): boolean
	return typeof(value) == "Instance" and (value :: Instance):IsA(className)
end

return Guard
