--!strict
--[[
	DevBossService — Boss Lab: проверка боссов и PvE в разработке (PROMPT 04).
	Доступ: только в Roblox Studio или владельцу места (game.CreatorId) / DEV_USER_IDS. Обычным игрокам
	в опубликованной игре — ничего: атрибут Developer не ставится, запросы DevBoss отбрасываются.
	Клиент (DevBossController) показывает окно Boss Lab только при атрибуте Developer.

	Действия DevBoss(action, bossId, arg):
	  go      — перенести к входу арены;            start   — разбудить и начать бой;
	  attack  — следующая (или названная) атака;     hp      — доля здоровья (arg 0..1), проверка фаз;
	  kill    — победить (награды как в игре);       reset   — усыпить с полным здоровьем / вернуть;
	  rewards — забыть победы над боссом (снова «первая» награда);
	  unlock  — выполнить условия доступа (врата, Mirebell, Kiln Seals, Kiln Key);
	  heal    — полное здоровье игрока;               hostile — агрессивный вид arg перед игроком.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Bosses = require(Shared.Config.Bosses)

local DataService = require(script.Parent.DataService)
local BossService = require(script.Parent.BossService)
local CombatService = require(script.Parent.CombatService)
local HostileService = require(script.Parent.HostileService)
local MapService = require(script.Parent.MapService)

local DEV_USER_IDS: { [number]: boolean } = {} -- доверенные тестировщики опубликованной игры (пусто)

local DevBossService = {
	Name = "DevBossService",
}

local function authorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return DEV_USER_IDS[player.UserId] == true
end

local function say(player: Player, text: string)
	Net.fireClient("Notify", player, "info", `[Boss Lab] {text}`)
	if RunService:IsStudio() then
		print(`[BossLab] {text}`)
	end
end

local function unlock(player: Player)
	DataService:Update(player, { "rebirths" }, function(old: number?)
		return math.max(old or 0, 1)
	end)
	for _, zone in { "gloomwood", "ember", "everwinter" } do
		DataService:Update(player, { "unlockedZones", zone }, function()
			return true
		end)
	end
	for _, gate in { "gate_gloomwood", "gate_ember" } do
		DataService:Update(player, { "upgrades", gate }, function(old: any)
			return old or 1
		end)
	end
	DataService:Update(player, { "exploration", "bosses", "mirebell" }, function(old: any)
		return old or { wins = 1, last = 0 }
	end)
	DataService:Update(player, { "exploration", "relics", "kiln_key" }, function()
		return true
	end)
	DataService:Update(player, { "exploration", "ritesDone", "kiln_seals" }, function()
		return true
	end)
end

local function handle(player: Player, action: string, bossId: string, arg: any)
	if not authorized(player) then
		return
	end
	local def = Bosses.byId[bossId]
	if action == "go" and def then
		local entry = BossService:EntryPoint(bossId)
		local character = player.Character
		if entry and character then
			character:PivotTo(CFrame.new(entry.X, MapService:GroundAt(entry.X, entry.Z) + 5, entry.Z))
			say(player, `At the entrance of {def.displayName}`)
		end
	elseif action == "start" and def then
		say(player, if BossService:Wake(bossId) then `{def.displayName} is awake` else "Could not wake")
	elseif action == "attack" and def then
		local name = BossService:ForceAttack(bossId, if type(arg) == "string" then arg else nil)
		say(player, if name then `Attack: {name}` else "Start the fight first")
	elseif action == "hp" and def and type(arg) == "number" then
		say(player, if BossService:SetHpFraction(bossId, arg) then `HP → {math.floor(arg * 100)}%` else "Start the fight first")
	elseif action == "kill" and def then
		BossService:Wake(bossId)
		BossService:Damage(bossId, player, 1e6)
		say(player, `{def.displayName} defeated`)
	elseif action == "reset" and def then
		BossService:Reset(bossId)
		say(player, `{def.displayName} reset`)
	elseif action == "rewards" and def then
		DataService:Update(player, { "exploration", "bosses", bossId }, function()
			return nil
		end)
		say(player, `Next win over {def.displayName} counts as the first`)
	elseif action == "unlock" then
		unlock(player)
		say(player, "Gates open, Mirebell beaten, Kiln Key and Kiln Seals done")
	elseif action == "heal" then
		CombatService:Heal(player)
	elseif action == "hostile" then
		say(player, if HostileService:SpawnNear(player, if type(arg) == "string" then arg else nil) then `Spawned {arg}` else "No ground in front")
	end
end

-- Тот же обработчик для dev-команды Studio (tests/DevCommands: lab <action> <boss> [arg]).
function DevBossService.Run(_self, player: Player, action: string, bossId: string, arg: any)
	handle(player, action, bossId, arg)
end

function DevBossService.Start(_self)
	local function onPlayer(player: Player)
		if authorized(player) then
			player:SetAttribute("Developer", true)
		end
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	local function isWord(value: unknown): boolean
		return Guard.string(value, 32)
	end
	local function isArg(value: unknown): boolean
		return value == nil or Guard.string(value, 32) or (type(value) == "number" and value == value and value >= 0 and value <= 1)
	end
	Net.onServerEvent("DevBoss", { isWord, isWord, isArg }, { perSecond = 6, burst = 6 }, handle)
end

return DevBossService
