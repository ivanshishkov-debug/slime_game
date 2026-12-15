--!strict
--[[
	RebirthService — перерождение ранчо (Logic/Rebirth). RebirthRequest() -> { ok, reason? }.
	Профиль переписывается по ключам через DataService:Update (клиент получает дельты), затем
	участок пересобирается (RanchService:Rebuild), заказы — заново (RequestService:Refill).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Bubbles = require(Shared.Logic.Bubbles)
local Rebirth = require(Shared.Logic.Rebirth)
local Template = require(script.Parent.Parent.Data.Template)

local DataService = require(script.Parent.DataService)
local RanchService = require(script.Parent.RanchService)
local VacuumService = require(script.Parent.VacuumService)
local RequestService = require(script.Parent.RequestService)

local RebirthService = {
	Name = "RebirthService",
}

local busy: { [Player]: boolean } = {}

local function onRequest(player: Player): any
	if busy[player] then
		return { ok = false, reason = "Busy" }
	end
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local ok, reason = Rebirth.check(data)
	if not ok then
		return { ok = false, reason = reason }
	end
	busy[player] = true
	-- Ошибка посреди пересборки не должна навсегда запереть перерождение (Net ловит её и отвечает отказом).
	task.delay(5, function()
		busy[player] = nil
	end)
	local fresh = Rebirth.apply(data, Template)
	for key, value in fresh do
		DataService:Update(player, { key }, function()
			return value
		end)
	end
	if player.Character then
		player.Character:SetAttribute("Bubbles", Bubbles.encode(fresh.bubbles))
	end
	RanchService:Rebuild(player)
	VacuumService:Refresh(player) -- пылесосы сбрасываются к стартовому, скины остаются
	RequestService:Refill(player)
	busy[player] = nil
	Net.fireClient("Notify", player, "discovery", `Rebirth {fresh.rebirths}! Sparks bonus x{Rebirth.multiplier(fresh.rebirths)}`)
	return { ok = true }
end

-- Для dev-команды «rebirth» (Studio) — тот же путь, что и Remote.
function RebirthService.Request(_self, player: Player): any
	return onRequest(player)
end

function RebirthService.Start(_self)
	Net.onServerInvoke("RebirthRequest", {}, { perSecond = 1, burst = 1 }, onRequest)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return RebirthService
