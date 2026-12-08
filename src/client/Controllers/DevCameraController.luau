--!strict
--[[
	DevCameraController — только Studio: обзорная камера для визуальной проверки карты.
	С вкладки Server:  workspace:SetAttribute("DevCamera", "x y z tx ty tz")   -- камера в точке, смотрит на цель
	                   workspace:SetAttribute("DevCamera", "off")              -- вернуть обычную камеру
]]

local RunService = game:GetService("RunService")

local DevCameraController = {
	Name = "DevCameraController",
}

local active: CFrame? = nil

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
	-- Каждый кадр после камерных скриптов Roblox.
	RunService:BindToRenderStep("SlimeWorld_DevCamera", Enum.RenderPriority.Last.Value, function()
		if active then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = active
		end
	end)
end

return DevCameraController
