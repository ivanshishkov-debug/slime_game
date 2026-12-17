--!strict
--[[
	CatchShowcaseController — окно «CREATURE CAUGHT» (UI/Showcase) после поимки.
	Когда показывается: новый вид, впервые пойманный редкий вариант или редкость существа Rare и выше.
	Обычная поимка — короткий тост «Caught {name} · {rarity}» цветом редкости.
	3D-модель: копия цели, снятая в момент отправки захвата (WandController.CaptureSent) — пока она ещё есть у клиента.
	Сервер подтверждает поимку событием Caught(speciesId, variant, isNew, newRare, creatureId).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Tags = require(Shared:WaitForChild("Tags"))
local Species = require(Shared:WaitForChild("Config"):WaitForChild("Species"))
local Variants = require(Shared:WaitForChild("Config"):WaitForChild("Variants"))
local Rarity = require(Shared:WaitForChild("Config"):WaitForChild("Rarity"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local Showcase = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Showcase"))
local WandController = require(script.Parent.WandController)

local CatchShowcaseController = {
	Name = "CatchShowcaseController",
}

local SNAPSHOT_TTL = 5
local snapshots: { [string]: { model: Model, at: number } } = {}
local toastGui: ScreenGui? = nil

local function strip(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.LocalTransparencyModifier = 0
		elseif d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("Constraint") or d:IsA("Highlight") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	for _, tag in CollectionService:GetTags(model) do
		CollectionService:RemoveTag(model, tag)
	end
	model:SetAttribute("Attract", nil)
	model:SetAttribute("Resist", nil)
end

local function snapshot(id: string)
	for _, instance in CollectionService:GetTagged(Tags.WAND_TARGET) do
		if instance:IsA("Model") and instance:GetAttribute("CreatureId") == id then
			local ok, copy = pcall(function()
				return instance:Clone()
			end)
			if ok and copy then
				strip(copy)
				snapshots[id] = { model = copy, at = os.clock() }
			end
			return
		end
	end
end

-- Запасная модель (снимок не успел): шар цвета вида.
local function fallbackModel(speciesId: string): Model
	local model = Instance.new("Model")
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 3
	ball.Material = Enum.Material.Glass
	ball.Transparency = 0.2
	ball.Color = Species[speciesId] and Species[speciesId].color or Color3.new(1, 1, 1)
	ball.Anchored = true
	ball.Parent = model
	model.PrimaryPart = ball
	return model
end

local function toast(text: string, color: Color3)
	if toastGui == nil then
		local gui = Instance.new("ScreenGui")
		gui.Name = "CatchToast"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 12
		Theme.autoScale(gui)
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		toastGui = gui
	end
	local frame = Theme.panel(toastGui :: ScreenGui, Theme.COLORS.panel, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, math.max(150, (Players.LocalPlayer:GetAttribute("TourBottom") or 0) + 46)),
		Size = UDim2.fromOffset(300, 40),
	})
	Theme.stroke(frame, 3, color)
	Theme.label(frame, text, 18, { Size = UDim2.fromScale(1, 1), TextColor3 = Theme.deep(color), FontFace = Theme.FONT_BODY_HEAVY })
	Theme.pop(frame)
	task.delay(1.6, function()
		local fade = TweenService:Create(frame, TweenInfo.new(0.3), { Position = UDim2.new(0.5, 0, 0, 120), BackgroundTransparency = 1 })
		fade:Play()
		for _, d in frame:GetDescendants() do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
		task.delay(0.35, function()
			frame:Destroy()
		end)
	end)
end

local function onCaught(speciesId: string, variant: string?, isNew: boolean, newRare: boolean, creatureId: string?)
	local species = Species[speciesId]
	if species == nil then
		return
	end
	local rarity = Rarity.get(species.rarity)
	local variantDef = if variant then Variants.get(variant) else nil
	local name = if variantDef then `{variantDef.displayName} {species.displayName}` else species.displayName
	local snap = if creatureId then snapshots[creatureId] else nil
	if creatureId then
		snapshots[creatureId] = nil
	end

	local big = isNew or newRare or rarity.order >= 3
	if not big then
		if snap then
			snap.model:Destroy()
		end
		toast(`Caught {name} · {rarity.displayName}`, rarity.color)
		return
	end
	-- Редкий вариант поднимает «звучание» окна на ступень.
	local shownRarity = species.rarity
	if variantDef and rarity.order < #Rarity.ORDER then
		shownRarity = Rarity.ORDER[rarity.order + 1]
	end
	Showcase.show({
		title = "CREATURE CAUGHT",
		name = name,
		rarity = shownRarity,
		model = if snap then snap.model else fallbackModel(speciesId),
		note = if isNew then "New species in your Mellowdex!" elseif newRare then "Rare variant discovered!" else "Successfully captured",
		badge = if isNew then "NEW!" elseif variantDef then string.upper(variantDef.displayName) else nil,
	})
end

function CatchShowcaseController.Start(_self)
	WandController.CaptureSent:Connect(snapshot)
	Net.onClientEvent("Caught", function(speciesId, variant, isNew, newRare, creatureId)
		if type(speciesId) == "string" then
			onCaught(speciesId, if type(variant) == "string" then variant else nil, isNew == true, newRare == true, if type(creatureId) == "string" then creatureId else nil)
		end
	end)
	-- Старые снимки (захват не подтвердился: цель убежала, пузыри полны).
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			for id, snap in snapshots do
				if now - snap.at > SNAPSHOT_TTL then
					snap.model:Destroy()
					snapshots[id] = nil
				end
			end
		end
	end)
end

return CatchShowcaseController
