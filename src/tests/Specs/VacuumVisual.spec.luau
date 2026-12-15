--!strict
-- Пылесосы: каждая модель собирается с каждым скином, инструмент цел; новые клиентские модули загружаются.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Vacuums = require(ReplicatedStorage.Shared.Config.Vacuums)
local VacuumSkins = require(ReplicatedStorage.Shared.Config.VacuumSkins)
local VacuumModels = require(ReplicatedStorage.Shared.Visual.VacuumModels)

return function(t)
	for _, def in Vacuums.list do
		local ok, err = pcall(function()
			for _, skin in VacuumSkins.list do
				local model = VacuumModels.build(def.style)
				VacuumModels.applySkin(model, skin.id)
				model:Destroy()
			end
		end)
		t.check(`{def.id}: builds with every skin`, ok, err)
		local tool = VacuumModels.makeTool(def.id, "aurora")
		local model = tool:FindFirstChild("VacuumModel")
		local rig = model and model:FindFirstChild("Rig")
		t.check(`{def.id}: tool has Handle`, tool:FindFirstChild("Handle") ~= nil)
		t.check(`{def.id}: Mouth attachment`, rig ~= nil and rig:FindFirstChild("Mouth") ~= nil)
		t.check(`{def.id}: RigWeld`, rig ~= nil and rig:FindFirstChild("RigWeld") ~= nil)
		local parts = 0
		if model then
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				end
			end
		end
		t.check(`{def.id}: detailed (>= 20 parts)`, parts >= 20, `{parts} parts`)
		tool:Destroy()
	end

	-- У каждого скина, кроме заводского, свои детали; повторная смена скина их не копит.
	local SkinOrnaments = require(ReplicatedStorage.Shared.Visual.SkinOrnaments)
	local plain = {}
	for _, skin in VacuumSkins.list do
		if skin.id ~= VacuumSkins.DEFAULT and not SkinOrnaments.has(skin.id) then
			table.insert(plain, skin.id)
		end
	end
	t.check("every skin has its own ornaments", #plain == 0, table.concat(plain, ", "))
	local function decorCount(model: Model): number
		local n = 0
		for _, child in model:GetChildren() do
			if child:GetAttribute("Role") == "Decor" then
				n += 1
			end
		end
		return n
	end
	local probe = VacuumModels.build("heavy")
	VacuumModels.applySkin(probe, "royal_gilt")
	local crown = decorCount(probe)
	VacuumModels.applySkin(probe, "royal_gilt")
	t.check("reapplying a skin does not pile up parts", crown > 0 and decorCount(probe) == crown)
	VacuumModels.applySkin(probe, "graphite")
	t.check("default skin removes ornaments", decorCount(probe) == 0)
	probe:Destroy()
	local heaviest, heaviestId = 0, ""
	for _, skin in VacuumSkins.list do
		local model = VacuumModels.build("compact")
		VacuumModels.applySkin(model, skin.id)
		local n = decorCount(model)
		if n > heaviest then
			heaviest, heaviestId = n, skin.id
		end
		model:Destroy()
	end
	t.check("ornaments stay light (<= 45 parts)", heaviest <= 45, `{heaviestId}: {heaviest}`)

	-- Клиентские модули без LocalPlayer на верхнем уровне должны грузиться.
	local client = StarterPlayer.StarterPlayerScripts:FindFirstChild("Client")
	if client then
		for _, path in { { "Audio", "Sfx" }, { "UI", "Showcase" } } do
			local module = client:FindFirstChild(path[1]) and (client :: any)[path[1]]:FindFirstChild(path[2])
			local ok, err = pcall(require, module)
			t.check(`client {path[2]} loads`, ok, err)
		end
	end
end
