--!strict
-- Sfx — короткий фасад над AudioManager (старые вызовы: play / loop / fade / setVolume).
local AudioManager = require(script.Parent:WaitForChild("AudioManager"))

local Sfx = {}

function Sfx.play(name: string, parent: Instance?): Sound?
	return AudioManager.play(name, parent)
end

function Sfx.loop(name: string, parent: Instance): Sound?
	return AudioManager.loop(name, parent)
end

function Sfx.fade(sound: Sound, volume: number, duration: number)
	AudioManager.fade(sound, volume, duration)
end

function Sfx.setVolume(groupName: string, volume: number)
	AudioManager.group(groupName).Volume = math.clamp(volume, 0, 1)
end

return Sfx
