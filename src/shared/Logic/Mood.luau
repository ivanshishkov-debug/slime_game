--!strict
--[[
	Mood — настроение существа для анимаций (атрибут модели `Mood`, ставит CreatureAI, рисует CreatureVisualController).
	Приоритет: scared > eat > happy > curious > hungry > sleep > idle.
	  scared  — убегает от игрока;
	  eat     — только что съел (EAT_TIME с);
	  happy   — только что произвёл ресурс (HAPPY_TIME с);
	  curious — подходит к игроку;
	  hungry  — голоден и ищет еду;
	  sleep   — ночь, сыт, вид не ночной (спит и не бродит; испуг будит);
	  idle    — всё остальное.
]]

local Mood = {}

Mood.EAT_TIME = 1.4
Mood.HAPPY_TIME = 2.5

export type Input = {
	now: number,
	reaction: string?, -- "flee" | "approach" | nil
	eatUntil: number?,
	happyUntil: number?,
	hungry: boolean,
	night: boolean,
	nightOnly: boolean,
}

function Mood.pick(input: Input): string
	if input.reaction == "flee" then
		return "scared"
	end
	if input.eatUntil and input.now < input.eatUntil then
		return "eat"
	end
	if input.happyUntil and input.now < input.happyUntil then
		return "happy"
	end
	if input.reaction == "approach" then
		return "curious"
	end
	if input.hungry then
		return "hungry"
	end
	if input.night and not input.nightOnly then
		return "sleep"
	end
	return "idle"
end

return Mood
