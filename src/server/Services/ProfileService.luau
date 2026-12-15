--!strict
--[[
	ProfileService — личное пространство игрока:
	  • SaveSettings(changes: { [key]: value }) — сервер проверяет каждое значение (Config/Settings) и сохраняет в data.settings;
	  • RedeemCode(code) -> { ok, reason?, rewards? } — промокоды из server/Config/Codes (клиент их не видит):
	      проверка (Logic/Codes), выдача наград только сервером, отметка data.redeemedCodes[id];
	  • NewsSeen(id) — номер последней прочитанной новости (для значка «новое» на кнопке News).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Settings = require(Shared.Config.Settings)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local Items = require(Shared.Config.Items)
local News = require(Shared.Config.News)
local CodesLogic = require(Shared.Logic.Codes)
local Capsule = require(Shared.Logic.Capsule)
local Bubbles = require(Shared.Logic.Bubbles)
local Capacity = require(Shared.Logic.Capacity)

local Codes = require(script.Parent.Parent.Config.Codes)
local DataService = require(script.Parent.DataService)

local ProfileService = {
	Name = "ProfileService",
}

local random = Random.new()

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
		if reward.kind == "sparks" and reward.amount then
			DataService:Update(player, { "sparks" }, function(old: number)
				return old + reward.amount
			end)
			table.insert(given, { kind = "sparks", text = `+{reward.amount} Sparks` })
		elseif reward.kind == "skin" and reward.id and VacuumSkins.byId[reward.id] then
			local data = DataService:Get(player)
			local skin = VacuumSkins.get(reward.id)
			if data and data.skins.owned[reward.id] then
				-- Уже есть — компенсация как за повтор из капсулы.
				local refund = Capsule.DUPLICATE_REFUND[skin.rarity] or 150
				DataService:Update(player, { "sparks" }, function(old: number)
					return old + refund
				end)
				table.insert(given, { kind = "sparks", text = `{skin.displayName} (owned) → +{refund} Sparks` })
			else
				DataService:Update(player, { "skins", "owned", reward.id }, function()
					return true
				end)
				table.insert(given, { kind = "skin", id = reward.id, text = `Skin: {skin.displayName}` })
			end
		elseif reward.kind == "capsule" then
			for _ = 1, reward.count or 1 do
				local skinId = Capsule.roll(random:NextNumber(), random:NextNumber())
				local data = DataService:Get(player)
				local skin = VacuumSkins.get(skinId)
				if data and data.skins.owned[skinId] then
					local refund = Capsule.DUPLICATE_REFUND[skin.rarity] or 150
					DataService:Update(player, { "sparks" }, function(old: number)
						return old + refund
					end)
					table.insert(given, { kind = "sparks", text = `Capsule: {skin.displayName} (owned) → +{refund} Sparks` })
				else
					DataService:Update(player, { "skins", "owned", skinId }, function()
						return true
					end)
					table.insert(given, { kind = "skin", id = skinId, text = `Capsule: {skin.displayName}` })
				end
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
				table.insert(given, { kind = "food", text = if placed > 0 then `{placed} × {Items[reward.id].displayName}` else "Tank is full: the food did not fit" })
			end
		end
	end
	return given
end

local function onRedeem(player: Player, input: string): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local code = CodesLogic.normalize(input)
	local def = Codes.byId[code]
	local ok, reason = CodesLogic.check(def, data, os.time())
	if not ok then
		return { ok = false, reason = reason }
	end
	-- Отметка до выдачи: двойной запрос не даст награду дважды.
	DataService:Update(player, { "redeemedCodes", (def :: any).id }, function()
		return true
	end)
	local given = grant(player, (def :: any).rewards)
	notify(player, "purchase", `Code {code} redeemed!`)
	return { ok = true, rewards = given }
end

function ProfileService.Start(_self)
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
