--!strict
--[[
	TravelService — быстрые телепорты из HUD: Travel(dest) где dest = "shop" | "sell" | "home".
	Кулдаун COOLDOWN секунд на игрока; на время телепорта ставится SpeedExempt (античит скорости).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)

local MapService = require(script.Parent.MapService)
local RanchService = require(script.Parent.RanchService)

local COOLDOWN = 4
local DESTINATIONS = { shop = true, sell = true, home = true }

local TravelService = {
	Name = "TravelService",
}

local lastUse: { [Player]: number } = {}

local function travel(player: Player, dest: string)
	local now = os.clock()
	if lastUse[player] and now - lastUse[player] < COOLDOWN then
		return
	end
	lastUse[player] = now
	if dest == "home" then
		RanchService:TeleportHome(player)
		return
	end
	local character = player.Character
	if character == nil or character:FindFirstChild("HumanoidRootPart") == nil then
		return
	end
	local hub = MapService:GetHub()
	local stand = if dest == "shop" then hub.shopStand else hub.sellStand
	local facing = if dest == "shop" then hub.shop.Position else hub.sellBin.Position
	character:SetAttribute("SpeedExempt", true)
	character:PivotTo(CFrame.lookAt(stand, Vector3.new(facing.X, stand.Y, facing.Z)))
	Net.fireAllClients("FxEvent", "release", stand, Color3.fromHex("FFE27A"))
	task.delay(1, function()
		if character.Parent then
			character:SetAttribute("SpeedExempt", nil)
		end
	end)
end

function TravelService.Start(_self)
	Net.onServerEvent("Travel", {
		function(value)
			return Guard.string(value, 8) and DESTINATIONS[value :: string] == true
		end,
	}, { perSecond = 1, burst = 2 }, travel)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return TravelService
