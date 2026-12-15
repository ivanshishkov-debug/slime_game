--!strict
--[[
	GoalsService — путь новичка и достижения (Config/Goals, Logic/Goals).
	  • Раз в секунду проверяет активный шаг пути каждого игрока; выполнен — награда, следующий шаг.
	    При входе все уже выполненные шаги закрываются разом с одним сообщением (старые профили).
	  • GoalClaim(id) -> { ok, reason?, rewards? } — забрать следующую ступень достижения.
	Отметка о выдаче пишется до награды: повторный запрос ничего не удвоит.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GoalsConfig = require(Shared.Config.Goals)
local Goals = require(Shared.Logic.Goals)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)

local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)
local RanchService = require(script.Parent.RanchService)

local CHECK_INTERVAL = 1

local GoalsService = {
	Name = "GoalsService",
}

local ready: { [Player]: boolean } = {}

-- Закрывает выполненные подряд шаги, не больше limit. Возвращает число шагов, сумму Sparks и последний шаг.
local function advance(player: Player, limit: number): (number, number, GoalsConfig.Step?)
	local steps, sparks = 0, 0
	local last: GoalsConfig.Step? = nil
	while steps < limit do
		local data = DataService:Get(player)
		if data == nil then
			break
		end
		local step, index = Goals.currentStep(data)
		if step == nil or not Goals.stepDone(data, step) then
			break
		end
		if not DataService:Update(player, { "guideStep" }, function()
			return index + 1
		end) then
			break
		end
		steps += 1
		sparks += step.reward
		last = step
	end
	if sparks > 0 then
		RewardService:Grant(player, { { kind = "sparks", amount = sparks } })
	end
	return steps, sparks, last
end

local function onLoaded(player: Player)
	local steps, sparks = advance(player, #GoalsConfig.JOURNEY)
	ready[player] = true
	local data = DataService:Get(player)
	local step = data and Goals.currentStep(data)
	if step and (step.id == "first_catch" or step.id == "first_sale") then
		task.delay(2, function()
			if step.id == "first_catch" then
				RanchService:StarterMellows(player)
			else
				RanchService:StarterFood(player) -- вышел, не докормив первого слайма
			end
		end)
	end
	if steps > 0 then
		task.delay(5, function()
			if player.Parent then
				Net.fireClient("Notify", player, "discovery", `Journey: {steps} goals already done, +{sparks} Sparks`)
			end
		end)
	end
end

local function onClaim(player: Player, id: string): any
	local data = DataService:Get(player)
	local def = GoalsConfig.byId[id]
	if data == nil or def == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local tier, index = Goals.nextTier(data, def)
	if tier == nil then
		return { ok = false, reason = "All done" }
	end
	if not Goals.canClaim(data, def) then
		return { ok = false, reason = "Not finished yet" }
	end
	if not DataService:Update(player, { "achievements", id }, function()
		return index
	end) then
		return { ok = false, reason = "Try again" }
	end
	local grants = { { kind = "sparks", amount = tier.sparks } }
	if tier.capsule then
		table.insert(grants, { kind = "capsule", amount = tier.capsule })
	end
	local rewards = RewardService:Grant(player, grants :: any)
	if index == #def.tiers then
		Net.fireAllClients("Notify", "discovery", `{player.DisplayName} completed "{def.title}"!`)
	end
	return { ok = true, rewards = rewards }
end

-- Для dev-проверок Studio — тот же путь, что и Remote GoalClaim.
function GoalsService.Claim(_self, player: Player, id: string): any
	return onClaim(player, id)
end

function GoalsService.Start(_self)
	DataService.PlayerLoaded:Connect(onLoaded)
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
	end)
	Net.onServerInvoke("GoalClaim", {
		function(value)
			return Guard.string(value, 24) and GoalsConfig.byId[value :: string] ~= nil
		end,
	}, { perSecond = 5, burst = 14 }, onClaim)
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			for player in ready do
				local steps, sparks, last = advance(player, 1)
				if steps > 0 and last then
					Net.fireClient("GoalEvent", player, "step", last.text, sparks)
					if last.id == "first_pen" then
						RanchService:StarterFood(player)
					end
				end
			end
		end
	end)
end

return GoalsService
