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
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local PathUtil = require(Shared.Util.PathUtil)

local Data = script.Parent.Parent.Data
local Template = require(Data.Template)
local Migrations = require(Data.Migrations)

local STORE_NAME = "PlayerData_v1"
local KEY_PREFIX = "Player_"
local PACKAGES_WAIT = 10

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
local profiles: { [Player]: Profile } = {}

local function log(message: string)
	print(`[SlimeWorld][DataService] {message}`)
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
	active:Reconcile()

	local migrated, reason = Migrations.run(active.Data :: any)
	if not migrated then
		warn(`[SlimeWorld][DataService] migration failed for {player.UserId}: {reason}`)
		active:EndSession()
		player:Kick("Your data is from a newer game version. Please rejoin later.")
		return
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
	DataService.PlayerLoaded:Fire(player, active.Data)
	log(`loaded {player.Name}, sparks = {active.Data.sparks}`)
end

function DataService.Init(_self)
	local packages = ServerScriptService:WaitForChild("ServerPackages", PACKAGES_WAIT)
	assert(packages, "ServerPackages not found — run `wally install`")
	local ProfileStore = require(packages:WaitForChild("ProfileStore")) :: any
	store = ProfileStore.New(STORE_NAME, Template)
end

function DataService.Start(_self)
	Players.PlayerAdded:Connect(loadProfile)
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profile:EndSession()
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

-- Профиль загружен и активен (ProcessReceipt выдаёт награду только в этом случае).
function DataService.IsReady(_self, player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and profile:IsActive()
end

return DataService
