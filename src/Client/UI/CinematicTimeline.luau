--!strict
-- Pure timing sheets for the unlock moments, one per rank (docs/unlock_moments.md explains them; this file is the
-- source of truth). plan() picks and shapes the sheet for one tame; sample(plan, t) gives the continuous values the
-- runtime needs at t (camera, screen layers, silhouette). No Roblox types and no requires, so Lune tests it.
--
-- plan.id follows Config.Rarities[rarity].cinematic: Pop | Flash | Reveal | Mythic | Secret, plus Card (the sticker on
-- its own: the skip setting, a full queue, or a repeat). plan.style says who owns the screen:
--   sticker  a small ribbon above the animal, play goes on
--   stage    HUD out, camera taken, Skip offered

local CinematicTimeline = {}

export type Phase = { name: string, t0: number, t1: number }
export type Key = { number } -- { time, value }
export type Beats = { arrive: number, wind: number, flash: number, trick: number, hero: number, out: number }
export type Ui = {
	word: number, -- the tier word (stage) or tier tag (sticker) lands
	ribbon: number, -- the ribbon opens from its middle
	name: number, -- the first letter of the name pops
	stamp: number, -- NEW, Guaranteed
	odds: number,
	income: number,
	shine: number?,
	confetti: number?,
}
export type Plan = {
	id: string,
	rank: number, -- Config.Rarities rank (1 Common .. 7 Secret)
	style: string, -- "sticker" | "stage"
	total: number,
	beats: Beats,
	ui: Ui,
	phases: { Phase }, -- contiguous; "Flash" is the burst (Audio lands the tame jingle on it)
	flashStart: number,
	camera: string, -- "None" | "Nod" (field of view only) | "Stage" (takes the camera)
	hush: number, -- seconds of stillness just before the burst
	skipFrom: number?, -- seconds from which Skip works, nil = no Skip
	fakeOut: { string }, -- rarity ids the silhouette's rim steps through before the burst
	ticks: { number }, -- when each of them shows
	hearts: { number }, -- the heartbeat of the build-up, quicker and quicker: rings, thumps and the lens all land on it
	silhouette: boolean, -- arrives as a dark shape that cracks open on the burst
	lowEffects: boolean,
	reduced: boolean,
	confetti: number,
	coins: number,
	cues: { { any } }, -- { time, sound key, volume }
	tracks: { fov: { Key }, push: { Key }, arc: { Key }, shake: { Key } },
}
export type Frame = {
	phase: string,
	done: boolean,
	fovDelta: number, -- degrees added to the player's field of view
	push: number, -- 0 the opening frame .. 1 the closest
	arc: number, -- radians round the animal, from the angle picked at the start
	shake: number, -- 0..1
	vignette: number, -- 0..1
	edge: number, -- 0..1 tier-coloured glow at the screen edge
	drain: number, -- 0..1 how far the colour is held back before the burst
	rim: string?, -- rarity id of the silhouette's rim now
	silhouette: number, -- 1 a dark shape .. 0 the animal itself
	glint: number, -- 0..1 the animal's own white flash as it opens
	skipAvailable: boolean,
}

local function seg(t: number, a: number, b: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- Piecewise track with smoothstep between keys.
function CinematicTimeline.track(keys: { Key }, t: number): number
	local n = #keys
	if n == 0 then
		return 0
	end
	if t <= keys[1][1] then
		return keys[1][2]
	end
	for i = 2, n do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			return a[2] + (b[2] - a[2]) * smooth(seg(t, a[1], b[1]))
		end
	end
	return keys[n][2]
end
local track = CinematicTimeline.track

------------------------------------------------------------------------ the seven sheets
type Sheet = {
	beats: Beats, total: number, ui: Ui, confetti: number, coins: number, vignette: number, edge: number,
	fake: { string }, arc: number, -- degrees either side
	cues: { { any } },
}

local SHEETS: { Sheet } = {
	{ -- Common: a paint pop
		beats = { arrive = 0, wind = 0.04, flash = 0.12, trick = 0.40, hero = 0.70, out = 0.92 }, total = 1.15,
		ui = { word = 0.30, ribbon = 0.16, name = 0.20, stamp = 0.42, odds = 0.5, income = 0.50 },
		confetti = 0, coins = 5, vignette = 0, edge = 0, fake = {}, arc = 0,
		cues = { { 0.12, "splatPop", 0.8 }, { 0.2, "tameCommon", 0.7 } },
	},
	{ -- Uncommon: a double pop
		beats = { arrive = 0, wind = 0.05, flash = 0.16, trick = 0.45, hero = 0.85, out = 1.18 }, total = 1.42,
		ui = { word = 0.34, ribbon = 0.20, name = 0.24, stamp = 0.50, odds = 0.6, income = 0.60 },
		confetti = 6, coins = 6, vignette = 0, edge = 0, fake = {}, arc = 0,
		cues = { { 0.16, "splatPop", 0.9 }, { 0.24, "tameCommon", 0.8 }, { 0.45, "bubblePop", 0.6 } },
	},
	{ -- Rare: a colour splash
		beats = { arrive = 0, wind = 0.10, flash = 0.32, trick = 0.60, hero = 1.25, out = 1.62 }, total = 1.90,
		ui = { word = 0.42, ribbon = 0.38, name = 0.44, stamp = 0.72, odds = 0.8, income = 0.84, shine = 1.0, confetti = 0.44 },
		confetti = 10, coins = 8, vignette = 0, edge = 0.18, fake = {}, arc = 0,
		cues = { { 0.32, "splatPop", 1 }, { 0.36, "tameCommon", 0.8 }, { 0.6, "orbitWhoosh", 0.4 } },
	},
	{ -- Epic: the camera nods
		beats = { arrive = 0, wind = 0.20, flash = 0.60, trick = 0.90, hero = 1.70, out = 2.25 }, total = 2.60,
		ui = { word = 0.68, ribbon = 0.74, name = 0.82, stamp = 1.12, odds = 1.22, income = 1.36, shine = 1.5, confetti = 0.72 },
		confetti = 18, coins = 10, vignette = 0.22, edge = 0.28, fake = {}, arc = 0,
		cues = { { 0.05, "splatPop", 0.6 }, { 0.6, "flashStinger", 0.9 }, { 0.92, "orbitWhoosh", 0.5 } },
	},
	{ -- Legendary: the stage
		beats = { arrive = 0, wind = 0.90, flash = 1.60, trick = 1.95, hero = 3.05, out = 4.15 }, total = 4.60,
		ui = { word = 1.68, ribbon = 2.15, name = 2.25, stamp = 2.60, odds = 2.75, income = 3.05, shine = 3.3, confetti = 1.72 },
		confetti = 30, coins = 16, vignette = 0.30, edge = 0.30, fake = {}, arc = 6,
		cues = { { 0.05, "orbitWhoosh", 0.5 }, { 0.9, "freezeSuck", 0.7 }, { 1.6, "flashStinger", 1 }, { 1.68, "impact", 0.8 }, { 1.98, "orbitWhoosh", 0.6 } },
	},
	{ -- Mythic: the paint fights back
		beats = { arrive = 0, wind = 1.20, flash = 2.40, trick = 2.80, hero = 4.30, out = 5.90 }, total = 6.40,
		ui = { word = 2.50, ribbon = 3.30, name = 3.42, stamp = 3.85, odds = 4.0, income = 4.35, shine = 4.8, confetti = 2.55 },
		confetti = 40, coins = 20, vignette = 0.36, edge = 0.34, fake = { "Common", "Rare", "Epic" }, arc = 9,
		cues = { { 0.05, "orbitWhoosh", 0.5 }, { 1.2, "riser", 0.8 }, { 2.4, "impact", 1 }, { 2.42, "flashStinger", 0.9 }, { 2.85, "orbitWhoosh", 0.7 } },
	},
	{ -- Secret: hush, then everything
		beats = { arrive = 0, wind = 1.40, flash = 3.00, trick = 3.45, hero = 5.30, out = 7.40 }, total = 8.00,
		ui = { word = 3.12, ribbon = 4.30, name = 4.42, stamp = 4.90, odds = 5.05, income = 5.45, shine = 5.9, confetti = 3.15 },
		confetti = 46, coins = 20, vignette = 0.42, edge = 0.36, fake = { "Common", "Rare", "Epic", "Legendary", "Mythic" }, arc = 12,
		cues = { { 0.05, "freezeSuck", 0.8 }, { 1.4, "riser", 0.8 }, { 3.0, "impact", 1 }, { 3.02, "flashStinger", 1 }, { 3.5, "orbitWhoosh", 0.8 }, { 5.3, "orbitWhoosh", 0.5 } },
	},
}
CinematicTimeline.HUSH = 0.14 -- seconds of stillness before the Secret burst
-- Every big reveal holds its breath, the rarer the longer.
function CinematicTimeline.hushFor(rank: number): number
	return if rank >= 7 then CinematicTimeline.HUSH elseif rank == 6 then 0.11 elseif rank == 5 then 0.08 else 0
end

-- Heartbeats between two times: gaps shrink from 0.5 s to 0.16 s, and none falls inside the hush.
function CinematicTimeline.heartbeat(from: number, to: number, hush: number, rank: number): { number }
	local out: { number } = {}
	if rank < 3 then
		return out
	end
	local last = to - hush - 0.06
	local t = from
	while t < last and #out < 14 do
		table.insert(out, t)
		local k = math.clamp((t - from) / math.max(to - from, 0.01), 0, 1)
		t += 0.5 - 0.34 * k
	end
	return out
end

local IDS = { "Pop", "Pop", "Pop", "Flash", "Reveal", "Mythic", "Secret" }

export type Opts = {
	rank: number,
	repeatTame: boolean?, -- already in the Index and no new variant
	skipSetting: boolean?, -- settings.skipCinematics
	lowEffects: boolean?,
	quick: boolean?, -- the queue is backed up: play the sticker only
	reduced: boolean?,
	isFirst: boolean?, -- the player's very first tame: more coins
}

local function stretch(p: Plan, k: number)
	local function each(tbl: any)
		for key, v in tbl do
			if type(v) == "number" then
				tbl[key] = v * k
			end
		end
	end
	p.total *= k
	each(p.beats)
	each(p.ui)
	for _, c in p.cues do
		c[1] *= k
	end
end

function CinematicTimeline.plan(o: Opts): Plan
	local rank = math.clamp(math.floor(o.rank), 1, 7)
	local s = SHEETS[rank]
	local low, reduced = o.lowEffects == true, o.reduced == true
	-- the sticker alone: Epic and up use the Rare sheet at their own rank, so they still read as something special
	local card = o.skipSetting == true or o.quick == true or (o.repeatTame == true and rank >= 4)
	if card then
		s = SHEETS[math.min(rank, 3)]
	end
	local stage = rank >= 5 and not card
	local cues: { { any } } = {}
	for _, c in s.cues do
		table.insert(cues, { c[1], c[2], c[3] })
	end
	local p: Plan = {
		id = if card then "Card" else IDS[rank], rank = rank, style = if stage then "stage" else "sticker", total = s.total,
		beats = table.clone(s.beats), ui = table.clone(s.ui), phases = {}, flashStart = s.beats.flash,
		camera = if stage then "Stage" elseif rank == 4 and not card then "Nod" else "None",
		hush = if stage then CinematicTimeline.hushFor(rank) else 0, skipFrom = nil, fakeOut = table.clone(s.fake), ticks = {}, hearts = {}, silhouette = rank >= 4 and not card,
		lowEffects = low, reduced = reduced,
		confetti = if reduced or card then 0 elseif low then s.confetti // 2 else s.confetti,
		coins = if low then math.min(s.coins, 5) elseif o.isFirst and rank <= 2 then 18 else s.coins,
		cues = cues, tracks = { fov = {}, push = {}, arc = {}, shake = {} },
	}
	if reduced and stage then
		stretch(p, 0.7)
	end
	local b = p.beats
	p.flashStart = b.flash
	p.phases = {
		{ name = "Arrive", t0 = 0, t1 = b.wind }, { name = "Wind", t0 = b.wind, t1 = b.flash },
		{ name = "Flash", t0 = b.flash, t1 = b.trick }, { name = "Trick", t0 = b.trick, t1 = b.hero },
		{ name = "Hero", t0 = b.hero, t1 = b.out }, { name = "Out", t0 = b.out, t1 = p.total },
	}
	local n = #p.fakeOut
	for i = 1, n do
		table.insert(p.ticks, b.wind + (i - 1) * (b.flash - b.wind) / n)
	end
	p.hearts = CinematicTimeline.heartbeat(b.wind * 0.4, b.flash, if stage then p.hush else 0, rank)
	if stage then
		for i, h in p.hearts do
			table.insert(p.cues, { h, "stampThud", math.min(0.3 + 0.09 * i, 0.75) })
		end
	end
	if p.camera == "Nod" and not reduced then
		p.tracks.fov = { { 0, 0 }, { b.flash - 0.05, -6 }, { b.flash + 0.18, 2 }, { b.trick + 0.3, 0 } }
		p.tracks.shake = if low then {} else { { b.flash - 0.01, 0 }, { b.flash, 0.25 }, { b.flash + 0.3, 0 } }
	elseif stage and not reduced then
		local a = math.rad(s.arc)
		p.tracks.fov = { { 0, 0 }, { b.wind, -4 }, { b.flash - 0.05, -10 }, { b.flash + 0.2, -2 }, { b.trick + 0.4, -6 }, { b.out, -8 } }
		p.tracks.push = { { 0, 0 }, { b.flash - 0.05, 0.8 }, { b.flash + 0.25, 0.25 }, { b.out, 1 } }
		p.tracks.arc = { { 0, -a }, { b.flash, -a * 0.6 }, { b.out, a } }
		local peak = 0.3 + 0.15 * (rank - 5)
		p.tracks.shake = if low then {} else { { b.wind, 0 }, { b.flash - 0.16, peak * 0.4 }, { b.flash - 0.12, 0 }, { b.flash - 0.01, 0 }, { b.flash, peak }, { b.flash + 0.45, 0 } }
	end
	if stage then
		-- a first reveal can be skipped once it has opened; a repeat after a second
		p.skipFrom = if o.repeatTame then math.min(1, b.flash) else b.flash + 0.4
	end
	return p
end

function CinematicTimeline.phaseAt(plan: Plan, t: number): string
	for _, p in plan.phases do
		if t < p.t1 then
			return p.name
		end
	end
	return plan.phases[#plan.phases].name
end

-- 1-based index of the fake-out rim showing at t; 0 before the first and after the burst.
function CinematicTimeline.tickIndex(plan: Plan, t: number): number
	if t >= plan.beats.flash then
		return 0
	end
	local idx = 0
	for i, at in plan.ticks do
		if t >= at then
			idx = i
		end
	end
	return idx
end

function CinematicTimeline.sample(plan: Plan, tIn: number): Frame
	local t = math.clamp(tIn, 0, plan.total)
	local b = plan.beats
	local s = SHEETS[if plan.id == "Card" then math.min(plan.rank, 3) else plan.rank]
	local outK = 1 - smooth(seg(t, b.out, plan.total - 0.05))
	local idx = CinematicTimeline.tickIndex(plan, t)
	local sil = 0
	if plan.silhouette then
		sil = 1 - smooth(seg(t, b.flash, b.flash + 0.12))
	end
	local glint = 0
	if t >= b.flash and plan.rank >= 3 then
		local peak = if plan.reduced then 0.25 else 0.85
		glint = peak * (1 - smooth(seg(t, b.flash + 0.05, b.flash + 0.4)))
	end
	-- the picture tightens for a moment on every heartbeat, a little more each time
	local thump = 0
	if #plan.tracks.fov > 0 and plan.style == "stage" and t < b.flash then
		for i, h in plan.hearts do
			if t >= h and t < h + 0.16 then
				thump = (0.6 + 0.25 * i) * (1 - (t - h) / 0.16)
			end
		end
	end
	return {
		phase = CinematicTimeline.phaseAt(plan, t),
		done = tIn >= plan.total,
		fovDelta = math.max(track(plan.tracks.fov, t) - thump, -10),
		push = track(plan.tracks.push, t),
		arc = track(plan.tracks.arc, t),
		shake = track(plan.tracks.shake, t),
		vignette = s.vignette * smooth(seg(t, 0, math.max(b.wind, 0.2))) * outK * (if plan.style == "sticker" then 1 - smooth(seg(t, b.trick, b.hero)) else 1),
		edge = if plan.id == "Card" then 0 else s.edge * smooth(seg(t, b.flash, b.flash + 0.1)) * (1 - smooth(seg(t, b.flash + 0.25, b.hero))),
		drain = if plan.rank >= 6 and plan.style == "stage" then smooth(seg(t, b.wind * 0.5, b.flash - 0.2)) * (1 - seg(t, b.flash, b.flash + 0.12)) else 0,
		rim = if t < b.flash and idx > 0 then plan.fakeOut[idx] else nil,
		silhouette = sil,
		glint = glint,
		skipAvailable = plan.skipFrom ~= nil and t >= (plan.skipFrom :: number) and t < b.out,
	}
end

return CinematicTimeline
