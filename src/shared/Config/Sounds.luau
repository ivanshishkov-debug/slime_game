--!strict
--[[
	Звуковые события (AUDIO.md). Один ID на событие + вариации высоты (pitch) — чтобы не звучало одинаково.
	group — SoundGroup: "SFX" | "UI" | "Music" | "Ambience" (громкость из настроек игрока).
	Сейчас часть событий использует встроенные звуки клиента (rbxasset://) с изменённой высотой —
	это временная замена до подбора лицензированных звуков из Creator Store (список требований — AUDIO.md).
]]

export type SoundDef = {
	id: string,
	volume: number,
	pitch: { number }, -- {min, max}
	group: string,
	looped: boolean?,
	rolloff: number?, -- RollOffMaxDistance для звуков в мире
}

local WIND = "rbxasset://sounds/action_falling.ogg"
local SWOOSH = "rbxasset://sounds/action_swim.mp3"
local PLOP = "rbxasset://sounds/impact_water.mp3"
local THUD = "rbxasset://sounds/action_jump_land.mp3"
local CLICK = "rbxasset://sounds/volume_slider.ogg"
local HOP = "rbxasset://sounds/action_jump.mp3"

local Sounds: { [string]: SoundDef } = {
	vacuum_on = { id = SWOOSH, volume = 0.35, pitch = { 1.5, 1.6 }, group = "SFX", rolloff = 60 },
	vacuum_loop = { id = WIND, volume = 0.0, pitch = { 1.6, 1.6 }, group = "SFX", looped = true, rolloff = 60 },
	vacuum_off = { id = SWOOSH, volume = 0.25, pitch = { 0.8, 0.85 }, group = "SFX", rolloff = 60 },
	vacuum_strain = { id = WIND, volume = 0.0, pitch = { 0.7, 0.7 }, group = "SFX", looped = true, rolloff = 60 },
	suck_item = { id = PLOP, volume = 0.45, pitch = { 1.7, 2.0 }, group = "SFX", rolloff = 70 },
	suck_small = { id = PLOP, volume = 0.55, pitch = { 1.3, 1.5 }, group = "SFX", rolloff = 80 },
	suck_big = { id = PLOP, volume = 0.65, pitch = { 0.85, 1.0 }, group = "SFX", rolloff = 90 },
	capture_pop = { id = HOP, volume = 0.35, pitch = { 1.6, 1.8 }, group = "SFX", rolloff = 70 },
	tank_full = { id = THUD, volume = 0.6, pitch = { 0.7, 0.75 }, group = "SFX" },
	too_strong = { id = THUD, volume = 0.45, pitch = { 1.2, 1.3 }, group = "SFX" },
	equip = { id = SWOOSH, volume = 0.3, pitch = { 1.9, 2.0 }, group = "SFX" },
	ui_click = { id = CLICK, volume = 0.5, pitch = { 1.0, 1.1 }, group = "UI" },
	ui_open = { id = SWOOSH, volume = 0.25, pitch = { 2.2, 2.3 }, group = "UI" },
	rarity_reveal = { id = HOP, volume = 0.5, pitch = { 0.9, 0.9 }, group = "UI" },
	rarity_high = { id = PLOP, volume = 0.6, pitch = { 0.6, 0.6 }, group = "UI" },
}

return table.freeze(Sounds)
