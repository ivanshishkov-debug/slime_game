--!strict
-- Проверка промокода (чистая логика, тестируется): код известен, не использован, в сроке, условия выполнены.

local Codes = {}

-- "YYYY-MM-DD" → секунды UTC начала дня.
function Codes.parseDate(text: string): number?
	local y, m, d = string.match(text, "^(%d%d%d%d)-(%d%d)-(%d%d)$")
	if y == nil then
		return nil
	end
	return os.time({ year = tonumber(y) :: number, month = tonumber(m) :: number, day = tonumber(d) :: number, hour = 0 })
end

function Codes.normalize(input: string): string
	return string.upper((string.gsub(input, "%s+", "")))
end

function Codes.check(def: any, data: any, now: number): (boolean, string?)
	if def == nil then
		return false, "Unknown code"
	end
	if data.redeemedCodes and data.redeemedCodes[def.id] then
		return false, "Already redeemed"
	end
	if def.starts then
		local start = Codes.parseDate(def.starts)
		if start and now < start then
			return false, "Not active yet"
		end
	end
	if def.expires then
		local finish = Codes.parseDate(def.expires)
		if finish and now >= finish + 86400 then
			return false, "Code expired"
		end
	end
	if def.minRebirths and (data.rebirths or 0) < def.minRebirths then
		return false, `Needs {def.minRebirths} rebirths`
	end
	return true, nil
end

return Codes
