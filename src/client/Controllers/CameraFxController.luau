--!strict
--[[
	CameraFxController — «ощущение» камерой: короткие толчки поля зрения (FOV) и дрожь.
	  :Punch(fov, shake) — разовый удар: FOV на +fov градусов и тряска силой shake (0..1), быстро затухают;
	  :SetRumble(amount)  — постоянная мелкая дрожь, пока держится (например, пылесос работает), 0 — выкл.
	Тряска накладывается после камерных скриптов и снимается перед ними в следующем кадре — камера не «уплывает».
]]

local RunService = game:GetService("RunService")

local MAX_FOV_KICK = 12
local MAX_SHAKE = 1.2

local CameraFxController = {
	Name = "CameraFxController",
}

local baseFov = 70
local fovKick = 0
local shake = 0
local rumble = 0
local applied = CFrame.identity
local random = Random.new()

function CameraFxController.Punch(_self, fov: number, amount: number)
	fovKick = math.min(MAX_FOV_KICK, fovKick + fov)
	shake = math.min(MAX_SHAKE, shake + amount)
end

function CameraFxController.SetRumble(_self, amount: number)
	rumble = math.clamp(amount, 0, 1)
end

function CameraFxController.Start(_self)
	local camera = workspace.CurrentCamera
	baseFov = camera.FieldOfView

	-- До камерных скриптов: убрать прошлую тряску.
	RunService:BindToRenderStep("SlimeWorld_CameraFxUndo", Enum.RenderPriority.Camera.Value - 1, function()
		if applied ~= CFrame.identity then
			camera.CFrame = camera.CFrame * applied:Inverse()
			applied = CFrame.identity
		end
	end)
	-- После камеры и прицела: наложить новую.
	RunService:BindToRenderStep("SlimeWorld_CameraFx", Enum.RenderPriority.Camera.Value + 5, function(dt)
		fovKick += (0 - fovKick) * math.min(1, dt * 9)
		shake = math.max(0, shake - dt * 3.5)
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.FieldOfView = baseFov + fovKick
		end
		local strength = shake + rumble * 0.25
		if strength > 0.001 and camera.CameraType ~= Enum.CameraType.Scriptable then
			local angle = math.rad(0.6) * strength
			applied = CFrame.Angles(random:NextNumber(-angle, angle), random:NextNumber(-angle, angle), random:NextNumber(-angle, angle) * 0.5)
			camera.CFrame = camera.CFrame * applied
		end
	end)
end

return CameraFxController
