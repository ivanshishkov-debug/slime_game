--!strict
--[[
	RewardService — единая серверная выдача наград исследования (сундуки, секреты, ритуалы, боссы).
	Grant(player, grants) -> { { kind, id?, amount, text } } — что реально выдано (для окна награды на клиенте).
	  sparks   — Sparks (без множителя перерождений: это находка, а не заработок);
	  material — data.materials (Config/Materials);
	  capsule  — капсула скина (повтор → компенсация Sparks, как в магазине);
	  skin     — эксклюзивный скин (уже есть → компенсация);
	  relic    — реликвия (data.exploration.relics) + бонусы за полную коллекцию зоны и всех реликвий.
	Вызывающий сначала отмечает «получено» (сундук/босс), потом вызывает Grant — повторный запрос награду не продублирует.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Materials = require(Shared.Config.Materials)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local Exploration = require(Shared.Config.Exploration)
local BackpackSkins = require(Shared.Config.BackpackSkins)
local Capsule = require(Shared.Logic.Capsule)
local Loot = require(Shared.Logic.Loot)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)

local RewardService = {
	Name = "RewardService",
}

export type Given = { kind: string, id: string?, amount: number, text: string }

local random = Random.new()

local function addSparks(player: Player, amount: number)
	DataService:Update(player, { "sparks" }, function(old: number)
		return old + amount
	end)
end

local function giveSkin(player: Player, skinId: string, prefix: string, given: { Given })
	local data = DataService:Get(player)
	local skin = VacuumSkins.get(skinId)
	if data and data.skins.owned[skinId] then
		local refund = Capsule.DUPLICATE_REFUND[skin.rarity] or 150
		addSparks(player, refund)
		table.insert(given, { kind = "sparks", amount = refund, text = `{prefix}{skin.displayName} (owned) → +{refund} Sparks` })
	else
		DataService:Update(player, { "skins", "owned", skinId }, function()
			return true
		end)
		table.insert(given, { kind = "skin", id = skinId, amount = 1, text = `{prefix}Skin: {skin.displayName}` })
	end
end

local function giveRelic(player: Player, relicId: string, given: { Given })
	local def = Exploration.relics[relicId]
	local data = DataService:Get(player)
	if def == nil or data == nil or data.exploration.relics[relicId] then
		return
	end
	DataService:Update(player, { "exploration", "relics", relicId }, function()
		return true
	end)
	table.insert(given, { kind = "relic", id = relicId, amount = 1, text = `Relic: {def.displayName}` })
	-- Бонусы коллекции (каждый — один раз).
	local fresh = DataService:Get(player)
	if fresh == nil then
		return
	end
	if Loot.zoneRelicsComplete(def.zone, fresh.exploration.relics) and not fresh.exploration.zoneBonus[def.zone] then
		DataService:Update(player, { "exploration", "zoneBonus", def.zone }, function()
			return true
		end)
		addSparks(player, Exploration.ZONE_RELIC_BONUS)
		table.insert(given, { kind = "sparks", amount = Exploration.ZONE_RELIC_BONUS, text = `All relics of this land! +{Exploration.ZONE_RELIC_BONUS} Sparks` })
	end
	if Loot.allRelics(fresh.exploration.relics) and not fresh.exploration.zoneBonus.all then
		DataService:Update(player, { "exploration", "zoneBonus", "all" }, function()
			return true
		end)
		giveSkin(player, Exploration.ALL_RELICS_SKIN, "Every relic found! ", given)
	end
end

function RewardService.Grant(_self, player: Player, grants: { Loot.Grant }): { Given }
	local given: { Given } = {}
	if DataService:Get(player) == nil then
		return given
	end
	for _, grant in grants do
		if grant.kind == "sparks" and grant.amount > 0 then
			addSparks(player, grant.amount)
			table.insert(given, { kind = "sparks", amount = grant.amount, text = `+{grant.amount} Sparks` })
		elseif grant.kind == "material" and grant.id and Materials.byId[grant.id] and grant.amount > 0 then
			local id = grant.id :: string
			DataService:Update(player, { "materials", id }, function(old: number?)
				return (old or 0) + grant.amount
			end)
			table.insert(given, { kind = "material", id = id, amount = grant.amount, text = `{grant.amount} × {Materials.byId[id].displayName}` })
		elseif grant.kind == "capsule" then
			for _ = 1, math.max(grant.amount, 1) do
				giveSkin(player, Capsule.roll(random:NextNumber(), random:NextNumber()), "Capsule: ", given)
			end
		elseif grant.kind == "skin" and grant.id and VacuumSkins.byId[grant.id] then
			giveSkin(player, grant.id :: string, "", given)
		elseif grant.kind == "backpack" and grant.id and BackpackSkins.byId[grant.id] then
			local def = BackpackSkins.get(grant.id)
			local data = DataService:Get(player)
			if data and not data.backpacks.owned[def.id] then
				DataService:Update(player, { "backpacks", "owned", def.id }, function()
					return true
				end)
				table.insert(given, { kind = "backpack", id = def.id, amount = 1, text = `Backpack: {def.displayName}` })
			elseif data and def.cost then
				local refund = math.floor(def.cost / 2)
				addSparks(player, refund)
				table.insert(given, { kind = "sparks", amount = refund, text = `{def.displayName} (owned) → +{refund} Sparks` })
			end
		elseif grant.kind == "relic" and grant.id then
			giveRelic(player, grant.id :: string, given)
		end
	end
	return given
end

-- Короткое уведомление (тост) — для мест, где окно награды не нужно.
function RewardService.Notify(_self, player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

return RewardService
