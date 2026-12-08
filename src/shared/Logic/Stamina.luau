--!strict
--[[
	Чистая логика выносливости (без Roblox API) — используется MovementController, тестируется в Specs.
	После полного истощения бег заблокирован, пока выносливость не восстановится до RESUME_FRACTION.
]]

export type State = { value: number, cooldown: number, exhausted: boolean }
export type Params = { max: number, drain: number, regen: number, regenDelay: number, resumeFraction: number }

local Stamina = {}

function Stamina.new(max: number): State
	return { value = max, cooldown = 0, exhausted = false }
end

-- Возвращает true, если в этом кадре игрок бежит.
function Stamina.step(state: State, dt: number, wantsSprint: boolean, moving: boolean, params: Params): boolean
	if state.exhausted and state.value >= params.max * params.resumeFraction then
		state.exhausted = false
	end

	if wantsSprint and moving and not state.exhausted and state.value > 0 then
		state.value = math.max(0, state.value - params.drain * dt)
		state.cooldown = params.regenDelay
		if state.value == 0 then
			state.exhausted = true
		end
		return true
	end

	if state.cooldown > 0 then
		state.cooldown = math.max(0, state.cooldown - dt)
	else
		state.value = math.min(params.max, state.value + params.regen * dt)
	end
	return false
end

return Stamina
