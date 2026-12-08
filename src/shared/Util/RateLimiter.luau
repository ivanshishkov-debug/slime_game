--!strict
--[[
	RateLimiter — token bucket на ключ (обычно Player).
	ratePerSecond — пополнение; burst — максимум токенов (по умолчанию = ratePerSecond).
	Вызывайте :remove(key) на PlayerRemoving; ключи также слабые (__mode = "k").
]]

export type RateLimiter = {
	allow: (self: RateLimiter, key: any) -> boolean,
	remove: (self: RateLimiter, key: any) -> (),
}

type Bucket = { tokens: number, last: number }

local RateLimiter = {}

function RateLimiter.new(ratePerSecond: number, burst: number?, clock: (() -> number)?): RateLimiter
	assert(ratePerSecond > 0, "ratePerSecond must be > 0")
	local capacity = burst or ratePerSecond
	local now = clock or os.clock
	local buckets: { [any]: Bucket } = setmetatable({}, { __mode = "k" }) :: any

	local limiter = {}

	function limiter.allow(_self: RateLimiter, key: any): boolean
		local t = now()
		local bucket = buckets[key]
		if bucket == nil then
			bucket = { tokens = capacity, last = t }
			buckets[key] = bucket
		else
			bucket.tokens = math.min(capacity, bucket.tokens + (t - bucket.last) * ratePerSecond)
			bucket.last = t
		end
		if bucket.tokens >= 1 then
			bucket.tokens -= 1
			return true
		end
		return false
	end

	function limiter.remove(_self: RateLimiter, key: any)
		buckets[key] = nil
	end

	return (limiter :: any) :: RateLimiter
end

return RateLimiter
