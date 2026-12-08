--!strict
--[[
	Миграции схемы данных. STEPS[n] переводит данные из версии n в n + 1.
	Добавляя шаг: увеличить CURRENT_VERSION, описать изменение в SlimeWorld/01_ARCHITECTURE/DATABASE.md.
]]

type Step = (data: { [string]: any }) -> ()

local Migrations = {}

Migrations.CURRENT_VERSION = 1

Migrations.STEPS = {} :: { [number]: Step }

-- Возвращает true при успехе; false — если версия неизвестна/новее текущей (данные не трогаем).
function Migrations.run(data: { [string]: any }, steps: { [number]: Step }?, currentVersion: number?): (boolean, string?)
	local useSteps = steps or Migrations.STEPS
	local target = currentVersion or Migrations.CURRENT_VERSION
	local version = data.schemaVersion
	if type(version) ~= "number" then
		return false, "schemaVersion missing"
	end
	if version > target then
		return false, `data version {version} is newer than server version {target}`
	end
	while version < target do
		local step = useSteps[version]
		if step == nil then
			return false, `no migration step from version {version}`
		end
		step(data)
		version += 1
		data.schemaVersion = version
	end
	return true, nil
end

return Migrations
