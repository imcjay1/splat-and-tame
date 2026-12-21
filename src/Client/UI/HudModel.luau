--!strict
-- Small pure models behind the HUD: flock countdown, pen chip, paint meter, coin counter smoothing.

local HudModel = {}

-- Side button order, top to bottom on PC. Rebirth is last: it is the quietest until the player can afford it.
HudModel.sideOrder = { "index", "daily", "shop", "pets", "settings", "rebirth" }

-- Pass 4 HUD slots (design section 10): every side button has an `order`; lower is higher up (first on a row).
-- Feature slots (Quests 10, Pets 20, Skills 30, Index 40, Map 50) come first, then the always-open buttons, with
-- Rebirth last so Layout.sideCell keeps it bottom-right. Third-party slots pick their own order.
HudModel.slotOrder = {
	quests = 10, pets = 20, skills = 30, index = 40, shop = 60, map = 65,
	daily = 70, goals = 75, rebirth = 80, settings = 90, players = 95,
}

-- Pass 7 (docs/ui_brand.md 11), pass 10 (nav10): the FIVE buttons a player opens all session form the main rail (colour, captions,
-- size); Map moved to the utility group with the low-frequency ones: at most five primary buttons, the rest fan out of More. The low-frequency ones plus the touch Players tile form the utility row. Unknown slots: utility.
HudModel.slotGroup = {
	quests = "main", pets = "main", skills = "main", index = "main", shop = "main",
	map = "utility", daily = "utility", goals = "utility", rebirth = "utility", settings = "utility", players = "utility",
} :: { [string]: string }

-- The group of a slot: the design's for known ids, else what the slot asked for, else utility.
function HudModel.groupOf(id: string, asked: string?): string
	local g = HudModel.slotGroup[id]
	if g then
		return g
	end
	return if asked == "main" then "main" else "utility"
end

-- The ui7 icon key of a HUD slot (Icons7.hud maps the ten HUD buttons to themselves).
HudModel.slotIcon = {
	quests = "quests", pets = "pets", skills = "skills", index = "index", map = "map", shop = "shop",
	daily = "daily", goals = "goals", rebirth = "rebirth", settings = "settings",
} :: { [string]: string }

-- Main rail tiles carry a caption; utility tiles are icon-only (brand book 11).
function HudModel.captioned(group: string): boolean
	return group == "main"
end

-- Where the stat tree's XP bar sits in the HUD (pass 4). Desktop: bottom centre. Touch: the bottom band between
-- the side buttons and the fire zone, but never in the left `thumbFraction` of the screen where Roblox's dynamic
-- thumbstick lives. If that band is too narrow (portrait phones) it moves to the top, under the coins block.
-- r: { viewW, viewH, margin = { left, right, bottom }, touch, side = Rect, fireX, coins = Rect }. Pure.
HudModel.XP_H = 34
HudModel.XP_THUMB_FRACTION = 0.4
function HudModel.xpRect(r: any): { x: number, y: number, w: number, h: number }
	local h = HudModel.XP_H
	local W, H, m = r.viewW, r.viewH, r.margin
	if not r.touch then
		local w = math.min(380, W - m.left - m.right)
		return { x = math.floor((W - w) / 2), y = math.floor(H - m.bottom - h), w = math.floor(w), h = h }
	end
	local left = math.max(m.left, W * HudModel.XP_THUMB_FRACTION)
	if r.side then
		left = math.max(left, r.side.x + r.side.w + 8)
	end
	left = math.ceil(left)
	local right = math.floor(math.min(W - m.right, (r.fireX or W * 0.62) - 8))
	local avail = right - left
	if avail >= 150 then
		local w = math.min(300, avail)
		return { x = math.floor(left + (avail - w) / 2), y = math.floor(H - m.bottom - h), w = math.floor(w), h = h }
	end
	local c = r.coins or { x = (W - 220) / 2, y = m.left, w = 220, h = 60 }
	local w = math.min(300, W - m.left - m.right)
	return { x = math.floor((W - w) / 2), y = math.floor(c.y + c.h + 6), w = math.floor(w), h = h }
end

-- Stable sort of registered slots by order; equal orders keep registration order (`seq`). Pure.
function HudModel.sortSlots(entries: { any }): { any }
	local out = table.clone(entries)
	table.sort(out, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.seq < b.seq
	end)
	return out
end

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

-- How hard a discrete gain should hit: "big" from 10 percent of the balance, "huge" from 50 percent.
function HudModel.gainTier(delta: number, prevBalance: number): string
	local ratio = delta / math.max(prevBalance, 1)
	if ratio >= 0.5 then
		return "huge"
	elseif ratio >= 0.1 then
		return "big"
	end
	return "small"
end

-- Passive pen income arrives as many tiny ticks. This gathers them and says when to float a "+N" over the pill:
-- at most once per `interval` seconds, only when at least 1 whole coin has gathered.
export type IncomeFloat = { acc: number, t: number }
function HudModel.newIncomeFloat(): IncomeFloat
	return { acc = 0, t = 0 }
end
function HudModel.stepIncomeFloat(f: IncomeFloat, gained: number, dt: number, interval: number?): number?
	f.acc += math.max(gained, 0)
	f.t += math.max(dt, 0)
	if f.t >= (interval or 3) then
		local whole = math.floor(f.acc + 1e-6)
		if whole >= 1 then
			f.acc, f.t = 0, 0
			return whole
		end
		f.t = interval or 3 -- keep waiting without letting t grow unbounded
	end
	return nil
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
export type PenView = { count: number, cap: number, full: boolean, ratio: number, resting: number }

-- resting: creatures over capacity that earn nothing (RestingModel); 0 when the pen is within capacity.
function HudModel.pen(count: number, cap: number, resting: number?): PenView
	local c = math.max(1, cap)
	return { count = count, cap = cap, full = count >= cap and cap > 0, ratio = math.clamp(count / c, 0, 1), resting = math.max(0, math.floor(resting or 0)) }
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

------------------------------------------------------------------------ coin change classification
-- Tells a discrete jump (tame, daily, sell: roll the counter) from passive income (keep ticking) and from a spend.
-- A gain counts when it is at least 1 percent of the balance (and 1 coin) and clearly more than a frame of income.
export type CoinChange = "gain" | "spend" | "tick" | "none"
function HudModel.classifyCoinChange(prevTarget: number, target: number, dt: number, rate: number): CoinChange
	local delta = target - prevTarget
	if delta < 0 then
		-- onb1: the server correcting the predicted income is not a spend (a red "-1" floated while painting). Anything
		-- under about a second of income is drift; a real price is far above it.
		return if -delta >= 1 and -delta > math.max(rate, 0) * 1.2 then "spend" else "none"
	end
	if delta == 0 then
		return "none"
	end
	if delta >= math.max(1, prevTarget * 0.01) and delta > math.max(rate, 0) * math.max(dt, 0) * 3 + 0.5 then
		return "gain"
	end
	return "tick"
end

-- live1: which CoinReason values may make a coin sound. Only gains the player caused (pick-up, chest, claims, gifts,
-- offline once on rejoin) are on the list; passive income (PenIncome) and sinks are silent by omission.
HudModel.coinSoundReasons = {
	Chest = "coinPickup",
	Offline = "coinBurst",
	DailyGift = "coinBurst",
	IndexReward = "coinBurst",
	StageReward = "coinBurst",
	Quest = "coinBurst",
	Milestone = "coinBurst",
	Gift = "coinBurst",
	Spin = "coinBurst",
	Code = "coinBurst",
	Release = "coinPickup",
} :: { [string]: string }

function HudModel.coinSoundFor(reason: string?): string?
	if type(reason) ~= "string" then
		return nil
	end
	return HudModel.coinSoundReasons[reason]
end

------------------------------------------------------------------------ goal card
-- Icon (Assets key) and accent colour token per goal id: tame green, buy violet, unlock teal, rebirth gold.
HudModel.goalStyles = {
	FirstTame = { icon = "tame", accent = "good" },
	Tame3 = { icon = "tame", accent = "good" },
	CrossBridge = { icon = "island", accent = "buttonAlt" },
	EquipPet = { icon = "pets", accent = "good" },
	BuyUpgrade = { icon = "upgrade", accent = "button" },
	PenSpace = { icon = "pen", accent = "button" },
	TamesFor = { icon = "tame", accent = "good" },
	UpgradeFor = { icon = "upgrade", accent = "button" },
	IndexFor = { icon = "index", accent = "good" },
	LevelFor = { icon = "skillpoint", accent = "good" },
	RebirthFor = { icon = "rebirth", accent = "gold" },
	AllStages = { icon = "map", accent = "gold" },
	SaveFor = { icon = "stat_coins", accent = "buttonAlt" },
	UnlockReady = { icon = "unlock", accent = "buttonAlt" },
	Rebirth = { icon = "rebirth", accent = "gold" },
	-- pass 4 retention layer (Client/Retention)
	Claim = { icon = "goals", accent = "gold" },
	SpendPoints = { icon = "skillpoint", accent = "good" },
	Onboarding = { icon = "star", accent = "good" },
	Explore = { icon = "star", accent = "good" },
} :: { [string]: { icon: string, accent: string } }

function HudModel.goalStyle(id: string): { icon: string, accent: string }
	return HudModel.goalStyles[id] or HudModel.goalStyles.Explore
end

------------------------------------------------------------------------ paint meter
-- Segments = hits to tame (1 to 8). Filled segments for a paint fraction.
function HudModel.segments(hitsToTame: number?): number
	return math.clamp(math.floor(hitsToTame or 1), 1, 8)
end

function HudModel.filledSegments(paint: number, segments: number): number
	return math.clamp(math.floor(math.clamp(paint, 0, 1) * segments + 1e-6), 0, segments)
end

------------------------------------------------------------------------ flock chip
-- Warning colours alternate at 2 Hz: returns 0 or 1.
function HudModel.warningPhase(now: number): number
	return math.floor(now * 4) % 2
end

-- Side button badge state: which button breathes for attention. Daily beats Index; Rebirth has its own gold loop.
-- ready = { daily = boolean, index = number (claimable sets), rebirth = boolean }
function HudModel.attention(ready: { daily: boolean?, index: number?, rebirth: boolean? }): string?
	if ready.daily then
		return "daily"
	elseif (ready.index or 0) > 0 then
		return "index"
	end
	return nil
end

-- Share of the Golden Flock time left (for the draining bar). `total` is the longest time seen this flock.
function HudModel.flockRatio(seconds: number, total: number): number
	if total <= 0 then
		return 0
	end
	return math.clamp(seconds / total, 0, 1)
end

return HudModel
