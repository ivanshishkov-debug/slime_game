--!strict
--[[
	TravelService — быстрые телепорты из HUD: Travel(dest) где dest = "shop" | "sell" | "home".
	Камни-порталы на площади и в Everwinter — ProximityPrompt, доступ по перерождению.
	Кулдаун COOLDOWN секунд на игрока; на время телепорта ставится SpeedExempt (античит скорости).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)

local MapService = require(script.Parent.MapService)
local RanchService = require(script.Parent.RanchService)
local DataService = require(script.Parent.DataService)
local ZoneAccess = require(ReplicatedStorage.Shared.Logic.ZoneAccess)

local COOLDOWN = 4
local DESTINATIONS = { shop = true, sell = true, home = true }

local TravelService = {
	Name = "TravelService",
}

local lastUse: { [Player]: number } = {}

local function moveTo(player: Player, cframe: CFrame)
	local character = player.Character
	if character == nil or character:FindFirstChild("HumanoidRootPart") == nil then
		return
	end
	character:SetAttribute("SpeedExempt", true)
	character:PivotTo(cframe)
	Net.fireAllClients("FxEvent", "release", cframe.Position, Color3.fromHex("8FF3FF"))
	task.delay(1, function()
		if character.Parent then
			character:SetAttribute("SpeedExempt", nil)
		end
	end)
end

-- Камни-порталы (MapService.waystone): площадь ↔ Everwinter. Вход только после перерождения — решает сервер.
local function buildWaystones()
	for id, other in { hub = "everwinter", everwinter = "hub" } do
		local world = workspace:WaitForChild("World")
		local stone = world:WaitForChild(`Waystone_{id}`) :: BasePart
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "WaystonePrompt"
		prompt.ObjectText = "Waystone"
		prompt.ActionText = if id == "hub" then "Travel to Everwinter" else "Return to the Market"
		prompt.HoldDuration = 0.6
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = stone
		prompt.Triggered:Connect(function(player)
			local data = DataService:Get(player)
			if id == "hub" and not ZoneAccess.allowed(data, "everwinter") then
				Net.fireClient("Notify", player, "info", "The stone hums: \"Come back new.\" Everwinter opens after your first Rebirth.")
				return
			end
			local now = os.clock()
			local at = MapService:GetWaystone(other)
			if at == nil or (lastUse[player] and now - lastUse[player] < COOLDOWN) then
				return
			end
			lastUse[player] = now
			local ground = Vector3.new(at.X, MapService:GroundAt(at.X, at.Z) + 4, at.Z)
			moveTo(player, CFrame.lookAt(ground, if other == "everwinter" then Vector3.new(-650, ground.Y, -212) else Vector3.new(0, ground.Y, 0)))
		end)
	end
end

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
	task.spawn(buildWaystones)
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
