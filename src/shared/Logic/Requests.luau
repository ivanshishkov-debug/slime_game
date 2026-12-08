--!strict
--[[
	Requests — «заказы рынка» (чистая логика, общая для сервера и клиента).
	У игрока до SLOTS заказов «привези N штук ресурса X → награда Sparks».
	Ресурсы берутся только у видов, которых игрок уже ловил (Mellowdex), — заказ всегда выполним.
	Награда выше обычной продажи (BONUS), поэтому заказы — ориентир, что фармить.

	Requests.pool(data) -> { itemId }
	Requests.generate(data, rng, exclude?) -> Request?
	Requests.fill(data, rng) -> { Request }          -- дополняет список до SLOTS
	Requests.countIn(bubbles, itemId) -> number
	Requests.take(bubbles, itemId, count) -> bubbles? -- забирает count штук из стаков; nil, если не хватает
]]

local Items = require(script.Parent.Parent.Config.Items)
local Species = require(script.Parent.Parent.Config.Species)

export type Request = { itemId: string, count: number, reward: number }

local Requests = {}

Requests.SLOTS = 3
Requests.BONUS = 1.6
Requests.FLAT = 15

function Requests.pool(data: any): { string }
	local result = {}
	local seen = {}
	for speciesId, entry in data.mellowdex do
		local def = Species[speciesId]
		if entry.caught and def and not seen[def.resourceId] and Items[def.resourceId] then
			seen[def.resourceId] = true
			table.insert(result, def.resourceId)
		end
	end
	table.sort(result) -- детерминированный порядок (для тестов и одинакового выбора при одном seed)
	if #result == 0 then
		table.insert(result, "moss_dew")
	end
	return result
end

function Requests.generate(data: any, rng: Random, exclude: { [string]: boolean }?): Request?
	local pool = Requests.pool(data)
	local choices = {}
	for _, itemId in pool do
		if not (exclude and exclude[itemId]) then
			table.insert(choices, itemId)
		end
	end
	if #choices == 0 then
		choices = pool
	end
	local itemId = choices[rng:NextInteger(1, #choices)]
	local price = Items[itemId].basePrice or 10
	-- Дешёвые ресурсы — больше штук, дорогие — меньше.
	local count = math.clamp(math.floor(60 / price + 0.5) + rng:NextInteger(0, 3), 2, 10)
	local reward = math.floor(price * count * Requests.BONUS + Requests.FLAT + 0.5)
	return { itemId = itemId, count = count, reward = reward }
end

function Requests.fill(data: any, rng: Random): { Request }
	local result: { Request } = table.clone(data.requests or {})
	local used = {}
	for _, request in result do
		used[request.itemId] = true
	end
	while #result < Requests.SLOTS do
		local request = Requests.generate(data, rng, used)
		if request == nil then
			break
		end
		used[request.itemId] = true
		table.insert(result, request)
	end
	return result
end

function Requests.countIn(bubbles: { any }, itemId: string): number
	local n = 0
	for _, slot in bubbles do
		if slot.kind == "item" and slot.itemId == itemId then
			n += slot.count
		end
	end
	return n
end

function Requests.take(bubbles: { any }, itemId: string, count: number): { any }?
	if Requests.countIn(bubbles, itemId) < count then
		return nil
	end
	local result = table.clone(bubbles)
	local left = count
	for index, slot in result do
		if left == 0 then
			break
		end
		if slot.kind == "item" and slot.itemId == itemId then
			local used = math.min(slot.count, left)
			left -= used
			if used == slot.count then
				result[index] = { kind = "empty" }
			else
				result[index] = { kind = "item", itemId = itemId, count = slot.count - used }
			end
		end
	end
	return result
end

return Requests
