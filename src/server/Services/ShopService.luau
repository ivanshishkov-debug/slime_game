--!strict
--[[
	ShopService — покупка улучшений (ECONOMY.md). ShopPurchase(upgradeId, corralIndex) -> { ok, reason? }
	corralIndex: 1..3 для улучшений загона, иначе 0. Проверки — Logic/Shop (общие с клиентом).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Upgrades = require(Shared.Config.Upgrades)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Shop = require(Shared.Logic.Shop)

local DataService = require(script.Parent.DataService)
local RanchService = require(script.Parent.RanchService)
local MapService = require(script.Parent.MapService)
local MarketService = require(script.Parent.MarketService)

local ShopService = {
	Name = "ShopService",
}

local function applyEffect(player: Player, def: any, corralIndex: number)
	local id = def.id
	if Shop.CORRAL_COUNT_FOR[id] then
		DataService:Update(player, { "ranch", "corrals" }, function(old: { any })
			local list = table.clone(old)
			table.insert(list, { level = 1, feeder = false, highWalls = false, feederStock = { count = 0 }, creatures = {}, drops = {} })
			return list
		end)
		RanchService:AddCorral(player)
	elseif Shop.CAPACITY_FOR[id] then
		local capacity = Shop.CAPACITY_FOR[id]
		DataService:Update(player, { "bubbles" }, function(old: { any })
			local list = table.clone(old)
			for slot = #list + 1, capacity do
				list[slot] = { kind = "empty" }
			end
			return list
		end)
		DataService:Update(player, { "wandCapacity" }, function()
			return capacity
		end)
	elseif id == "gate_gloomwood" then
		DataService:Update(player, { "unlockedZones", "gloomwood" }, function()
			return true
		end)
	elseif def.perCorral then
		local field = if id == "corral_level_2" then "level" elseif id == "auto_feeder" then "feeder" else "highWalls"
		DataService:Update(player, { "ranch", "corrals", tostring(corralIndex), field }, function()
			return if field == "level" then 2 else true
		end)
		RanchService:RebuildCorral(player, corralIndex)
		return
	end
	-- Общий флаг владения (wand_range, stamina_plus, puffer_pack читаются клиентом и сервером отсюда).
	DataService:Update(player, { "upgrades", id }, function()
		return 1
	end)
end

local function onPurchase(player: Player, upgradeId: string, corralIndex: number): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local ok, reason = Shop.check(data, upgradeId, corralIndex)
	if not ok then
		return { ok = false, reason = reason }
	end
	local def = Upgrades[upgradeId]
	DataService:Update(player, { "sparks" }, function(old: number)
		return old - def.cost
	end)
	applyEffect(player, def, corralIndex)
	Net.fireClient("Notify", player, "purchase", `Bought {def.displayName}!`)
	return { ok = true }
end

function ShopService.Start(_self)
	-- Хаб: киоск открывает магазин на клиенте (ShopController ловит промпт по имени), бак — продажа из пузырей.
	local hub = MapService:GetHub()
	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.Name = "ShopPrompt"
	shopPrompt.ActionText = "Open Shop"
	shopPrompt.ObjectText = "Shop"
	shopPrompt.HoldDuration = 0
	shopPrompt.MaxActivationDistance = 14
	shopPrompt.RequiresLineOfSight = false
	shopPrompt.Parent = hub.shop
	local sellPrompt = Instance.new("ProximityPrompt")
	sellPrompt.ActionText = "Sell resources"
	sellPrompt.ObjectText = "Exchange Bin"
	sellPrompt.HoldDuration = 0
	sellPrompt.MaxActivationDistance = 12
	sellPrompt.RequiresLineOfSight = false
	sellPrompt.Parent = hub.sellBin
	sellPrompt.Triggered:Connect(function(player)
		MarketService:SellBubbles(player)
	end)

	Net.onServerInvoke("ShopPurchase", {
		function(value)
			return Guard.string(value, 32) and Upgrades[value :: string] ~= nil
		end,
		function(value)
			return Guard.integer(value, 0, 3)
		end,
	}, { perSecond = 2, burst = 4 }, onPurchase)
end

return ShopService
