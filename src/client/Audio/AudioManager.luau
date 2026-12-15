--!strict
--[[
	AudioManager — единая аудиосистема клиента (AUDIO.md). Все звуки — через неё.

	Группы (SoundService): Master → Music, Ambient, Creature, SFX, UI. Громкость — AudioManager.applySettings(settings).
	  play(name, parent?)            — разовый звук из Config/Sounds.sfx (в мире, если parent — деталь/вложение);
	                                   лимит одновременных копий (maxInstances, по умолчанию 3) и общий лимит MAX_ONESHOTS;
	                                   PlaybackRegion для отрезков длинных клипов (region / случайный из regions).
	  loop(name, parent) -> Sound    — зацикленный звук (громкостью управляет вызывающий);
	  fade(sound, volume, time)
	  setMusic(context)              — плейлист Config/Sounds.music[context]: случайный трек без повтора подряд,
	                                   кроссфейд 2.5 с, по окончании трека — следующий из того же набора;
	  pushMusic(context) / popMusic(context) — временная музыка (магазин, коллекции) поверх локации;
	  setIntensity(k)                — темп музыки: выше с каждой фазой босса, плавно;
	  sting(name)                    — короткое событие: музыка приглушается на время звука;
	  setAmbient(zone)               — фон локации: 2D-слои + 3D-источники в мире (с затуханием по расстоянию);
	  voice(model, kind)             — голос существа (kind: idle/happy/scared/angry/eat/attracted/sleep),
	                                   высота — по размеру тела, у вида своя «тональность»; не чаще 1 раза в 1.2 с на существо
	                                   и не больше VOICES_PER_SECOND в секунду на всех.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

local AudioManager = {}

local MAX_ONESHOTS = 24
local VOICES_PER_SECOND = 5
local CROSSFADE = 2.5
local DEFAULTS = { master = 0.8, music = 0.5, ambient = 0.6, creature = 0.7, sfx = 0.8, ui = 0.7 }

local random = Random.new()
local groups: { [string]: SoundGroup } = {}
local active: { [string]: number } = {}
local oneShots = 0

local function ensureGroups()
	if groups.Master then
		return
	end
	local master = SoundService:FindFirstChild("Master") :: SoundGroup?
	if master == nil then
		local created = Instance.new("SoundGroup")
		created.Name = "Master"
		created.Parent = SoundService
		master = created
	end
	groups.Master = master :: SoundGroup
	for _, name in { "Music", "Ambient", "Creature", "SFX", "UI" } do
		local g = (master :: SoundGroup):FindFirstChild(name) :: SoundGroup?
		if g == nil then
			local created = Instance.new("SoundGroup")
			created.Name = name
			created.Parent = master
			g = created
		end
		groups[name] = g :: SoundGroup
	end
end

function AudioManager.group(name: string): SoundGroup
	ensureGroups()
	return groups[name] or groups.SFX
end

function AudioManager.applySettings(settings: any)
	ensureGroups()
	local s = if type(settings) == "table" then settings else {}
	local function value(key: string): number
		local v = s[key]
		return math.clamp(if type(v) == "number" then v else DEFAULTS[key], 0, 1)
	end
	groups.Master.Volume = value("master")
	groups.Music.Volume = value("music")
	groups.Ambient.Volume = value("ambient")
	groups.Creature.Volume = value("creature")
	groups.SFX.Volume = value("sfx")
	groups.UI.Volume = value("ui")
end

local function applyRegion(sound: Sound, def: any)
	local region = def.region
	if def.regions and #def.regions > 0 then
		region = def.regions[random:NextInteger(1, #def.regions)]
	end
	if region then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(region[1], region[1] + region[2])
	end
end

local function make(name: string, parent: Instance?): Sound?
	local def = Config.sfx[name]
	if def == nil then
		return nil
	end
	ensureGroups()
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = random:NextNumber(def.pitch[1], def.pitch[2])
	sound.Looped = def.looped == true
	sound.SoundGroup = groups[def.group] or groups.SFX
	sound.RollOffMaxDistance = def.rolloff or 80
	sound.RollOffMinDistance = 6
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	applyRegion(sound, def)
	sound.Parent = parent or SoundService
	return sound
end

function AudioManager.play(name: string, parent: Instance?, pitchMultiplier: number?): Sound?
	local def = Config.sfx[name]
	if def == nil or oneShots >= MAX_ONESHOTS then
		return nil
	end
	if (active[name] or 0) >= (def.maxInstances or 3) then
		return nil
	end
	local sound = make(name, parent)
	if sound == nil then
		return nil
	end
	if pitchMultiplier then
		sound.PlaybackSpeed *= pitchMultiplier
	end
	active[name] = (active[name] or 0) + 1
	oneShots += 1
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		active[name] = math.max((active[name] or 1) - 1, 0)
		oneShots = math.max(oneShots - 1, 0)
		sound:Destroy()
	end
	sound.Ended:Once(finish)
	sound:Play()
	-- Страховка: отрезок или неподгрузившийся звук не держит слот дольше 8 с.
	task.delay(8, finish)
	return sound
end

function AudioManager.loop(name: string, parent: Instance): Sound?
	local sound = make(name, parent)
	if sound then
		sound:Play()
	end
	return sound
end

function AudioManager.fade(sound: Sound, volume: number, duration: number)
	TweenService:Create(sound, TweenInfo.new(duration, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

-- ===== Музыка =====

local musicStack: { string } = {}
local musicContext = ""
local musicSound: Sound? = nil
local lastTrack: { [string]: string } = {}
local musicToken = 0
local duck = 1
local intensity = 1 -- темп музыки (setIntensity)

local function pickTrack(context: string): any
	local list = Config.music[context]
	if list == nil or #list == 0 then
		return nil
	end
	local candidate = list[random:NextInteger(1, #list)]
	if #list > 1 and candidate.id == lastTrack[context] then
		candidate = list[(table.find(list, candidate) :: number) % #list + 1]
	end
	lastTrack[context] = candidate.id
	return candidate
end

local function startMusic(context: string)
	ensureGroups()
	musicToken += 1
	local token = musicToken
	local old = musicSound
	if old then
		AudioManager.fade(old, 0, CROSSFADE)
		task.delay(CROSSFADE + 0.1, function()
			old:Destroy()
		end)
	end
	musicSound = nil
	local def = pickTrack(context)
	if def == nil then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "Music_" .. context
	sound.SoundId = def.id
	sound.Volume = 0
	sound.SoundGroup = groups.Music
	sound.Parent = SoundService
	sound.PlaybackSpeed = intensity
	sound:SetAttribute("TargetVolume", def.volume)
	sound:Play()
	AudioManager.fade(sound, def.volume * duck, CROSSFADE)
	musicSound = sound
	-- Трек закончился — следующий из того же плейлиста (если контекст не сменился).
	sound.Ended:Once(function()
		if token == musicToken then
			startMusic(context)
		end
	end)
end

local function currentContext(): string
	return musicStack[#musicStack] or ""
end

function AudioManager.setMusic(context: string)
	if musicStack[1] == context then
		return
	end
	musicStack[1] = context
	local top = currentContext()
	if top ~= musicContext then
		musicContext = top
		startMusic(top)
	end
end

function AudioManager.pushMusic(context: string)
	if musicStack[1] == nil then
		musicStack[1] = ""
	end
	table.insert(musicStack, context)
	if context ~= musicContext then
		musicContext = context
		startMusic(context)
	end
end

function AudioManager.popMusic(context: string)
	for i = #musicStack, 2, -1 do
		if musicStack[i] == context then
			table.remove(musicStack, i)
			break
		end
	end
	local top = currentContext()
	if top ~= musicContext then
		musicContext = top
		startMusic(top)
	end
end

-- Напряжение текущей музыки: темп плавно растёт с фазами босса (1 — обычный). Новый трек начинается с него же.
function AudioManager.setIntensity(value: number)
	intensity = math.clamp(value, 0.8, 1.25)
	if musicSound then
		TweenService:Create(musicSound, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { PlaybackSpeed = intensity }):Play()
	end
end

-- Короткое событие поверх музыки: музыка приглушается до 25 % и возвращается.
function AudioManager.sting(name: string, parent: Instance?)
	local sound = AudioManager.play(name, parent)
	if sound == nil then
		return
	end
	duck = 0.25
	if musicSound then
		AudioManager.fade(musicSound, ((musicSound:GetAttribute("TargetVolume") :: number?) or 0.35) * duck, 0.3)
	end
	task.delay(math.min(sound.TimeLength > 0 and sound.TimeLength or 3, 5), function()
		duck = 1
		if musicSound then
			AudioManager.fade(musicSound, (musicSound:GetAttribute("TargetVolume") :: number?) or 0.35, 1.2)
		end
	end)
end

-- ===== Фон локаций =====

local ambientZone = ""
local ambientNodes: { Instance } = {}

function AudioManager.setAmbient(zone: string)
	if zone == ambientZone then
		return
	end
	ambientZone = zone
	ensureGroups()
	for _, node in ambientNodes do
		if node:IsA("Sound") then
			local s = node
			AudioManager.fade(s, 0, CROSSFADE)
			task.delay(CROSSFADE + 0.1, function()
				s:Destroy()
			end)
		else
			local holder = node
			for _, child in holder:GetDescendants() do
				if child:IsA("Sound") then
					AudioManager.fade(child, 0, CROSSFADE)
				end
			end
			task.delay(CROSSFADE + 0.1, function()
				holder:Destroy()
			end)
		end
	end
	table.clear(ambientNodes)
	local def = Config.ambient[zone]
	if def == nil then
		return
	end
	for _, layer in def.layers do
		local sound = Instance.new("Sound")
		sound.Name = "Ambient_" .. zone
		sound.SoundId = layer.id
		sound.Looped = true
		sound.Volume = 0
		sound.PlaybackSpeed = layer.pitch or 1
		sound.SoundGroup = groups.Ambient
		sound.Parent = SoundService
		sound:Play()
		AudioManager.fade(sound, layer.volume, CROSSFADE)
		table.insert(ambientNodes, sound)
	end
	-- Источники в мире: невидимые якоря, звук затухает с расстоянием (пространственное звучание).
	local holder = Instance.new("Folder")
	holder.Name = "AmbientEmitters_" .. zone
	for _, emitter in def.emitters do
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one
		anchor.Position = emitter.at
		anchor.Parent = holder
		local sound = Instance.new("Sound")
		sound.SoundId = emitter.id
		sound.Looped = true
		sound.Volume = 0
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = emitter.range
		sound.SoundGroup = groups.Ambient
		sound.Parent = anchor
		sound:Play()
		AudioManager.fade(sound, emitter.volume, CROSSFADE)
	end
	holder.Parent = workspace
	table.insert(ambientNodes, holder)
end

-- ===== Голоса существ =====

local lastVoice: { [Instance]: number } = {}
local voiceWindowStart = 0
local voicesInWindow = 0

local VOICE_SOUND: { [string]: string } = {
	idle = "voice_idle",
	happy = "voice_happy",
	scared = "voice_scared",
	angry = "voice_angry",
	eat = "voice_eat",
	attracted = "voice_attracted",
	sleep = "voice_sleep",
	hop = "creature_hop",
}

-- Тональность вида: стабильная по id (хеш), чтобы виды звучали по-разному, а особи одного вида — похоже.
local function speciesTone(speciesId: string): number
	local h = 0
	for i = 1, #speciesId do
		h = (h * 31 + string.byte(speciesId, i)) % 1000
	end
	return 0.85 + (h / 1000) * 0.35
end

function AudioManager.voice(model: Model, kind: string)
	local name = VOICE_SOUND[kind]
	local body = model.PrimaryPart or model:FindFirstChild("Body") :: BasePart?
	if name == nil or body == nil then
		return
	end
	local now = os.clock()
	if now - (lastVoice[model] or -math.huge) < (if kind == "hop" then 0.4 else 1.2) then
		return
	end
	if now - voiceWindowStart > 1 then
		voiceWindowStart = now
		voicesInWindow = 0
	end
	if voicesInWindow >= VOICES_PER_SECOND and kind ~= "hop" then
		return
	end
	lastVoice[model] = now
	voicesInWindow += 1
	-- Крупные — ниже, мелкие — выше; редкие варианты звучат чуть «волшебнее» (выше).
	local size = (body :: BasePart).Size.Y
	local speciesId = model:GetAttribute("SpeciesId")
	local tone = if type(speciesId) == "string" then speciesTone(speciesId) else 1
	local variant = model:GetAttribute("Variant")
	local pitch = tone * math.clamp(3.6 / math.max(size, 1), 0.6, 1.5) * (if variant == "giant" then 0.75 elseif variant then 1.1 else 1)
	AudioManager.play(name, body, pitch)
	-- Чистка таблицы от исчезнувших существ.
	if math.random() < 0.02 then
		for m in lastVoice do
			if m.Parent == nil then
				lastVoice[m] = nil
			end
		end
	end
end

return AudioManager
