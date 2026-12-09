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

-- Creator Store: официальные звуки Roblox (автор Roblox) и лицензированная музыка (автор DistrokidOfficial) —
-- публичные, разрешены в любом опыте. Подбор — AUDIO.md.
local function asset(id: number): string
	return `rbxassetid://{id}`
end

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
	shoot = { id = SWOOSH, volume = 0.55, pitch = { 1.05, 1.15 }, group = "SFX", rolloff = 70 },
	shoot_pop = { id = PLOP, volume = 0.5, pitch = { 0.7, 0.8 }, group = "SFX", rolloff = 70 },
	ui_click = { id = asset(15675032796), volume = 0.5, pitch = { 0.97, 1.05 }, group = "UI" }, -- Roblox_UI_Small_Click
	ui_hover = { id = CLICK, volume = 0.15, pitch = { 1.4, 1.5 }, group = "UI" },
	ui_open = { id = asset(15674975792), volume = 0.35, pitch = { 1.1, 1.15 }, group = "UI" }, -- Roblox_UI_Whoosh_03
	ui_close = { id = asset(15675081158), volume = 0.35, pitch = { 1.0, 1.0 }, group = "UI" }, -- Roblox_UI_Cute_Goodbye
	coin = { id = asset(127645268874265), volume = 0.45, pitch = { 1.0, 1.1 }, group = "UI" }, -- CoinTransfer_01
	notify = { id = asset(17208361335), volume = 0.3, pitch = { 1.0, 1.0 }, group = "UI" }, -- Roblox GUI - Notification High
	warning = { id = asset(17208372272), volume = 0.35, pitch = { 1.0, 1.0 }, group = "UI" }, -- Roblox GUI - Notification Low
	first_catch = { id = asset(15675043410), volume = 0.55, pitch = { 1.0, 1.0 }, group = "UI" }, -- Roblox_UI_Tonal_Stinger
	rarity_reveal = { id = HOP, volume = 0.5, pitch = { 0.9, 0.9 }, group = "UI" },
	rarity_high = { id = PLOP, volume = 0.6, pitch = { 0.6, 0.6 }, group = "UI" },

	-- Музыка (MusicController): по зоне, ночью — своя. Громкость группы Music — data.settings.music.
	music_meadow = { id = asset(116727326488399), volume = 0.4, pitch = { 1, 1 }, group = "Music", looped = true }, -- Cozy Acoustic Uke Session
	music_gloomwood = { id = asset(131046029665764), volume = 0.4, pitch = { 1, 1 }, group = "Music", looped = true }, -- Mysterious forest
	music_ember = { id = asset(100585407454746), volume = 0.3, pitch = { 1, 1 }, group = "Music", looped = true }, -- Lava-Level
	music_night = { id = asset(15675069601), volume = 0.4, pitch = { 1, 1 }, group = "Music", looped = true }, -- Roblox_UI_Loop_Calm_Music
}

return table.freeze(Sounds)
