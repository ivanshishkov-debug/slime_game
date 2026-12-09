--!strict
--[[
	Промокоды (только сервер — клиент не видит список и не может выдать себе награду).
	Код вводится без учёта регистра. Поля:
	  rewards  — список наград: { kind = "sparks", amount } | { kind = "skin", id } | { kind = "capsule", count }
	             | { kind = "food", id, count } (еда в пузырь, если есть место);
	  expires  — UTC-дата окончания "YYYY-MM-DD" (включительно) или nil — бессрочный;
	  starts   — UTC-дата начала (необязательно);
	  minRebirths — минимум перерождений (необязательно).
	Один код — одна активация на игрока (data.redeemedCodes[id]).
]]

export type Reward = { kind: string, amount: number?, id: string?, count: number? }
export type CodeDef = { id: string, rewards: { Reward }, expires: string?, starts: string?, minRebirths: number?, note: string? }

local list: { CodeDef } = {
	{ id = "WELCOME", rewards = { { kind = "sparks", amount = 500 } }, note = "Starter bonus" },
	{ id = "SLIMEWORLD", rewards = { { kind = "skin", id = "mint" }, { kind = "sparks", amount = 250 } }, note = "Launch skin" },
	{ id = "VACUUMDAY", rewards = { { kind = "capsule", count = 1 } }, expires = "2027-03-31", note = "Free skin capsule" },
	{ id = "GLOOMWOOD", rewards = { { kind = "sparks", amount = 1500 } }, expires = "2027-06-30", minRebirths = 0, note = "Gloomwood update" },
	{ id = "EMBERREACH", rewards = { { kind = "skin", id = "volcanic" } }, expires = "2027-06-30", note = "Ember Reach update" },
}

local byId: { [string]: CodeDef } = {}
for _, def in list do
	byId[string.upper(def.id)] = def
end

return table.freeze({ byId = byId, list = list })
