--!strict
-- Token-bucket rate limiter, one bucket per (player, remote). Pure: pass the clock in.

local RateLimit = {}
RateLimit.__index = RateLimit

export type Bucket = { tokens: number, last: number }
export type Limiter = typeof(setmetatable(
	{} :: { perSecond: number, burst: number, buckets: { [any]: Bucket } },
	RateLimit
))

function RateLimit.new(perSecond: number, burst: number): Limiter
	assert(perSecond > 0 and burst >= 1, "RateLimit: perSecond > 0 and burst >= 1")
	return setmetatable({ perSecond = perSecond, burst = burst, buckets = {} }, RateLimit)
end

-- Returns true if the call is allowed (and spends a token).
function RateLimit.take(self: Limiter, key: any, now: number): boolean
	local b = self.buckets[key]
	if not b then
		b = { tokens = self.burst, last = now }
		self.buckets[key] = b
	end
	local elapsed = math.max(0, now - b.last)
	b.tokens = math.min(self.burst, b.tokens + elapsed * self.perSecond)
	b.last = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

function RateLimit.forget(self: Limiter, key: any)
	self.buckets[key] = nil
end

return RateLimit
