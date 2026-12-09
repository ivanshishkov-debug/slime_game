--!strict
--[[
	Единый каталог Remotes. Добавлять Remote можно только здесь.
	kind: "Event" (RemoteEvent) | "Function" (RemoteFunction, только C→S) | "Unreliable" (UnreliableRemoteEvent)
	Описание аргументов и проверок — в SlimeWorld/01_ARCHITECTURE/NETWORK_ARCHITECTURE.md.
]]

export type RemoteKind = "Event" | "Function" | "Unreliable"

local Remotes: { [string]: RemoteKind } = table.freeze({
	-- C → S
	WandCapture = "Event",
	WandRelease = "Event",
	ShopPurchase = "Function",
	Travel = "Event", -- (dest: "shop"|"sell"|"home") быстрый телепорт из HUD, кулдаун 4 с
	RebirthRequest = "Function", -- () -> { ok, reason? }: перерождение ранчо (Logic/Rebirth)
	RequestDeliver = "Function", -- (index 1..3) -> { ok, reason? }: сдать заказ рынка
	DevCommand = "Event", -- только Studio: клиент шлёт dev-команду (сервер в опубликованной игре её игнорирует)
	-- S → C
	DataInit = "Event",
	DataDelta = "Event",
	MarketPrices = "Event",
	Notify = "Event",
	FxEvent = "Unreliable",
})

return Remotes
