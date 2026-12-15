--!strict
--[[
	PerformanceController — качество «Auto» (Settings → Graphics Quality).
	Старт: телефоны и планшеты — Medium, остальные — High (ClientSettings.graphicsLevel). Дальше меряем FPS
	окнами по WINDOW секунд: два плохих окна подряд — уровень ниже. Вверх за сессию не поднимаем, чтобы
	картинка не прыгала туда-сюда. Если игрок выбрал уровень сам — ничего не трогаем.
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local ClientSettings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientSettings"))

local WINDOW = 5
local LOW_FPS = 38
local WARMUP = 20 -- загрузка карты и моделей всегда дёргается: первые секунды не считаем
local BAD_WINDOWS = 2

local PerformanceController = {
	Name = "PerformanceController",
}

function PerformanceController.Start(_self)
	task.delay(WARMUP, function()
		local frames, elapsed, bad = 0, 0, 0
		RunService.Heartbeat:Connect(function(dt)
			-- Свёрнутое окно и главное меню искажают замер.
			if dt > 0.5 or Players.LocalPlayer:GetAttribute("MenuOpen") == true then
				frames, elapsed = 0, 0
				return
			end
			frames += 1
			elapsed += dt
			if elapsed < WINDOW then
				return
			end
			local fps = frames / elapsed
			frames, elapsed = 0, 0
			if ClientSettings.get("graphics") ~= "Auto" then
				bad = 0
				return
			end
			bad = if fps < LOW_FPS then bad + 1 else 0
			if bad >= BAD_WINDOWS then
				bad = 0
				ClientSettings.lowerAuto()
			end
		end)
	end)
end

return PerformanceController
