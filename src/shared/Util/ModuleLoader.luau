--!strict
--[[
	ModuleLoader — общий загрузчик сервисов (сервер) и контроллеров (клиент).

	Контракт модуля:
		return {
			Name = "DataService",
			Init = function(self) end,   -- необязательно: создать состояние; НЕ вызывать другие модули
			Start = function(self) end,  -- необязательно: подписки/циклы; другие модули уже инициализированы
		}

	Порядок: все модули require → все Init (последовательно, по алфавиту) → все Start (каждый в своём потоке).
	Ошибка в одном модуле логируется и не мешает остальным; модуль с ошибкой в Init не получает Start.
]]

export type LoadableModule = {
	Name: string,
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
}

export type LoadResult = {
	modules: { [string]: LoadableModule },
	failed: { string },
}

local ModuleLoader = {}

local function logWarn(kind: string, message: string)
	warn(`[SlimeWorld][{kind}] {message}`)
end

local function isLoadable(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end
	local candidate = value :: { [string]: unknown }
	if type(candidate.Name) ~= "string" then
		return false
	end
	if candidate.Init ~= nil and type(candidate.Init) ~= "function" then
		return false
	end
	if candidate.Start ~= nil and type(candidate.Start) ~= "function" then
		return false
	end
	return true
end

-- kind: "Service" | "Controller" — только для логов.
function ModuleLoader.load(container: Instance?, kind: string): LoadResult
	local result: LoadResult = { modules = {}, failed = {} }

	if container == nil then
		logWarn(kind, "container not found, nothing to load")
		return result
	end

	local scripts: { ModuleScript } = {}
	for _, child in container:GetChildren() do
		if child:IsA("ModuleScript") then
			table.insert(scripts, child)
		end
	end
	table.sort(scripts, function(a, b)
		return a.Name < b.Name
	end)

	-- 1. require
	local ordered: { LoadableModule } = {}
	for _, moduleScript in scripts do
		local ok, value = pcall(require, moduleScript)
		if not ok then
			logWarn(kind, `require failed for {moduleScript.Name}: {value}`)
			table.insert(result.failed, moduleScript.Name)
		elseif not isLoadable(value) then
			logWarn(kind, `{moduleScript.Name} does not match the module contract (needs Name: string)`)
			table.insert(result.failed, moduleScript.Name)
		else
			local loadable = value :: LoadableModule
			if result.modules[loadable.Name] then
				logWarn(kind, `duplicate module name "{loadable.Name}" in {moduleScript.Name}, skipped`)
				table.insert(result.failed, moduleScript.Name)
			else
				result.modules[loadable.Name] = loadable
				table.insert(ordered, loadable)
			end
		end
	end

	-- 2. Init (последовательно: Init не должен yield'ить надолго)
	local initialized: { LoadableModule } = {}
	for _, loadable in ordered do
		local init = loadable.Init
		if init then
			local ok, err = xpcall(init, debug.traceback, loadable)
			if not ok then
				logWarn(kind, `Init failed for {loadable.Name}: {err}`)
				result.modules[loadable.Name] = nil
				table.insert(result.failed, loadable.Name)
				continue
			end
		end
		table.insert(initialized, loadable)
	end

	-- 3. Start (каждый в своём потоке, чтобы yield одного не блокировал других)
	for _, loadable in initialized do
		local start = loadable.Start
		if start then
			task.spawn(function()
				local ok, err = xpcall(start, debug.traceback, loadable)
				if not ok then
					logWarn(kind, `Start failed for {loadable.Name}: {err}`)
				end
			end)
		end
	end

	return result
end

return ModuleLoader
