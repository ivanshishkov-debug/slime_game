--!strict
--[[
	Настройки игрока: описание для окна Settings и проверка на сервере (сохраняются в data.settings).
	slider: число в [min, max]; choice: одно из options; toggle: boolean.
]]

export type SettingDef = {
	key: string,
	label: string,
	section: string,
	kind: string, -- "slider" | "choice" | "toggle"
	default: any,
	min: number?,
	max: number?,
	step: number?,
	options: { string }?,
	hint: string?,
}

local list: { SettingDef } = {
	{ key = "master", label = "Master Volume", section = "Audio", kind = "slider", default = 0.8, min = 0, max = 1, step = 0.05 },
	{ key = "music", label = "Music", section = "Audio", kind = "slider", default = 0.5, min = 0, max = 1, step = 0.05 },
	{ key = "ambient", label = "Ambient", section = "Audio", kind = "slider", default = 0.6, min = 0, max = 1, step = 0.05 },
	{ key = "creature", label = "Creatures", section = "Audio", kind = "slider", default = 0.7, min = 0, max = 1, step = 0.05 },
	{ key = "sfx", label = "Effects (SFX)", section = "Audio", kind = "slider", default = 0.8, min = 0, max = 1, step = 0.05 },
	{ key = "ui", label = "Interface", section = "Audio", kind = "slider", default = 0.7, min = 0, max = 1, step = 0.05 },
	{ key = "graphics", label = "Graphics Quality", section = "Graphics", kind = "choice", default = "Auto", options = { "Auto", "Low", "Medium", "High" }, hint = "Auto picks a level for your device and lowers it if the game runs slowly" },
	{ key = "particles", label = "Particle Effects", section = "Graphics", kind = "choice", default = "Full", options = { "Off", "Reduced", "Full" } },
	{ key = "screenEffects", label = "Screen Effects", section = "Graphics", kind = "toggle", default = true, hint = "Bloom, sun rays and color grading" },
	{ key = "motion", label = "Motion Effects", section = "Graphics", kind = "toggle", default = true, hint = "Vacuum shake, UI bounce, camera kick" },
	{ key = "sensitivity", label = "Camera Sensitivity", section = "Camera", kind = "slider", default = 1, min = 0.3, max = 2.5, step = 0.05 },
	{ key = "fov", label = "Field of View", section = "Camera", kind = "slider", default = 70, min = 55, max = 95, step = 1 },
	{ key = "uiScale", label = "UI Scale", section = "Interface", kind = "slider", default = 1, min = 0.75, max = 1.3, step = 0.05 },
	{ key = "compass", label = "Compass", section = "Interface", kind = "toggle", default = true, hint = "Directions and places at the top of the screen" },
	{ key = "language", label = "Language", section = "Interface", kind = "choice", default = "English", options = { "English" }, hint = "More languages after localization" },
	{ key = "autoVacuum", label = "Auto-Vacuum", section = "Gameplay", kind = "toggle", default = false, hint = "Pulls in nearby Mellows and items without holding the button (key V)" },
}

local byKey: { [string]: SettingDef } = {}
local defaults: { [string]: any } = {}
for _, def in list do
	byKey[def.key] = def
	defaults[def.key] = def.default
end

local Settings = {
	list = list,
	byKey = byKey,
	SECTIONS = { "Gameplay", "Audio", "Graphics", "Camera", "Interface" },
}

function Settings.defaults(): { [string]: any }
	return table.clone(defaults)
end

-- Проверка одного значения (сервер). Возвращает нормализованное значение или nil.
function Settings.validate(key: string, value: any): any
	local def = byKey[key]
	if def == nil then
		return nil
	end
	if def.kind == "slider" then
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		return math.clamp(value, def.min :: number, def.max :: number)
	elseif def.kind == "choice" then
		return if type(value) == "string" and table.find(def.options :: { string }, value) then value else nil
	elseif def.kind == "toggle" then
		return if type(value) == "boolean" then value else nil
	end
	return nil
end

return Settings
