--!strict
--[[
	ZoneAccess — чистая логика доступа к зонам (античит PROMPT 07a). Сервер (ZoneGuardService) решает по ней,
	можно ли игроку быть и действовать в точке. Клиенту не доверяем: врата открываются у него локально.

	Закрываемые зоны — у которых есть врата (Config/Zones.gateUpgrade): gloomwood, ember, frostveil,
	и зоны за перерождение (Config/Zones.rebirths): everwinter.
	Остальные (hub, plots, mossmeadow) открыты всегда.
]]

local Zones = require(script.Parent.Parent.Config.Zones)
local WorldAreas = require(script.Parent.Parent.Config.WorldAreas)

local ZoneAccess = {}

function ZoneAccess.isLockable(zoneId: string?): boolean
	if zoneId == nil then
		return false
	end
	local def = Zones[zoneId] :: any
	return def ~= nil and (def.gateUpgrade ~= nil or def.rebirths ~= nil)
end

-- Открыта ли зона игроку (data — профиль игрока).
function ZoneAccess.allowed(data: any, zoneId: string?): boolean
	if not ZoneAccess.isLockable(zoneId) then
		return true
	end
	local needed = (Zones[zoneId :: string] :: any).rebirths
	if data ~= nil and needed ~= nil and (data.rebirths or 0) < needed then
		return false
	end
	return data ~= nil and data.unlockedZones ~= nil and data.unlockedZones[zoneId :: string] == true
end

local function inRect(rect: { number }?, x: number, z: number): boolean
	if rect == nil then
		return false
	end
	local minX, maxX = math.min(rect[1], rect[2]), math.max(rect[1], rect[2])
	local minZ, maxZ = math.min(rect[3], rect[4]), math.max(rect[3], rect[4])
	return x >= minX and x <= maxX and z >= minZ and z <= maxZ
end

-- Зона участка (WorldAreas: rect / corridor / круг вокруг center) в точке, или nil.
function ZoneAccess.areaZoneAt(x: number, z: number): string?
	for _, area in WorldAreas.list do
		local a = area :: any
		if a.zone and (inRect(a.rect, x, z) or inRect(a.corridor, x, z)) then
			return a.zone
		end
	end
	for _, area in WorldAreas.list do
		local a = area :: any
		if a.zone and a.rect == nil and a.center and a.radius then
			local dx, dz = x - a.center.X, z - a.center.Z
			if dx * dx + dz * dz <= a.radius * a.radius then
				return a.zone
			end
		end
	end
	return nil
end

function ZoneAccess.displayName(zoneId: string): string
	local def = Zones[zoneId] :: any
	return if def then def.displayName else zoneId
end

-- Почему закрыто — текст игроку.
function ZoneAccess.lockedText(zoneId: string): string
	local def = Zones[zoneId] :: any
	local name = ZoneAccess.displayName(zoneId)
	if def and def.rebirths then
		return `{name} sleeps until your first Rebirth (Market, Special Items).`
	end
	return `{name} is locked. Buy its gate first.`
end

return ZoneAccess
