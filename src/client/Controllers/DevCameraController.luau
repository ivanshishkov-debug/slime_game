--!strict
--[[
	DevCameraController — только Studio: обзорные камеры и отладочные клавиши (для визуальной проверки без Command Bar).
	  P — следующая обзорная камера (рядом с игроком, участок, загон крупно, хаб, дикий Меллоу, Gloomwood, вид сверху)
	  O — обычная камера
	  L — +1000 Sparks · K — все существа голодные · J — 5 Rootbulb перед игроком · N — время суток по кругу (рассвет → ночь) · U — день
	Камеру можно задать и вручную: workspace:SetAttribute("DevCamera", "x y z tx ty tz") (на клиенте), "off" — выключить.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local DevCameraController = {
	Name = "DevCameraController",
}

local player = Players.LocalPlayer
local active: CFrame? = nil
local presetIndex = 0
local BOSSES = { "thistlehide", "mirebell", "matriarch", "slagback", "kilnmother" }
local bossIndex = 1
local TIMES = { 6.1, 9, 16.8, 18.1, 19.1, 22 }
local timeIndex = 0
local wide = true -- C на боссе: чередует ближний (первый) и дальний план

local function plotCenter(): Vector3
	local index = player:GetAttribute("PlotIndex")
	local world = workspace:FindFirstChild("World")
	local plot = world and type(index) == "number" and world:FindFirstChild(`Plot{index}`)
	local ranch = plot and plot:FindFirstChild(`Ranch_{player.UserId}`)
	local corral = ranch and ranch:FindFirstChild("Corral1")
	local floor = corral and corral:FindFirstChild("Floor") :: BasePart?
	return if floor then floor.Position + Vector3.new(20, 0, 20) else Vector3.zero
end

local function corralCenter(): Vector3
	return plotCenter() - Vector3.new(20, 0, 20)
end

local function nearestWild(): Vector3
	local creatures = workspace:FindFirstChild("Runtime") and workspace.Runtime:FindFirstChild("Creatures")
	local origin = plotCenter()
	local best, bestDistance = Vector3.new(300, 0, 0), math.huge
	for _, model in if creatures then creatures:GetChildren() else {} do
		if model:IsA("Model") and model:GetAttribute("State") == "Wild" then
			local position = model:GetPivot().Position
			local distance = (position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = position, distance
			end
		end
	end
	return best
end

local function playerPosition(): Vector3
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else plotCenter()
end

local PRESETS: { () -> CFrame } = {
	function()
		local c = playerPosition()
		return CFrame.lookAt(c + Vector3.new(16, 6, 16), c + Vector3.new(0, 2, 0))
	end,
	function()
		local c = plotCenter()
		return CFrame.lookAt(c + Vector3.new(55, 60, 55), c)
	end,
	function()
		local c = corralCenter()
		return CFrame.lookAt(c + Vector3.new(14, 9, 18), c)
	end,
	function()
		return CFrame.lookAt(Vector3.new(50, 45, 60), Vector3.new(0, 2, -20))
	end,
	function()
		local c = nearestWild()
		return CFrame.lookAt(c + Vector3.new(12, 7, 12), c)
	end,
	function()
		return CFrame.lookAt(Vector3.new(80, 110, -320), Vector3.new(0, 0, -560))
	end,
	function()
		return CFrame.lookAt(Vector3.new(0, 700, 300), Vector3.new(0, 0, -60))
	end,
}

local function dev(command: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild("DevCommand") :: RemoteEvent?
	if remote then
		remote:FireServer(command)
	end
end

function DevCameraController.Start(_self)
	if not RunService:IsStudio() then
		return
	end
	local camera = workspace.CurrentCamera
	workspace:GetAttributeChangedSignal("DevCamera"):Connect(function()
		local value = workspace:GetAttribute("DevCamera")
		local numbers = {}
		if type(value) == "string" then
			for token in string.gmatch(value, "%S+") do
				table.insert(numbers, tonumber(token))
			end
		end
		if #numbers == 6 then
			active = CFrame.lookAt(Vector3.new(numbers[1], numbers[2], numbers[3]), Vector3.new(numbers[4], numbers[5], numbers[6]))
		else
			active = nil
			camera.CameraType = Enum.CameraType.Custom
		end
	end)

	-- jumpwatch: время в воздухе каждого настоящего прыжка, зум и угол камеры раз в 2 с (проверка ввода).
	player:GetAttributeChangedSignal("DevJumpWatch"):Connect(function()
		local started = os.clock()
		local wheel = UserInputService.InputChanged:Connect(function(input, processed)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				print(`[JumpWatch] wheel {input.Position.Z} processed={processed}`)
			end
		end)
		local right = UserInputService.InputBegan:Connect(function(input, processed)
			if input.UserInputType == Enum.UserInputType.MouseButton2 then
				print(`[JumpWatch] right button processed={processed}`)
			end
		end)
		task.delay(60, function()
			wheel:Disconnect()
			right:Disconnect()
		end)
		local airSince: number? = nil
		local top, from, lastPrint = 0, 0, 0
		while os.clock() - started < 120 do
			local dt = RunService.Heartbeat:Wait()
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and root then
				local air = humanoid.FloorMaterial == Enum.Material.Air
				if air and airSince == nil then
					airSince, from, top = os.clock(), root.Position.Y, root.Position.Y
				elseif air then
					top = math.max(top, root.Position.Y)
				elseif airSince then
					print(string.format("[JumpWatch] air %.2fs height %.1f", os.clock() - airSince, top - from))
					airSince = nil
				end
				lastPrint += dt
				if lastPrint > 1 then
					lastPrint = 0
					local _, yaw = camera.CFrame:ToOrientation()
					local aimed = (require(script.Parent:WaitForChild("AimController")) :: any):GetTarget()
					local suction = (require(script.Parent:WaitForChild("WandController")) :: any):GetSuction()
					local held = (require(script.Parent:WaitForChild("InputController")) :: any):IsHeld("Capture")
					local at = UserInputService:GetMouseLocation()
					print(`[JumpWatch] mouse={math.floor(at.X)},{math.floor(at.Y)} view={math.floor(camera.ViewportSize.X)}x{math.floor(camera.ViewportSize.Y)} held={held} target={if aimed then aimed.Name else "-"} active={suction.active} progress={suction.progress}`)
					print(string.format("[JumpWatch] zoom %.1f yaw %.0f mouse %s", (camera.CFrame.Position - root.Position).Magnitude, math.deg(yaw), UserInputService.MouseBehavior.Name))
				end
			end
		end
	end)

	-- aimcheck: выпустить слайма к «курсору», навести курсор на край его тела и поймать обратно.
	player:GetAttributeChangedSignal("DevAim"):Connect(function()
		local Aim = require(script.Parent:WaitForChild("AimController")) :: any
		local Input = require(script.Parent:WaitForChild("InputController")) :: any
		local Wand = require(script.Parent:WaitForChild("WandController")) :: any
		local Data = require(script.Parent:WaitForChild("DataController")) :: any
		local CollectionService = game:GetService("CollectionService")
		local root = (player.Character :: Model):WaitForChild("HumanoidRootPart") :: BasePart
		for _, side in { 0.5, 0.65, 0.35, 0.75, 0.25 } do
			local known = {}
			for _, item in CollectionService:GetTagged("WandTarget") do
				known[item] = true
			end
			local bag = #Data:Get().slimeBag
			local point = camera.ViewportSize * Vector2.new(side, 0.6)
			player:SetAttribute("DevMouse", point)
			Wand:SetActiveSlot(101)
			task.wait(0.3)
			Input:DevHold("Release", true)
			task.wait(0.1)
			Input:DevHold("Release", false)
			task.wait(2.5)
			local best: PVInstance?, near = nil, 40
			for _, item in CollectionService:GetTagged("WandTarget") do
				if not known[item] and item:IsA("Model") and item:GetAttribute("SpeciesId") and item:GetAttribute("State") ~= "Penned" then
					local d = (item:GetPivot().Position - root.Position).Magnitude
					if d < near then
						best, near = item, d
					end
				end
			end
			if best == nil then
				print("[AimCheck] no slime nearby")
				continue
			end
			local thrown = camera:WorldToViewportPoint(best:GetPivot().Position)
			print(string.format("[AimCheck] cursor x %.0f, slime landed x %.0f, bag %d -> %d", point.X, thrown.X, bag, #Data:Get().slimeBag))
			local hits, frames = 0, 0
			Input:DevHold("Capture", true)
			local started = os.clock()
			while os.clock() - started < 4 and best:IsDescendantOf(workspace) do
				local at = camera:WorldToViewportPoint(best:GetPivot().Position + camera.CFrame.RightVector * 1.1) -- не центр, а бок
				player:SetAttribute("DevMouse", Vector2.new(at.X, at.Y))
				frames += 1
				hits += if Aim:GetTarget() == best then 1 else 0
				RunService.Heartbeat:Wait()
			end
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			local to = (best:GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
			print(string.format("[AimCheck] on target %d%% of frames, facing off by %.0f deg, held %s", hits / math.max(frames, 1) * 100, math.deg(look.Unit:Angle(to.Unit)), tostring(Input:IsHeld("Capture"))))
			Input:DevHold("Capture", false)
			task.wait(1)
			print(`[AimCheck] caught back in {string.format("%.1f", os.clock() - started - 1)}s: bag={#Data:Get().slimeBag}`)
		end
		player:SetAttribute("DevMouse", nil)
		print("[AimCheck] done")
	end)

	-- jumpcheck: высота и время прыжка — обычного, с поворотом к прицелу и «как раньше» (CFrame каждый кадр).
	player:GetAttributeChangedSignal("DevJump"):Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid == nil or root == nil then
			return
		end
		local Aim = require(script.Parent:WaitForChild("AimController")) :: any
		for _, kind in { "plain", "facing", "old", "plain" } do
			task.wait(1)
			if kind == "facing" then
				Aim:FaceAim(2)
			elseif kind == "old" then
				RunService:BindToRenderStep("SlimeWorld_OldTurn", Enum.RenderPriority.Camera.Value + 1, function()
					local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
					root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
				end)
			end
			local from, top, started = root.Position.Y, root.Position.Y, os.clock()
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			task.wait(0.15)
			while humanoid.FloorMaterial == Enum.Material.Air and os.clock() - started < 4 do
				top = math.max(top, root.Position.Y)
				RunService.Heartbeat:Wait()
			end
			RunService:UnbindFromRenderStep("SlimeWorld_OldTurn")
			print(string.format("[JumpCheck] %s: height %.2f, air %.2fs (JumpHeight %.1f, JumpPower %.0f, gravity %.0f)", kind, top - from, os.clock() - started, humanoid.JumpHeight, humanoid.JumpPower, workspace.Gravity))
		end
	end)

	-- Снимки для страницы игры: без интерфейса, меток и имён (dev-команда photo on|off).
	player:GetAttributeChangedSignal("DevPhoto"):Connect(function()
		local on = player:GetAttribute("DevPhoto") == true
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.All, not on)
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false) -- свой инвентарь в HUD
		if on then
			task.spawn(function()
				while player:GetAttribute("DevPhoto") == true do
					for _, root in { player:WaitForChild("PlayerGui") :: Instance, workspace } do
						for _, item in root:GetDescendants() do
							if item:IsA("LayerCollector") and item.Enabled then
								item.Enabled = false
								item:SetAttribute("PhotoHidden", true)
							end
						end
					end
					task.wait(0.5)
				end
			end)
		else
			for _, root in { player:WaitForChild("PlayerGui") :: Instance, workspace } do
				for _, item in root:GetDescendants() do
					if item:GetAttribute("PhotoHidden") then
						item:SetAttribute("PhotoHidden", nil)
						local layer = item :: LayerCollector
						layer.Enabled = true
					end
				end
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.P then
			presetIndex = presetIndex % #PRESETS + 1
			active = PRESETS[presetIndex]()
		elseif key == Enum.KeyCode.O then
			active = nil
			camera.CameraType = Enum.CameraType.Custom
		elseif key == Enum.KeyCode.L then
			dev("sparks 1000")
		elseif key == Enum.KeyCode.K then
			dev("hungry")
		elseif key == Enum.KeyCode.J then
			dev("food rootbulb 5")
		elseif key == Enum.KeyCode.N then -- время суток по кругу: рассвет, утро, золотой час, закат, сумерки, ночь
			timeIndex = timeIndex % #TIMES + 1
			dev(`time {TIMES[timeIndex]}`)
		elseif key == Enum.KeyCode.U then -- день (M занята главным меню)
			dev("time 14")
		-- Боссы: = — следующий босс (и к его арене), минус — к арене (G занята выпуском), T — разбудить, Y — атака (по кругу),
		-- X — ярость (20 % HP), Z — победить, R — сбросить, C — камера на босса.
		elseif key == Enum.KeyCode.Equals then
			bossIndex = bossIndex % #BOSSES + 1
			dev(`lab go {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.Minus then
			dev(`lab go {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.T then
			dev(`lab start {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.Y then
			dev(`lab attack {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.Z then
			dev(`lab kill {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.R then
			dev(`lab reset {BOSSES[bossIndex]}`)
		elseif key == Enum.KeyCode.X then
			dev(`lab hp {BOSSES[bossIndex]} 0.2`) -- последняя фаза: ярость
		elseif key == Enum.KeyCode.C then
			-- Камера на Old Thistlehide спереди-сбоку; босс в левой части кадра. Повтор — обновить.
			local folder = workspace:FindFirstChild("Bosses")
			local boss = folder and folder:FindFirstChild(`Boss_{BOSSES[bossIndex]}`) :: Model?
			local body = boss and boss.PrimaryPart
			if body then
				local look = body.CFrame.LookVector * Vector3.new(1, 0, 1)
				local front = if look.Magnitude > 1e-3 then look.Unit else Vector3.zAxis
				-- Повтор C — дальний план (видно игрока и метки атак).
				wide = not wide
				local far = if wide then 1 else 0
				local eye = body.Position + front * (20 + far * 16) + front:Cross(Vector3.yAxis) * (9 + far * 6) + Vector3.new(0, 6 + far * 12, 0)
				active = CFrame.lookAt(eye, body.Position) * CFrame.Angles(0, math.rad(-14), 0)
			end
		end
	end)

	-- Каждый кадр после камерных скриптов Roblox.
	RunService:BindToRenderStep("SlimeWorld_DevCamera", Enum.RenderPriority.Last.Value, function()
		if active then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = active
		end
	end)
end

return DevCameraController
