--!strict
--[[
	VacuumService — пылесосы игрока (VACUUM_SYSTEM.md):
	  • выдаёт инструмент выбранной модели и скина при каждом спавне и после смены;
	  • VacuumAction(action, id): "buy" — купить следующую модель, "equip" — взять купленную;
	  • SkinAction(action, id?): "equip" — надеть скин, "open" — открыть капсулу (Logic/Capsule).
	  • LoadoutAction(action, index): "save" — запомнить пылесос+скин в набор, "apply" — надеть набор, "clear".
	    Число наборов — Logic/Capacity.loadouts (база + gamepass Extra Vacuum Loadout).
	Вместимость пузырей (data.wandCapacity) всегда равна capacity выбранной модели.
	Модель на персонаже видят все (инструмент реплицируется), вкл. скин.
]]

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Vacuums = require(Shared.Config.Vacuums)
local VacuumSkins = require(Shared.Config.VacuumSkins)
local Rarity = require(Shared.Config.Rarity)
local Net = require(Shared.Net)
local Guard = require(Shared.Util.Guard)
local Shop = require(Shared.Logic.Shop)
local Capacity = require(Shared.Logic.Capacity)
local Capsule = require(Shared.Logic.Capsule)
local Bubbles = require(Shared.Logic.Bubbles)
local VacuumModels = require(Shared.Visual.VacuumModels)

local DataService = require(script.Parent.DataService)

local VacuumService = {
	Name = "VacuumService",
}

local random = Random.new()

local function notify(player: Player, kind: string, text: string)
	Net.fireClient("Notify", player, kind, text)
end

local function removeTools(player: Player)
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and (child.Name == VacuumModels.TOOL_NAME or child.Name == "BubbleWand") then
					child:Destroy()
				end
			end
		end
	end
end

-- Вместимость = модель; лишние пустые слоты убираются, недостающие добавляются.
local function syncCapacity(player: Player)
	local data = DataService:Get(player)
	if data == nil then
		return
	end
	local capacity = Vacuums.get(data.vacuums.equipped).capacity
	if data.wandCapacity ~= capacity or #data.bubbles ~= capacity then
		DataService:Update(player, { "bubbles" }, function(old: { any })
			local list = {}
			for slot = 1, capacity do
				list[slot] = old[slot] or { kind = "empty" }
			end
			return list
		end)
		DataService:Update(player, { "wandCapacity" }, function()
			return capacity
		end)
		if player.Character then
			local fresh = DataService:Get(player)
			if fresh then
				player.Character:SetAttribute("Bubbles", Bubbles.encode(fresh.bubbles))
			end
		end
	end
end

local function giveTool(player: Player)
	local data = DataService:Get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if data == nil or humanoid == nil or backpack == nil or character == nil then
		return
	end
	removeTools(player)
	local tool = VacuumModels.makeTool(data.vacuums.equipped, data.skins.equipped)
	tool.Parent = backpack
	humanoid:EquipTool(tool)
	character:SetAttribute("VacuumId", data.vacuums.equipped)
	character:SetAttribute("SkinId", data.skins.equipped)
end

local function onCharacter(player: Player, character: Model)
	character:WaitForChild("Humanoid", 10)
	player:WaitForChild("Backpack", 10)
	-- Данные могут ещё грузиться.
	for _ = 1, 40 do
		if DataService:Get(player) then
			break
		end
		task.wait(0.25)
	end
	if player.Character ~= character then
		return
	end
	syncCapacity(player)
	giveTool(player)
end

local function onVacuumAction(player: Player, action: string, id: string): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local def = Vacuums.byId[id]
	if def == nil then
		return { ok = false, reason = "Unknown vacuum" }
	end
	if action == "buy" then
		local ok, reason = Shop.checkVacuum(data, id)
		if not ok then
			return { ok = false, reason = reason }
		end
		DataService:Update(player, { "sparks" }, function(old: number)
			return old - def.cost
		end)
		DataService:Update(player, { "vacuums", "owned", id }, function()
			return true
		end)
		notify(player, "purchase", `New vacuum: {def.displayName}!`)
		-- Новая модель сразу в руки.
		action = "equip"
		data = DataService:Get(player) :: any
	end
	if action == "equip" then
		if not data.vacuums.owned[id] then
			return { ok = false, reason = "Not owned" }
		end
		-- Меньший контейнер: лишние пузыри должны быть пустыми.
		for slot = def.capacity + 1, #data.bubbles do
			if data.bubbles[slot].kind ~= "empty" then
				return { ok = false, reason = `Empty bubbles {def.capacity + 1}–{#data.bubbles} first` }
			end
		end
		DataService:Update(player, { "vacuums", "equipped" }, function()
			return id
		end)
		syncCapacity(player)
		giveTool(player)
		return { ok = true }
	end
	return { ok = false, reason = "Unknown action" }
end

local function onSkinAction(player: Player, action: string, id: string?): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	if action == "equip" then
		local skinId = if id and VacuumSkins.byId[id] then id else VacuumSkins.DEFAULT
		if not data.skins.owned[skinId] then
			return { ok = false, reason = "Not unlocked" }
		end
		DataService:Update(player, { "skins", "equipped" }, function()
			return skinId
		end)
		giveTool(player)
		return { ok = true }
	elseif action == "open" then
		if player:GetAttribute("CapsuleBlocked") ~= false then
			return { ok = false, reason = "Skin Capsules are not available in your region. You can still find them in chests and achievements" }
		end
		if data.sparks < Capsule.COST then
			return { ok = false, reason = "Not enough Sparks" }
		end
		DataService:Update(player, { "sparks" }, function(old: number)
			return old - Capsule.COST
		end)
		local skinId = Capsule.roll(random:NextNumber(), random:NextNumber())
		local skin = VacuumSkins.get(skinId)
		local duplicate = data.skins.owned[skinId] == true
		local refund = 0
		if duplicate then
			refund = Capsule.DUPLICATE_REFUND[skin.rarity] or 0
			DataService:Update(player, { "sparks" }, function(old: number)
				return old + refund
			end)
		else
			DataService:Update(player, { "skins", "owned", skinId }, function()
				return true
			end)
		end
		DataService:Update(player, { "skins", "opened" }, function(old: number?)
			return (old or 0) + 1
		end)
		if not duplicate and Rarity.get(skin.rarity).order >= 4 then
			-- Эпик и выше — объявление для всех.
			Net.fireAllClients("Notify", "discovery", `{player.DisplayName} unlocked {skin.rarity} skin {skin.displayName}!`)
		end
		return { ok = true, skinId = skinId, duplicate = duplicate, refund = refund }
	end
	return { ok = false, reason = "Unknown action" }
end

-- Правила Roblox о платных случайных предметах: Sparks продаются за Robux, поэтому там, где это запрещено законом,
-- капсулу купить нельзя (бесплатные капсулы из сундуков и наград остаются). Нет ответа — считаем, что нельзя.
local function checkCapsulePolicy(player: Player)
	local blocked = true
	for attempt = 1, 3 do
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok then
			blocked = info.ArePaidRandomItemsRestricted ~= false
			break
		end
		warn(`[SlimeWorld][Capsule] policy check failed ({attempt}/3): {info}`)
		task.wait(2 * attempt)
	end
	if player.Parent then
		player:SetAttribute("CapsuleBlocked", blocked)
	end
end

local function onLoadoutAction(player: Player, action: string, index: number): any
	local data = DataService:Get(player)
	if data == nil then
		return { ok = false, reason = "Data not loaded" }
	end
	local slots = Capacity.loadouts(data)
	if index > slots then
		return { ok = false, reason = "Get Extra Vacuum Loadout for more slots" }
	end
	local loadouts = table.clone(data.loadouts or {})
	for i = #loadouts + 1, index do
		loadouts[i] = {}
	end
	if action == "save" then
		loadouts[index] = { vacuum = data.vacuums.equipped, skin = data.skins.equipped }
	elseif action == "clear" then
		loadouts[index] = {}
	elseif action == "apply" then
		local loadout = loadouts[index]
		if loadout == nil or loadout.vacuum == nil then
			return { ok = false, reason = "Empty loadout" }
		end
		if loadout.vacuum ~= data.vacuums.equipped then
			local result = onVacuumAction(player, "equip", loadout.vacuum)
			if not result.ok then
				return result
			end
		end
		local fresh = DataService:Get(player) :: any
		if loadout.skin and fresh.skins.owned[loadout.skin] and fresh.skins.equipped ~= loadout.skin then
			onSkinAction(player, "equip", loadout.skin)
		end
		return { ok = true }
	else
		return { ok = false, reason = "Unknown action" }
	end
	DataService:Update(player, { "loadouts" }, function()
		return loadouts
	end)
	return { ok = true }
end

function VacuumService.Start(_self)
	Players.PlayerAdded:Connect(checkCapsulePolicy)
	for _, player in Players:GetPlayers() do
		task.spawn(checkCapsulePolicy, player)
	end
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(onCharacter, player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	Net.onServerInvoke("VacuumAction", {
		function(value)
			return value == "buy" or value == "equip"
		end,
		function(value)
			return Guard.string(value, 24) and Vacuums.byId[value :: string] ~= nil
		end,
	}, { perSecond = 2, burst = 4 }, onVacuumAction)

	Net.onServerInvoke("SkinAction", {
		function(value)
			return value == "equip" or value == "open"
		end,
		function(value)
			return value == nil or Guard.string(value, 24)
		end,
	}, { perSecond = 2, burst = 4 }, onSkinAction)

	Net.onServerInvoke("LoadoutAction", {
		function(value)
			return value == "save" or value == "apply" or value == "clear"
		end,
		function(value)
			return Guard.integer(value, 1, 16)
		end,
	}, { perSecond = 2, burst = 4 }, onLoadoutAction)
end

-- Перерождение и dev-команды: заново выдать инструмент по текущим данным.
function VacuumService.Refresh(_self, player: Player)
	syncCapacity(player)
	giveTool(player)
end

return VacuumService
