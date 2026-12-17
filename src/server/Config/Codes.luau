--!strict
--[[
	Промокоды (только сервер — клиент не видит список и не может выдать себе награду).
	Код вводится без учёта регистра и пробелов. Перед активацией сервер проверяет сообщество (CommunityService).
	Новый код — одна строка в списке. Поля:
	  rewards  — { kind = "sparks", amount } | { kind = "material", id, amount } | { kind = "skin", id }
	             | { kind = "backpack", id } | { kind = "capsule", count } | { kind = "food", id, count };
	             уже полученный скин или рюкзак заменяется на Sparks;
	  expires  — последний день UTC "YYYY-MM-DD" или nil (бессрочный);
	  starts   — первый день UTC (необязательно);
	  minRebirths — минимум перерождений (необязательно).
	Один код — одна активация на игрока (data.redeemedCodes[id]). id не менять: по нему хранится отметка.
	Описание для команды: SlimeWorld/02_GAMEPLAY/PROMO_CODES.md. Награды проверяет тест Profile.spec.
]]

export type Reward = { kind: string, amount: number?, id: string?, count: number? }
export type CodeDef = { id: string, rewards: { Reward }, expires: string?, starts: string?, minRebirths: number?, note: string? }

local list: { CodeDef } = {
	{ id = "WELCOME", rewards = { { kind = "sparks", amount = 500 } }, note = "Starter bonus" },
	{ id = "SLIMEWORLD", rewards = { { kind = "skin", id = "mint" }, { kind = "sparks", amount = 250 } }, note = "Launch skin" },
	{ id = "VACUUMDAY", rewards = { { kind = "capsule", count = 1 } }, expires = "2027-03-31", note = "Free skin capsule" },
	{ id = "GLOOMWOOD", rewards = { { kind = "sparks", amount = 1500 } }, expires = "2027-06-30", minRebirths = 0, note = "Gloomwood update" },
	{ id = "EMBERREACH", rewards = { { kind = "skin", id = "volcanic" } }, expires = "2027-06-30", note = "Ember Reach update" },
	{ id = "BUTTON", rewards = { { kind = "backpack", id = "picnic" }, { kind = "food", id = "sunberry", count = 5 } }, note = "Button's picnic" },
	{ id = "EVERWINTER", rewards = { { kind = "material", id = "glimmer_ore", amount = 3 }, { kind = "sparks", amount = 750 } }, expires = "2027-03-31", note = "Everwinter update" },
	{ id = "KEEPERS", rewards = { { kind = "material", id = "ancient_gear", amount = 1 }, { kind = "capsule", count = 1 } }, note = "Community thank-you" },
}

local byId: { [string]: CodeDef } = {}
for _, def in list do
	byId[string.upper(def.id)] = def
end

return table.freeze({ byId = byId, list = list })
