--!strict
--[[
	ItemService — физические предметы мира (еда, ресурсы, Chord Gems).

	API:
		ItemService:Spawn(itemId, cframe, options?) -> WorldItem?   -- options.zoneId, options.velocity
		ItemService:Despawn(uid)
		ItemService:Get(uid) -> WorldItem?
		ItemService:ForEachFood(fn(item))
		ItemService:CountInZone(zoneId) -> number
	Предмет: Part с тегами Item + WandTarget, атрибуты ItemUid/ItemId/Kind. Ничейные предметы исчезают через WILD_LIFETIME.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Gameplay = require(Shared.Config.Gameplay)
local Tags = require(Shared.Tags)
local Signal = require(Shared.Util.Signal)

local ItemModels = require(script.Parent.Parent.Assets.ItemModels)
local RuntimeFolders = require(script.Parent.Parent.Util.RuntimeFolders)

export type WorldItem = {
	uid: string,
	itemId: string,
	kind: string,
	part: Part,
	zoneId: string?,
	spawnedAt: number,
	protectedUserId: number?, -- только этот игрок может поймать предмет до protectedUntil
	protectedUntil: number,
}

export type SpawnOptions = { zoneId: string?, velocity: Vector3?, protectFor: number?, protectSeconds: number? }

local CLEANUP_INTERVAL = 15

local ItemService = {
	Name = "ItemService",
	Despawned = Signal.new() :: Signal.Signal<WorldItem>,
}

local items: { [string]: WorldItem } = {}
local count = 0
local nextId = 0
local folder: Folder

function ItemService.Init(_self)
	folder = RuntimeFolders.get("Items")
end

function ItemService.Start(_self)
	task.spawn(function()
		while true do
			task.wait(CLEANUP_INTERVAL)
			local now = os.clock()
			for uid, item in items do
				if now - item.spawnedAt > Gameplay.Item.WILD_LIFETIME or not item.part:IsDescendantOf(workspace) then
					ItemService:Despawn(uid)
				end
			end
		end
	end)
end

function ItemService.Spawn(_self, itemId: string, cframe: CFrame, options: SpawnOptions?): WorldItem?
	local def = Items[itemId]
	if def == nil then
		warn(`[SlimeWorld][ItemService] unknown item {itemId}`)
		return nil
	end
	if count >= Gameplay.Item.MAX_TOTAL then
		return nil
	end

	nextId += 1
	local uid = `i{nextId}`
	local part = ItemModels.create(itemId)
	part:PivotTo(cframe * part.CFrame.Rotation) -- PivotTo двигает и приваренные детали модели
	part:SetAttribute("ItemUid", uid)
	part:SetAttribute("ItemId", itemId)
	part:SetAttribute("Kind", def.kind)
	CollectionService:AddTag(part, Tags.ITEM)
	CollectionService:AddTag(part, Tags.WAND_TARGET)
	part.Parent = folder
	part:SetNetworkOwner(nil)
	if options and options.velocity then
		part.AssemblyLinearVelocity = options.velocity
	end

	local item: WorldItem = {
		uid = uid,
		itemId = itemId,
		kind = def.kind,
		part = part,
		zoneId = options and options.zoneId,
		spawnedAt = os.clock(),
		protectedUserId = options and options.protectFor,
		protectedUntil = os.clock() + (options and options.protectSeconds or 0),
	}
	items[uid] = item
	count += 1
	return item
end

function ItemService.Despawn(_self, uid: string)
	local item = items[uid]
	if item == nil then
		return
	end
	items[uid] = nil
	count -= 1
	item.part:Destroy()
	ItemService.Despawned:Fire(item)
end

function ItemService.Get(_self, uid: string): WorldItem?
	return items[uid]
end

function ItemService.ForEachFood(_self, callback: (item: WorldItem) -> ())
	for _, item in items do
		if item.kind == "Food" then
			callback(item)
		end
	end
end

function ItemService.CountInZone(_self, zoneId: string): number
	local n = 0
	for _, item in items do
		if item.zoneId == zoneId then
			n += 1
		end
	end
	return n
end

function ItemService.Count(_self): number
	return count
end

return ItemService
