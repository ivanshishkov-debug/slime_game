--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Stamina = require(ReplicatedStorage.Shared.Logic.Stamina)

return function(t)
	local params = { max = 100, drain = 20, regen = 15, regenDelay = 1, resumeFraction = 0.25 }
	local s = Stamina.new(100)

	t.check("sprints when moving", Stamina.step(s, 1, true, true, params) and s.value == 80)
	t.check("no sprint when standing", not Stamina.step(s, 1, true, false, params))
	t.check("regen waits for delay", s.value == 80 and s.cooldown == 0)
	Stamina.step(s, 1, false, true, params)
	t.check("regen after delay", s.value == 95, tostring(s.value))

	for _ = 1, 5 do -- 95 → 0
		Stamina.step(s, 1, true, true, params)
	end
	t.check("exhausted at zero", s.value == 0 and s.exhausted)
	t.check("cannot sprint while exhausted", not Stamina.step(s, 1, true, true, params))
	Stamina.step(s, 1, false, false, params) -- регенерация +15
	t.check("still exhausted below resume fraction", s.exhausted and not Stamina.step(s, 0, true, true, params))
	Stamina.step(s, 1, false, false, params) -- 30 ≥ 25
	t.check("resumes after fraction", Stamina.step(s, 0.1, true, true, params) and not s.exhausted)
	for _ = 1, 20 do
		Stamina.step(s, 1, false, false, params)
	end
	t.check("regen capped at max", s.value == 100)
end
