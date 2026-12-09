--!strict
--[[
	RequestService — заказы рынка (Logic/Requests). У игрока до Requests.SLOTS заказов «привези N штук → Sparks».
	RequestDeliver(index) -> { ok, reason? }: забирает ресурсы из пузырей, платит награду, ставит новый заказ.
	Список дополняется при загрузке профиля и после каждой сдачи.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Bubbles = require(Shared.Logic.Bubbles)
local Requests = require(Shared.Logic.Requests)
local Rebirth = require(Shared.Logic.Rebirth)

local DataService = require(script.Parent.DataService)

local RequestService = {
	Name = "RequestService",
}

local random = Random.new()

local function refill(player: Player)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	local list = Requests.fill(data, random)
	DataService:Update(player, { "requests" }, function()
		return list
	end)
end

local function onDeliver(player: Player, index: number): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local request = data.requests[index]
	if request == nil then
		return { ok = false, reason = "No such request" }
	end
	local reward = math.floor(request.reward * Rebirth.multiplier(data.rebirths) + 0.5)
	local newBubbles = Requests.take(data.bubbles, request.itemId, request.count)
	if newBubbles == nil then
		local have = Requests.countIn(data.bubbles, request.itemId)
		return { ok = false, reason = `Need {request.count} {Items[request.itemId].displayName} (have {have})` }
	end

	DataService:Update(player, { "bubbles" }, function()
		return newBubbles
	end)
	if player.Character then
		player.Character:SetAttribute("Bubbles", Bubbles.encode(newBubbles))
	end
	DataService:Update(player, { "sparks" }, function(old: number)
		return old + reward
	end)
	DataService:Update(player, { "stats", "earned" }, function(old: number)
		return (old or 0) + reward
	end)
	DataService:Update(player, { "stats", "requests" }, function(old: number?)
		return (old or 0) + 1
	end)
	-- Сданный заказ убираем и дополняем список новым (другим ресурсом, если есть выбор).
	local remaining = table.clone(data.requests)
	table.remove(remaining, index)
	DataService:Update(player, { "requests" }, function()
		return Requests.fill({ mellowdex = data.mellowdex, requests = remaining }, random)
	end)

	Net.fireClient("Notify", player, "purchase", `Request done: +{reward} Sparks`)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Net.fireAllClients("FxEvent", "sell", root.Position)
	end
	return { ok = true }
end

function RequestService.Refill(_self, player: Player)
	refill(player)
end

function RequestService.Start(_self)
	DataService.PlayerLoaded:Connect(refill)
	Net.onServerInvoke("RequestDeliver", {
		function(value)
			return Guard.integer(value, 1, Requests.SLOTS)
		end,
	}, { perSecond = 2, burst = 4 }, onDeliver)
end

return RequestService
