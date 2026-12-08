--!strict
--[[
	Dev-команды для ручной проверки в Studio (в опубликованной игре не работают).
	Command Bar живёт в отдельном кэше модулей, поэтому команды передаются через атрибут:
		workspace:SetAttribute("DevCommand", "sparks 25")   -- +25 Sparks первому игроку
		workspace:SetAttribute("DevCommand", "targets")     -- тестовые цели палочки перед игроком
		workspace:SetAttribute("DevCommand", "zone mossmeadow") -- тестовая зона 140×140 вокруг игрока (спавн существ и еды)
		workspace:SetAttribute("DevCommand", "hungry")      -- всем существам голод = 100
		workspace:SetAttribute("DevCommand", "food sunberry 5") -- еда перед игроком
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

if not RunService:IsStudio() then
	return
end

local Services = ServerScriptService.Server.Services
local DataService = require(Services.DataService) :: any
local CreatureService = require(Services.CreatureService) :: any
local ItemService = require(Services.ItemService) :: any
local Tags = require(ReplicatedStorage.Shared.Tags)

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local COMMANDS: { [string]: (player: Player, arg: string?) -> boolean } = {
	zone = function(player, arg)
		local root = rootOf(player)
		if root == nil or arg == nil or arg == "" then
			return false
		end
		local volume = Instance.new("Part")
		volume.Name = `DevZone_{arg}`
		volume.Anchored = true
		volume.CanCollide = false
		volume.CanQuery = false
		volume.CanTouch = false
		volume.Transparency = 1
		volume.Size = Vector3.new(140, 40, 140)
		volume.CFrame = CFrame.new(root.Position + Vector3.new(0, 15, 0))
		volume:SetAttribute("ZoneId", arg)
		CollectionService:AddTag(volume, Tags.ZONE_VOLUME)
		volume.Parent = workspace
		return true
	end,

	hungry = function()
		for _, creature in CreatureService:All() do
			CreatureService:SetHunger(creature, 100)
		end
		return true
	end,

	food = function(player, arg)
		local root = rootOf(player)
		local itemId, countText = string.match(arg or "", "^(%S+)%s*(%d*)$")
		if root == nil or itemId == nil then
			return false
		end
		local n = tonumber(countText) or 1
		for i = 1, n do
			local offset = root.CFrame * CFrame.new((i - (n + 1) / 2) * 3, 0, -10)
			if ItemService:Spawn(itemId, CFrame.new(offset.Position)) == nil then
				return false
			end
		end
		return true
	end,

	sparks = function(player, arg)
		local amount = tonumber(arg)
		if amount == nil or amount ~= math.floor(amount) then
			return false
		end
		return DataService:Update(player, { "sparks" }, function(old: number)
			return math.max(0, old + amount)
		end)
	end,

	-- 5 тестовых целей палочки перед игроком: 3 в ряд, 1 далеко (вне дальности), 1 за стеной.
	targets = function(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root == nil then
			return false
		end
		local old = workspace:FindFirstChild("DevTargets")
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "DevTargets"

		local base = root.CFrame
		local function sphere(name: string, offset: Vector3, tagged: boolean, size: number)
			local part = Instance.new("Part")
			part.Name = name
			part.Shape = if tagged then Enum.PartType.Ball else Enum.PartType.Block
			part.Size = Vector3.one * size
			part.Anchored = true
			part.Color = if tagged then Color3.fromHex("8BD17C") else Color3.fromHex("777777")
			part.CFrame = base * CFrame.new(offset)
			if tagged then
				CollectionService:AddTag(part, Tags.WAND_TARGET)
			end
			part.Parent = folder
		end
		sphere("Near_Left", Vector3.new(-6, 0, -12), true, 3)
		sphere("Near_Center", Vector3.new(0, 0, -15), true, 3)
		sphere("Near_Right", Vector3.new(6, 0, -12), true, 3)
		sphere("Far_OutOfRange", Vector3.new(0, 0, -45), true, 3)
		sphere("Hidden_Behind", Vector3.new(14, 0, -18), true, 3)
		sphere("Wall", Vector3.new(14, 0, -12), false, 6)
		folder.Parent = workspace
		return true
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
