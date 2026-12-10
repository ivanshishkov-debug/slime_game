--!strict
--[[
	MarketService — общий на сервер рынок ресурсов (ECONOMY.md) и продажа.

	API:
		MarketService:PriceOf(itemId) -> number?        -- nil: предмет не продаётся (еда)
		MarketService:Sell(player, itemId, count) -> number   -- начисляет Sparks, возвращает выручку
		MarketService:SellBubbles(player) -> number     -- продаёт все ресурсы из пузырей
	Цены рассылаются всем каждые BROADCAST_INTERVAL (`MarketPrices`) и новому игроку при загрузке данных.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Gameplay = require(Shared.Config.Gameplay)
local Net = require(Shared.Net)
local Market = require(Shared.Logic.Market)
local Rebirth = require(Shared.Logic.Rebirth)
local Bubbles = require(Shared.Logic.Bubbles)

local DataService = require(script.Parent.DataService)

local M = Gameplay.Market

local MarketService = {
	Name = "MarketService",
}

local demand: { [string]: number } = {}

local function today(): number
	return math.floor(os.time() / 86400)
end

local function sellable(itemId: string): boolean
	local def = Items[itemId]
	return def ~= nil and def.basePrice ~= nil
end

function MarketService.PriceOf(_self, itemId: string): number?
	local def = Items[itemId]
	if def == nil or def.basePrice == nil then
		return nil
	end
	return Market.price(def.basePrice * Gameplay.Economy.SELL_MULT, demand[itemId] or M.DEMAND_START, Market.dailyMod(today(), itemId))
end

local function prices(): { [string]: number }
	local result = {}
	for itemId in Items do
		local price = MarketService:PriceOf(itemId)
		if price then
			result[itemId] = price
		end
	end
	return result
end

function MarketService.Sell(_self, player: Player, itemId: string, count: number): number
	if count <= 0 or not sellable(itemId) or DataService:Get(player) == nil then
		return 0
	end
	-- Цена считается поштучно: спрос падает с каждой продажей.
	local earned = 0
	for _ = 1, count do
		earned += MarketService:PriceOf(itemId) :: number
		demand[itemId] = Market.afterSale(demand[itemId] or M.DEMAND_START, 1)
	end
	-- Бонус перерождений (Logic/Rebirth).
	local data = DataService:Get(player) :: any
	earned = math.floor(earned * Rebirth.multiplier(data and data.rebirths) + 0.5)
	DataService:Update(player, { "sparks" }, function(old: number)
		return old + earned
	end)
	DataService:Update(player, { "stats", "sold" }, function(old: number)
		return old + count
	end)
	DataService:Update(player, { "stats", "earned" }, function(old: number)
		return old + earned
	end)
	return earned
end

function MarketService.SellBubbles(_self, player: Player): number
	local data = DataService:Get(player)
	if data == nil then
		return 0
	end
	local total, sold = 0, 0
	local current: { any } = {}
	for slot, bubble in data.bubbles do
		local b = bubble :: any
		if b.kind == "item" and sellable(b.itemId) then
			total += MarketService:Sell(player, b.itemId, b.count)
			sold += b.count
			current[slot] = { kind = "empty" }
		else
			current[slot] = table.clone(b)
		end
	end
	if sold == 0 then
		Net.fireClient("Notify", player, "warning", "Nothing to sell — catch resources (drops) first")
		return 0
	end
	DataService:Update(player, { "bubbles" }, function()
		return current
	end)
	if player.Character then
		player.Character:SetAttribute("Bubbles", Bubbles.encode(current))
	end
	Net.fireClient("Notify", player, "sale", `Sold {sold} for {total} Sparks`)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		Net.fireAllClients("FxEvent", "sell", root.Position)
	end
	return total
end

function MarketService.Start(_self)
	DataService.PlayerLoaded:Connect(function(player)
		Net.fireClient("MarketPrices", player, prices())
	end)
	task.spawn(function()
		local elapsed = 0
		while true do
			task.wait(M.RECOVERY_INTERVAL)
			for itemId, value in demand do
				demand[itemId] = Market.recover(value)
			end
			elapsed += M.RECOVERY_INTERVAL
			if elapsed >= M.BROADCAST_INTERVAL then
				elapsed = 0
				Net.fireAllClients("MarketPrices", prices())
			end
		end
	end)
end

return MarketService
