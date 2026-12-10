--!strict
--[[
	StoreController — API магазина для любого UI (SHOP_SYSTEM.md, раздел «Подключение дизайна Figma»).
	Здесь нет ни одного элемента интерфейса: карточки рисует ShopController (вкладка Store) или будущий UI.

	StoreController:GetCategories() -> { { id, displayName, description } }
	StoreController:GetItems(categoryId) -> { ItemView }   — товары категории со статусами для текущего игрока
	StoreController:Purchase(itemId)                       — попросить покупку; итог придёт сигналом
	StoreController:GetState(itemId) -> "idle" | "pending"
	StoreController:GetCapacity() -> Capacity.summary       — сумка, пузыри, стопка, наборы (used / max)
	StoreController:GetBoosterLeft() -> секунд временной сумки
	StoreController.Changed: Signal<>                      — что-то поменялось (данные, статусы, состояние) — перерисовать
	StoreController.PurchaseResult: Signal<itemId, ok, message, lines?>
	                                                       — успех / отмена / ошибка (для уведомлений)

	ItemView: { id, category, kind ("gamepass"|"product"|"donation"|"vacuum"|"upgrade"|"skin"),
	            currency ("Robux"|"Sparks"), displayName, description, icon, art (ImageAtlas), glyph, accent, badge?,
	            price, priceText, owned, canBuy, reason?, label, state }
	Клиент ничего не выдаёт: Purchase только просит сервер открыть окно Roblox (или песочницу в Studio).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Config = Shared:WaitForChild("Config")
local Store = require(Config:WaitForChild("Store"))
local Vacuums = require(Config:WaitForChild("Vacuums"))
local VacuumSkins = require(Config:WaitForChild("VacuumSkins"))
local Upgrades = require(Config:WaitForChild("Upgrades"))
local Logic = Shared:WaitForChild("Logic")
local StoreRules = require(Logic:WaitForChild("StoreRules"))
local Capacity = require(Logic:WaitForChild("Capacity"))
local Shop = require(Logic:WaitForChild("Shop"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local StoreController = {
	Name = "StoreController",
	Changed = Signal.new() :: Signal.Signal<()>,
	PurchaseResult = Signal.new() :: Signal.Signal<string, boolean, string, { string }?>,
}

local IS_STUDIO = RunService:IsStudio()
local PENDING_TIMEOUT = 45
local pendingSince: { [string]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function setPending(itemId: string, on: boolean)
	pendingSince[itemId] = if on then os.clock() else nil
	StoreController.Changed:Fire()
end

function StoreController.GetCategories(_self): { any }
	return Store.CATEGORIES
end

function StoreController.GetState(_self, itemId: string): string
	local since = pendingSince[itemId]
	if since and os.clock() - since < PENDING_TIMEOUT then
		return "pending"
	end
	return "idle"
end

local function robuxView(item: any, data: any): any
	local status = StoreRules.status(data, item, now(), IS_STUDIO)
	return {
		id = item.id,
		category = item.category,
		kind = item.kind,
		currency = "Robux",
		displayName = item.displayName,
		description = item.description,
		icon = item.icon,
		art = item.art,
		glyph = item.glyph,
		accent = item.accent,
		badge = item.badge,
		price = item.price,
		priceText = StoreRules.priceText(item),
		owned = status.owned,
		canBuy = status.canBuy,
		reason = status.reason,
		label = status.label,
		state = StoreController:GetState(item.id),
		sandbox = item.robloxId <= 0 and IS_STUDIO,
	}
end

local function sparksView(kind: string, id: string, category: string, name: string, description: string, price: number, owned: boolean, ok: boolean, reason: string?, glyph: string): any
	return {
		id = `{kind}:{id}`,
		ref = id,
		category = category,
		kind = kind,
		currency = "Sparks",
		displayName = name,
		description = description,
		icon = "",
		art = if kind == "upgrade" then `up_{id}` elseif kind == "vacuum" then "vacuum" elseif kind == "skin" then "skins" else nil,
		glyph = glyph,
		accent = "FFC83D",
		price = price,
		priceText = `{price} Sparks`,
		owned = owned,
		canBuy = ok,
		reason = reason,
		label = if owned then "Owned" elseif ok then `{price} Sparks` else (reason or "Locked"),
		state = StoreController:GetState(`{kind}:{id}`),
	}
end

function StoreController.GetItems(_self, categoryId: string): { any }
	local data = DataController:Get()
	if data == nil then
		return {}
	end
	local views = {}
	-- Товары за Sparks: ссылки на существующие конфиги, цены не дублируются.
	if categoryId == "vacuums" then
		for _, def in Vacuums.list do
			local ok, reason = Shop.checkVacuum(data, def.id)
			table.insert(views, sparksView("vacuum", def.id, categoryId, def.displayName, def.tagline, def.cost, data.vacuums.owned[def.id] == true, ok, reason, `P{def.power}`))
		end
	elseif categoryId == "skins" then
		for _, skin in VacuumSkins.list do
			local owned = data.skins.owned[skin.id] == true
			local source = if skin.store then "Store" elseif skin.exclusive then "Exploration" else "Capsule"
			local view = sparksView("skin", skin.id, categoryId, skin.displayName, skin.theme, 0, owned, false, `From {source}`, skin.rarity:sub(1, 1))
			view.priceText = source
			view.label = if owned then "Owned" else source
			table.insert(views, view)
		end
	elseif categoryId == "inventory" then
		for _, def in Upgrades do
			if def.category == "Bag" then
				local ok, reason = Shop.check(data, def.id, 0)
				table.insert(views, sparksView("upgrade", def.id, categoryId, def.displayName, def.description or "", def.cost, Shop.isOwned(data, def, 0), ok, reason, `+{(def :: any).bagSlots}`))
			end
		end
		table.sort(views, function(a, b)
			return a.price < b.price
		end)
	end
	for _, item in StoreRules.itemsIn(categoryId) do
		table.insert(views, robuxView(item, data))
	end
	return views
end

function StoreController.GetCapacity(_self): any
	local data = DataController:Get()
	return if data then Capacity.summary(data, now()) else nil
end

function StoreController.GetBoosterLeft(_self): number
	local data = DataController:Get()
	return if data then Capacity.tempBagLeft(data, now()) else 0
end

local function finish(itemId: string, ok: boolean, message: string, lines: { string }?)
	setPending(itemId, false)
	StoreController.PurchaseResult:Fire(itemId, ok, message, lines)
end

function StoreController.Purchase(_self, itemId: string)
	if StoreController:GetState(itemId) == "pending" then
		return
	end
	local kind, ref = string.match(itemId, "^(%a+):(.+)$")
	setPending(itemId, true)
	task.spawn(function()
		local result: any
		if kind == "vacuum" then
			result = Net.invokeServer("VacuumAction", "buy", ref)
		elseif kind == "upgrade" then
			result = Net.invokeServer("ShopPurchase", ref, 0)
		elseif kind == "skin" then
			result = { ok = false, reason = "Skins come from capsules, exploration and store perks" }
		else
			result = Net.invokeServer("StoreAction", "buy", itemId)
		end
		if type(result) ~= "table" and result ~= true then
			finish(itemId, false, "No answer from server, try again")
			return
		end
		local ok = result == true or result.ok == true
		if not ok then
			finish(itemId, false, result.reason or "Purchase failed")
		elseif kind ~= nil then
			finish(itemId, true, "Purchased!") -- за Sparks: ответ сразу
		end
		-- За Robux: итог (granted / cancelled) придёт StoreEvent — в песочнице он уже пришёл.
	end)
end

function StoreController.Start(_self)
	Net.onClientEvent("StoreEvent", function(kind: string, itemId: string, lines: { string }?)
		local item = Store.byId[itemId]
		local name = if item then item.displayName else itemId
		if kind == "granted" then
			finish(itemId, true, `{name}: thank you for your purchase!`, lines)
		elseif kind == "cancelled" then
			finish(itemId, false, "Purchase cancelled")
		elseif kind == "revoked" then
			finish(itemId, false, `{name} is no longer owned`)
		else
			finish(itemId, false, "Purchase failed — you were not charged twice; try again")
		end
	end)
	for _, key in { "store", "sparks", "vacuums", "skins", "upgrades", "slimeBag", "loadouts" } do
		DataController:Observe(key, function()
			StoreController.Changed:Fire()
		end)
	end
	-- Свежая проверка владения при открытии игры (сервер сам сверяет при входе; это на случай покупки на сайте).
	task.delay(5, function()
		if Players.LocalPlayer.Parent then
			Net.invokeServer("StoreAction", "refresh")
		end
	end)
end

return StoreController
