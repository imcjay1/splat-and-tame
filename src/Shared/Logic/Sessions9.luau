--!strict
-- Pass 9 session retention maths (Retention role): playtime gifts, the daily spin, server events and the
-- "come back" line. Pure: no requires, no Roblox globals; times are passed in (seconds). Lune-tested in
-- tests/retention_sessions9.spec.luau. Config is Config.Sessions.

local Sessions9 = {}

local DAY = 86400

------------------------------------------------------------------------ playtime gifts
export type GiftView = { index: number, id: string, readyAt: number, ready: boolean, claimed: boolean, remaining: number }

-- Every gift's state for a session that started at `startedAt` (server seconds). `claimed` maps gift id -> true.
function Sessions9.gifts(cfg: any, startedAt: number, now: number, claimed: { [string]: boolean }): { GiftView }
	local out: { GiftView } = {}
	for i, g in cfg.gifts do
		local readyAt = startedAt + g.minute * 60
		table.insert(out, {
			index = i, id = g.id, readyAt = readyAt, ready = now >= readyAt, claimed = claimed[g.id] == true,
			remaining = math.max(0, readyAt - now),
		})
	end
	return out
end

-- The gifts due now (ready and not yet paid). Gifts pay themselves (design review 3.2), so the server pays these.
function Sessions9.due(cfg: any, startedAt: number, now: number, claimed: { [string]: boolean }): { GiftView }
	local out: { GiftView } = {}
	for _, v in Sessions9.gifts(cfg, startedAt, now, claimed) do
		if v.ready and not v.claimed then
			table.insert(out, v)
		end
	end
	return out
end

-- Ready and unpaid, and the next one still counting down (nil when every gift is due or paid).
function Sessions9.giftSummary(cfg: any, startedAt: number, now: number, claimed: { [string]: boolean }): (number, GiftView?)
	local ready, nextUp = 0, nil
	for _, v in Sessions9.gifts(cfg, startedAt, now, claimed) do
		if v.ready and not v.claimed then
			ready += 1
		elseif not v.ready and nextUp == nil then
			nextUp = v
		end
	end
	return ready, nextUp
end

-- Share of the way from the previous gift (or the session start) to `nextUp`, 0..1, for the countdown ring.
function Sessions9.ringFraction(cfg: any, startedAt: number, now: number, nextUp: GiftView?): number
	if not nextUp then
		return 1
	end
	local prevAt = startedAt
	local g = cfg.gifts[nextUp.index - 1]
	if g then
		prevAt = startedAt + g.minute * 60
	end
	local span = math.max(1, nextUp.readyAt - prevAt)
	return math.clamp((now - prevAt) / span, 0, 1)
end

------------------------------------------------------------------------ rewards
-- A reward bundle for Data's grantReward, with coins worked out from the next gate's coins.
function Sessions9.bundle(reward: any, gateCoins: number): { coins: number?, luckMinutes: number?, points: number?, pod: string? }
	local out: any = {}
	if type(reward.gateFraction) == "number" and reward.gateFraction > 0 then
		out.coins = math.max(1, math.floor(gateCoins * reward.gateFraction))
	end
	if type(reward.luckMinutes) == "number" and reward.luckMinutes > 0 then
		out.luckMinutes = reward.luckMinutes
	end
	if type(reward.points) == "number" and reward.points >= 1 then
		out.points = math.floor(reward.points)
	end
	if type(reward.pod) == "string" then
		out.pod = reward.pod
	end
	return out
end

------------------------------------------------------------------------ daily spin
export type SpinState = { lastFreeDay: number, extra: number, total: number }

function Sessions9.dayOf(t: number): number
	return math.floor(t / DAY)
end

-- Whether a spin is available now, and which kind it would use ("Free" first, then "Extra").
function Sessions9.spinAvailable(st: SpinState, now: number): (boolean, string?)
	if st.lastFreeDay < Sessions9.dayOf(now) then
		return true, "Free"
	end
	if st.extra > 0 then
		return true, "Extra"
	end
	return false, nil
end

-- Uses one spin (mutates `st`); false when none is available. Returns the kind used.
function Sessions9.useSpin(st: SpinState, now: number): (boolean, string?)
	local ok, kind = Sessions9.spinAvailable(st, now)
	if not ok then
		return false, nil
	end
	if kind == "Free" then
		st.lastFreeDay = Sessions9.dayOf(now)
	else
		st.extra -= 1
	end
	st.total += 1
	return true, kind
end

-- Adds banked extra spins, never past `max`. Returns how many were really added.
function Sessions9.addSpins(st: SpinState, n: number, max: number): number
	local before = st.extra
	st.extra = math.clamp(st.extra + math.max(0, math.floor(n)), 0, max)
	return st.extra - before
end

-- Seconds until the next free spin (0 when one is ready).
function Sessions9.nextFreeIn(st: SpinState, now: number): number
	if st.lastFreeDay < Sessions9.dayOf(now) then
		return 0
	end
	return (Sessions9.dayOf(now) + 1) * DAY - now
end

-- The segment a roll in [0, 1) lands on (weights need not sum to 100).
function Sessions9.pickSegment(segments: { any }, roll: number): number
	local total = 0
	for _, s in segments do
		total += s.weight
	end
	local acc = 0
	local x = math.clamp(roll, 0, 0.999999999) * total
	for i, s in segments do
		acc += s.weight
		if x < acc then
			return i
		end
	end
	return #segments
end

-- Each segment's chance in percent, rounded to one decimal, for the odds list in the panel.
function Sessions9.oddsPercent(segments: { any }): { number }
	local total = 0
	for _, s in segments do
		total += s.weight
	end
	local out: { number } = {}
	for i, s in segments do
		out[i] = math.floor(s.weight / math.max(total, 1) * 1000 + 0.5) / 10
	end
	return out
end

------------------------------------------------------------------------ shown = paid (display9)
-- Coins of the next gate for a player whose highest stage is `highest`: the gate every goal reward is priced on
-- (gifts, the spin, milestones, weekly, rush). stagesByOrder: Stage.order -> stage. The server pays with it and the
-- client shows it, so the two can never disagree. A stage with no coin gate prices at 100.
function Sessions9.gateCoins(stagesByOrder: { [number]: any }, lastOrder: number, highest: number): number
	local order = math.min(math.max(1, math.floor(tonumber(highest) or 1)) + 1, lastOrder)
	local st = stagesByOrder[order]
	if not st then
		return 100
	end
	for _, g in st.gate or {} do
		if g.kind == "Coins" and type(g.amount) == "number" and g.amount > 0 then
			return g.amount
		end
	end
	return 100
end

-- The coins a gift or wheel slice pays (nil when it pays none): the bundle's coins at `gateCoins`, then the session
-- share past Candy_10 (EconBudget.sessionShare, applied by Data's grantBundle for the Gift and Spin reasons).
function Sessions9.paidCoins(reward: any, gateCoins: number, share: number): number?
	local b = Sessions9.bundle(reward, gateCoins)
	if b.coins == nil then
		return nil
	end
	return math.max(1, math.floor(math.floor(b.coins) * share))
end

-- What a gift or wheel slice pays a player whose highest stage is `highest`, as the panel shows it: the bundle at
-- gateCoins with the coins after the session share, plus the extra spins that still fit the bank (spinRoom =
-- maxExtra - banked; a full bank takes none, as addSpins does). share = EconBudget.sessionShare(...).
function Sessions9.preview(reward: any, stagesByOrder: { [number]: any }, lastOrder: number, highest: number, share: number, spinRoom: number?): any
	local gate = Sessions9.gateCoins(stagesByOrder, lastOrder, highest)
	local b: any = Sessions9.bundle(reward, gate)
	b.coins = Sessions9.paidCoins(reward, gate, share)
	if type(reward.spins) == "number" and reward.spins > 0 then
		local n = math.min(math.floor(reward.spins), math.max(0, math.floor(spinRoom or math.huge)))
		b.spins = if n > 0 then n else nil
	end
	return b
end

-- Wheel angle (degrees, clockwise) that puts segment `i` of `n` under the pointer at the top, after `turns` full
-- turns from `from`. Segment i's centre sits at (i - 0.5) * 360 / n on the unturned wheel.
function Sessions9.landingRotation(from: number, i: number, n: number, turns: number): number
	local seg = 360 / n
	local centre = (i - 0.5) * seg
	local target = -centre -- turning the wheel by -centre brings that centre to 0 (the top)
	local base = from + turns * 360
	-- the smallest landing at or past `base` that matches the target modulo 360 (always spinning forward)
	local k = math.ceil((base - target) / 360)
	return target + k * 360
end

-- Which segment sits under the pointer at wheel rotation `rot` (for the ticks while it turns).
function Sessions9.segmentAt(rot: number, n: number): number
	local seg = 360 / n
	local a = (-rot) % 360
	return math.floor(a / seg) % n + 1
end

------------------------------------------------------------------------ server events
export type EventWindow = { id: string, startsAt: number, endsAt: number }

local function defOf(cfg: any, id: string): any
	for _, d in cfg.events.defs do
		if d.id == id then
			return d
		end
	end
	return nil
end
Sessions9.eventDef = defOf

-- The global (UTC-scheduled) event running at unix time `t`, or nil. Every server computes the same answer.
function Sessions9.globalAt(cfg: any, t: number): EventWindow?
	local hour = math.floor(t / 3600)
	for _, g in cfg.events.global do
		local d = defOf(cfg, g.id)
		if d then
			-- this hour's slot and the previous hour's (an event may run over the hour)
			for _, h in { hour, hour - 1 } do
				if (h - g.hourOffset) % g.everyHours == 0 then
					local s = h * 3600 + g.startMinute * 60
					local e = s + d.minutes * 60
					if t >= s and t < e then
						return { id = g.id, startsAt = s, endsAt = e }
					end
				end
			end
		end
	end
	return nil
end

-- The next global event starting after `t` (searches 48 hours ahead).
function Sessions9.nextGlobal(cfg: any, t: number): EventWindow?
	local best: EventWindow? = nil
	local hour = math.floor(t / 3600)
	for h = hour, hour + 48 do
		for _, g in cfg.events.global do
			local d = defOf(cfg, g.id)
			if d and (h - g.hourOffset) % g.everyHours == 0 then
				local s = h * 3600 + g.startMinute * 60
				if s > t and (best == nil or s < (best :: EventWindow).startsAt) then
					best = { id = g.id, startsAt = s, endsAt = s + d.minutes * 60 }
				end
			end
		end
		if best then
			return best
		end
	end
	return best
end

-- A mini event this server may start at `t`: picks one (roll in [0, 1)) when nothing global runs now or within
-- its length plus clearMinutes. nil when the global schedule is in the way.
function Sessions9.miniAt(cfg: any, t: number, roll: number): EventWindow?
	local mini = cfg.events.mini
	local ids = mini.ids
	if #ids == 0 then
		return nil
	end
	local id = ids[math.clamp(math.floor(roll * #ids) + 1, 1, #ids)]
	local d = defOf(cfg, id)
	if not d then
		return nil
	end
	local e = t + d.minutes * 60
	if Sessions9.globalAt(cfg, t) then
		return nil
	end
	local nextG = Sessions9.nextGlobal(cfg, t)
	if nextG and nextG.startsAt < e + mini.clearMinutes * 60 then
		return nil
	end
	return { id = id, startsAt = t, endsAt = e }
end

-- Seconds until the next mini-event roll, from a roll in [0, 1).
function Sessions9.miniGap(cfg: any, roll: number): number
	local m = cfg.events.mini
	return math.floor((m.minGapMinutes + (m.maxGapMinutes - m.minGapMinutes) * math.clamp(roll, 0, 1)) * 60)
end

-- Luck and coin multipliers for the events running (they multiply).
function Sessions9.effects(cfg: any, ids: { string }): (number, number)
	local luck, coins = 1, 1
	for _, id in ids do
		local d = defOf(cfg, id)
		if d then
			luck *= d.luck
			coins *= d.coins
		end
	end
	return luck, coins
end

------------------------------------------------------------------------ come back
export type ComeBack = { spinIn: number, nextEvent: EventWindow?, giftsReset: boolean }

-- The soonest of two windows (either may be nil).
function Sessions9.sooner(a: EventWindow?, b: EventWindow?): EventWindow?
	if a == nil then
		return b
	end
	if b == nil then
		return a
	end
	return if (a :: EventWindow).startsAt <= (b :: EventWindow).startsAt then a else b
end

-- What waits for a returning player: seconds until the free spin (0 = ready), the next global event, and that the
-- playtime gifts start again on the next visit.
function Sessions9.comeBack(cfg: any, st: SpinState, now: number): ComeBack
	return { spinIn = Sessions9.nextFreeIn(st, now), nextEvent = Sessions9.nextGlobal(cfg, now), giftsReset = true }
end

------------------------------------------------------------------------ the HUD's event line
export type ChipView = { mode: string, id: string?, seconds: number }

-- What the HUD's event line says (design review 3.3): an event running counts down ("Active"); otherwise the next
-- event, server event or Golden Flock (flockAt), counts down once it is `soonSeconds` away ("Soon"); else "None".
-- cur: the running event id or nil, curEndsAt its end; nextId/nextAt the next server event (nil when unknown).
function Sessions9.chipView(now: number, cur: string?, curEndsAt: number, nextId: string?, nextAt: number?, flockAt: number?, soonSeconds: number): ChipView
	if cur and cur ~= "" and curEndsAt > now then
		return { mode = "Active", id = cur, seconds = curEndsAt - now }
	end
	local id, at = nil, math.huge
	if nextId and nextId ~= "" and nextAt and nextAt > now then
		id, at = nextId, nextAt
	end
	if flockAt and flockAt > now and flockAt < at then
		id, at = "GoldenFlock", flockAt
	end
	if id and at - now <= soonSeconds then
		return { mode = "Soon", id = id, seconds = at - now }
	end
	return { mode = "None", id = nil, seconds = 0 }
end

-- Compact phones show the event line only for a few seconds at these moments (coverage): when the countdown first
-- appears, at the last minute, and when an event starts. Returns a key per moment (nil = no pulse now), so the
-- caller pulses each one once.
function Sessions9.chipPulseKey(v: ChipView, soonSeconds: number): string?
	if v.mode == "Active" then
		return "start:" .. tostring(v.id)
	elseif v.mode == "Soon" then
		if v.seconds <= 60 then
			return "minute:" .. tostring(v.id)
		end
		if v.seconds <= soonSeconds then
			return "soon:" .. tostring(v.id)
		end
	end
	return nil
end

return Sessions9
