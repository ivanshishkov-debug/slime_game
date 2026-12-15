--!strict
--[[
	Daily — ежедневная награда за вход (серия до 7 дней по кругу) и 3 задания на день.
	Чистая логика без Roblox-сервисов (сервер — DailyService, клиент — DailyController).

	День — номер суток UTC (dayOf(unixTime)). Серия растёт, если забирать награду каждый день; пропуск — с начала.
	Задания считают прогресс как прирост stats.* с момента выдачи (base): ни один сервис не нужно трогать.
	Награды заданий и ежедневные не идут в stats.earned (иначе задание «заработай» кормило бы само себя).
]]

export type Quest = { id: string, base: number, claimed: boolean }
export type State = {
	lastClaimDay: number, -- день последней забранной ежедневной награды (0 — ни разу)
	streak: number, -- дней подряд на момент последней награды
	questDay: number, -- день, на который выданы задания
	quests: { Quest },
}
export type QuestDef = { id: string, stat: string, goal: number, reward: number, text: string }

local Daily = {}

Daily.SECONDS_PER_DAY = 86400
Daily.REWARDS = table.freeze({ 50, 75, 100, 150, 200, 250, 500 }) -- день 1..7 серии, дальше по кругу
Daily.QUEST_COUNT = 3

Daily.QUESTS = table.freeze({
	table.freeze({ id = "catch5", stat = "caught", goal = 5, reward = 60, text = "Catch 5 Mellows" }),
	table.freeze({ id = "catch12", stat = "caught", goal = 12, reward = 120, text = "Catch 12 Mellows" }),
	table.freeze({ id = "sell10", stat = "sold", goal = 10, reward = 70, text = "Sell 10 drops" }),
	table.freeze({ id = "sell25", stat = "sold", goal = 25, reward = 130, text = "Sell 25 drops" }),
	table.freeze({ id = "earn300", stat = "earned", goal = 300, reward = 80, text = "Earn 300 Sparks" }),
	table.freeze({ id = "defeat3", stat = "defeated", goal = 3, reward = 150, text = "Defeat 3 aggressive Mellows" }),
	table.freeze({ id = "chests2", stat = "chests", goal = 2, reward = 120, text = "Open 2 treasure chests" }),
	table.freeze({ id = "requests2", stat = "requests", goal = 2, reward = 100, text = "Complete 2 market requests" }),
} :: { QuestDef })

local byId: { [string]: QuestDef } = {}
for _, def in Daily.QUESTS do
	byId[def.id] = def
end

function Daily.dayOf(unixTime: number): number
	return math.floor(unixTime / Daily.SECONDS_PER_DAY)
end

function Daily.def(id: string): QuestDef?
	return byId[id]
end

function Daily.empty(): State
	return { lastClaimDay = 0, streak = 0, questDay = 0, quests = {} }
end

-- Можно ли забрать ежедневную награду сегодня.
function Daily.canClaim(state: State, today: number): boolean
	return state.lastClaimDay ~= today
end

-- Серия, которая будет после сегодняшней награды (1..∞), и сама награда.
function Daily.nextStreak(state: State, today: number): number
	if state.lastClaimDay == today - 1 then
		return state.streak + 1
	end
	return 1
end

function Daily.rewardFor(streak: number): number
	local index = ((math.max(streak, 1) - 1) % #Daily.REWARDS) + 1
	return Daily.REWARDS[index]
end

-- Забрать награду: новое состояние и Sparks; nil — уже забрано сегодня.
function Daily.claim(state: State, today: number): (State?, number)
	if not Daily.canClaim(state, today) then
		return nil, 0
	end
	local streak = Daily.nextStreak(state, today)
	local nextState = table.clone(state)
	nextState.lastClaimDay = today
	nextState.streak = streak
	return nextState, Daily.rewardFor(streak)
end

-- Набор заданий на день: детерминирован по номеру дня, без двух заданий на одну статистику.
function Daily.pick(day: number): { string }
	local rng = Random.new(day * 7919 + 17)
	local order = table.clone(Daily.QUESTS) :: { QuestDef }
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local picked, usedStats = {}, {}
	for _, def in order do
		if not usedStats[def.stat] then
			usedStats[def.stat] = true
			table.insert(picked, def.id)
			if #picked == Daily.QUEST_COUNT then
				break
			end
		end
	end
	return picked
end

-- Обновить задания, если наступил новый день (base — текущая статистика). nil — обновлять не нужно.
function Daily.refresh(state: State, today: number, stats: { [string]: number }): State?
	if state.questDay == today and #state.quests > 0 then
		return nil
	end
	local nextState = table.clone(state)
	nextState.questDay = today
	nextState.quests = {}
	for _, id in Daily.pick(today) do
		local def = byId[id]
		table.insert(nextState.quests, { id = id, base = stats[def.stat] or 0, claimed = false })
	end
	return nextState
end

function Daily.progress(quest: Quest, stats: { [string]: number }): (number, number)
	local def = byId[quest.id]
	if def == nil then
		return 0, 1
	end
	local done = math.clamp((stats[def.stat] or 0) - quest.base, 0, def.goal)
	return done, def.goal
end

function Daily.isComplete(quest: Quest, stats: { [string]: number }): boolean
	local done, goal = Daily.progress(quest, stats)
	return done >= goal
end

-- Сколько всего можно забрать прямо сейчас (награда дня + готовые задания) — для метки на кнопке.
function Daily.pendingCount(state: State, today: number, stats: { [string]: number }): number
	local n = if Daily.canClaim(state, today) then 1 else 0
	if state.questDay == today then
		for _, quest in state.quests do
			if not quest.claimed and Daily.isComplete(quest, stats) then
				n += 1
			end
		end
	end
	return n
end

return table.freeze(Daily)
