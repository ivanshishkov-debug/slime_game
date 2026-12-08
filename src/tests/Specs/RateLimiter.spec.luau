--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimiter = require(ReplicatedStorage.Shared.Util.RateLimiter)

return function(t)
	local now = 0
	local limiter = RateLimiter.new(2, 2, function()
		return now
	end)

	t.check("burst allows 2", limiter:allow("p1") and limiter:allow("p1"))
	t.check("3rd denied", not limiter:allow("p1"))
	t.check("keys independent", limiter:allow("p2"))

	now = 0.5 -- +1 токен
	t.check("refill after 0.5s", limiter:allow("p1"))
	t.check("denied again", not limiter:allow("p1"))

	now = 100
	t.check("refill capped at burst", limiter:allow("p1") and limiter:allow("p1") and not limiter:allow("p1"))

	limiter:remove("p1")
	t.check("remove resets bucket", limiter:allow("p1"))
end
