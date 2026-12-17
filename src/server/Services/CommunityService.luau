--!strict
--[[
	CommunityService — состоит ли игрок в официальном сообществе (Config/Community).
	Проверяет только сервер. Ответ клиента «я вступил» ничего не решает.

	CommunityService:Status(player) -> "member" | "guest" | "error" | "unset"
	  member — подтверждено Roblox (запоминается до выхода игрока);
	  guest  — не состоит; после вступления можно проверить ещё раз;
	  error  — Roblox не ответил: награду не выдаём, предлагаем повторить;
	  unset  — сообщество ещё не создано (GROUP_ID = 0).
	Player:IsInGroupAsync запоминает первый ответ на сервере, поэтому «не состоит» перепроверяем через
	GroupService:GetGroupsAsync — иначе вступивший посреди игры ждал бы перезахода.

	Studio: атрибут игрока DevMember = "yes" | "no" | "error" имитирует ответ (в опубликованной игре не читается).
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Community = require(Shared.Config.Community)
local Net = require(Shared.Net)

local ATTEMPTS = 2
local RETRY_DELAY = 0.6

local CommunityService = {
	Name = "CommunityService",
}

local confirmed: { [Player]: boolean } = {}

local function ask(call: () -> boolean): (boolean, boolean)
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(call)
		if ok then
			return true, result
		end
		warn(`[SlimeWorld][Community] membership check failed ({attempt}/{ATTEMPTS}): {result}`)
		if attempt < ATTEMPTS then
			task.wait(RETRY_DELAY)
		end
	end
	return false, false
end

function CommunityService.Status(_self, player: Player): string
	if RunService:IsStudio() then
		local simulated = player:GetAttribute("DevMember")
		if simulated == "yes" then
			return "member"
		elseif simulated == "no" then
			return "guest"
		elseif simulated == "error" then
			return "error"
		end
	end
	if Community.GROUP_ID <= 0 then
		return "unset"
	end
	if confirmed[player] then
		return "member"
	end
	local ok, inside = ask(function()
		return player:IsInGroupAsync(Community.GROUP_ID)
	end)
	if not inside then
		local okList, inList = ask(function()
			for _, group in GroupService:GetGroupsAsync(player.UserId) do
				if group.Id == Community.GROUP_ID then
					return true
				end
			end
			return false
		end)
		ok, inside = ok or okList, inList
		-- Список не пришёл, а первый ответ мог устареть: честнее попросить повторить, чем отказать.
		if not okList then
			ok = false
		end
	end
	if inside then
		confirmed[player] = if player.Parent then true else nil
		return "member"
	end
	return if ok then "guest" else "error"
end

function CommunityService.Start(_self)
	Net.onServerInvoke("CommunityCheck", {}, { perSecond = 0.5, burst = 4 }, function(player: Player)
		return { status = CommunityService:Status(player) }
	end)
	Players.PlayerRemoving:Connect(function(player)
		confirmed[player] = nil
	end)
end

return CommunityService
