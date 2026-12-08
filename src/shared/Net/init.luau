--!strict
--[[
	Net — обёртка над Remotes.

	Сервер:
		Net.onServerEvent(name, spec, rate, handler)    -- handler(player, ...validated args)
		Net.onServerInvoke(name, spec, rate, handler)   -- handler(player, ...) -> any; отказ → { ok = false, reason = "rejected" }
		Net.fireClient(name, player, ...) / Net.fireAllClients(name, ...)
	Клиент:
		Net.fireServer(name, ...) / Net.invokeServer(name, ...) / Net.onClientEvent(name, handler)

	spec — массив валидаторов по позициям аргументов: { (value: unknown) -> boolean }.
	Лишние аргументы, неверные типы и превышение лимита → запрос отклоняется до вызова handler.
	Сервер при первом require создаёт ReplicatedStorage.Remotes со всеми Remotes каталога; клиент их ждёт.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Remotes)
local RateLimiter = require(script.Parent.Util.RateLimiter)

export type Validator = (value: unknown) -> boolean
export type ArgSpec = { Validator }
export type RateSpec = { perSecond: number, burst: number? }

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"
local CLIENT_WAIT_TIMEOUT = 30
local REJECTED = table.freeze({ ok = false, reason = "rejected" })
local REJECT_LOG_INTERVAL = 10 -- секунд между логами отказов на игрока и Remote

local CLASS_BY_KIND = {
	Event = "RemoteEvent",
	Function = "RemoteFunction",
	Unreliable = "UnreliableRemoteEvent",
}

local Net = {}

local folder: Folder? = nil
local limiters: { RateLimiter.RateLimiter } = {}
local lastRejectLog: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local cleanupConnected = false

local function getFolder(): Folder
	if folder then
		return folder
	end
	if IS_SERVER then
		-- Все Remotes из каталога создаются сразу, папка публикуется уже заполненной:
		-- клиент может ждать любой Remote, даже если сервер ещё ни разу его не вызывал.
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		for name, kind in Remotes do
			local remote = Instance.new(CLASS_BY_KIND[kind])
			remote.Name = name
			remote.Parent = created
		end
		created.Parent = ReplicatedStorage
		folder = created
	else
		local found = ReplicatedStorage:WaitForChild(FOLDER_NAME, CLIENT_WAIT_TIMEOUT)
		assert(found and found:IsA("Folder"), "[Net] Remotes folder not found")
		folder = found
	end
	return folder :: Folder
end

local function getRemote(name: string): Instance
	local kind = Remotes[name]
	assert(kind ~= nil, `[Net] unknown remote "{name}" — declare it in Net/Remotes`)
	local parent = getFolder()
	local remote = if IS_SERVER then parent:FindFirstChild(name) else parent:WaitForChild(name, CLIENT_WAIT_TIMEOUT)
	assert(remote ~= nil, `[Net] remote "{name}" ({kind}) not found`)
	return remote :: Instance
end

local function ensureCleanup()
	if cleanupConnected then
		return
	end
	cleanupConnected = true
	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter:remove(player)
		end
	end)
end

local function logReject(player: any, remoteName: string, reason: string)
	local key = remoteName
	local perPlayer = lastRejectLog[player]
	if perPlayer == nil then
		perPlayer = {}
		lastRejectLog[player] = perPlayer
	end
	local now = os.clock()
	if (perPlayer[key] or -math.huge) + REJECT_LOG_INTERVAL <= now then
		perPlayer[key] = now
		local who = if typeof(player) == "Instance" then (player :: Player).Name else tostring(player)
		warn(`[Net] rejected {remoteName} from {who}: {reason}`)
	end
end

-- Проверка аргументов по spec. Экспортируется для тестов.
function Net.validateArgs(spec: ArgSpec, ...: any): (boolean, string?)
	local count = select("#", ...)
	if count > #spec then
		return false, `too many args ({count} > {#spec})`
	end
	for index, validator in spec do
		local value = (select(index, ...))
		if not validator(value) then
			return false, `arg #{index} invalid`
		end
	end
	return true, nil
end

-- Обёртка «проверка → лимит → handler». Экспортируется для тестов.
-- onReject вызывается при отказе и возвращает значение для RemoteFunction.
function Net.guard<R>(
	remoteName: string,
	spec: ArgSpec,
	rate: RateSpec,
	handler: (player: any, ...any) -> R,
	onReject: () -> R
): (player: any, ...any) -> R
	local limiter = RateLimiter.new(rate.perSecond, rate.burst)
	table.insert(limiters, limiter)
	if IS_SERVER then
		ensureCleanup()
	end

	return function(player: any, ...: any): R
		if not limiter:allow(player) then
			logReject(player, remoteName, "rate limit")
			return onReject()
		end
		local ok, reason = Net.validateArgs(spec, ...)
		if not ok then
			logReject(player, remoteName, reason or "invalid args")
			return onReject()
		end
		return handler(player, ...)
	end
end

-- ===== Сервер =====

function Net.onServerEvent(name: string, spec: ArgSpec, rate: RateSpec, handler: (player: Player, ...any) -> ())
	assert(IS_SERVER, "[Net] onServerEvent is server-only")
	local remote = getRemote(name)
	assert(remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent"), `[Net] {name} is not an event`)
	local guarded = Net.guard(name, spec, rate, handler, function() end)
	local event: any = remote
	event.OnServerEvent:Connect(guarded)
end

function Net.onServerInvoke(name: string, spec: ArgSpec, rate: RateSpec, handler: (player: Player, ...any) -> any)
	assert(IS_SERVER, "[Net] onServerInvoke is server-only")
	local remote = getRemote(name)
	assert(remote:IsA("RemoteFunction"), `[Net] {name} is not a function`)
	local guarded = Net.guard(name, spec, rate, handler, function(): any
		return REJECTED
	end)
	remote.OnServerInvoke = function(player: Player, ...: any): any
		local ok, result = pcall(guarded, player, ...)
		if not ok then
			warn(`[Net] {name} handler error: {result}`)
			return REJECTED
		end
		return result
	end
end

function Net.fireClient(name: string, player: Player, ...: any)
	assert(IS_SERVER, "[Net] fireClient is server-only")
	local remote: any = getRemote(name)
	remote:FireClient(player, ...)
end

function Net.fireAllClients(name: string, ...: any)
	assert(IS_SERVER, "[Net] fireAllClients is server-only")
	local remote: any = getRemote(name)
	remote:FireAllClients(...)
end

-- ===== Клиент =====

function Net.fireServer(name: string, ...: any)
	assert(not IS_SERVER, "[Net] fireServer is client-only")
	local remote: any = getRemote(name)
	remote:FireServer(...)
end

function Net.invokeServer(name: string, ...: any): any
	assert(not IS_SERVER, "[Net] invokeServer is client-only")
	local remote = getRemote(name)
	assert(remote:IsA("RemoteFunction"), `[Net] {name} is not a function`)
	return remote:InvokeServer(...)
end

function Net.onClientEvent(name: string, handler: (...any) -> ()): RBXScriptConnection
	assert(not IS_SERVER, "[Net] onClientEvent is client-only")
	local remote: any = getRemote(name)
	return remote.OnClientEvent:Connect(handler)
end

if IS_SERVER then
	getFolder()
end

return Net
