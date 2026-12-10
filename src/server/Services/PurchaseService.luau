--!strict
--[[
	PurchaseService — покупки за Robux (SHOP_SYSTEM.md, ROBLOX_PURCHASE_SETUP.md). Вся выдача — только здесь, на сервере.

	Клиент может только попросить показать окно покупки:
	  StoreAction("buy", itemId) -> { ok, reason?, state? }   state: "prompted" | "granted" (песочница Studio)
	  StoreAction("refresh")     -> { ok }                    перепроверить владение gamepasses
	Сервер сообщает итог: StoreEvent(kind, itemId, lines?)    kind: "granted" | "cancelled" | "failed" | "revoked"

	Gamepasses: владение проверяет MarketplaceService.UserOwnsGamePassAsync при входе (и по "refresh").
	  Кэш data.store.passes нужен, чтобы игрок не терял перк, если сервис Roblox недоступен.
	  Ответ «не владеет» (успешный) снимает перк — так работает возврат Robux.
	Developer Products: награда выдаётся ТОЛЬКО в MarketplaceService.ProcessReceipt.
	  Обработанные PurchaseId хранятся в data.store.receipts → повтор того же чека ничего не выдаёт.
	  Игрок не в игре / профиль не загружен / ошибка → NotProcessedYet (Roblox повторит позже).
	Песочница Studio: товар с robloxId = 0 «покупается» без окна Roblox, через тот же путь выдачи
	  (для products — через тот же обработчик чека с PurchaseId "studio-…"). Только RunService:IsStudio().
]]

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Store = require(Shared.Config.Store)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local StoreRules = require(Shared.Logic.StoreRules)
local Capacity = require(Shared.Logic.Capacity)
local DataService = require(script.Parent.DataService)

local PurchaseService = {
	Name = "PurchaseService",
}

local IS_STUDIO = RunService:IsStudio()
local PENDING_TIMEOUT = 30 -- сек: пока окно покупки открыто, второе не показываем
local OWNERSHIP_TRIES = 3

local pending: { [Player]: { itemId: string, at: number } } = {}
-- Для тестов: подмена UserOwnsGamePassAsync (userId, passId) -> boolean (может бросить ошибку).
local ownsPass: (userId: number, passId: number) -> boolean = function(userId, passId)
	return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
end

local function log(message: string)
	print(`[SlimeWorld][Purchase] {message}`)
end

local function notify(player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

local function storeEvent(player: Player, kind: string, itemId: string, lines: { string }?)
	Net.fireClient("StoreEvent", player, kind, itemId, lines)
end

-- Косметика VIP / Collector видна всем: атрибуты игрока читают клиенты (VipController).
local function syncAttributes(player: Player)
	local data = DataService:Get(player)
	if data then
		player:SetAttribute("VIP", Capacity.isVip(data))
		player:SetAttribute("Collector", Capacity.isCollector(data))
	end
end

local function applyUpdates(player: Player, updates: { { path: { string }, value: any } })
	for _, update in updates do
		DataService:Update(player, update.path, function()
			return update.value
		end)
	end
end

-- Выдать gamepass (после подтверждения Roblox или в песочнице). Повторная выдача ничего не делает.
local function grantPass(player: Player, item: any, silent: boolean?): boolean
	local data = DataService:Get(player)
	if data == nil then
		return false
	end
	if Capacity.passOwned(data, item.id) then
		return true
	end
	local updates, lines = StoreRules.rewardUpdates(data, item, os.time())
	applyUpdates(player, updates)
	syncAttributes(player)
	DataService:Save(player)
	log(`{player.UserId} pass {item.id} granted`)
	if not silent then
		storeEvent(player, "granted", item.id, lines)
		notify(player, "purchase", `{item.displayName} unlocked!`)
	end
	return true
end

-- Снять gamepass (Roblox ответил, что игрок им не владеет: возврат). Скин перка тоже снимается.
local function revokePass(player: Player, item: any)
	local data = DataService:Get(player)
	if data == nil or not Capacity.passOwned(data, item.id) then
		return
	end
	local passes = table.clone(data.store.passes)
	passes[item.id] = nil
	DataService:Update(player, { "store", "passes" }, function()
		return passes
	end)
	local skinId = item.reward.skin
	if skinId and VacuumSkins.byId[skinId] and VacuumSkins.byId[skinId].store == item.id then
		DataService:Update(player, { "skins", "owned", skinId }, function()
			return nil
		end)
		if data.skins.equipped == skinId then
			DataService:Update(player, { "skins", "equipped" }, function()
				return VacuumSkins.DEFAULT
			end)
		end
	end
	syncAttributes(player)
	log(`{player.UserId} pass {item.id} revoked (not owned on Roblox)`)
	storeEvent(player, "revoked", item.id)
end

-- Сверка gamepasses с Roblox. Ошибка сервиса — кэш не трогаем.
local function refreshPasses(player: Player)
	for _, item in Store.ITEMS do
		if item.kind == "gamepass" and item.robloxId > 0 then
			local owned: boolean? = nil
			for attempt = 1, OWNERSHIP_TRIES do
				local ok, result = pcall(ownsPass, player.UserId, item.robloxId)
				if ok then
					owned = result == true
					break
				end
				warn(`[SlimeWorld][Purchase] ownership check {item.id} failed ({attempt}/{OWNERSHIP_TRIES}): {result}`)
				task.wait(attempt)
			end
			if player.Parent ~= Players then
				return
			end
			if owned == true then
				grantPass(player, item, true)
			elseif owned == false then
				revokePass(player, item)
			end
		end
	end
	syncAttributes(player)
end

-- Обработка чека Developer Product. itemOverride — песочница Studio (товар без robloxId).
local function handleReceipt(receipt: any, itemOverride: any?): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if player == nil or not DataService:IsReady(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local item = itemOverride or Store.byProductId[receipt.ProductId]
	if item == nil then
		warn(`[SlimeWorld][Purchase] unknown product {receipt.ProductId} — add it to Config/Store`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataService:Get(player) :: any
	local purchaseId = tostring(receipt.PurchaseId)
	if StoreRules.receiptSeen(data.store, purchaseId) then
		log(`{player.UserId} receipt {purchaseId} already granted — skipped`)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	-- Сначала считаем все изменения (ошибка здесь ничего не меняет), потом применяем вместе с отметкой чека.
	local ok, updates, lines = pcall(function()
		local list, text = StoreRules.rewardUpdates(data, item, os.time())
		local receipts, order = StoreRules.withReceipt(data.store, purchaseId, Store.RECEIPT_HISTORY)
		table.insert(list, { path = { "store", "receipts" }, value = receipts })
		table.insert(list, { path = { "store", "receiptOrder" }, value = order })
		return list, text
	end)
	if not ok then
		warn(`[SlimeWorld][Purchase] receipt {purchaseId} for {item.id} failed: {updates}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	applyUpdates(player, updates :: any)
	DataService:Save(player)
	pending[player] = nil
	log(`{player.UserId} receipt {purchaseId} → {item.id} granted`)
	storeEvent(player, "granted", item.id, lines :: any)
	if item.kind == "donation" then
		Net.fireAllClients("Notify", "discovery", `{player.DisplayName} supported SlimeWorld — thank you!`)
	else
		notify(player, "purchase", `{item.displayName}: {table.concat(lines :: any, ", ")}`)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function onStoreAction(player: Player, action: string, itemId: string?): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	if action == "refresh" then
		task.spawn(refreshPasses, player)
		return { ok = true }
	end
	local item = itemId and Store.byId[itemId]
	local status = StoreRules.status(data, item, os.time(), IS_STUDIO)
	if not status.canBuy then
		return { ok = false, reason = status.reason }
	end
	item = item :: any
	if item.robloxId <= 0 then
		-- Песочница: status.canBuy с robloxId = 0 возможен только в Studio.
		if not IS_STUDIO then
			return { ok = false, reason = "Coming soon" }
		end
		if item.kind == "gamepass" then
			grantPass(player, item)
		else
			local decision = handleReceipt({ PlayerId = player.UserId, ProductId = 0, PurchaseId = `studio-{HttpService:GenerateGUID(false)}` }, item)
			if decision ~= Enum.ProductPurchaseDecision.PurchaseGranted then
				return { ok = false, reason = "Purchase failed, try again" }
			end
		end
		return { ok = true, state = "granted", sandbox = true }
	end
	local current = pending[player]
	if current and os.clock() - current.at < PENDING_TIMEOUT then
		return { ok = false, reason = "Finish the open purchase first" }
	end
	pending[player] = { itemId = item.id, at = os.clock() }
	local ok, err = pcall(function()
		if item.kind == "gamepass" then
			MarketplaceService:PromptGamePassPurchase(player, item.robloxId)
		else
			MarketplaceService:PromptProductPurchase(player, item.robloxId)
		end
	end)
	if not ok then
		pending[player] = nil
		warn(`[SlimeWorld][Purchase] prompt {item.id} failed: {err}`)
		return { ok = false, reason = "Store is unavailable right now. Try again later." }
	end
	return { ok = true, state = "prompted" }
end

function PurchaseService.Start(_self)
	MarketplaceService.ProcessReceipt = function(receipt)
		local ok, decision = pcall(handleReceipt, receipt)
		if not ok then
			warn(`[SlimeWorld][Purchase] ProcessReceipt error: {decision}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		pending[player] = nil
		local item = Store.byPassId[passId]
		if item == nil then
			return
		end
		if purchased then
			-- Событие сервера надёжно, но владение всё равно сверяем при следующем входе.
			grantPass(player, item)
		else
			storeEvent(player, "cancelled", item.id)
		end
	end)

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		if player == nil then
			return
		end
		local item = Store.byProductId[productId]
		if not purchased then
			pending[player] = nil
			if item then
				storeEvent(player, "cancelled", item.id)
			end
		end
		-- Покупка прошла: награду выдаст ProcessReceipt (он же пришлёт StoreEvent "granted").
	end)

	DataService.PlayerLoaded:Connect(function(player: Player)
		syncAttributes(player)
		task.spawn(refreshPasses, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)

	Net.onServerInvoke("StoreAction", {
		function(value)
			return value == "buy" or value == "refresh"
		end,
		function(value)
			return value == nil or (Guard.string(value, 32) and Store.byId[value :: string] ~= nil)
		end,
	}, { perSecond = 2, burst = 4 }, onStoreAction)
end

-- ===== Для тестов и dev-команд (Studio) =====
PurchaseService._handleReceipt = handleReceipt
PurchaseService._onStoreAction = onStoreAction
PurchaseService._grantPass = grantPass
PurchaseService._revokePass = revokePass
PurchaseService._refreshPasses = refreshPasses
function PurchaseService._setOwnsPass(fn: (number, number) -> boolean)
	ownsPass = fn
end

return PurchaseService
