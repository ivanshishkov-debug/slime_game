--!strict
--[[
	DailyService — ежедневная награда за вход и задания дня (Logic/Daily).
	  • при загрузке профиля и раз в минуту — выдаёт задания нового дня (base = текущая статистика);
	  • DailyClaim(0) — награда дня (серия), DailyClaim(1..3) — награда выполненного задания.
	День — сутки UTC по серверным часам. Награды не идут в stats.earned (см. Logic/Daily).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Daily = require(Shared.Logic.Daily)

local DataService = require(script.Parent.DataService)

local REFRESH_INTERVAL = 60

local DailyService = {
	Name = "DailyService",
}

local function today(): number
	return Daily.dayOf(os.time())
end

local function stateOf(data: any): Daily.State
	return data.daily or Daily.empty()
end

local function refresh(player: Player)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	local nextState = Daily.refresh(stateOf(data), today(), data.stats :: any)
	if nextState then
		DataService:Update(player, { "daily" }, function()
			return nextState
		end)
	end
end

local function addSparks(player: Player, amount: number)
	DataService:Update(player, { "sparks" }, function(old: number)
		return old + amount
	end)
end

local function onClaim(player: Player, index: number): any
	refresh(player)
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local state = stateOf(data)
	local day = today()

	if index == 0 then
		local nextState, reward = Daily.claim(state, day)
		if nextState == nil then
			return { ok = false, reason = "Already claimed today — come back tomorrow" }
		end
		DataService:Update(player, { "daily" }, function()
			return nextState
		end)
		addSparks(player, reward)
		Net.fireClient("Notify", player, "purchase", `Day {nextState.streak} reward: +{reward} Sparks`)
		return { ok = true, reward = reward }
	end

	local quest = state.quests[index]
	if quest == nil then
		return { ok = false, reason = "No such quest" }
	end
	if quest.claimed then
		return { ok = false, reason = "Already claimed" }
	end
	if not Daily.isComplete(quest, data.stats :: any) then
		return { ok = false, reason = "Not finished yet" }
	end
	local def = Daily.def(quest.id) :: Daily.QuestDef
	local quests = table.clone(state.quests)
	quests[index] = { id = quest.id, base = quest.base, claimed = true }
	DataService:Update(player, { "daily", "quests" }, function()
		return quests
	end)
	addSparks(player, def.reward)
	Net.fireClient("Notify", player, "purchase", `Quest done: +{def.reward} Sparks`)
	return { ok = true, reward = def.reward }
end

function DailyService.Start(_self)
	DataService.PlayerLoaded:Connect(refresh)
	Net.onServerInvoke("DailyClaim", {
		function(value)
			return Guard.integer(value, 0, Daily.QUEST_COUNT)
		end,
	}, { perSecond = 2, burst = 4 }, onClaim)

	-- Смена суток у тех, кто играет через полночь UTC.
	task.spawn(function()
		while true do
			task.wait(REFRESH_INTERVAL)
			for _, player in Players:GetPlayers() do
				refresh(player)
			end
		end
	end)
end

return DailyService
