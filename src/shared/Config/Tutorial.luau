--!strict
--[[
	Обучение с гидом Button (TUTORIAL_DESIGN.md). Порядок, реплики и условия шагов меняются только здесь.

	Шаг:
	  title — название шага в окне обучения;
	  lines — реплики по порядку { text, mood }; в тексте подставляются кнопки устройства: {move} {look} {run} {jump}
	    {capture} {release} {bag} {talk};
	  task  — короткое задание в карточке гида, пока условие не выполнено;
	  goal  — когда шаг пройден:
	    { kind = "talk" }                         — реплики дослушаны;
	    { kind = "metric", name, count }          — счётчик Logic/Goals (сервер проверяет его сам);
	    { kind = "move", distance }               — игрок прошёл столько studs;
	    { kind = "action", name }                 — нажал действие (InputController);
	    { kind = "window", name }                 — открыл окно (контроллер с IsOpen);
	    { kind = "near", place, distance }        — подошёл: "corral" | "market" | "sell";
	  hint  — что гид скажет, если шаг не даётся HINT_AFTER секунд (повтор — через HINT_REPEAT);
	  place — куда гид показывает: "wild" | "corral" | "sell" | "market" (nil — смотрит на игрока).
	mood: "happy" | "joy" | "surprised" | "thinking" | "worried" | "proud" | "sleepy" | "wink".
]]

export type Line = { text: string, mood: string }
export type Goal = { kind: string, name: string?, count: number?, distance: number?, place: string? }
export type Step = { id: string, title: string, lines: { Line }, task: string?, goal: Goal, hint: Line?, place: string? }

local STEPS: { Step } = {
	{
		id = "hello",
		title = "Hello!",
		goal = { kind = "talk" },
		lines = {
			{ text = "Oh! You're early. Or I'm late. Let's say you're early.", mood = "surprised" },
			{ text = "I'm Button. I show new ranchers around the island. You're my first one this week!", mood = "happy" },
			{ text = "First one ever, actually. Don't tell the Mellows.", mood = "wink" },
		},
	},
	{
		id = "move",
		title = "A little walk",
		task = "Take a walk with Button",
		goal = { kind = "move", distance = 30 },
		lines = {
			{ text = "Let's stretch. {move} to walk, {run} to hurry, {jump} to jump. I mostly wobble.", mood = "happy" },
			{ text = "And look around! {look} turns the camera.", mood = "joy" },
		},
		hint = { text = "Any direction is fine. I'm not picky. {move}, remember?", mood = "thinking" },
	},
	{
		id = "vacuum",
		title = "Your vacuum",
		task = "Switch the vacuum on",
		goal = { kind = "action", name = "Capture" },
		lines = {
			{ text = "See that thing in your hands? It's a vacuum. I know how it sounds. They come out giggling, I promise.", mood = "wink" },
			{ text = "Hold {capture} and listen to it hum.", mood = "happy" },
		},
		hint = { text = "Hold {capture}. Nothing to be afraid of, it only looks hungry.", mood = "happy" },
	},
	{
		id = "catch",
		title = "First catch",
		task = "Catch your first Mellow",
		goal = { kind = "metric", name = "caught", count = 1 },
		place = "wild",
		lines = {
			{ text = "Look, somebody round! Aim at it and keep holding {capture} until it pops in.", mood = "joy" },
		},
		hint = { text = "Get a little closer and keep holding {capture}. If it's outlined in red, your vacuum is still too small for it.", mood = "thinking" },
	},
	{
		id = "bag",
		title = "Your backpack",
		goal = { kind = "talk" },
		lines = {
			{ text = "You did it! It's in your backpack now. Turn the camera around, I think it's waving.", mood = "joy" },
			{ text = "Mellows ride on your back, snacks and treasures go in the slots below. {bag} picks a Mellow.", mood = "happy" },
		},
	},
	{
		id = "ranch",
		title = "Way home",
		task = "Walk back to your corral",
		goal = { kind = "near", place = "corral", distance = 85 },
		place = "corral",
		lines = {
			{ text = "Now let's get it home. Your corral is the fence with nobody in it. Yet.", mood = "happy" },
		},
		hint = { text = "Lost? The Home button brings you right back. I use it every time.", mood = "wink" },
	},
	{
		id = "pen",
		title = "Moving in",
		task = "Put the Mellow in the corral",
		goal = { kind = "metric", name = "penned", count = 1 },
		place = "corral",
		lines = {
			{ text = "Pick it with {bag}, face the corral and press {release}. Gently. Well, as gently as a vacuum can.", mood = "thinking" },
		},
		hint = { text = "{bag} first, then {release} while you look inside the fence. It likes to land on the grass.", mood = "thinking" },
	},
	{
		id = "drop",
		title = "Lunch time",
		task = "Feed it and collect the drop",
		goal = { kind = "resource" },
		place = "corral",
		lines = {
			{ text = "A happy Mellow makes a little treasure after lunch. Throw it a snack the same way you released it.", mood = "happy" },
			{ text = "Then vacuum up whatever shines.", mood = "joy" },
		},
		hint = { text = "Vacuum a snack off the ground, pick its slot, throw it in the corral and wait a moment. Chewing takes time.", mood = "thinking" },
	},
	{
		id = "sell",
		title = "First Sparks",
		task = "Sell the drop at the Sell Station",
		goal = { kind = "metric", name = "sold", count = 1 },
		place = "sell",
		lines = {
			{ text = "Shiny! The blue bin by the Market turns those into Sparks. Throw it in, I'll make the coin noise.", mood = "joy" },
			{ text = "Prices go down when everyone sells the same thing, and climb back when you leave them alone.", mood = "thinking" },
		},
		hint = { text = "Tap Sell in the menu to hop there. Then pick the drop and press {release} at the bin.", mood = "happy" },
	},
	{
		id = "upgrades",
		title = "The Market",
		task = "Have a look inside the Market",
		goal = { kind = "window", name = "ShopController" },
		place = "market",
		lines = {
			{ text = "You have Sparks! That's how it starts. Stronger vacuums catch pickier Mellows, and corrals can feed themselves.", mood = "proud" },
			{ text = "Open the Market and dream a little. No need to buy anything today.", mood = "happy" },
		},
		hint = { text = "Market, first button in the menu. Basket full of fruit. Can't miss it.", mood = "wink" },
	},
	{
		id = "map",
		title = "The Atlas",
		task = "Open the Atlas",
		goal = { kind = "window", name = "AtlasController" },
		lines = {
			{ text = "This meadow is only the front yard. There's a forest that glows, a valley that snows, and a place where I don't go because it's on fire.", mood = "worried" },
			{ text = "The Atlas keeps hints about chests and hidden spots. Open it, the blank pages are the best ones.", mood = "wink" },
		},
		hint = { text = "Atlas. The folded map in the menu.", mood = "happy" },
	},
	{
		id = "dex",
		title = "The Dex",
		task = "Open the Dex",
		goal = { kind = "window", name = "MellowdexController" },
		lines = {
			{ text = "And this is the Dex. Everyone you've met gets a page: what they eat, who they like, where they nap.", mood = "happy" },
			{ text = "I'm not in it. I checked. Twice.", mood = "sleepy" },
		},
		hint = { text = "Dex, the purple book in the menu.", mood = "happy" },
	},
	{
		id = "rarity",
		title = "Rare Mellows",
		goal = { kind = "talk" },
		lines = {
			{ text = "About the colours on those pages: grey is common, green and blue are special, purple makes people whisper.", mood = "thinking" },
			{ text = "Gold and pink? If you see one, don't shout. Rare Mellows love bad weather and quiet nights.", mood = "surprised" },
		},
	},
	{
		id = "goals",
		title = "Your journey",
		task = "Open Goals",
		goal = { kind = "window", name = "GoalsController" },
		lines = {
			{ text = "Not sure what to do next? Goals knows. One step at a time, and every step pays in Sparks.", mood = "happy" },
			{ text = "It goes all the way to a very large, very hot lady. No rush.", mood = "worried" },
		},
		hint = { text = "Goals, the checklist in the menu. The red dot means a reward is waiting.", mood = "happy" },
	},
	{
		id = "solo",
		title = "On your own",
		task = "Catch 3 different kinds on your own",
		goal = { kind = "metric", name = "kinds", count = 3 },
		place = "wild",
		lines = {
			{ text = "Time for a real one: three different kinds. I won't help. I'll just stand here, helpfully.", mood = "wink" },
		},
		hint = { text = "Different kinds live in different corners. Ponds, flowers, tall grass. Wander a bit.", mood = "happy" },
	},
	{
		id = "goodbye",
		title = "Good luck!",
		goal = { kind = "talk" },
		lines = {
			{ text = "Three kinds! I'm not crying, I'm a slime, we're just damp.", mood = "proud" },
			{ text = "You don't need me on your heels any more. I'll be at the Market counter if you want to talk.", mood = "happy" },
			{ text = "Go on. Somebody out there hasn't met you yet.", mood = "wink" },
		},
	},
}

-- Болтовня у прилавка после обучения: выбирается по прогрессу (when — метрика и порог), без повтора подряд.
export type Chat = { text: string, mood: string, when: { metric: string, atLeast: number?, below: number? }? }
local CHATS: { Chat } = {
	{ text = "I counted the apples. Then somebody bought one. Now I have to start again.", mood = "sleepy" },
	{ text = "If a corral looks grumpy, read its sign. Somebody in there probably can't stand somebody else.", mood = "thinking" },
	{ text = "Rain is good for business. Ranch Mellows make more while it lasts.", mood = "happy" },
	{ text = "Saw a rainbow one once. Told everyone. Nobody believed me. Catch one, please.", mood = "wink", when = { metric = "variants", below = 1 } },
	{ text = "There's a beach behind the southern cliffs. You didn't hear it from me.", mood = "wink", when = { metric = "secrets", below = 4 } },
	{ text = "Old Thistlehide isn't mean, he's just prickly before noon. And after.", mood = "worried", when = { metric = "boss_thistlehide", below = 1 } },
	{ text = "Thistlehide was here. He bought a cushion. He said nothing about you, which is a compliment.", mood = "proud", when = { metric = "boss_thistlehide", atLeast = 1 } },
	{ text = "You can drain the red-eyed ones, not catch them. Believe me, they don't want to live in a backpack.", mood = "worried", when = { metric = "defeated", below = 3 } },
	{ text = "A feeder and a collector, and the ranch runs itself while you sleep. I also run while I sleep.", mood = "happy", when = { metric = "collectors", below = 1 } },
	{ text = "There's a stone by the fountain that hums. It says: come back new. I think it means a Rebirth.", mood = "thinking", when = { metric = "rebirths", below = 1 } },
	{ text = "You smell like snow. Was it quiet up there? It's always so quiet up there.", mood = "surprised", when = { metric = "rebirths", atLeast = 1 } },
	{ text = "Hoarhorn bowed to you? He didn't even nod at me, and I waved for an hour.", mood = "surprised", when = { metric = "boss_hoarhorn", atLeast = 1 } },
	{ text = "Nice backpack. Are they comfortable in there? Is there room for one more? Asking for me.", mood = "wink" },
}

return table.freeze({
	GUIDE_NAME = "Button",
	STEPS = table.freeze(STEPS),
	CHATS = table.freeze(CHATS),
	HINT_AFTER = 35,
	HINT_REPEAT = 60,
	REWARD_SPARKS = 150, -- один раз за всю игру, даже если обучение пройдут снова
})
