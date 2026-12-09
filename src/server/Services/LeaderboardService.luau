--!strict
--[[
	LeaderboardService — таблица лидеров в стандартном списке игроков Roblox (leaderstats):
	Sparks, Caught (поймано всего), Rebirths. Обновляется раз в секунду из профиля.
]]

local Players = game:GetService("Players")

local DataService = require(script.Parent.DataService)

local UPDATE_INTERVAL = 1
local STATS = { "Sparks", "Caught", "Rebirths" }

local LeaderboardService = {
	Name = "LeaderboardService",
}

local function valuesOf(data: any): { [string]: number }
	return {
		Sparks = data.sparks or 0,
		Caught = data.stats and data.stats.caught or 0,
		Rebirths = data.rebirths or 0,
	}
end

local function ensure(player: Player): Folder
	local existing = player:FindFirstChild("leaderstats")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	for _, name in STATS do
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = folder
	end
	folder.Parent = player
	return folder
end

local function update(player: Player)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	local folder = ensure(player)
	for name, amount in valuesOf(data) do
		local value = folder:FindFirstChild(name) :: IntValue?
		if value and value.Value ~= amount then
			value.Value = amount
		end
	end
end

function LeaderboardService.Start(_self)
	DataService.PlayerLoaded:Connect(update)
	task.spawn(function()
		while true do
			task.wait(UPDATE_INTERVAL)
			for _, player in Players:GetPlayers() do
				update(player)
			end
		end
	end)
end

return LeaderboardService
