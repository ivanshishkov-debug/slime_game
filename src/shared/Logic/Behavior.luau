--!strict
--[[
	Behavior — реакция дикого Меллоу на ближайшего игрока (чистая логика, без Roblox API).
	Поле вида `wild` (Config/Species):
	  flee      — радиус, ближе которого существо убегает (пугливые);
	  fleeSpeed — множитель скорости прыжка при бегстве;
	  curious   — радиус, в котором существо само подходит к игроку (любопытные), но не ближе CURIOUS_STOP.
	Пугливые редкие варианты (shimmer, swift, rainbow — Config/Variants) всегда убегают: радиус не меньше SHIMMER_FLEE.
	Голодное существо с найденной едой игрока не замечает — это проверяет AI до вызова react (приманка едой).
]]

local Types = require(script.Parent.Parent.Types)
local Variants = require(script.Parent.Parent.Config.Variants)

local Behavior = {}

Behavior.CURIOUS_STOP = 7
Behavior.SHIMMER_FLEE = 22
Behavior.SHIMMER_SPEED = 1.7

export type Reaction = "flee" | "approach"

function Behavior.react(species: Types.SpeciesDef, variant: string?, distance: number): (Reaction?, number)
	local wild = species.wild
	local flee = if wild and wild.flee then wild.flee else 0
	local fleeSpeed = if wild and wild.fleeSpeed then wild.fleeSpeed else 1.3
	local def = Variants.get(variant)
	local skittish = def ~= nil and def.skittish
	if skittish then
		flee = math.max(flee, Behavior.SHIMMER_FLEE)
		fleeSpeed = math.max(fleeSpeed, Behavior.SHIMMER_SPEED)
	end
	if distance < flee then
		return "flee", fleeSpeed
	end
	local curious = if wild and wild.curious then wild.curious else 0
	if not skittish and distance < curious and distance > Behavior.CURIOUS_STOP then
		return "approach", 0.6
	end
	return nil, 1
end

-- Направление бегства: от игрока, с небольшим разбросом (угол в радианах), только по горизонтали.
function Behavior.fleeDirection(from: Vector3, threat: Vector3, jitter: number): Vector3
	local away = Vector3.new(from.X - threat.X, 0, from.Z - threat.Z)
	if away.Magnitude < 1e-3 then
		away = Vector3.xAxis
	end
	return CFrame.Angles(0, jitter, 0):VectorToWorldSpace(away.Unit)
end

return Behavior
