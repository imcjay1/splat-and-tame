--!strict
-- Pure analytics rules: economy batching, funnel once-only gate, client-event rate limits and
-- custom-field shaping. No requires and no Roblox globals, so Lune tests load it by path.
-- Config (batchedSources, batchSeconds, funnel names) is passed in by the runtime wrapper.

local AnalyticsLogic = {}

export type EconEvent = { reason: string, amount: number, balance: number, flow: "Source" | "Sink" }

------------------------------------------------------------------------ economy batching
-- Source reasons listed in batchedSources are summed and released at most once per batchSeconds per
-- (player, reason). Everything else (sinks, one-off sources) is released immediately.
export type Batcher = {
	batched: { [string]: boolean },
	batchSeconds: number,
	pending: { [any]: { [string]: { sum: number, balance: number, since: number } } },
}

function AnalyticsLogic.newBatcher(batchedSources: { [string]: boolean }, batchSeconds: number): Batcher
	return { batched = batchedSources, batchSeconds = batchSeconds, pending = {} }
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function release(b: Batcher, key: any, reason: string, out: { EconEvent })
	local byReason = b.pending[key]
	local slot = byReason and byReason[reason]
	if byReason and slot then
		if slot.sum > 0 then
			table.insert(out, { reason = reason, amount = slot.sum, balance = slot.balance, flow = "Source" })
		end
		byReason[reason] = nil
		if next(byReason) == nil then
			b.pending[key] = nil
		end
	end
end

-- Returns the events that should be logged now (possibly none).
function AnalyticsLogic.add(b: Batcher, key: any, reason: string, delta: number, balance: number, now: number): { EconEvent }
	local out: { EconEvent } = {}
	if not finite(delta) or not finite(balance) or delta == 0 then
		return out
	end
	if delta > 0 and b.batched[reason] == true then
		local byReason = b.pending[key]
		if not byReason then
			byReason = {}
			b.pending[key] = byReason
		end
		local slot = byReason[reason]
		if not slot then
			slot = { sum = 0, balance = balance, since = now }
			byReason[reason] = slot
		end
		slot.sum += delta
		slot.balance = balance
		if now - slot.since >= b.batchSeconds then
			release(b, key, reason, out)
		end
		return out
	end
	table.insert(out, {
		reason = reason,
		amount = math.abs(delta),
		balance = balance,
		flow = if delta > 0 then "Source" else "Sink",
	})
	return out
end

-- Releases every batch whose window has elapsed. Returns { { key, event } }.
function AnalyticsLogic.due(b: Batcher, now: number): { { key: any, event: EconEvent } }
	local out: { { key: any, event: EconEvent } } = {}
	for key, byReason in b.pending do
		for reason, slot in byReason do
			if now - slot.since >= b.batchSeconds then
				local tmp: { EconEvent } = {}
				release(b, key, reason, tmp)
				for _, e in tmp do
					table.insert(out, { key = key, event = e })
				end
			end
		end
	end
	return out
end

-- Releases everything held for one player (on leave) regardless of the window.
function AnalyticsLogic.flush(b: Batcher, key: any): { EconEvent }
	local out: { EconEvent } = {}
	local byReason = b.pending[key]
	if byReason then
		local reasons = {}
		for reason in byReason do
			table.insert(reasons, reason)
		end
		for _, reason in reasons do
			release(b, key, reason, out)
		end
	end
	return out
end

function AnalyticsLogic.flushAll(b: Batcher): { { key: any, event: EconEvent } }
	local out: { { key: any, event: EconEvent } } = {}
	local keys = {}
	for key in b.pending do
		table.insert(keys, key)
	end
	for _, key in keys do
		for _, e in AnalyticsLogic.flush(b, key) do
			table.insert(out, { key = key, event = e })
		end
	end
	return out
end

------------------------------------------------------------------------ funnel gate
-- Each step is logged once per player per server session. Persistent once-ever is DataService's job
-- (funnelStep); this is the second guard so a repeated call can never double count.
export type FunnelGate = { seen: { [any]: { [number]: boolean } } }

function AnalyticsLogic.newFunnelGate(): FunnelGate
	return { seen = {} }
end

-- true the first time (key, step) is passed in.
function AnalyticsLogic.firstTime(g: FunnelGate, key: any, step: number): boolean
	local s = g.seen[key]
	if not s then
		s = {}
		g.seen[key] = s
	end
	if s[step] then
		return false
	end
	s[step] = true
	return true
end

function AnalyticsLogic.forgetFunnel(g: FunnelGate, key: any)
	g.seen[key] = nil
end

------------------------------------------------------------------------ rate limit
-- Token bucket per key. Used per (player, event name) and per player overall for ClientEvent, on top
-- of the per-remote limit Net already applies.
export type Limiter = { perSecond: number, burst: number, buckets: { [any]: { tokens: number, last: number } } }

function AnalyticsLogic.newLimiter(perSecond: number, burst: number): Limiter
	return { perSecond = perSecond, burst = burst, buckets = {} }
end

function AnalyticsLogic.take(l: Limiter, key: any, now: number): boolean
	local b = l.buckets[key]
	if not b then
		b = { tokens = l.burst, last = now }
		l.buckets[key] = b
	end
	b.tokens = math.min(l.burst, b.tokens + math.max(0, now - b.last) * l.perSecond)
	b.last = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

function AnalyticsLogic.forgetLimiter(l: Limiter, key: any)
	l.buckets[key] = nil
end

------------------------------------------------------------------------ custom fields
AnalyticsLogic.STAGE3_ORDER = 3 -- Meadow_03 opening is funnel step Stage3Unlocked
AnalyticsLogic.MAX_FIELDS = 3
AnalyticsLogic.MAX_FIELD_LENGTH = 32

-- At most 3 string fields, each trimmed to 32 characters. nil entries become "".
function AnalyticsLogic.shapeFields(fields: { any }?): { string }
	local out: { string } = {}
	if fields then
		for i = 1, math.min(#fields, AnalyticsLogic.MAX_FIELDS) do
			local f = fields[i]
			out[i] = string.sub(if f == nil then "" else tostring(f), 1, AnalyticsLogic.MAX_FIELD_LENGTH)
		end
	end
	return out
end

-- Numeric value safe to send; nil when not a finite number.
function AnalyticsLogic.cleanValue(v: any): number?
	if finite(v) then
		return v :: number
	end
	return nil
end

------------------------------------------------------------------------ retention funnel (12 Dec)
-- Island 2 to 4 reached = the first stage of Candy, Crystal and Storm opening. Names are Analytics.Funnel entries.
AnalyticsLogic.ISLAND_FUNNEL = { Candy = "Island2Reached", Crystal = "Island3Reached", Storm = "Island4Reached" } :: { [string]: string }
-- The player attribute World/Glider sets when a glide starts (Glider.Attributes.Start). A change to a value
-- (not nil) is a flight; clearing it at the end is not.
AnalyticsLogic.GLIDE_ATTRIBUTE = "GlideStart"

-- Whether a funnel step is the once-ever kind that is tracked in PlayerData.firsts.
function AnalyticsLogic.isFirstsStep(step: { [string]: any }?): boolean
	return step ~= nil and step.once == "firsts"
end

-- "<n>m": the label of a session bucket (minutes). A session below the first bucket is "0m".
function AnalyticsLogic.bucketLabel(bucket: number): string
	return string.format("%dm", math.max(0, math.floor(bucket)))
end

-- The highest bucket a session of `minutes` has passed (0 when none).
function AnalyticsLogic.bucketFor(minutes: number, buckets: { number }): number
	local out = 0
	for _, b in buckets do
		if minutes >= b then
			out = b
		end
	end
	return out
end

-- Buckets newly passed since `lastBucket` (the highest already logged, 0 = none), in order. A long gap between
-- checks (a hitch, a throttled server) logs every bucket it crossed, each exactly once.
function AnalyticsLogic.newBuckets(minutes: number, lastBucket: number, buckets: { number }): { number }
	local out: { number } = {}
	for _, b in buckets do
		if b > lastBucket and minutes >= b then
			table.insert(out, b)
		end
	end
	return out
end

function AnalyticsLogic.minutes(seconds: number): number
	return math.floor(math.max(0, seconds) / 6 + 0.5) / 10 -- one decimal
end

function AnalyticsLogic.hoursAway(seconds: number): string
	return string.format("%.1f", math.max(0, seconds) / 3600)
end

return AnalyticsLogic
