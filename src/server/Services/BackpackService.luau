--!strict
--[[
	BackpackService — скины рюкзака (Config/BackpackSkins).
	  • BackpackAction("buy" | "equip", id) -> { ok, reason? }; рюкзак сохраняется и переживает перерождение.
	  • Что нарисовать на спине, клиенты берут из атрибутов персонажа: Backpack (id скина) и BackpackView —
	    последние VIEW_MAX слаймов сумки (Logic/Bubbles.encode). Атрибут считается из настоящей data.slimeBag,
	    поэтому картинка не может разойтись с инвентарём, откуда бы сумку ни изменили (ловля, загон, перерождение).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BackpackSkins = require(Shared.Config.BackpackSkins)
local Bubbles = require(Shared.Logic.Bubbles)
local Guard = require(Shared.Util.Guard)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)

local VIEW_MAX = 5
local SYNC_EVERY = 0.25

local BackpackService = {
	Name = "BackpackService",
}

local function sync(player: Player)
	local data = DataService:Get(player)
	local character = player.Character
	if data == nil or character == nil then
		return
	end
	if character:GetAttribute("Backpack") ~= data.backpacks.equipped then
		character:SetAttribute("Backpack", data.backpacks.equipped)
	end
	-- Свежие — первыми: только что пойманный занимает самое видное место.
	local view = {}
	local bag = data.slimeBag
	for index = #bag, math.max(#bag - VIEW_MAX + 1, 1), -1 do
		table.insert(view, bag[index])
	end
	local encoded = Bubbles.encode(view)
	if character:GetAttribute("BackpackView") ~= encoded then
		character:SetAttribute("BackpackView", encoded)
	end
end

local function onAction(player: Player, action: string, id: string): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	if action == "buy" then
		local ok, reason = BackpackSkins.check(data, id)
		if not ok then
			return { ok = false, reason = reason }
		end
		local def = BackpackSkins.get(id)
		if not DataService:Update(player, { "sparks" }, function(old: number)
			return old - (def.cost :: number)
		end) then
			return { ok = false, reason = "Try again" }
		end
		DataService:Update(player, { "backpacks", "owned", id }, function()
			return true
		end)
		Net.fireClient("Notify", player, "purchase", `New backpack: {def.displayName}!`)
	elseif not data.backpacks.owned[id] then
		return { ok = false, reason = "Not unlocked" }
	end
	DataService:Update(player, { "backpacks", "equipped" }, function()
		return id
	end)
	sync(player)
	return { ok = true }
end

-- Dev-проверки Studio: тот же путь, что и Remote.
function BackpackService.Action(_self, player: Player, action: string, id: string): any
	return onAction(player, action, id)
end

function BackpackService.Start(_self)
	Net.onServerInvoke("BackpackAction", {
		function(value)
			return value == "buy" or value == "equip"
		end,
		function(value)
			return Guard.string(value, 24) and BackpackSkins.byId[value :: string] ~= nil
		end,
	}, { perSecond = 2, burst = 4 }, onAction)
	task.spawn(function()
		while true do
			task.wait(SYNC_EVERY)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(sync, player) -- сбой у одного игрока не должен остановить рюкзаки у всех
				if not ok then
					warn(`[SlimeWorld][BackpackService] sync failed for {player.Name}: {err}`)
				end
			end
		end
	end)
end

return BackpackService
