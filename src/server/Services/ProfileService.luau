--!strict
--[[
	ProfileService — личное пространство игрока:
	  • SaveSettings(changes: { [key]: value }) — сервер проверяет каждое значение (Config/Settings) и сохраняет в data.settings;
	  • RedeemCode(code) -> { ok, reason?, rewards? } — промокоды из server/Config/Codes (клиент их не видит):
	      сначала членство в сообществе (CommunityService), затем проверка (Logic/Codes), выдача наград только сервером, отметка data.redeemedCodes[id];
	  • NewsSeen(id) — номер последней прочитанной новости (для значка «новое» на кнопке News).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Settings = require(Shared.Config.Settings)
local Items = require(Shared.Config.Items)
local News = require(Shared.Config.News)
local CodesLogic = require(Shared.Logic.Codes)
local Bubbles = require(Shared.Logic.Bubbles)
local Capacity = require(Shared.Logic.Capacity)

local Codes = require(script.Parent.Parent.Config.Codes)
local CommunityService = require(script.Parent.CommunityService)
local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)

local ProfileService = {
	Name = "ProfileService",
}

local function notify(player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

local function onSaveSettings(player: Player, changes: any)
	if DataService:Get(player) == nil then
		return
	end
	local count = 0
	for key, value in changes do
		count += 1
		if count > 20 then
			break
		end
		local normalized = if type(key) == "string" then Settings.validate(key, value) else nil
		if normalized ~= nil then
			DataService:Update(player, { "settings", key }, function()
				return normalized
			end)
		end
	end
end

-- Выдаёт награды; возвращает их описание для клиента.
local function grant(player: Player, rewards: { any }): { { kind: string, text: string, id: string? } }
	local given = {}
	for _, reward in rewards do
		if reward.kind ~= "food" then
			-- Всё, кроме еды, выдаёт общий RewardService (Sparks, материалы, скины, капсулы, рюкзаки).
			for _, item in RewardService:Grant(player, { { kind = reward.kind, id = reward.id, amount = reward.amount or reward.count or 1 } } :: any) do
				table.insert(given, item)
			end
		elseif reward.kind == "food" and reward.id and Items[reward.id] then
			local data = DataService:Get(player)
			if data then
				local bubbles = data.bubbles
				local placed = 0
				for _ = 1, reward.count or 1 do
					local nextBubbles = Bubbles.withInserted(bubbles, data.wandCapacity, { kind = "item", itemId = reward.id }, Capacity.stackMax(data))
					if nextBubbles == nil then
						break
					end
					bubbles = nextBubbles
					placed += 1
				end
				DataService:Update(player, { "bubbles" }, function()
					return bubbles
				end)
				if player.Character then
					player.Character:SetAttribute("Bubbles", Bubbles.encode(bubbles))
				end
				table.insert(given, { kind = "food", id = reward.id, text = if placed > 0 then `{placed} × {Items[reward.id].displayName}` else "Tank is full: the food did not fit" })
			end
		end
	end
	return given
end

-- Защита от перебора: WRONG_LIMIT неизвестных кодов подряд — пауза. Один запрос игрока за раз.
local WRONG_LIMIT = 6
local LOCK_SECONDS = 60
local checking: { [Player]: boolean } = {}
local wrong: { [Player]: { count: number, lockedUntil: number } } = {}

local MEMBER_REASON = {
	guest = "Join our community first, then try again",
	error = "Roblox did not answer. Please try again in a moment",
}

local function redeem(player: Player, input: string): any
	local state = wrong[player] or { count = 0, lockedUntil = 0 }
	wrong[player] = state
	if os.clock() < state.lockedUntil then
		return { ok = false, reason = `Too many tries. Wait {math.ceil(state.lockedUntil - os.clock())} s` }
	end
	if DataService:Get(player) == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local membership = CommunityService:Status(player)
	-- Сообщества ещё нет (unset) — условия вступления тоже нет: коды открыты всем.
	if membership ~= "member" and membership ~= "unset" then
		return { ok = false, reason = (MEMBER_REASON :: any)[membership], membership = membership }
	end
	-- Проверка сообщества ждала ответа Roblox: данные берём заново, дальше до отметки пауз нет.
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local code = CodesLogic.normalize(input)
	local def = Codes.byId[code]
	local ok, reason = CodesLogic.check(def, data, os.time())
	if not ok then
		if def == nil then
			state.count += 1
			if state.count >= WRONG_LIMIT then
				state.count = 0
				state.lockedUntil = os.clock() + LOCK_SECONDS
			end
		end
		return { ok = false, reason = reason }
	end
	state.count = 0
	-- Отметка до выдачи: двойной запрос не даст награду дважды.
	DataService:Update(player, { "redeemedCodes", (def :: any).id }, function()
		return true
	end)
	local given = grant(player, (def :: any).rewards)
	notify(player, "purchase", `Code {code} redeemed!`)
	return { ok = true, rewards = given }
end

local function onRedeem(player: Player, input: string): any
	if checking[player] then
		return { ok = false, reason = "Still checking the last code" }
	end
	checking[player] = true
	local ok, result = pcall(redeem, player, input)
	checking[player] = nil
	if not ok then
		warn(`[SlimeWorld][Codes] {result}`)
		return { ok = false, reason = "Something went wrong. Try again" }
	end
	return result
end

-- Dev-проверки Studio: тот же путь, что и Remote.
function ProfileService.Redeem(_self, player: Player, input: string): any
	return onRedeem(player, input)
end

function ProfileService.Start(_self)
	Players.PlayerRemoving:Connect(function(player)
		checking[player] = nil
		wrong[player] = nil
	end)
	Net.onServerEvent("SaveSettings", {
		function(value)
			return type(value) == "table"
		end,
	}, { perSecond = 3, burst = 6 }, onSaveSettings)

	Net.onServerInvoke("RedeemCode", {
		function(value)
			return Guard.string(value, 32)
		end,
	}, { perSecond = 1, burst = 3 }, onRedeem)

	Net.onServerEvent("NewsSeen", {
		function(value)
			return Guard.integer(value, 0, 1e6)
		end,
	}, { perSecond = 2, burst = 4 }, function(player: Player, id: number)
		local latest = News[1] and News[1].id or 0
		DataService:Update(player, { "newsSeen" }, function(old: number?)
			return math.max(old or 0, math.min(id, latest))
		end)
	end)
end

-- Для тестов: выдача наград без проверки кода.
ProfileService._grant = grant

return ProfileService
