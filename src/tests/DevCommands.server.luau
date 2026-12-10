--!strict
--[[
	Dev-команды для ручной проверки в Studio (в опубликованной игре не работают).
	Command Bar живёт в отдельном кэше модулей, поэтому команды передаются через атрибут:
		workspace:SetAttribute("DevCommand", "sparks 25")   -- +25 Sparks первому игроку
		workspace:SetAttribute("DevCommand", "time 22")      -- перемотать время суток (ночь)
		workspace:SetAttribute("DevCommand", "targets")     -- тестовые цели палочки перед игроком
		workspace:SetAttribute("DevCommand", "zone mossmeadow") -- тестовая зона 140×140 вокруг игрока (спавн существ и еды)
		workspace:SetAttribute("DevCommand", "hungry")      -- всем существам голод = 100
		workspace:SetAttribute("DevCommand", "food sunberry 5") -- еда перед игроком
		workspace:SetAttribute("DevCommand", "shelf mossbun") -- полки 0..8 studs с существом/предметом (цель в прицеле)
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
local DayNightService = require(Services.DayNightService) :: any
local WeatherService = require(Services.WeatherService) :: any
local BossService = require(Services.BossService) :: any
local HostileService = require(Services.HostileService) :: any
local MapService = require(Services.MapService) :: any
local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)
local MaterialsConfig = require(ReplicatedStorage.Shared.Config.Materials)
local RebirthService = require(Services.RebirthService) :: any
local Tags = require(ReplicatedStorage.Shared.Tags)

local function rootOf(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local COMMANDS: { [string]: (player: Player, arg: string?) -> boolean } = {
	-- rebirth — перерождение первого игрока (проверки как у Remote).
	rebirth = function(player)
		local result = RebirthService:Request(player)
		print(`[Dev] rebirth: {result.ok} {result.reason or ""}`)
		return result.ok
	end,
	-- gate — открыть Gloomwood без покупки.
	gate = function(player)
		return DataService:Update(player, { "unlockedZones", "gloomwood" }, function()
			return true
		end)
	end,
	-- time 22 — перемотать время суток (часы 0..24).
	time = function(_player, arg)
		local hours = tonumber(arg)
		if hours == nil then
			return false
		end
		DayNightService:SetClock(hours)
		return true
	end,
	-- weather meadow rain | weather gloomwood fog | weather ember emberstorm — включить погоду (Logic/Weather).
	weather = function(_player, arg)
		local region, id = string.match(arg or "", "^(%S+)%s+(%S+)$")
		if region == nil then
			return false
		end
		return WeatherService:Set(region, id)
	end,
	-- tp sunset_cove | tp mossy_grotto — к участку (Config/WorldAreas), в пещере — в зал.
	tp = function(player, arg)
		local area = WorldAreas.byId[arg or ""]
		local character = player.Character
		if area == nil or character == nil then
			return false
		end
		local at = area.center
		local y = if area.cave then MapService:CaveFloor(area.id) else MapService:GroundAt(at.X, at.Z)
		character:PivotTo(CFrame.new(at.X, (y or 0) + 5, at.Z))
		return true
	end,
	-- boss thistlehide — разбудить босса; bossdmg thistlehide 999 — нанести урон (щит снимается).
	boss = function(_player, arg)
		return BossService:Wake(arg or "")
	end,
	bossdmg = function(player, arg)
		local id, amount = string.match(arg or "", "^(%S+)%s+(%d+)$")
		return id ~= nil and BossService:Damage(id, player, tonumber(amount))
	end,
	-- hostile — Gnashling в 20 studs перед игроком.
	hostile = function(player)
		return HostileService:SpawnNear(player)
	end,
	-- mats — по 10 каждого материала.
	mats = function(player)
		for _, def in MaterialsConfig.list do
			DataService:Update(player, { "materials", def.id }, function(old)
				return (old or 0) + 10
			end)
		end
		return true
	end,
	-- explore_reset — забыть сундуки, секреты, реликвии, ритуалы и победы над боссами.
	explore_reset = function(player)
		return DataService:Update(player, { "exploration" }, function()
			return { chests = {}, secrets = {}, relics = {}, rites = {}, ritesDone = {}, bosses = {}, zoneBonus = {} }
		end)
	end,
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

	-- Полки на высотах 0..8 studs в 14 studs перед игроком, на каждой — предмет или существо (id из Items/Species).
	-- Нужны, чтобы цель гарантированно попала в центр прицела без вращения камеры.
	shelf = function(player, arg)
		local root = rootOf(player)
		if root == nil or arg == nil or arg == "" then
			return false
		end
		local old = workspace:FindFirstChild("DevShelves")
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = "DevShelves"
		folder.Parent = workspace
		local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
		for index, height in { 0, 2, 4, 6, 8 } do
			local base = root.Position + flatLook * 14 + root.CFrame.RightVector * (index - 3) * 0.6 + Vector3.new(0, height, 0)
			local shelf = Instance.new("Part")
			shelf.Anchored = true
			shelf.Size = Vector3.new(4, 0.4, 4)
			shelf.CFrame = CFrame.new(base)
			shelf.Color = Color3.fromHex("C98B5A")
			shelf.Parent = folder
			local spot = CFrame.new(base + Vector3.new(0, 1, 0)) -- ниже следующей полки (шаг 2 studs), иначе физика выталкивает предмет
			local isSpecies = require(ReplicatedStorage.Shared.Config.Species)[arg] ~= nil
			local ok = if isSpecies then CreatureService:Spawn(arg, spot) ~= nil else ItemService:Spawn(arg, spot) ~= nil
			if not ok then
				return false
			end
		end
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

-- Из клиентского Command Bar: game.ReplicatedStorage.Remotes.DevCommand:FireServer("sparks 300")
local Net = require(ReplicatedStorage.Shared.Net)
Net.onServerEvent("DevCommand", {
	function(value)
		return type(value) == "string" and #value < 120
	end,
}, { perSecond = 5, burst = 5 }, function(player, raw: string)
	local name, arg = string.match(raw, "^(%S+)%s*(.*)$")
	local command = name and COMMANDS[name]
	if command == nil then
		warn(`[Dev] unknown command: {raw}`)
		return
	end
	print(`[Dev] {raw} -> {command(player, arg)}`)
end)

workspace:GetAttributeChangedSignal("DevCommand"):Connect(function()
	local raw = workspace:GetAttribute("DevCommand")
	if type(raw) ~= "string" or raw == "" then
		return
	end
	workspace:SetAttribute("DevCommand", nil)

	local name, arg = string.match(raw, "^(%S+)%s*(.*)$")
	local command = name and COMMANDS[name]
	local player = Players:GetPlayers()[1]
	local worldOnly = name == "time" or name == "weather" -- не нужен игрок (работает и в режиме Run)
	if command == nil or (player == nil and not worldOnly) then
		warn(`[Dev] unknown command or no player: {raw}`)
		return
	end
	print(`[Dev] {raw} -> {command(player :: any, arg)}`)
end)

-- Автозапуск для проверок: в Edit-режиме workspace:SetAttribute("DevAutorun", "sparks 30000;gate;rebirth"),
-- затем Play — команды выполнятся по очереди после входа первого игрока (атрибут потом убрать).
task.spawn(function()
	local script = workspace:GetAttribute("DevAutorun")
	if type(script) ~= "string" or script == "" then
		return
	end
	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	while DataService:Get(player) == nil do
		task.wait(0.5)
	end
	task.wait(3)
	for line in string.gmatch(script, "[^;]+") do
		workspace:SetAttribute("DevCommand", line)
		task.wait(1.5)
	end
	print("[Dev] autorun done")
end)
