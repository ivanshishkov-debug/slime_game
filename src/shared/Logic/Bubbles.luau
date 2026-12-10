--!strict
--[[
	Чистая логика слотов-пузырей (ADR-005). Функции не меняют входной массив — возвращают новый,
	чтобы DataService мог атомарно заменить bubbles.
	Слот: { kind = "empty" } | { kind = "creature", speciesId, hunger } | { kind = "item", itemId, count }
]]

local Types = require(script.Parent.Parent.Types)

type Slot = Types.BubbleSlot

export type Taken = { kind: "creature", speciesId: string, hunger: number, variant: string? } | { kind: "item", itemId: string }

local Bubbles = {}

local function copy(bubbles: { Slot }): { Slot }
	local result = table.create(#bubbles)
	for index, slot in bubbles do
		result[index] = table.clone(slot :: any) :: any
	end
	return result
end

-- Кладёт существо или 1 предмет. Возвращает новый массив и номер слота, либо nil, если места нет.
function Bubbles.withInserted(bubbles: { Slot }, capacity: number, entry: Taken, stackMax: number): ({ Slot }?, number?)
	local limit = math.min(capacity, #bubbles)
	if entry.kind == "item" then
		for index = 1, limit do
			local slot = bubbles[index] :: any
			if slot.kind == "item" and slot.itemId == entry.itemId and slot.count < stackMax then
				local result = copy(bubbles);
				(result[index] :: any).count += 1
				return result, index
			end
		end
	end
	for index = 1, limit do
		if bubbles[index].kind == "empty" then
			local result = copy(bubbles)
			if entry.kind == "creature" then
				result[index] = { kind = "creature", speciesId = entry.speciesId, hunger = entry.hunger, variant = entry.variant }
			else
				result[index] = { kind = "item", itemId = entry.itemId, count = 1 }
			end
			return result, index
		end
	end
	return nil, nil
end

-- Достаёт содержимое слота (из стака — одну штуку). nil, если слот пуст или вне массива.
function Bubbles.withTaken(bubbles: { Slot }, slotIndex: number): ({ Slot }?, Taken?)
	local slot = bubbles[slotIndex] :: any
	if slot == nil or slot.kind == "empty" then
		return nil, nil
	end
	local result = copy(bubbles)
	if slot.kind == "creature" then
		result[slotIndex] = { kind = "empty" }
		return result, { kind = "creature", speciesId = slot.speciesId, hunger = slot.hunger, variant = slot.variant }
	end
	if slot.count <= 1 then
		result[slotIndex] = { kind = "empty" }
	else
		(result[slotIndex] :: any).count = slot.count - 1
	end
	return result, { kind = "item", itemId = slot.itemId }
end

-- ===== Сумка для слаймов (плотный список существ) =====

-- Кладёт существо в сумку; nil, если сумка полна.
function Bubbles.bagInserted(bag: { Slot }, capacity: number, entry: Taken): { Slot }?
	if entry.kind ~= "creature" or #bag >= capacity then
		return nil
	end
	local result = copy(bag)
	table.insert(result, { kind = "creature", speciesId = entry.speciesId, hunger = entry.hunger, variant = entry.variant } :: any)
	return result
end

-- Забирает существо с номером index; остальные сдвигаются.
function Bubbles.bagTaken(bag: { Slot }, index: number): ({ Slot }?, Taken?)
	local slot = bag[index] :: any
	if slot == nil or slot.kind ~= "creature" then
		return nil, nil
	end
	local result = copy(bag)
	table.remove(result, index)
	return result, { kind = "creature", speciesId = slot.speciesId, hunger = slot.hunger, variant = slot.variant }
end

-- Компактная строка для атрибута персонажа (пузыри видят другие игроки): "c:mossbun;i:sunberry:3;;"
function Bubbles.encode(bubbles: { Slot }): string
	local parts = table.create(#bubbles)
	for index, slot in bubbles do
		local s = slot :: any
		if s.kind == "creature" then
			parts[index] = if s.variant then `c:{s.speciesId}:{s.variant}` else `c:{s.speciesId}`
		elseif s.kind == "item" then
			parts[index] = `i:{s.itemId}:{s.count}`
		else
			parts[index] = ""
		end
	end
	return table.concat(parts, ";")
end

function Bubbles.decode(text: string): { Slot }
	local result: { Slot } = {}
	for _, part in string.split(text, ";") do
		local creatureId, variant = string.match(part, "^c:([%w_]+):?(%a*)$")
		local kind, id, count = string.match(part, "^(%a):([%w_]+):?(%d*)$")
		if creatureId then
			table.insert(result, { kind = "creature", speciesId = creatureId, hunger = 0, variant = if variant ~= "" then variant else nil })
		elseif kind == "i" and id then
			table.insert(result, { kind = "item", itemId = id, count = tonumber(count) or 1 })
		else
			table.insert(result, { kind = "empty" })
		end
	end
	return result
end

return Bubbles
