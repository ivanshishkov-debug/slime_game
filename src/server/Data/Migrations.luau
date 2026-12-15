--!strict
--[[
	Миграции схемы данных. STEPS[n] переводит данные из версии n в n + 1.
	Добавляя шаг: увеличить CURRENT_VERSION, описать изменение в SlimeWorld/01_ARCHITECTURE/DATABASE.md.
]]

type Step = (data: { [string]: any }) -> ()

local Settings = require(game:GetService("ReplicatedStorage").Shared.Config.Settings)

local Rebirth = require(game:GetService("ReplicatedStorage").Shared.Logic.Rebirth)

local Migrations = {}

Migrations.CURRENT_VERSION = 8

Migrations.STEPS = {
	-- v1 → v2: пылесосы вместо улучшений палочки. Купленная вместимость превращается в модели того же уровня.
	[1] = function(data)
		local owned = { breeze = true }
		local equipped = "breeze"
		local capacity = data.wandCapacity or 4
		if capacity >= 6 then
			owned.gust = true
			equipped = "gust"
		end
		if capacity >= 8 then
			owned.cyclone = true
		end
		data.vacuums = { owned = owned, equipped = equipped }
		data.skins = data.skins or { owned = { graphite = true }, equipped = "graphite", opened = 0 }
		if data.upgrades then
			data.upgrades.wand_capacity_6 = nil
			data.upgrades.wand_capacity_8 = nil
			data.upgrades.wand_range = nil
		end
	end,
	-- v2 → v3: полные настройки (Config/Settings), промокоды, прочитанные новости.
	[2] = function(data)
		local old = data.settings or {}
		local settings = Settings.defaults()
		if type(old.music) == "number" then
			settings.music = old.music
		end
		if type(old.sfx) == "number" then
			settings.sfx = old.sfx
		end
		data.settings = settings
		data.redeemedCodes = data.redeemedCodes or {}
		data.newsSeen = data.newsSeen or 0
	end,
	-- v3 → v4: исследование мира (сундуки, секреты, реликвии, боссы) и материалы улучшений.
	[3] = function(data)
		data.exploration = data.exploration or { chests = {}, secrets = {}, relics = {}, rites = {}, ritesDone = {}, bosses = {}, zoneBonus = {} }
		data.materials = data.materials or {}
		if type(data.settings) == "table" and data.settings.autoVacuum == nil then
			data.settings.autoVacuum = false
		end
	end,
	-- v4 → v5: сумка для слаймов — пойманные Меллоу переезжают из пузырей в slimeBag.
	[4] = function(data)
		local bag = data.slimeBag or {}
		if type(data.bubbles) == "table" then
			for index, slot in data.bubbles do
				if type(slot) == "table" and slot.kind == "creature" then
					table.insert(bag, { kind = "creature", speciesId = slot.speciesId, hunger = slot.hunger or 0, variant = slot.variant })
					data.bubbles[index] = { kind = "empty" }
				end
			end
		end
		data.slimeBag = bag
	end,
	-- v5 → v6 (PROMPT 06): магазин за Robux и наборы пылесоса. Только новые поля, старые данные не трогаем.
	[5] = function(data)
		local store = if type(data.store) == "table" then data.store else {}
		store.passes = if type(store.passes) == "table" then store.passes else {}
		store.receipts = if type(store.receipts) == "table" then store.receipts else {}
		store.receiptOrder = if type(store.receiptOrder) == "table" then store.receiptOrder else {}
		store.bought = if type(store.bought) == "table" then store.bought else {}
		store.tempBagUntil = if type(store.tempBagUntil) == "number" then store.tempBagUntil else 0
		store.donated = if type(store.donated) == "number" then store.donated else 0
		data.store = store
		if type(data.loadouts) ~= "table" then
			data.loadouts = {}
		end
	end,
	-- v6 → v7 (PROMPT 08): цели и достижения, Auto-Collector, качество графики «Auto».
	[6] = function(data)
		if type(data.achievements) ~= "table" then
			data.achievements = {}
		end
		-- Счётчики, которых раньше не было, восстанавливаем из того, что уже сохранено.
		local stats = if type(data.stats) == "table" then data.stats else {}
		local exploration = if type(data.exploration) == "table" then data.exploration else {}
		local chests, bosses, defeated = 0, 0, 0
		for _ in exploration.chests or {} do
			chests += 1
		end
		for _, record in exploration.bosses or {} do
			bosses += if type(record) == "table" then record.wins or 0 else 0
		end
		for _, entry in data.mellowdex or {} do
			defeated += if type(entry) == "table" then entry.defeated or 0 else 0
		end
		stats.chests = math.max(stats.chests or 0, chests)
		stats.bosses = math.max(stats.bosses or 0, bosses)
		stats.defeated = math.max(stats.defeated or 0, defeated)
		data.stats = stats
		for _, corral in (data.ranch and data.ranch.corrals) or {} do
			if type(corral) == "table" then
				corral.collector = corral.collector == true
				corral.drops = if type(corral.drops) == "table" then corral.drops else {}
			end
		end
		-- «High» раньше стояло у всех по умолчанию, даже на слабых телефонах: теперь «Auto» подбирает сам.
		if type(data.settings) == "table" and data.settings.graphics == "High" then
			data.settings.graphics = "Auto"
		end
	end,
	-- v7 → v8 (PROMPT 09): скины рюкзака, обучение с гидом, земли за перерождение.
	[7] = function(data)
		if type(data.backpacks) ~= "table" then
			data.backpacks = { owned = { explorer = true }, equipped = "explorer" }
		end
		-- Кто уже играл, обучение не увидит; пройти его можно из настроек.
		local played = (data.guideStep or 1) > 3 or (type(data.stats) == "table" and (data.stats.caught or 0) > 5) or (data.rebirths or 0) > 0
		if type(data.tutorial) ~= "table" or played then
			data.tutorial = { step = 1, done = played, rewarded = played }
		end
		if type(data.unlockedZones) == "table" then
			Rebirth.unlockZones(data)
		end
	end,
} :: { [number]: Step }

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
