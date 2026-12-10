--!strict
--[[
	ZoneGuardService — базовый античит зон (PROMPT 07a).

	Врата в Gloomwood / Ember Reach / Frostveil открываются у клиента локально, поэтому сервер сам следит:
	  • игрок в закрытой ему зоне (прошёл сквозь врата, телепорт, полёт) → возвращаем на последнее
	    разрешённое место (или к рынку) и пишем подсказку «откройте зону»;
	  • любое действие в закрытой зоне (ловля, высасывание, сундуки, ритуалы, алтари, урон боссу) сервисы
	    проверяют через ZoneGuardService:CanAct(player, position) и молча отклоняют.
	Зона точки: участки WorldAreas (rect / corridor / радиус), затем невидимые ZoneVolume из MapService.
	Нарушения пишутся в Output: [ZoneGuard] … (для разбора, не для бана).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Tags = require(Shared.Tags)
local ZoneAccess = require(Shared.Logic.ZoneAccess)

local DataService = require(script.Parent.DataService)

local CHECK_EVERY = 0.5 -- секунд между проверками позиции
local NOTIFY_EVERY = 4 -- не чаще одной подсказки за столько секунд

local ZoneGuardService = {
	Name = "ZoneGuardService",
}

local lastSafe: { [Player]: CFrame } = {}
local lastNotice: { [Player]: number } = {}
local violations: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Зона точки или nil (вне всех зон — горы, ущелья между зонами).
function ZoneGuardService.ZoneAt(_self, position: Vector3): string?
	local areaZone = ZoneAccess.areaZoneAt(position.X, position.Z)
	if areaZone then
		return areaZone
	end
	for _, volume in CollectionService:GetTagged(Tags.ZONE_VOLUME) do
		if volume:IsA("BasePart") then
			local zoneId = volume:GetAttribute("ZoneId")
			if type(zoneId) == "string" then
				local localPos = volume.CFrame:PointToObjectSpace(position)
				local half = volume.Size / 2
				if math.abs(localPos.X) <= half.X and math.abs(localPos.Z) <= half.Z and ZoneAccess.isLockable(zoneId) then
					return zoneId
				end
			end
		end
	end
	return nil
end

local function notify(player: Player, zoneId: string)
	local now = os.clock()
	if now - (lastNotice[player] or -math.huge) < NOTIFY_EVERY then
		return
	end
	lastNotice[player] = now
	Net.fireClient("Notify", player, "warning", `{ZoneAccess.displayName(zoneId)} is locked. Buy its gate first.`)
end

-- Можно ли игроку действовать в точке position (и там, где стоит он сам).
-- Возвращает (true) или (false, zoneId закрытой зоны).
function ZoneGuardService.CanAct(self, player: Player, position: Vector3?): (boolean, string?)
	local data = DataService:Get(player)
	if data == nil then
		return false, nil
	end
	local points = { position }
	local root = rootOf(player)
	if root then
		table.insert(points, root.Position)
	end
	for _, point in points do
		local zoneId = self:ZoneAt(point)
		if zoneId and not ZoneAccess.allowed(data, zoneId) then
			violations[player] = (violations[player] or 0) + 1
			notify(player, zoneId)
			return false, zoneId
		end
	end
	return true, nil
end

local function spawnCFrame(): CFrame
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		return (spawn :: SpawnLocation).CFrame + Vector3.new(0, 4, 0)
	end
	return CFrame.new(0, 20, 0)
end

local function check(player: Player)
	local root = rootOf(player)
	local data = DataService:Get(player)
	if root == nil or data == nil then
		return
	end
	local zoneId = ZoneGuardService:ZoneAt(root.Position)
	if zoneId == nil or ZoneAccess.allowed(data, zoneId) then
		local humanoid = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
			lastSafe[player] = root.CFrame
		end
		return
	end
	-- В закрытой зоне: назад.
	violations[player] = (violations[player] or 0) + 1
	warn(`[ZoneGuard] {player.Name} ({player.UserId}) in locked zone {zoneId} at {math.floor(root.Position.X)},{math.floor(root.Position.Z)}; violations={violations[player]}`)
	local character = root.Parent :: Model
	character:SetAttribute("SpeedExempt", true) -- телепорт не должен сработать как «слишком быстро»
	root.AssemblyLinearVelocity = Vector3.zero
	-- Последнее безопасное место могло закрыться (перерождение сбрасывает врата) — тогда к точке появления.
	local back = lastSafe[player]
	if back == nil or not ZoneAccess.allowed(data, ZoneGuardService:ZoneAt(back.Position)) then
		back = spawnCFrame()
		lastSafe[player] = nil
	end
	character:PivotTo(back :: CFrame)
	task.delay(1, function()
		if character.Parent then
			character:SetAttribute("SpeedExempt", nil)
		end
	end)
	lastNotice[player] = nil
	notify(player, zoneId)
end

function ZoneGuardService.Violations(_self, player: Player): number
	return violations[player] or 0
end

function ZoneGuardService.Start(_self)
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(check, player)
				if not ok then
					warn(`[ZoneGuard] check failed: {err}`)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSafe[player] = nil
		lastNotice[player] = nil
		violations[player] = nil
	end)
end

return ZoneGuardService
