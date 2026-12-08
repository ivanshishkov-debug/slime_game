--!strict
-- Чтение/запись вложенных значений по пути { "ranch", "corrals", "1", ... }.
-- Числовые сегменты-строки трактуются как индексы массивов.

local PathUtil = {}

local function key(segment: string): any
	local n = tonumber(segment)
	if n ~= nil and math.floor(n) == n then
		return n
	end
	return segment
end

function PathUtil.get(root: any, path: { string }): any
	local node = root
	for _, segment in path do
		if type(node) ~= "table" then
			return nil
		end
		node = node[key(segment)]
	end
	return node
end

-- Возвращает false, если промежуточный узел отсутствует (путь не создаётся неявно).
function PathUtil.set(root: any, path: { string }, value: any): boolean
	if #path == 0 or type(root) ~= "table" then
		return false
	end
	local node = root
	for index = 1, #path - 1 do
		node = node[key(path[index])]
		if type(node) ~= "table" then
			return false
		end
	end
	node[key(path[#path])] = value
	return true
end

return PathUtil
