--!strict
--[[
	Rebirth — «перерождение» ранчо (чистая логика, общая для сервера и клиента).
	Требования: открыт Gloomwood и есть cost(n) Sparks на руках.
	Что сбрасывается (RESET): Sparks, улучшения, пылесосы, загоны (и существа в них), зоны за вратами, пузыри, сумка, заказы.
	Что остаётся (KEEP): Mellowdex, скины, исследование (сундуки, реликвии, боссы), материалы, цели, серия дней, покупки.
	Награда: +1 rebirth → множитель Sparks за продажу и заказы = 1 + BONUS_PER_REBIRTH * n.

	Rebirth.cost(n) -> number            -- цена следующего перерождения при n уже сделанных
	Rebirth.multiplier(n) -> number
	Rebirth.check(data) -> (ok, reason?)
	Rebirth.apply(data, template) -> data -- новая таблица; data не меняется
]]

local Zones = require(script.Parent.Parent.Config.Zones)

local Rebirth = {}

Rebirth.BASE_COST = 15000
Rebirth.COST_GROWTH = 1.6
Rebirth.BONUS_PER_REBIRTH = 0.25
-- Каждое поле профиля (server/Data/Template) обязано быть в KEEP или RESET — за этим следит Rebirth.spec.
-- Раньше забытые поля молча стирались: так пропадали сундуки, реликвии, победы над боссами и материалы.
Rebirth.KEEP = {
	"schemaVersion", "settings", "guideStep", "newsSeen", "redeemedCodes", "lastSeen",
	"mellowdex", "lanterns", "stats", "skins", "backpacks", "tutorial", "achievements", "daily",
	"exploration", "materials", -- исследование мира и редкие материалы (PROMPT 08)
	"store", "loadouts", -- покупки за Robux и история чеков (PROMPT 06)
}
Rebirth.RESET = { "sparks", "upgrades", "vacuums", "wandCapacity", "bubbles", "slimeBag", "unlockedZones", "ranch", "requests" }

-- Земли за перерождения (Config/Zones.rebirths) открываются сами и больше не закрываются.
function Rebirth.unlockZones(data: any)
	for id, zone in Zones do
		if zone.rebirths and (data.rebirths or 0) >= zone.rebirths then
			data.unlockedZones[id] = true
		end
	end
end

function Rebirth.cost(n: number): number
	return math.floor(Rebirth.BASE_COST * Rebirth.COST_GROWTH ^ n / 100 + 0.5) * 100
end

function Rebirth.multiplier(n: number?): number
	return 1 + Rebirth.BONUS_PER_REBIRTH * (n or 0)
end

function Rebirth.check(data: any): (boolean, string?)
	if not (data.unlockedZones and data.unlockedZones.gloomwood) then
		return false, "Open Gloomwood first"
	end
	local need = Rebirth.cost(data.rebirths or 0)
	if data.sparks < need then
		return false, `Need {need} Sparks`
	end
	return true, nil
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for k, v in value do
		result[k] = deepCopy(v)
	end
	return result
end

function Rebirth.apply(data: any, template: any): any
	local result = deepCopy(template)
	for _, key in Rebirth.KEEP do
		if data[key] ~= nil then
			result[key] = deepCopy(data[key])
		end
	end
	result.rebirths = (data.rebirths or 0) + 1
	Rebirth.unlockZones(result)
	return result
end

return Rebirth
