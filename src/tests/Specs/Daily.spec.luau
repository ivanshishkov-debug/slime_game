--!strict
-- Daily — ежедневная награда и задания.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Daily = require(ReplicatedStorage.Shared.Logic.Daily)

return function(t)
	t.check("dayOf: same UTC day", Daily.dayOf(86400 * 100 + 5) == 100 and Daily.dayOf(86400 * 101 - 1) == 100)

	local fresh = Daily.empty()
	t.check("fresh player can claim", Daily.canClaim(fresh, 100))
	local s1, r1 = Daily.claim(fresh, 100)
	t.check("first claim: streak 1, reward 50", s1 ~= nil and s1.streak == 1 and r1 == 50)
	local again = Daily.claim(s1 :: any, 100)
	t.check("second claim same day refused", again == nil)
	local s2, r2 = Daily.claim(s1 :: any, 101)
	t.check("next day continues streak", s2 ~= nil and s2.streak == 2 and r2 == 75)
	local s3 = Daily.claim(s2 :: any, 104)
	t.check("missed day resets streak", s3 ~= nil and s3.streak == 1)
	t.check("day 7 is the big one, then wraps", Daily.rewardFor(7) == 500 and Daily.rewardFor(8) == 50)
	t.check("claim does not mutate input", fresh.lastClaimDay == 0 and fresh.streak == 0)

	local picked = Daily.pick(200)
	local stats = {}
	local distinct = true
	for _, id in picked do
		local def = Daily.def(id)
		if def == nil or stats[def.stat] then
			distinct = false
		else
			stats[def.stat] = true
		end
	end
	t.check("pick: 3 quests, all on different stats", #picked == Daily.QUEST_COUNT and distinct)
	local same = Daily.pick(200)
	t.check("pick is deterministic per day", same[1] == picked[1] and same[2] == picked[2] and same[3] == picked[3])

	local playerStats = { caught = 10, sold = 4, earned = 900, requests = 1, defeated = 2, chests = 3 }
	local q = Daily.refresh(Daily.empty(), 200, playerStats)
	t.check("refresh gives quests with base = current stats", q ~= nil and #q.quests == 3 and q.questDay == 200)
	local baseOk = true
	for _, quest in (q :: any).quests do
		local def = Daily.def(quest.id) :: any
		if quest.base ~= playerStats[def.stat] or quest.claimed then
			baseOk = false
		end
	end
	t.check("quest base snapshot", baseOk)
	t.check("refresh same day → nil", Daily.refresh(q :: any, 200, playerStats) == nil)

	local quest = { id = "catch5", base = 10, claimed = false }
	local done0 = Daily.progress(quest, { caught = 10 })
	local done3 = Daily.progress(quest, { caught = 13 })
	local done9 = Daily.progress(quest, { caught = 99 })
	t.check("progress counts growth and caps at goal", done0 == 0 and done3 == 3 and done9 == 5)
	t.check("complete at goal", Daily.isComplete(quest, { caught = 15 }) and not Daily.isComplete(quest, { caught = 14 }))

	local state = { lastClaimDay = 199, streak = 1, questDay = 200, quests = { quest } }
	t.check("pending: daily + finished quest", Daily.pendingCount(state, 200, { caught = 15 }) == 2)
	t.check("pending: none when all done", Daily.pendingCount({ lastClaimDay = 200, streak = 2, questDay = 200, quests = { { id = "catch5", base = 10, claimed = true } } }, 200, { caught = 15 }) == 0)
end
