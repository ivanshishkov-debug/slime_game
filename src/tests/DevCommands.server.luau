--!strict
--[[
	Dev-команды для ручной проверки в Studio (в опубликованной игре не работают).
	Command Bar живёт в отдельном кэше модулей, поэтому команды передаются через атрибут:
		workspace:SetAttribute("DevCommand", "sparks 25")   -- +25 Sparks первому игроку
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

if not RunService:IsStudio() then
	return
end

local DataService = require(ServerScriptService.Server.Services.DataService) :: any

local COMMANDS: { [string]: (player: Player, arg: string?) -> boolean } = {
	sparks = function(player, arg)
		local amount = tonumber(arg)
		if amount == nil or amount ~= math.floor(amount) then
			return false
		end
		return DataService:Update(player, { "sparks" }, function(old: number)
			return math.max(0, old + amount)
		end)
	end,
}

workspace:GetAttributeChangedSignal("DevCommand"):Connect(function()
	local raw = workspace:GetAttribute("DevCommand")
	if type(raw) ~= "string" or raw == "" then
		return
	end
	workspace:SetAttribute("DevCommand", nil)

	local name, arg = string.match(raw, "^(%S+)%s*(.*)$")
	local command = name and COMMANDS[name]
	local player = Players:GetPlayers()[1]
	if command == nil or player == nil then
		warn(`[Dev] unknown command or no player: {raw}`)
		return
	end
	print(`[Dev] {raw} -> {command(player, arg)}`)
end)
