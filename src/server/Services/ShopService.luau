--!strict
--[[
	ShopService — покупка улучшений (ECONOMY.md). ShopPurchase(upgradeId, corralIndex) -> { ok, reason? }
	corralIndex: 1..3 для улучшений загона, иначе 0. Проверки — Logic/Shop (общие с клиентом).
]]

local Players = game:GetService("Players")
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
local ItemService = require(script.Parent.ItemService)
local Items = require(Shared.Config.Items)

local SENSOR_SELL_RANGE = 45 -- брошенный в Sell Station ресурс продаётся ближайшему игроку в этом радиусе

-- Улучшения загона → поле CorralData.
local CORRAL_FIELDS: { [string]: string } = {
	corral_level_2 = "level",
	auto_feeder = "feeder",
	auto_collector = "collector",
	high_walls = "highWalls",
}

local ShopService = {
	Name = "ShopService",
}

local function applyEffect(player: Player, def: any, corralIndex: number)
	local id = def.id
	if Shop.CORRAL_COUNT_FOR[id] then
		DataService:Update(player, { "ranch", "corrals" }, function(old: { any })
			local list = table.clone(old)
			table.insert(list, { level = 1, feeder = false, highWalls = false, collector = false, feederStock = { count = 0 }, creatures = {}, drops = {} })
			return list
		end)
		RanchService:AddCorral(player)
	elseif def.unlocksZone then
		DataService:Update(player, { "unlockedZones", def.unlocksZone }, function()
			return true
		end)
	elseif def.perCorral then
		local field = CORRAL_FIELDS[id]
		DataService:Update(player, { "ranch", "corrals", tostring(corralIndex), field }, function()
			return if field == "level" then 2 else true
		end)
		RanchService:RebuildCorral(player, corralIndex)
		return
	end
	-- Общий флаг владения (stamina_plus, puffer_pack читаются клиентом и сервером отсюда).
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
	for materialId, count in def.materials or {} do
		DataService:Update(player, { "materials", materialId }, function(old: number?)
			return math.max((old or 0) - count, 0)
		end)
	end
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
	sellPrompt.ObjectText = "Sell Station"
	sellPrompt.HoldDuration = 0
	sellPrompt.MaxActivationDistance = 12
	sellPrompt.RequiresLineOfSight = false
	sellPrompt.Parent = hub.sellBin
	sellPrompt.Triggered:Connect(function(player)
		MarketService:SellBubbles(player)
	end)
	-- Ресурсы можно и бросить в бак: продажа ближайшему игроку.
	hub.sellSensor.Touched:Connect(function(hit)
		local uid = hit:GetAttribute("ItemUid")
		if type(uid) ~= "string" then
			return
		end
		local item = ItemService:Get(uid)
		if item == nil or (item.kind ~= "Resource" and item.kind ~= "ChordGem") then
			return
		end
		-- Выручка — тому, кто бросил предмет (раньше её получал ближайший игрок); ничейный — ближайшему.
		local thrower = if item.protectedUserId then Players:GetPlayerByUserId(item.protectedUserId) else nil
		local best: Player?, bestDistance = thrower, SENSOR_SELL_RANGE
		for _, candidate in if thrower then {} else Players:GetPlayers() do
			local root = candidate.Character and candidate.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - hit.Position).Magnitude < bestDistance then
				best, bestDistance = candidate, (root.Position - hit.Position).Magnitude
			end
		end
		if best == nil then
			return
		end
		ItemService:Despawn(uid)
		Net.fireAllClients("FxEvent", "sell", hit.Position)
		local earned = MarketService:Sell(best, item.itemId, 1)
		if earned > 0 then
			Net.fireClient("Notify", best, "sale", `+{earned} Sparks ({Items[item.itemId].displayName})`)
		end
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
