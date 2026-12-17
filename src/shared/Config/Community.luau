--!strict
--[[
	Официальное сообщество игры (COMMUNITY_SETUP.md). Условие для промокодов — вступление.
	GROUP_ID — число из ссылки roblox.com/communities/<ID>/... После создания сообщества вписать его сюда.
	Пока 0: вступать некуда, коды открыты всем (перед вводом игра просит о лайке — просьба, не условие).
	Как только число вписано, сервер сам начнёт требовать вступление. В Studio ответ имитирует dev-команда member.
]]

local GROUP_ID = 0

return table.freeze({
	GROUP_ID = GROUP_ID,
	NAME = "SlimeWorld Keepers",
	URL = if GROUP_ID > 0 then `roblox.com/communities/{GROUP_ID}` else "",
	PERKS = "Members can redeem codes and hear about updates first.",
})
