--!strict
--[[
	Sfx — проигрывание звуков из Config/Sounds.
	  Sfx.play(name, parent?)          — разовый звук (в мире, если parent — BasePart/Attachment; иначе 2D);
	  Sfx.loop(name, parent) -> Sound  — зацикленный звук (громкость меняет вызывающий, плавно);
	  Sfx.fade(sound, volume, time)    — плавное изменение громкости.
	SoundGroups SFX / UI / Music / Ambience создаются в SoundService; громкость — data.settings (sfx/music).
	Разовые одинаковые звуки не накладываются чаще MIN_GAP.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

local Sfx = {}

local MIN_GAP = 0.05
local random = Random.new()
local lastPlayed: { [string]: number } = {}

local function group(name: string): SoundGroup
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local created = Instance.new("SoundGroup")
	created.Name = name
	created.Volume = 1
	created.Parent = SoundService
	return created
end

function Sfx.setVolume(groupName: string, volume: number)
	group(groupName).Volume = math.clamp(volume, 0, 1)
end

local function make(name: string, parent: Instance?): Sound?
	local def = Sounds[name]
	if def == nil then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = random:NextNumber(def.pitch[1], def.pitch[2])
	sound.Looped = def.looped == true
	sound.SoundGroup = group(def.group)
	sound.RollOffMaxDistance = def.rolloff or 80
	sound.RollOffMinDistance = 6
	sound.Parent = if parent then parent else SoundService
	return sound
end

function Sfx.play(name: string, parent: Instance?): Sound?
	local now = os.clock()
	if now - (lastPlayed[name] or -math.huge) < MIN_GAP then
		return nil
	end
	lastPlayed[name] = now
	local sound = make(name, parent)
	if sound == nil then
		return nil
	end
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(6, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	return sound
end

function Sfx.loop(name: string, parent: Instance): Sound?
	local sound = make(name, parent)
	if sound then
		sound:Play()
	end
	return sound
end

function Sfx.fade(sound: Sound, volume: number, duration: number)
	TweenService:Create(sound, TweenInfo.new(duration, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

return Sfx
