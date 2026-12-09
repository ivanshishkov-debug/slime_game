--!strict
--[[
	CharacterAnims — анимации персонажа (R15) из официальных наборов Roblox (создатель — Roblox,
	можно использовать в любой игре). Проверено через economy.roblox.com/v2/assets/<id>/details.
	PACK — какой набор ставит CharacterAnimController; EMOTES — короткие жесты по событиям игры.
]]

export type Pack = {
	idle: { number },
	walk: number,
	run: number,
	jump: number,
	fall: number,
	climb: number,
	swim: number,
	swimidle: number,
}

local PACKS: { [string]: Pack } = {
	-- Мультяшный, пружинящий шаг — основной для SlimeWorld.
	cartoony = {
		idle = { 742637544, 742638445 }, -- Cartoony_Idle, Cartoony_Lookaround
		walk = 742640026,
		run = 742638842,
		jump = 742637942,
		fall = 742637151,
		climb = 742636889,
		swim = 742639220,
		swimidle = 742639812,
	},
	-- Мягкий «пузырчатый».
	bubbly = {
		idle = { 910004836, 910009958 },
		walk = 910034870,
		run = 910025107,
		jump = 910016857,
		fall = 910001910,
		climb = 909997997,
		swim = 910028158,
		swimidle = 910030921,
	},
	-- Игрушечный, деревянный.
	toy = {
		idle = { 782841498, 782845736 },
		walk = 782843345,
		run = 782842708,
		jump = 782847020,
		fall = 782846423,
		climb = 742636889,
		swim = 742639220,
		swimidle = 742639812,
	},
}

return table.freeze({
	PACK = "cartoony",
	PACKS = PACKS,
	EMOTES = table.freeze({
		cheer = 507770677, -- R15Cheer: новый вид в Mellowdex
		wave = 507770239, -- R15Wave
	}),
})
