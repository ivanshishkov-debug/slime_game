--!strict
--[[
	CombatService — серверная «боёвка» без оружия: снаряды — то, что игрок выпускает из пылесоса (ПКМ).
	  • CaptureService.Released → снаряд отслеживается PROJECTILE_LIFE секунд; первое касание цели = попадание.
	    Цели регистрируют HostileService (Gnashling) и BossService (боссы, ядра щита).
	  • HitPlayer — удар по игроку: отбрасывание и оглушение (CombatEvent "hit" → клиент применяет локально),
	    KO_HITS ударов за KO_WINDOW → нокаут: игрока переносит в безопасную точку (без смерти и потерь).
	Улучшения: thistle_guard — вдвое слабее отбрасывание и +1 удар до нокаута; kiln_nozzle — урон ×1.5.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Bosses = require(Shared.Config.Bosses)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)
local CaptureService = require(script.Parent.CaptureService)
local ItemService = require(script.Parent.ItemService)
local CreatureService = require(script.Parent.CreatureService)

local PROJECTILE_LIFE = 2.5
local MIN_SPEED = 6 -- лежащий предмет уже не снаряд
local CHECK_HZ = 20
local INVULNERABLE_AFTER_KO = 4

export type Target = {
	position: () -> Vector3?,
	radius: number,
	onHit: (player: Player, kind: string, damage: number, at: Vector3) -> (),
}

type Projectile = { player: Player, part: BasePart, kind: string, uid: string?, creatureId: string?, expires: number, hit: { [string]: boolean } }

local CombatService = {
	Name = "CombatService",
}

local targets: { [string]: Target } = {}
local projectiles: { Projectile } = {}
local hitLog: { [Player]: { number } } = {}
local invulnerableUntil: { [Player]: number } = {}

function CombatService.AddTarget(_self, id: string, target: Target)
	targets[id] = target
end

function CombatService.RemoveTarget(_self, id: string)
	targets[id] = nil
end

local function damageFor(player: Player, kind: string): number
	local base = if kind == "creature" then Bosses.DAMAGE.creature else Bosses.DAMAGE.item
	local data = DataService:Get(player)
	if data and data.upgrades.kiln_nozzle then
		return base * 1.5
	end
	return base
end

local function step()
	local now = os.clock()
	for index = #projectiles, 1, -1 do
		local p = projectiles[index]
		local alive = p.part.Parent ~= nil and now < p.expires
		if alive and p.part.AssemblyLinearVelocity.Magnitude >= MIN_SPEED then
			local position = p.part.Position
			for id, target in targets do
				if not p.hit[id] then
					local at = target.position()
					if at and (at - position).Magnitude <= target.radius + 1.5 then
						p.hit[id] = true
						alive = false
						target.onHit(p.player, p.kind, damageFor(p.player, p.kind), position)
						Net.fireAllClients("CombatFx", "impact", position)
						-- Предмет «разбивается» о цель; Меллоу отскакивает и остаётся диким.
						if p.uid then
							ItemService:Despawn(p.uid)
						elseif p.creatureId then
							local creature = CreatureService:Get(p.creatureId)
							if creature then
								local away = (position - at) * Vector3.new(1, 0, 1)
								away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
								creature.root.AssemblyLinearVelocity = away * 18 + Vector3.new(0, 22, 0)
							end
						end
						break
					end
				end
			end
		else
			alive = false
		end
		if not alive then
			table.remove(projectiles, index)
		end
	end
end

-- Удар по игроку. from — откуда пришёл удар (для направления отбрасывания), safePoint — куда переносить при нокауте.
function CombatService.HitPlayer(_self, player: Player, from: Vector3, strength: number, source: string, safePoint: Vector3?)
	local now = os.clock()
	if now < (invulnerableUntil[player] or 0) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return
	end
	local data = DataService:Get(player)
	local guarded = data ~= nil and data.upgrades.thistle_guard ~= nil
	local push = strength * (if guarded then 0.5 else 1)
	local away = (root.Position - from) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 1e-3 then away.Unit else root.CFrame.LookVector * -1
	local log = hitLog[player] or {}
	hitLog[player] = log
	table.insert(log, now)
	while #log > 0 and now - log[1] > Bosses.KO_WINDOW do
		table.remove(log, 1)
	end
	local koHits = Bosses.KO_HITS + (if guarded then 1 else 0)
	if #log >= koHits and safePoint then
		table.clear(log)
		invulnerableUntil[player] = now + INVULNERABLE_AFTER_KO
		character:PivotTo(CFrame.new(safePoint + Vector3.new(0, 4, 0)))
		Net.fireClient("CombatEvent", player, "ko", source)
		return
	end
	invulnerableUntil[player] = now + 0.6 -- короткая неуязвимость, чтобы один удар не засчитался дважды
	Net.fireClient("CombatEvent", player, "hit", away * push + Vector3.new(0, push * 0.45, 0), Bosses.DAZE_SECONDS * (if guarded then 0.6 else 1), source, #log, koHits)
end

function CombatService.Start(_self)
	CaptureService.Released:Connect(function(player: Player, kind: string, part: BasePart, id: string)
		table.insert(projectiles, {
			player = player,
			part = part,
			kind = kind,
			uid = if kind == "item" then id else nil,
			creatureId = if kind == "creature" then id else nil,
			expires = os.clock() + PROJECTILE_LIFE,
			hit = {},
		})
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 / CHECK_HZ then
			accumulator = 0
			if #projectiles > 0 then
				step()
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		hitLog[player] = nil
		invulnerableUntil[player] = nil
	end)
end

return CombatService
