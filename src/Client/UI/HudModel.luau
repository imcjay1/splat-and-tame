--!strict
-- Small pure models behind the HUD: flock countdown, pen chip, paint meter, coin counter smoothing.

local HudModel = {}

-- Side button order, top to bottom on PC. Rebirth is last: it is the quietest until the player can afford it.
HudModel.sideOrder = { "index", "daily", "shop", "settings", "rebirth" }

------------------------------------------------------------------------ smoothing
-- Exponential approach; snaps when within `snap` so counters land exactly.
function HudModel.approach(current: number, target: number, dt: number, rate: number, snap: number?): number
	local diff = target - current
	if math.abs(diff) <= (snap or 0.5) then
		return target
	end
	return current + diff * (1 - math.exp(-rate * math.max(dt, 0)))
end

export type CoinDisplay = { shown: number, punch: number }

function HudModel.newCoinDisplay(): CoinDisplay
	return { shown = 0, punch = 0 }
end

-- Ticks up smoothly (rate 9), drops quickly on a spend (rate 20). `punch` is 1 right after a jump up of more
-- than 2% so the counter can bounce; it decays by itself.
function HudModel.stepCoins(d: CoinDisplay, target: number, dt: number): number
	local prev = d.shown
	local rate = if target < d.shown then 20 else 9
	d.shown = HudModel.approach(d.shown, target, dt, rate, 0.5)
	if target - prev > math.max(1, prev * 0.02) and d.shown > prev then
		d.punch = 1
	else
		d.punch = math.max(0, d.punch - dt * 5)
	end
	return d.shown
end

------------------------------------------------------------------------ flock
export type FlockView = { mode: string, seconds: number, urgent: boolean }

-- phase: "Idle" | "Warning" | "Active" (Remotes.FlockState). Times are server time.
function HudModel.flock(phase: string?, phaseEndsAt: number, nextFlockAt: number, serverNow: number): FlockView
	if phase == nil then
		return { mode = "Unknown", seconds = 0, urgent = false }
	end
	if phase == "Warning" then
		local s = math.max(0, math.ceil(phaseEndsAt - serverNow))
		return { mode = "Warning", seconds = s, urgent = true }
	elseif phase == "Active" then
		local s = math.max(0, math.ceil(phaseEndsAt - serverNow))
		return { mode = "Active", seconds = s, urgent = s <= 10 }
	end
	local s = math.max(0, math.ceil(nextFlockAt - serverNow))
	if nextFlockAt <= 0 or s <= 0 then
		return { mode = "Unknown", seconds = 0, urgent = false }
	end
	return { mode = "Idle", seconds = s, urgent = false }
end

------------------------------------------------------------------------ pen chip
export type PenView = { count: number, cap: number, full: boolean, ratio: number }

function HudModel.pen(count: number, cap: number): PenView
	local c = math.max(1, cap)
	return { count = count, cap = cap, full = count >= cap and cap > 0, ratio = math.clamp(count / c, 0, 1) }
end

------------------------------------------------------------------------ paint meter
-- Shows while aimed at a creature, lingers briefly after losing aim, fill eases toward the Paint attribute.
export type Meter = { visible: boolean, fill: number, linger: number, hold: number }

local LINGER = 0.6

function HudModel.newMeter(): Meter
	return { visible = false, fill = 0, linger = 0, hold = 0 }
end

-- paint: the aimed creature's Paint attribute (0..1), or nil when nothing is aimed at.
function HudModel.stepMeter(m: Meter, paint: number?, dt: number): Meter
	if paint ~= nil then
		local target = math.clamp(paint, 0, 1)
		if not m.visible then
			m.fill = target -- a fresh target starts at its real paint, no sweep from the last one
		end
		m.visible = true
		m.linger = LINGER
		m.fill = HudModel.approach(m.fill, target, dt, 16, 0.002)
	else
		m.linger -= dt
		if m.linger <= 0 then
			m.visible = false
			m.fill = 0
		end
	end
	return m
end

return HudModel
