--!strict
-- The egg hatch (pass 9): every number the hatch shows or waits for. Pure: rarities, results and sizes come in, so
-- Lune tests it (tests/ui9_hatch.spec.luau). Hatch.luau only drives instances from these plans.
--
--   plan(result, opts)        one pod's beats: drop in with a bounce, wobble with rising strength, crack in stages,
--                             (Legendary+, Shiny or Gold: a slow-motion pause with rays), burst, reveal. Tinted by
--                             rarity (beam, confetti, shake, flash, sound cues). Common about 1.2 s (design review R9:
--                             1 to 1.5 s, so a ten-pod open is not a chore), Legendary about 3.7 s.
--   group(results, opts)      up to three pods side by side, best last, staggered so they burst one after another.
--   split(results, minRank)   "Open all": what gets the full reveal (Epic and better) and what is only counted.
--   batches(list, size)       reveals three at a time.
--   auto*                     Auto open: keeps opening while affordable, stops on Legendary+ or a new species.
--   stage(...)                where the pods, reveal cards and the bottom bar go on screen (drawn-edge gaps).
--   dropRows / oddsText / oddsLayout   the pod's drop table card on the shelf.
--
-- The same presentation serves an instant open (the shop) and a nested open (R9 Paint Nest): opts.nest makes it
-- one step bigger, keeping the result's own rarity colours.

local HatchModel = {}

export type Result = {
	uid: string, creatureId: string, rarity: string, finish: string?, isNewToIndex: boolean?, penFull: boolean?,
	incomePerSecond: number?,
	exclusive: any?, -- a store animal's own name, colour and model (Hatch.playExclusive); nil for everything hatched
}
export type Cue = { t: number, key: string, fallback: string, volume: number }
export type Plan = {
	rarity: string,
	rank: number, -- the result's rarity rank (1 Common .. 7 Secret)
	step: number, -- presentation size 1..7: rank, +1 for a nested open; 5+ is the big reveal
	extra: boolean, -- the extra beat: Legendary+, Shiny, Gold or better
	rays: boolean,
	newSpecies: boolean, -- the "NEW!" stamp
	variant: boolean, -- Shiny, Gold or better
	drop: number, -- seconds: the pod lands (bounce included)
	wobbleEnd: number,
	cracks: { number }, -- crack stages
	pauseStart: number, pauseEnd: number, -- the slow-motion beat (equal when there is none)
	burst: number,
	total: number, -- the reveal has had its read time; the hatch may end
	wobbleMax: number, -- degrees at the end of the wobble
	confetti: number,
	shake: number, -- px; 0 in reduced motion
	flash: number, -- peak flash opacity (0..1)
	cues: { Cue },
	tier: string, -- 16 Dec: the animation tier by rarity (HatchModel.TIERS): Common, Uncommon, Rare, Epic, Legendary
	fx: Tier,
	sparkle: boolean, -- Shiny or Gold: the extra sparkle pass after the reveal
	-- 23 Dec, the opening act (opts.suspense; empty without it): who could be inside, then how rare it is, a rung at a time
	gatherAt: number, gatherEnd: number, -- the pod's animals circle it as dark shapes and are drawn in
	climb: { Rung },
}
export type Rung = { t: number, rank: number } -- from t the egg glows in this rank's colour, up to its own
-- 16 Dec altar rework: what each rarity tier adds on top of the shared drop / wobble / crack / burst.
--   Common     a quick crack, a pop and confetti
--   Uncommon   a stronger shake and a burst in its colour
--   Rare       a longer build-up, cracks glowing in the rarity colour, a light beam, a burst and a sting
--   Epic       the screen darkens, the pod rises, beams spin, a big burst and a camera punch
--   Legendary  (and Mythic, Secret) gold rays, slow motion, a rarity banner (the server-wide feed line is the
--              server's TameAnnounce)
export type Tier = {
	id: string,
	buildUp: number, -- seconds of build-up before the burst (the pause; Legendary keeps its own longer one)
	wobble: number, -- wobble strength multiplier
	shake: number, -- px floor for the burst shake
	glowCracks: boolean,
	beam: boolean, -- the light beam during the build-up
	darken: number, -- extra scrim opacity during the build-up (0 = none)
	rise: number, -- how far the pod rises during the build-up (share of its size)
	spin: boolean, -- spinning beams behind the pod
	punch: number, -- camera punch at the burst (scale overshoot, 0 = none)
	banner: boolean, -- the big rarity banner across the screen
	gold: boolean, -- gold rays background
	slowmo: number, -- clock speed through the build-up (1 = normal)
	burstScale: number, -- confetti multiplier
}
export type Opts = { fast: boolean?, reduced: boolean?, nest: boolean?, suspense: boolean? }

HatchModel.LEGENDARY = 5
HatchModel.EPIC = 4
HatchModel.FAST_AFTER = 10 -- hatches in this session before the skip-speed option appears
HatchModel.FAST_SCALE = 0.5
HatchModel.STAGGER = 0.14 -- seconds between pods of a 3-up

-- Per presentation step (1..7). drop / wobble / crack gap / pause / reveal seconds; crack count.
local DROP = { 0.18, 0.18, 0.22, 0.22, 0.3, 0.3, 0.3 }
local WOBBLE = { 0.28, 0.32, 0.5, 0.62, 0.8, 0.9, 1.0 }
local CRACKS = { 1, 1, 2, 2, 3, 3, 3 }
local CRACK_GAP = { 0.08, 0.08, 0.1, 0.12, 0.15, 0.15, 0.15 }
local PAUSE = { 0, 0, 0, 0, 0.6, 0.8, 1.0 }
local BURST = { 0.06, 0.06, 0.08, 0.08, 0.1, 0.1, 0.1 }
local REVEAL = { 0.55, 0.6, 0.8, 1.0, 1.4, 1.6, 1.8 }
local WOBBLE_DEG = { 8, 9, 11, 13, 16, 18, 20 }
local CONFETTI = { 0, 10, 16, 24, 40, 56, 72 }
local SHAKE = { 0, 0, 2, 3, 6, 8, 10 }
local FLASH = { 0.15, 0.2, 0.3, 0.35, 0.5, 0.55, 0.6 }

HatchModel.TIERS = {
	Common = { id = "Common", buildUp = 0, wobble = 1, shake = 0, glowCracks = false, beam = false, darken = 0, rise = 0, spin = false, punch = 0, banner = false, gold = false, slowmo = 1, burstScale = 1 },
	Uncommon = { id = "Uncommon", buildUp = 0, wobble = 1.35, shake = 4, glowCracks = false, beam = false, darken = 0, rise = 0, spin = false, punch = 0, banner = false, gold = false, slowmo = 1, burstScale = 1.3 },
	Rare = { id = "Rare", buildUp = 0.3, wobble = 1.3, shake = 4, glowCracks = true, beam = true, darken = 0, rise = 0, spin = false, punch = 0, banner = false, gold = false, slowmo = 1, burstScale = 1.4 },
	Epic = { id = "Epic", buildUp = 0.45, wobble = 1.3, shake = 6, glowCracks = true, beam = true, darken = 0.3, rise = 0.18, spin = true, punch = 0.12, banner = false, gold = false, slowmo = 1, burstScale = 1.6 },
	Legendary = { id = "Legendary", buildUp = 0.6, wobble = 1.2, shake = 8, glowCracks = true, beam = true, darken = 0.45, rise = 0.22, spin = true, punch = 0.16, banner = true, gold = true, slowmo = 0.5, burstScale = 1.8 },
} :: { [string]: Tier }

-- The tier a result gets, by its rarity rank alone (a nested open is one presentation step bigger, never a higher tier).
function HatchModel.tierOf(rank: number): string
	if rank >= HatchModel.LEGENDARY then
		return "Legendary"
	elseif rank >= HatchModel.EPIC then
		return "Epic"
	elseif rank >= 3 then
		return "Rare"
	elseif rank >= 2 then
		return "Uncommon"
	end
	return "Common"
end

-- Sound keys for the audio agent (SoundService ids in Sounds.ids). Until a key has an id, its fallback (an existing
-- key) plays instead, so the hatch is never silent.
HatchModel.SOUNDS = {
	drop = { key = "hatchDrop", fallback = "bubbleLaunch" },
	wobble = { key = "hatchWobble", fallback = "uiClick" },
	crack = { key = "hatchCrack", fallback = "splatPop" },
	riser = { key = "hatchRiser", fallback = "riser" },
	burst = { key = "hatchBurst", fallback = "impact" },
	new = { key = "hatchNew", fallback = "goalDone" },
	-- 16 Dec tier beats: existing Config/Sounds keys (Roblox / APM / Pro Sound Effects library assets already cleared)
	pop = { key = "splatPop", fallback = "splatPop" },
	sting = { key = "flashStinger", fallback = "flashStinger" },
	darken = { key = "freezeSuck", fallback = "freezeSuck" },
	spin = { key = "orbitWhoosh", fallback = "orbitWhoosh" },
	punch = { key = "impact", fallback = "impact" },
	banner = { key = "bannerRare", fallback = "bannerRare" },
	sparkle = { key = "hatchNew", fallback = "hatchNew" },
}
-- The reveal sting per rarity: hatchReveal<Rarity>, falling back by tier.
function HatchModel.revealSound(rarity: string, rank: number): (string, string)
	local fb = if rank >= HatchModel.LEGENDARY then "bannerRare" elseif rank >= 3 then "flashStinger" else "tameCommon"
	return "hatchReveal" .. rarity, fb
end

-- The opening act (Cameron, 23 Dec: "it doesn't feel random or special at all"). It never lies: the shapes are the animals
-- that pod can really give, and the light stops on the rarity already rolled. Every pod climbs the same way for as long as
-- it climbs, so nobody can tell early where it will stop.
HatchModel.GATHER = 1.25
HatchModel.RUNG = 0.34 -- seconds on the first colour; each one after it is held a little longer
HatchModel.RUNG_MORE = 0.07
function HatchModel.climb(rank: number, from: number): ({ Rung }, number)
	local out: { Rung } = {}
	local t = from
	for r = 1, math.clamp(math.floor(rank), 1, 7) do
		table.insert(out, { t = t, rank = r })
		t += HatchModel.RUNG + HatchModel.RUNG_MORE * (r - 1)
	end
	return out, t
end

-- The rung lit at time t (nil before the first).
function HatchModel.rungAt(p: Plan, t: number): Rung?
	local at: Rung? = nil
	for _, r in p.climb do
		if t >= r.t then
			at = r
		end
	end
	return at
end

-- Shape i of n round the pod at time t: x, y from its middle in pod sizes, scale, and how much shows. A flat ring that
-- turns faster and closes in, one shape after another gone into the egg by gatherEnd.
function HatchModel.orbit(p: Plan, i: number, n: number, t: number): (number, number, number, number)
	local span = math.max(0.01, p.gatherEnd - p.gatherAt)
	local k = math.clamp((t - p.gatherAt) / span, 0, 1)
	if t < p.gatherAt or t >= p.gatherEnd then
		return 0, 0, 0, 0
	end
	local a = (i - 1) / math.max(1, n) * 2 * math.pi + k * k * 5.5 + k * 1.2
	local leave = 0.55 + 0.4 * i / math.max(1, n)
	local pull = math.clamp((k - leave + 0.22) / 0.22, 0, 1)
	pull = pull * pull
	local r = 0.98 * (1 - pull)
	local depth = math.sin(a) -- in front (1) or behind (-1)
	return math.cos(a) * r, depth * r * 0.30 - 0.02, (0.30 + 0.05 * depth) * (1 - 0.7 * pull), math.clamp(k * 8, 0, 1) * (1 - pull)
end

local function clampStep(n: number): number
	return math.clamp(math.floor(n), 1, 7)
end

local function isVariant(finish: string?): boolean
	return finish ~= nil and finish ~= "None" and finish ~= ""
end

function HatchModel.plan(result: Result, rankOf: (string) -> number, opts: Opts?): Plan
	local o = opts or {}
	local rank = clampStep(rankOf(result.rarity) or 1)
	local variant = isVariant(result.finish)
	local step = clampStep(rank + (if o.nest then 1 else 0))
	local extra = rank >= HatchModel.LEGENDARY or variant
	local scale = if o.fast then HatchModel.FAST_SCALE else 1
	local drop = DROP[step] * scale
	local gatherAt, gatherEnd = drop, drop
	local climb: { Rung } = {}
	local calm = drop -- when the last straining may start: straight after the landing, or after the opening act
	if o.suspense and not o.fast then
		gatherAt = drop + 0.12
		gatherEnd = gatherAt + HatchModel.GATHER
		climb, calm = HatchModel.climb(rank, gatherEnd)
	end
	local wobbleEnd = calm + WOBBLE[step] * scale
	local cracks: { number } = {}
	local t = wobbleEnd
	for i = 1, CRACKS[step] do
		t += CRACK_GAP[step] * scale
		cracks[i] = t
	end
	local tierId = HatchModel.tierOf(rank)
	local fx = HatchModel.TIERS[tierId]
	local pause = math.max(PAUSE[step], fx.buildUp)
	if extra and pause <= 0 then
		pause = 0.45 -- a Shiny Common still gets its beat
	end
	if o.fast and rank < HatchModel.LEGENDARY then
		pause = 0 -- skip speed keeps the pause for Legendary and better only
	end
	pause *= scale
	local pauseStart = t
	local pauseEnd = t + pause
	local burst = pauseEnd + BURST[step] * scale
	local total = burst + REVEAL[step] * scale
	local cues: { Cue } = {}
	local S = HatchModel.SOUNDS
	table.insert(cues, { t = 0, key = S.drop.key, fallback = S.drop.fallback, volume = 0.6 })
	table.insert(cues, { t = drop, key = S.wobble.key, fallback = S.wobble.fallback, volume = 0.4 })
	for i, r in climb do
		-- each colour is a note higher; the one it stays on rings longest
		table.insert(cues, { t = r.t, key = if i == #climb and i > 2 then "bannerRare" else "comboStep", fallback = "coinTick", volume = 0.55 + 0.06 * i })
	end
	for _, c in cracks do
		table.insert(cues, { t = c, key = S.crack.key, fallback = S.crack.fallback, volume = 0.7 })
	end
	if pause > 0 then
		table.insert(cues, { t = pauseStart, key = S.riser.key, fallback = S.riser.fallback, volume = 0.7 })
	end
	table.insert(cues, { t = pauseEnd, key = S.burst.key, fallback = if rank >= 3 then S.burst.fallback else "splatPop", volume = 0.8 })
	local rk, rfb = HatchModel.revealSound(result.rarity, rank)
	table.insert(cues, { t = burst, key = rk, fallback = rfb, volume = 0.8 })
	if result.isNewToIndex then
		table.insert(cues, { t = burst + 0.25 * scale, key = S.new.key, fallback = S.new.fallback, volume = 0.7 })
	end
	-- the tier's own beats
	if tierId == "Common" or tierId == "Uncommon" then
		table.insert(cues, { t = pauseEnd, key = S.pop.key, fallback = S.pop.fallback, volume = 0.7 })
	end
	if fx.glowCracks and pause > 0 then
		table.insert(cues, { t = pauseStart, key = S.sting.key, fallback = S.sting.fallback, volume = 0.5 })
	end
	if fx.darken > 0 and pause > 0 then
		table.insert(cues, { t = pauseStart, key = S.darken.key, fallback = S.darken.fallback, volume = 0.6 })
	end
	if fx.spin and pause > 0 then
		table.insert(cues, { t = pauseStart + (pauseEnd - pauseStart) * 0.3, key = S.spin.key, fallback = S.spin.fallback, volume = 0.5 })
	end
	if fx.punch > 0 then
		table.insert(cues, { t = pauseEnd, key = S.punch.key, fallback = S.punch.fallback, volume = 0.8 })
	end
	if fx.banner then
		table.insert(cues, { t = burst + 0.1 * scale, key = S.banner.key, fallback = S.banner.fallback, volume = 0.8 })
	end
	if variant then
		table.insert(cues, { t = burst + 0.35 * scale, key = S.sparkle.key, fallback = S.sparkle.fallback, volume = 0.6 })
	end
	local shake = math.max(SHAKE[step], fx.shake)
	return {
		rarity = result.rarity, rank = rank, step = step, extra = extra, rays = extra and not o.reduced,
		newSpecies = result.isNewToIndex == true, variant = variant,
		drop = drop, wobbleEnd = wobbleEnd, cracks = cracks, pauseStart = pauseStart, pauseEnd = pauseEnd, burst = burst, total = total,
		wobbleMax = WOBBLE_DEG[step] * fx.wobble * (if o.reduced then 0.4 else 1),
		confetti = math.floor((CONFETTI[step] + (if variant then 12 else 0)) * fx.burstScale + (if tierId == "Common" then 8 else 0)),
		shake = if o.reduced then 0 else shake, flash = if o.reduced then math.min(0.35, FLASH[step]) else FLASH[step],
		cues = cues,
		tier = tierId, fx = fx, sparkle = variant,
		gatherAt = gatherAt, gatherEnd = gatherEnd, climb = climb,
	}
end

-- Wobble angle at time t (degrees): rising strength and rate between the landing and the end of the wobble, still
-- during the pause.
function HatchModel.wobbleAt(p: Plan, t: number): number
	if t < p.drop or t >= p.pauseStart then
		return 0
	end
	local span = math.max(0.01, p.pauseStart - p.drop)
	local k = math.clamp((t - p.drop) / span, 0, 1)
	local amp = p.wobbleMax * (0.3 + 0.7 * k)
	local freq = 2.5 + 3.5 * k -- swings per second rise with it
	return amp * math.sin((t - p.drop) * freq * 2 * math.pi)
end

-- How many crack stages show at time t.
function HatchModel.cracksAt(p: Plan, t: number): number
	local n = 0
	for _, c in p.cracks do
		if t >= c then
			n += 1
		end
	end
	return n
end

------------------------------------------------------------------------ several at once
export type Slot = { result: Result, plan: Plan, offset: number }
-- Up to three pods together. The best result goes last, so the biggest burst ends the row.
function HatchModel.group(results: { Result }, rankOf: (string) -> number, opts: Opts?): ({ Slot }, number)
	local list = table.clone(results)
	table.sort(list, function(a: Result, b: Result): boolean
		local ra, rb = rankOf(a.rarity) or 1, rankOf(b.rarity) or 1
		if ra ~= rb then
			return ra < rb
		end
		return a.uid < b.uid
	end)
	local stagger = HatchModel.STAGGER * (if opts and opts.fast then HatchModel.FAST_SCALE else 1)
	local out: { Slot } = {}
	local total = 0
	for i, r in list do
		local p = HatchModel.plan(r, rankOf, opts)
		local off = (i - 1) * stagger
		table.insert(out, { result = r, plan = p, offset = off })
		total = math.max(total, off + p.total)
	end
	return out, total
end

-- The best result of a list (rank, then variant).
function HatchModel.best(results: { Result }, rankOf: (string) -> number): Result?
	local best: Result? = nil
	local bestScore = -1
	for _, r in results do
		local score = (rankOf(r.rarity) or 1) * 2 + (if isVariant(r.finish) then 1 else 0)
		if score > bestScore then
			best, bestScore = r, score
		end
	end
	return best
end

export type Count = { rarity: string, rank: number, n: number }
export type Split = { shown: { Result }, counted: { Count }, total: number }
-- "Open all, show only Epic and better": Epic+ (and any Shiny, Gold or new species) get the full reveal; the rest
-- are only counted on the summary line, lowest rarity first.
function HatchModel.split(results: { Result }, rankOf: (string) -> number, minRank: number?): Split
	local floor = minRank or HatchModel.EPIC
	local shown: { Result } = {}
	local byRarity: { [string]: Count } = {}
	local counted: { Count } = {}
	for _, r in results do
		local rank = rankOf(r.rarity) or 1
		if rank >= floor or isVariant(r.finish) or r.isNewToIndex then
			table.insert(shown, r)
		else
			local c = byRarity[r.rarity]
			if not c then
				c = { rarity = r.rarity, rank = rank, n = 0 }
				byRarity[r.rarity] = c
				table.insert(counted, c)
			end
			c.n += 1
		end
	end
	table.sort(counted, function(a: Count, b: Count): boolean
		return a.rank < b.rank
	end)
	return { shown = shown, counted = counted, total = #results }
end

function HatchModel.batches<T>(list: { T }, size: number): { { T } }
	local out: { { T } } = {}
	local n = math.max(1, size)
	for i, v in list do
		local b = math.floor((i - 1) / n) + 1
		out[b] = out[b] or {}
		table.insert(out[b], v)
	end
	return out
end

------------------------------------------------------------------------ Auto open
export type Auto = { on: boolean, hatches: number, reason: string? }

function HatchModel.autoNew(): Auto
	return { on = true, hatches = 0, reason = nil }
end

-- After a hatch: count it and say whether to stop. Stops on Legendary or better, a new species, or a full pen.
function HatchModel.autoAfter(a: Auto, results: { Result }, rankOf: (string) -> number): boolean
	a.hatches += #results
	for _, r in results do
		if (rankOf(r.rarity) or 1) >= HatchModel.LEGENDARY then
			a.on, a.reason = false, "Rare"
			return false
		end
		if r.isNewToIndex then
			a.on, a.reason = false, "NewSpecies"
			return false
		end
		if r.penFull then
			a.on, a.reason = false, "PenFull"
			return false
		end
	end
	return a.on
end

export type ShopSlot = { eggId: string, stock: number, price: number }
-- Where the next pod of `eggId` comes from: the first slot with that pod in stock. nil and the reason ("Stock",
-- "Coins") when there is none to buy.
function HatchModel.nextSlot(slots: { ShopSlot }, eggId: string, coins: number): (number?, string?)
	local cheapest: number? = nil
	for i, s in slots do
		if s.eggId == eggId and (s.stock or 0) > 0 then
			if coins >= (s.price or math.huge) then
				return i, nil
			end
			cheapest = cheapest or i
		end
	end
	return nil, if cheapest then "Coins" else "Stock"
end

-- How many of `eggId` can be bought now (stock across its slots, coins at each slot's price), up to `cap`.
function HatchModel.affordable(slots: { ShopSlot }, eggId: string, coins: number, cap: number): number
	local n, left = 0, coins
	for _, s in slots do
		if s.eggId == eggId then
			for _ = 1, math.max(0, s.stock or 0) do
				if n >= cap or left < (s.price or math.huge) then
					return n
				end
				n += 1
				left -= s.price
			end
		end
	end
	return n
end

function HatchModel.fastAvailable(sessionHatches: number): boolean
	return sessionHatches >= HatchModel.FAST_AFTER
end

------------------------------------------------------------------------ on screen
export type Rect = { x: number, y: number, w: number, h: number }
local function r(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

export type Sizes = { heading: number, label: number, chip: number, button: number, touch: number }
export type Column = { pod: Rect, card: Rect, name: Rect, rarity: Rect, power: Rect, pen: Rect }
export type Stage = { columns: { Column }, bar: Rect, hint: Rect, stop: Rect?, fast: Rect?, summary: Rect?, newStamp: number }

HatchModel.COL_GAP = 24 -- reveal card | reveal card: 12 drawn (3 outline each side, 5 edge under) with room to spare
HatchModel.PAD = 12

-- Where n pods (1..3) go in a viewW x viewH screen. lines: text heights (Theme7 tokens for the form). auto: the
-- bottom bar carries Stop and (after FAST_AFTER hatches) Faster. summary: room for the "Also: 4 Common ..." line.
function HatchModel.stage(viewW: number, viewH: number, n: number, sz: Sizes, auto: boolean, fast: boolean, summary: boolean): Stage
	local count = math.clamp(n, 1, 3)
	local margin = math.max(16, math.floor(viewW * 0.04))
	local barH = math.max(sz.button, sz.touch)
	local bar = r(margin, viewH - math.max(16, math.floor(viewH * 0.04)) - barH, viewW - margin * 2, barH)
	local sumH = if summary then sz.label + 10 else 0
	local top = math.max(16, math.floor(viewH * 0.04))
	-- the reveal card draws its outline and block edge below its box (up to a 5 pt rarity frame and the 5 pt edge)
	local cardBleed = 10
	local room = bar.y - 16 - top - cardBleed - (if summary then sumH + 12 else 0)
	local pad = HatchModel.PAD
	local cardH = pad + sz.heading + 6 + sz.chip + 6 + sz.label + 4 + sz.label + pad
	local podMax = if count == 1 then 220 else 170
	local usableW = math.min(viewW - margin * 2, 1040)
	local colW = if count == 1 then math.min(usableW, 380) else math.floor((usableW - (count - 1) * HatchModel.COL_GAP) / count)
	local pod = math.max(64, math.min(podMax, room - cardH - 16, math.floor(colW * 0.7)))
	local blockH = pod + 16 + cardH
	local y0 = top + math.max(0, math.floor((room - blockH) / 2))
	local rowW = count * colW + (count - 1) * HatchModel.COL_GAP
	local x0 = math.floor((viewW - rowW) / 2)
	local cols: { Column } = {}
	for i = 1, count do
		local x = x0 + (i - 1) * (colW + HatchModel.COL_GAP)
		-- pass 11 pet popups (Cameron 21 Dec): the pet's card sits ABOVE the animal, the pod / hatched pet under it
		local cy = y0
		local podY = y0 + cardH + cardBleed + 12 -- 12 drawn below the card's outline and edge
		local inner = colW - pad * 2
		local ny = cy + pad
		local ry = ny + sz.heading + 6
		local py = ry + sz.chip + 6
		cols[i] = {
			pod = r(x + (colW - pod) / 2, podY, pod, pod),
			card = r(x, cy, colW, cardH),
			name = r(x + pad, ny, inner, sz.heading),
			rarity = r(x + pad, ry, inner, sz.chip),
			power = r(x + pad, py, inner, sz.label),
			pen = r(x + pad, py + sz.label + 4, inner, sz.label),
		}
	end
	-- the bottom bar: the hint in the middle; Stop at the left and Faster at the right while Auto open runs
	local btnW = math.min(180, math.floor((bar.w - 32) / 3))
	local stop = if auto then r(bar.x, bar.y, btnW, barH) else nil
	local fastR = if auto and fast then r(bar.x + bar.w - btnW, bar.y, btnW, barH) else nil
	local hintX = if auto then bar.x + btnW + 16 else bar.x
	local hint = r(hintX, bar.y + (barH - sz.label) / 2, bar.w - (if auto then (btnW + 16) * 2 else 0), sz.label)
	local sumR = if summary then r(margin, bar.y - 12 - sumH, viewW - margin * 2, sumH) else nil
	return { columns = cols, bar = bar, hint = hint, stop = stop, fast = fastR, summary = sumR, newStamp = math.max(28, math.floor(pod * 0.32)) }
end

------------------------------------------------------------------------ the grid reveal (16 Dec)
-- Open 3 and Open Max: every pod at once as a quick grid of result tiles (lowest first, best last), then the best
-- pull gets the full one-pod moment. bestIndex is the tile the big moment belongs to.
export type Grid = { cells: { Rect }, cols: number, rows: number, cell: number, order: { Result }, bestIndex: number, step: number }
HatchModel.GRID_GAP = 16 -- tile | tile: drawn gap 8+ (3 outline each side, 5 edge under)
HatchModel.GRID_STEP = 0.09 -- seconds between tiles popping in

function HatchModel.grid(results: { Result }, rankOf: (string) -> number, viewW: number, viewH: number, barH: number): Grid
	local order = table.clone(results)
	table.sort(order, function(a: Result, b: Result): boolean
		local ra, rb = rankOf(a.rarity) or 1, rankOf(b.rarity) or 1
		if ra ~= rb then
			return ra < rb
		end
		local va, vb = isVariant(a.finish), isVariant(b.finish)
		if va ~= vb then
			return vb
		end
		return a.uid < b.uid
	end)
	local n = math.max(1, #order)
	local cols = if n <= 5 then n else math.ceil(n / 2)
	local rows = math.ceil(n / cols)
	local margin = math.max(16, math.floor(viewW * 0.04))
	local top = math.max(16, math.floor(viewH * 0.06))
	local room = viewH - top - barH - 32
	local gap = HatchModel.GRID_GAP
	local cell = math.floor(math.min((viewW - margin * 2 - (cols - 1) * gap) / cols, (room - (rows - 1) * gap) / rows, 150))
	cell = math.max(40, cell)
	local rowW = cols * cell + (cols - 1) * gap
	local blockH = rows * cell + (rows - 1) * gap
	local x0 = math.floor((viewW - rowW) / 2)
	local y0 = top + math.max(0, math.floor((room - blockH) / 2))
	local cells: { Rect } = {}
	for i = 1, #order do
		local c = (i - 1) % cols
		local rr = math.floor((i - 1) / cols)
		-- the last row is centred when it is short
		local inRow = math.min(cols, #order - rr * cols)
		local rx = x0 + math.floor((rowW - (inRow * cell + (inRow - 1) * gap)) / 2)
		cells[i] = r(rx + c * (cell + gap), y0 + rr * (cell + gap), cell, cell)
	end
	return { cells = cells, cols = cols, rows = rows, cell = cell, order = order, bestIndex = #order, step = HatchModel.GRID_STEP }
end

-- The best pull gets the big moment when it is worth one (Rare or better, a variant or a new species); a grid of
-- Commons just ends on the grid.
function HatchModel.bigMoment(best: Result?, rankOf: (string) -> number): boolean
	if not best then
		return false
	end
	return (rankOf(best.rarity) or 1) >= 3 or isVariant(best.finish) or best.isNewToIndex == true
end

-- The Skip button shows once the hatch has played this long (it still taps through from the start).
HatchModel.SKIP_AFTER = 0.6
HatchModel.HOLD_SPEED = 3 -- holding on Auto open fast-forwards the clock

------------------------------------------------------------------------ the drop table
-- "60%", "4.5%", "0.25%", then "1 in 12,000" under one in a thousand.
local function commas(n: number): string
	local s = tostring(math.floor(n + 0.5))
	while true do
		local out, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		s = out
		if k == 0 then
			return s
		end
	end
end

function HatchModel.oddsText(p: number): string
	if p >= 0.995 then
		return "100%"
	elseif p >= 0.1 then
		return string.format("%d%%", math.floor(p * 100 + 0.5))
	elseif p >= 0.01 then
		return (string.gsub(string.format("%.1f%%", p * 100), "%.0%%", "%%"))
	elseif p >= 0.001 then
		return string.format("%.2f%%", p * 100)
	elseif p > 0 then
		return "1 in " .. commas(1 / p)
	end
	return "0%"
end

export type Species = { id: string, name: string, found: boolean }
export type DropRow = { rarity: string, rank: number, chance: number, text: string, species: { Species }, more: number }
export type Drop = { rows: { DropRow }, best: { id: string, name: string, found: boolean, rarity: string, rank: number, chance: number }?, bestRank: number }

-- odds: the EggShopState slot's `odds` ({ { r, p, s } }); found(id): the player has it in the Index; nameOf(id):
-- its display name; maxIcons: species icons per row (the rest are "+n"). The best pet you can get is the top
-- rarity's species you have not found yet (the chase), else its first species.
function HatchModel.dropRows(odds: { any }?, rankOf: (string) -> number, found: (string) -> boolean, nameOf: (string) -> string, maxIcons: number): Drop
	local rows: { DropRow } = {}
	for _, o in odds or {} do
		if type(o) == "table" and type(o.r) == "string" and type(o.p) == "number" and o.p > 0 then
			local sp: { Species } = {}
			local ids = if type(o.s) == "table" then o.s else {}
			-- undiscovered ones first: the silhouettes are the promise
			local list = table.clone(ids)
			table.sort(list, function(a: string, b: string): boolean
				local fa, fb = found(a), found(b)
				if fa ~= fb then
					return not fa
				end
				return a < b
			end)
			for i, id in list do
				if i > maxIcons then
					break
				end
				table.insert(sp, { id = id, name = nameOf(id), found = found(id) })
			end
			table.insert(rows, { rarity = o.r, rank = rankOf(o.r) or 1, chance = o.p, text = HatchModel.oddsText(o.p), species = sp, more = math.max(0, #ids - maxIcons) })
		end
	end
	table.sort(rows, function(a: DropRow, b: DropRow): boolean
		return a.rank < b.rank
	end)
	local top = rows[#rows]
	local best = nil
	if top and #top.species > 0 then
		local pick = top.species[1]
		best = { id = pick.id, name = pick.name, found = pick.found, rarity = top.rarity, rank = top.rank, chance = top.chance }
	end
	return { rows = rows, best = best, bestRank = if top then top.rank else 0 }
end

export type OddsLayout = {
	compact: boolean,
	card: Rect, title: Rect, nest: Rect, auto: Rect, autoLabel: Rect, close: Rect, list: Rect, rowH: number,
	best: Rect, bestIcon: Rect, bestLabel: Rect, bestName: Rect, bestChip: Rect,
	one: Rect, three: Rect, all: Rect, hint: Rect, hint2: Rect?,
}
-- The drop table card in a W x H window (the panel overlay): a header (title, the Auto open switch, close), the
-- rarity rows on the left (they scroll), the best pet and the open buttons on the right. compact (short phone
-- windows): the best pet is one row and the three open buttons share one row.
function HatchModel.oddsLayout(W: number, H: number, sz: Sizes): OddsLayout
	local pad = 16
	local cw = math.min(W - 24, 780)
	local btnH = math.max(sz.button, sz.touch)
	local headH = math.max(btnH, sz.heading)
	local gap = 6
	-- the tall layout when it fits, else compact
	local tallH = pad + headH + 20 + (pad + sz.label + 10 + 72 + 6 + sz.heading + 6 + sz.chip + pad) + 20 + btnH + 14 + btnH + 12 + sz.label + 4 + sz.label + pad
	local compact = H < 420 or tallH > H - 16
	local textCol = sz.label + gap + sz.heading + gap + sz.chip
	local bestPad = if compact then 12 else pad
	local bestH = if compact then bestPad + math.max(56, textCol) + bestPad else pad + sz.label + 10 + 72 + 6 + sz.heading + 6 + sz.chip + pad
	local rightH = if compact then bestH + 14 + btnH + 12 + sz.label
		else bestH + 20 + btnH + 14 + btnH + 12 + sz.label + 4 + sz.label
	local ch = math.min(H - 16, pad + headH + 20 + math.max(rightH, 4 * 52) + pad)
	local card = r((W - cw) / 2, (H - ch) / 2, cw, ch)
	local close = r(cw - pad - sz.touch, pad, sz.touch, sz.touch)
	local autoW = 64
	local autoLabelW = math.min(150, math.floor(cw * 0.22))
	local auto = r(close.x - 20 - autoW, pad + (headH - 36) / 2, autoW, 36)
	local autoLabel = r(auto.x - 12 - autoLabelW, pad + (headH - sz.label) / 2, autoLabelW, sz.label)
	-- R9: "Nest it" (a button) left of the Auto open switch
	local nestW = math.min(150, math.max(96, math.floor(cw * 0.17)))
	local nest = r(autoLabel.x - 20 - nestW, pad + (headH - btnH) / 2, nestW, btnH)
	local title = r(pad, pad + (headH - sz.heading) / 2, nest.x - 16 - pad, sz.heading)
	local bodyY = pad + headH + 20
	local bodyH = ch - bodyY - pad
	local leftW = math.floor((cw - pad * 2 - 20) * (if compact then 0.5 else 0.56))
	local list = r(pad, bodyY, leftW, bodyH)
	local rx = pad + leftW + 20
	local rw = cw - rx - pad
	local best = r(rx, bodyY, rw, bestH)
	local bestIcon, bestLabel, bestName, bestChip
	if compact then
		local ic = 56
		bestIcon = r(rx + bestPad, bodyY + (bestH - ic) / 2, ic, ic)
		local tx = bestIcon.x + ic + 14
		local tw = rx + rw - pad - tx
		local ty = bodyY + bestPad
		bestLabel = r(tx, ty, tw, sz.label)
		bestName = r(tx, ty + sz.label + gap, tw, sz.heading)
		bestChip = r(tx, ty + sz.label + gap + sz.heading + gap, math.min(tw, 130), sz.chip)
	else
		bestLabel = r(rx + pad, bodyY + pad, rw - pad * 2, sz.label)
		bestIcon = r(rx + (rw - 72) / 2, bestLabel.y + sz.label + 10, 72, 72)
		bestName = r(rx + pad, bestIcon.y + 72 + 6, rw - pad * 2, sz.heading)
		local chipW = math.min(rw - pad * 2, 130)
		bestChip = r(rx + (rw - chipW) / 2, bestName.y + sz.heading + 6, chipW, sz.chip)
	end
	local one, three, all, hint, hint2
	if compact then
		local by = bodyY + bestH + 14
		local w3 = math.floor((rw - 28) / 3)
		one = r(rx, by, w3, btnH)
		three = r(rx + w3 + 14, by, w3, btnH)
		all = r(rx + (w3 + 14) * 2, by, rw - (w3 + 14) * 2, btnH)
		hint = r(rx, by + btnH + 12, rw, sz.label)
		hint2 = nil
	else
		local by = bodyY + bestH + 20
		local half = math.floor((rw - 14) / 2)
		one = r(rx, by, half, btnH)
		three = r(rx + half + 14, by, rw - half - 14, btnH)
		all = r(rx, by + btnH + 14, rw, btnH)
		hint = r(rx, all.y + btnH + 12, rw, sz.label)
		hint2 = r(rx, hint.y + sz.label + 4, rw, sz.label)
	end
	return {
		compact = compact,
		card = card, title = title, nest = nest, auto = auto, autoLabel = autoLabel, close = close, list = list, rowH = math.max(48, sz.chip + 16),
		best = best, bestIcon = bestIcon, bestLabel = bestLabel, bestName = bestName, bestChip = bestChip,
		one = one, three = three, all = all, hint = hint, hint2 = hint2,
	}
end

return HatchModel
