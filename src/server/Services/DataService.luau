--!strict
--[[
	DataService — профили игроков (ProfileStore), миграции, репликация изменений владельцу.

	API:
		DataService:Get(player) -> PlayerData?          -- только чтение! менять — через Update
		DataService:Update(player, path, fn) -> boolean -- fn(old) -> new; отправляет DataDelta клиенту
		DataService.PlayerLoaded: Signal<Player, PlayerData>
		DataService:Save(player) / DataService:IsReady(player)    -- покупки за Robux (PurchaseService)
	Без доступа к API в Studio ProfileStore сам переходит на mock-хранилище (данные не сохраняются).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local PathUtil = require(Shared.Util.PathUtil)

local Data = script.Parent.Parent.Data
local Template = require(Data.Template)
local Migrations = require(Data.Migrations)
local Sanitize = require(Data.Sanitize)

local STORE_NAME = "PlayerData_v1"
-- Studio пишет в отдельное хранилище: проверки и dev-команды не трогают прогресс живой игры.
-- При первом входе в Studio профиль копируется из живого (только чтение), дальше они независимы.
local STUDIO_STORE_NAME = "PlayerData_v1_studio"
local KEY_PREFIX = "Player_"
local PACKAGES_WAIT = 10
local LAST_SEEN_INTERVAL = 30 -- как часто отмечать lastSeen у игроков в сети

type Profile = {
	Data: Types.PlayerData,
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
	AddUserId: (self: any, userId: number) -> (),
	Reconcile: (self: any) -> (),
	EndSession: (self: any) -> (),
	IsActive: (self: any) -> boolean,
	Save: (self: any) -> (),
}

local DataService = {
	Name = "DataService",
	PlayerLoaded = Signal.new() :: Signal.Signal<Player, Types.PlayerData>,
}

local store: any = nil
local liveStore: any = nil -- только в Studio: источник первой копии
local profiles: { [Player]: Profile } = {}

local function log(message: string)
	print(`[SlimeWorld][DataService] {message}`)
end

-- Studio: новый тестовый профиль начинается с копии живого (GetAsync сеанс не открывает и ничего не пишет).
local function replaceData(active: Profile, source: any)
	table.clear(active.Data :: any)
	for key, value in source do
		(active.Data :: any)[key] = value
	end
end

local function seedFromLive(player: Player, active: Profile, force: boolean?)
	if liveStore == nil or ((active :: any).SessionLoadCount > 1 and not force) then
		return
	end
	local ok, live = pcall(function()
		return liveStore:GetAsync(`{KEY_PREFIX}{player.UserId}`)
	end)
	if ok and live and type(live.Data) == "table" then
		replaceData(active, live.Data)
		log(`studio profile seeded from live data for {player.Name}`)
	end
end

local function loadProfile(player: Player)
	local profile: Profile? = store:StartSessionAsync(`{KEY_PREFIX}{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile == nil then
		if player.Parent == Players then
			player:Kick("Could not load your data. Please rejoin.")
		end
		return
	end
	local active = profile :: Profile

	active:AddUserId(player.UserId) -- GDPR
	seedFromLive(player, active)
	active:Reconcile()

	local migrated, reason = Migrations.run(active.Data :: any)
	if not migrated then
		warn(`[SlimeWorld][DataService] migration failed for {player.UserId}: {reason}`)
		active:EndSession()
		player:Kick("Your data is from a newer game version. Please rejoin later.")
		return
	end

	-- Битые значения (NaN, исчезнувшие виды и предметы) чиним до того, как их увидят сервисы.
	local checked, fixes = pcall(Sanitize.run, active.Data, Template)
	if not checked then
		warn(`[SlimeWorld][DataService] sanitize failed for {player.UserId}: {fixes}`)
	elseif #fixes > 0 then
		warn(`[SlimeWorld][DataService] repaired profile {player.UserId}: {table.concat(fixes, "; ")}`)
	end

	active.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if player.Parent == Players then
			player:Kick("Your data session ended (joined on another server?). Please rejoin.")
		end
	end)

	if player.Parent ~= Players then
		active:EndSession()
		return
	end

	profiles[player] = active
	Net.fireClient("DataInit", player, active.Data)
	DataService.PlayerLoaded:Fire(player, active.Data) -- слушатели видят прежний lastSeen (RanchService: доход за отсутствие)
	active.Data.lastSeen = os.time()
	log(`loaded {player.Name}, sparks = {active.Data.sparks}`)
end

function DataService.Init(_self)
	local packages = ServerScriptService:WaitForChild("ServerPackages", PACKAGES_WAIT)
	assert(packages, "ServerPackages not found — run `wally install`")
	local ProfileStore = require(packages:WaitForChild("ProfileStore")) :: any
	if RunService:IsStudio() then
		store = ProfileStore.New(STUDIO_STORE_NAME, Template)
		liveStore = ProfileStore.New(STORE_NAME, Template)
	else
		store = ProfileStore.New(STORE_NAME, Template)
	end
end

function DataService.Start(_self)
	Players.PlayerAdded:Connect(loadProfile)
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			if profile:IsActive() then
				profile.Data.lastSeen = os.time()
			end
			profile:EndSession()
		end
	end)
	-- Отметка «был в сети» пишется прямо в профиль (клиенту не нужна): после сбоя сервера
	-- доход загонов за отсутствие считается от последней минуты игры, а не от входа.
	task.spawn(function()
		while true do
			task.wait(LAST_SEEN_INTERVAL)
			for _, profile in profiles do
				if profile:IsActive() then
					profile.Data.lastSeen = os.time()
				end
			end
		end
	end)
end

function DataService.Get(_self, player: Player): Types.PlayerData?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

function DataService.Update(_self, player: Player, path: { string }, transform: (old: any) -> any): boolean
	local profile = profiles[player]
	if profile == nil or not profile:IsActive() then
		return false
	end
	local newValue = transform(PathUtil.get(profile.Data, path))
	if not PathUtil.set(profile.Data, path, newValue) then
		warn(`[SlimeWorld][DataService] invalid path {table.concat(path, ".")}`)
		return false
	end
	Net.fireClient("DataDelta", player, path, newValue)
	return true
end

-- Внеочередное сохранение профиля (после покупки за Robux). Не блокирует: ProfileStore пишет в фоне.
function DataService.Save(_self, player: Player): boolean
	local profile = profiles[player]
	if profile == nil or not profile:IsActive() then
		return false
	end
	local ok, err = pcall(function()
		profile:Save()
	end)
	if not ok then
		warn(`[SlimeWorld][DataService] save failed for {player.UserId}: {err}`)
	end
	return ok
end

-- Studio (dev-команда «profile»): подменить тестовый профиль чистым ("fresh") или копией живого ("live").
-- Действует со следующего Play. В опубликованной игре ничего не делает.
function DataService.ResetStudioProfile(_self, player: Player, kind: string): boolean
	local profile = profiles[player]
	if liveStore == nil or profile == nil then
		return false
	end
	if kind == "live" then
		seedFromLive(player, profile, true)
	else
		local function copy(value: any): any
			if type(value) ~= "table" then
				return value
			end
			local result = {}
			for k, v in value do
				result[k] = copy(v)
			end
			return result
		end
		replaceData(profile, copy(Template))
	end
	-- Копия живого профиля может быть старой схемы: сервисы этой же сессии ждут новую.
	profile:Reconcile()
	Migrations.run(profile.Data :: any)
	Sanitize.run(profile.Data, Template)
	return true
end

-- Профиль загружен и активен (ProcessReceipt выдаёт награду только в этом случае).
function DataService.IsReady(_self, player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and profile:IsActive()
end

return DataService
