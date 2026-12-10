--!strict
--[[
	PurchaseFxController — праздник после успешной покупки (PROMPT 06b). Слушает StoreController.PurchaseResult,
	рисует UI/PurchaseFx. Новый магазин из Figma получит анимации бесплатно: они висят на результате покупки, а не на кнопке.
	  gamepass → «UNLOCKED!», product → «PURCHASED!», donation → «THANK YOU!» (+ сердечки), Sparks → искры летят в счётчик.
	  Покупки за Sparks (пылесос, Bag Stitching) — то же окно, короче.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Store = require(Config:WaitForChild("Store"))
local Vacuums = require(Config:WaitForChild("Vacuums"))
local Upgrades = require(Config:WaitForChild("Upgrades"))
local PurchaseFx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("PurchaseFx"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local StoreController = require(script.Parent:WaitForChild("StoreController"))

local PurchaseFxController = {
	Name = "PurchaseFxController",
}

local TITLES = { gamepass = "UNLOCKED!", product = "PURCHASED!", donation = "THANK YOU!" }

local function onResult(itemId: string, ok: boolean, _message: string, lines: { string }?)
	if not ok then
		return
	end
	-- Главное меню прячет все остальные экраны: праздник ждёт, пока игрок его закроет
	-- (так бывает, когда Roblox досылает чек при входе в игру).
	local player = Players.LocalPlayer
	while player:GetAttribute("MenuOpen") == true do
		player:GetAttributeChangedSignal("MenuOpen"):Wait()
	end
	task.wait(0.2)
	local item = Store.byId[itemId]
	local character = Players.LocalPlayer.Character
	if item then
		local accent = Color3.fromHex(item.accent)
		PurchaseFx.celebrate({
			art = item.art,
			glyph = item.glyph,
			accent = accent,
			title = TITLES[item.kind] or "PURCHASED!",
			name = item.displayName,
			lines = lines or {},
			kind = item.kind,
			sparks = item.reward.sparks,
		})
		PurchaseFx.worldBurst(character, accent)
		return
	end
	-- Покупки за Sparks: "vacuum:id" / "upgrade:id".
	local kind, ref = string.match(itemId, "^(%a+):(.+)$")
	if kind == "vacuum" and Vacuums.byId[ref :: string] then
		PurchaseFx.celebrate({ art = "vacuum", accent = Theme.COLORS.blue, title = "NEW VACUUM!", name = Vacuums.byId[ref :: string].displayName, lines = {}, kind = "product" })
	elseif kind == "upgrade" and Upgrades[ref :: string] then
		local def = Upgrades[ref :: string]
		PurchaseFx.celebrate({ art = `up_{def.id}`, accent = Theme.COLORS.pink, title = "UPGRADED!", name = def.displayName, lines = { def.description or "" }, kind = "product" })
	end
	PurchaseFx.worldBurst(character, Theme.COLORS.yellow)
end

function PurchaseFxController.Start(_self)
	StoreController.PurchaseResult:Connect(function(...)
		task.spawn(onResult, ...)
	end)
	-- Studio: показать анимацию без покупки — атрибут игрока DevPurchaseFx = itemId (dev-команда «purchasefx»).
	if game:GetService("RunService"):IsStudio() then
		local player = Players.LocalPlayer
		player:GetAttributeChangedSignal("DevPurchaseFx"):Connect(function()
			local id = player:GetAttribute("DevPurchaseFx")
			if type(id) == "string" and id ~= "" then
				local item = Store.byId[id]
				local lines = {}
				if item and item.reward.sparks then
					table.insert(lines, `+{item.reward.sparks} Sparks`)
				end
				task.spawn(onResult, id, true, "", lines)
			end
		end)
	end
end

return PurchaseFxController
