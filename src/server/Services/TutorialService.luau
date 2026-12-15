--!strict
--[[
	TutorialService — прогресс обучения с гидом (Config/Tutorial), data.tutorial = { step, done, rewarded }.
	TutorialAction(action, step):
	  "next"    — шаг step пройден. Принимается только текущий шаг; если у шага есть счётчик (goal.kind = "metric"),
	              сервер проверяет его сам. После последнего — done и награда (один раз за всю игру);
	  "skip"    — закончить обучение без награды;
	  "restart" — пройти заново из настроек (награда второй раз не выдаётся).
	Обучение ничего не запирает: играть можно, не слушая гида.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Tutorial = require(Shared.Config.Tutorial)
local Goals = require(Shared.Logic.Goals)
local Guard = require(Shared.Util.Guard)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)

local TutorialService = {
	Name = "TutorialService",
}

local function set(player: Player, value: any)
	DataService:Update(player, { "tutorial" }, function()
		return value
	end)
end

local function onAction(player: Player, action: string, step: number)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	local state = data.tutorial
	if action == "restart" then
		set(player, { step = 1, done = false, rewarded = state.rewarded })
	elseif action == "skip" then
		set(player, { step = 1, done = true, rewarded = state.rewarded })
	elseif not state.done and step == state.step then
		local def = Tutorial.STEPS[step]
		if def == nil then
			set(player, { step = 1, done = true, rewarded = state.rewarded })
			return
		end
		if def.goal.kind == "metric" and Goals.metric(data, def.goal.name :: string) < (def.goal.count or 1) then
			return
		end
		if step < #Tutorial.STEPS then
			set(player, { step = step + 1, done = false, rewarded = state.rewarded })
			return
		end
		-- Отметка о награде пишется раньше самой награды: повторный запрос ничего не удвоит.
		set(player, { step = 1, done = true, rewarded = true })
		if not state.rewarded then
			RewardService:Grant(player, { { kind = "sparks", amount = Tutorial.REWARD_SPARKS } })
			Net.fireClient("Notify", player, "discovery", `Button's farewell gift: +{Tutorial.REWARD_SPARKS} Sparks`)
		end
	end
end

-- Dev-проверки Studio: тот же путь, что и Remote.
function TutorialService.Action(_self, player: Player, action: string, step: number)
	onAction(player, action, step)
end

function TutorialService.Start(_self)
	Net.onServerEvent("TutorialAction", {
		function(value)
			return value == "next" or value == "skip" or value == "restart"
		end,
		function(value)
			return Guard.integer(value, 1, 64)
		end,
	}, { perSecond = 3, burst = 6 }, onAction)
end

return TutorialService
