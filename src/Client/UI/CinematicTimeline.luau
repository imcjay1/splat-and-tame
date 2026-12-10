--!strict
-- Pure timeline for the tame cinematics (spec: docs/research/rare-pet-presentation.md section 2).
-- plan() decides phases and animation tracks for one tame; sample(plan, t) returns everything the runtime
-- needs at time t (camera offsets, flash, card, colour fake-out). No Roblox types, so Lune tests it.
--
-- Tiers come from Config.Rarities[rarity].cinematic: Pop | Flash | Reveal | Mythic | Secret.
--   Pop      card only, no camera
--   Flash    short FOV punch + colour flash + card
--   Reveal   camera pull-in, 0.3x slow moment, stinger flash, card with odds
--   Mythic   freeze (0.2x feel) -> colour fake-out -> flash -> camera orbit -> card
--   Secret   as Mythic, longer fake-out, plus the sky takeover

local CinematicTimeline = {}

export type Phase = { name: string, t0: number, t1: number }
export type Key = { number } -- { time, value }
export type Plan = {
	id: string, -- Pop | Flash | Reveal | Mythic | Secret | Card
	rank: number?, -- Config.Rarities rank (1 Common .. 7 Secret); CinematicFx reads it to escalate the celebration
	total: number,
	phases: { Phase },
	cardStart: number,
	cardEnd: number,
	skipFrom: number?, -- seconds from which the skip button works, nil = no skip button
	camera: string, -- "None" | "Fov" | "Orbit"
	fakeOut: { string }, -- rarity ids the splat colour cycles through
	flashStart: number?,
	flashEnd: number?,
	sky: boolean,
	lowEffects: boolean,
	tracks: { fov: { Key }, dolly: { Key }, orbit: { Key }, shake: { Key } },
}

export type Frame = {
	phase: string,
	done: boolean,
	timeScale: number, -- how slowed the scene should feel (0.2 in the freeze)
	splat: { visible: boolean, scale: number },
	colourPos: number, -- 1-based position along plan.fakeOut (fractional = blending); 0 when no fake-out
	tierMix: number, -- 0 = fake-out colour, 1 = the tier's own colour (after the flash)
	flash: { alpha: number, toTier: number },
	burst: number, -- 0..1 radial paint burst progress (0 when not bursting)
	shake: number, -- 0..1 amplitude, already zero in low effects
	fovDelta: number, -- degrees to add to the base FOV
	dolly: number, -- camera distance multiplier (1 = base)
	orbit: number, -- radians around the creature
	card: { alpha: number, scale: number },
	sky: number, -- 0..1 sky takeover strength
	skipAvailable: boolean,
}

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function seg(t: number, a: number, b: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	return clamp01((t - a) / (b - a))
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

local function easeOutBack(x: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

-- Piecewise track with smoothstep between keys.
local function track(keys: { Key }, t: number): number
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
			local k = smooth(seg(t, a[1], b[1]))
			return a[2] + (b[2] - a[2]) * k
		end
	end
	return keys[n][2]
end
CinematicTimeline.track = track

local FAKE_MYTHIC = { "Common", "Rare", "Epic" } -- grey -> blue -> purple, per the brief
local FAKE_SECRET = { "Common", "Rare", "Epic", "Legendary", "Mythic" }

local function noTracks(): { fov: { Key }, dolly: { Key }, orbit: { Key }, shake: { Key } }
	return { fov = {}, dolly = {}, orbit = {}, shake = {} }
end

export type Opts = {
	cinematic: string,
	seconds: number, -- Config.Rarities cinematicSeconds
	rank: number,
	repeatTame: boolean, -- creature already in the index
	skipSetting: boolean, -- settings.skipCinematics
	lowEffects: boolean,
	quick: boolean?, -- queue is backed up: play the shortest card
	reduced: boolean?, -- reduced motion: shorter fake-out, no orbit
}

local function cardOnly(opts: Opts): Plan
	local total = if opts.rank >= 5 then 2.2 elseif opts.quick then 0.7 else math.clamp(opts.seconds, 0.8, 1.5)
	return {
		id = "Card", total = total,
		phases = { { name = "Splat", t0 = 0, t1 = 0.15 }, { name = "Card", t0 = 0.15, t1 = total - 0.25 }, { name = "Out", t0 = total - 0.25, t1 = total } },
		cardStart = 0.08, cardEnd = total, skipFrom = nil, camera = "None", fakeOut = {},
		sky = false, lowEffects = opts.lowEffects, tracks = noTracks(), rank = opts.rank,
	}
end

function CinematicTimeline.plan(opts: Opts): Plan
	local id = opts.cinematic
	if opts.skipSetting or (opts.quick and id == "Pop") then
		return cardOnly(opts)
	end
	local plan: Plan
	if id == "Flash" then
		local total = math.max(opts.seconds, 2)
		plan = {
			id = id, total = total,
			phases = {
				{ name = "Zoom", t0 = 0, t1 = 0.5 }, { name = "Flash", t0 = 0.5, t1 = 1.0 },
				{ name = "Hold", t0 = 1.0, t1 = total - 0.3 }, { name = "Out", t0 = total - 0.3, t1 = total },
			},
			cardStart = 0.7, cardEnd = total, skipFrom = nil, camera = "Fov", fakeOut = {},
			flashStart = 0.5, flashEnd = 1.0, sky = false, lowEffects = opts.lowEffects,
			tracks = { fov = { { 0, 0 }, { 0.45, -9 }, { 1.0, 3 }, { total, 0 } }, dolly = {}, orbit = {}, shake = { { 0, 0 }, { 0.5, 0.4 }, { 0.9, 0 } } },
		}
	elseif id == "Reveal" then
		local total = math.max(opts.seconds, 3.2)
		plan = {
			id = id, total = total,
			phases = {
				{ name = "PullIn", t0 = 0, t1 = 1.4 }, { name = "SlowMo", t0 = 1.4, t1 = 2.2 },
				{ name = "Flash", t0 = 2.2, t1 = 2.7 }, { name = "Hold", t0 = 2.7, t1 = total - 0.3 },
				{ name = "Out", t0 = total - 0.3, t1 = total },
			},
			cardStart = 2.5, cardEnd = total, skipFrom = nil, camera = "Orbit", fakeOut = {},
			flashStart = 2.2, flashEnd = 2.7, sky = false, lowEffects = opts.lowEffects,
			tracks = {
				fov = { { 0, 0 }, { 1.4, -8 }, { 2.2, -10 }, { 2.35, 4 }, { total, -2 } },
				dolly = { { 0, 1 }, { 1.4, 0.55 }, { total, 0.5 } },
				orbit = if opts.reduced then {} else { { 0, 0 }, { 2.2, 0.1 }, { total, 0.7 } },
				shake = if opts.reduced then {} else { { 0, 0 }, { 2.2, 0.2 }, { 2.4, 0.7 }, { 3.0, 0 } },
			},
		}
	elseif id == "Mythic" or id == "Secret" then
		local secret = id == "Secret"
		local fakeEnd = if secret then 3.4 else 3.0
		if opts.reduced then
			fakeEnd = if secret then 2.4 else 2.0 -- shorter: the colour fake-out is the long part
		end
		local flashEnd = fakeEnd + 1.0
		local total = if opts.reduced then flashEnd + 2.0 else math.max(opts.seconds, flashEnd + 2.2)
		local cardStart = if secret then 5.4 else 4.6
		cardStart = math.min(cardStart, total - 1.6)
		plan = {
			id = id, total = total,
			phases = {
				{ name = "Freeze", t0 = 0, t1 = 1.0 }, { name = "FakeOut", t0 = 1.0, t1 = fakeEnd },
				{ name = "Flash", t0 = fakeEnd, t1 = flashEnd }, { name = "Orbit", t0 = flashEnd, t1 = total - 0.4 },
				{ name = "Out", t0 = total - 0.4, t1 = total },
			},
			cardStart = cardStart, cardEnd = total, skipFrom = nil, camera = "Orbit",
			fakeOut = if secret then FAKE_SECRET else FAKE_MYTHIC,
			flashStart = fakeEnd, flashEnd = flashEnd, sky = secret, lowEffects = opts.lowEffects,
			tracks = {
				fov = { { 0, 0 }, { 1.0, -4 }, { fakeEnd, -14 }, { fakeEnd + 0.25, 6 }, { flashEnd, -6 }, { total, -3 } },
				dolly = { { 0, 1 }, { 1.0, 0.9 }, { fakeEnd, 0.7 }, { flashEnd, 0.8 }, { total - 0.4, 0.55 } },
				orbit = if opts.reduced then {} else { { 0, 0 }, { flashEnd, 0 }, { total - 0.4, math.pi } }, -- reduced: hold the framing
				shake = if opts.reduced then {} else { { 0, 0 }, { 1.0, 0.1 }, { fakeEnd, 1 }, { fakeEnd + 0.4, 0.5 }, { flashEnd, 0 } },
			},
		}
	else -- Pop and anything unknown
		local total = math.clamp(opts.seconds, 0.8, 1.5)
		plan = {
			id = "Pop", total = total,
			phases = {
				{ name = "Splat", t0 = 0, t1 = 0.18 }, { name = "Pop", t0 = 0.18, t1 = 0.45 },
				{ name = "Hold", t0 = 0.45, t1 = total - 0.25 }, { name = "Out", t0 = total - 0.25, t1 = total },
			},
			cardStart = 0.1, cardEnd = total, skipFrom = nil, camera = "None", fakeOut = {},
			sky = false, lowEffects = opts.lowEffects, tracks = noTracks(),
		}
	end
	plan.rank = opts.rank
	-- skip: always offered on repeats after 1 s; a first-time reveal can only be skipped once its card is up
	if plan.total > 1.6 then
		local from = if opts.repeatTame then 1.0 else plan.cardStart
		plan.skipFrom = math.max(1.0, from)
	end
	return plan
end

local function phaseAt(plan: Plan, t: number): string
	for _, p in plan.phases do
		if t < p.t1 then
			return p.name
		end
	end
	return plan.phases[#plan.phases].name
end

function CinematicTimeline.sample(plan: Plan, tIn: number): Frame
	local t = math.clamp(tIn, 0, plan.total)
	local name = phaseAt(plan, t)
	local low = plan.lowEffects
	local n = #plan.fakeOut
	local big = plan.id == "Mythic" or plan.id == "Secret"

	-- time scale feel
	local timeScale = 1
	if name == "Freeze" then
		timeScale = 0.2
	elseif name == "SlowMo" then
		timeScale = 0.3
	end

	-- splat
	local splatVisible = false
	local splatScale = 1
	if big then
		splatVisible = t < (plan.flashStart or 0) + 0.15
		local g = seg(t, 0, plan.flashStart or 1)
		splatScale = 0.6 + 0.5 * g
		if name == "FakeOut" then
			splatScale += 0.08 * math.sin(t * 38) -- pulses while the paint fights back
		end
	elseif plan.id == "Pop" or plan.id == "Card" then
		splatVisible = t < 0.45
		splatScale = 0.5 + 0.9 * smooth(seg(t, 0, 0.3))
	elseif plan.id == "Flash" then
		splatVisible = t < 0.6
		splatScale = 0.6 + 0.8 * smooth(seg(t, 0, 0.5))
	end

	-- colour fake-out
	local colourPos = 0
	if n > 0 then
		local fakeStart = 1.0
		local fakeStop = plan.flashStart or fakeStart
		local p = seg(t, fakeStart, fakeStop)
		colourPos = 1 + p * (n - 1)
	end

	-- flash
	local flashAlpha, toTier, burst, tierMix = 0, 0, 0, 0
	if plan.flashStart and plan.flashEnd then
		local p = seg(t, plan.flashStart, plan.flashEnd)
		if t >= plan.flashStart then
			if p < 0.25 then
				flashAlpha = p / 0.25
			else
				flashAlpha = 1 - (p - 0.25) / 0.75
			end
			toTier = p
			tierMix = smooth(seg(p, 0.2, 0.7))
			burst = p
			if t >= plan.flashEnd then
				tierMix, burst, toTier, flashAlpha = 1, 1, 1, 0
			end
		end
		if plan.id == "Flash" or plan.id == "Reveal" then
			flashAlpha *= 0.7 -- the smaller tiers never blind the player
		end
		if low then
			flashAlpha *= 0.5
		end
	end

	-- card
	local cardIn = seg(t, plan.cardStart, plan.cardStart + 0.3)
	local cardOut = 1 - seg(t, plan.total - 0.25, plan.total)
	local cardAlpha = math.min(smooth(cardIn), cardOut)
	local cardScale = 0.8 + 0.2 * easeOutBack(cardIn)

	-- sky takeover (Secret): ramps in after the flash, fades before the end
	local sky = 0
	if plan.sky and plan.flashEnd then
		sky = smooth(seg(t, plan.flashEnd - 0.5, plan.flashEnd + 1.0)) * (1 - smooth(seg(t, plan.total - 1.2, plan.total)))
	end

	return {
		phase = name,
		done = tIn >= plan.total,
		timeScale = timeScale,
		splat = { visible = splatVisible, scale = splatScale },
		colourPos = colourPos,
		tierMix = tierMix,
		flash = { alpha = flashAlpha, toTier = toTier },
		burst = burst,
		shake = if low then 0 else clamp01(track(plan.tracks.shake, t)),
		fovDelta = track(plan.tracks.fov, t),
		dolly = if #plan.tracks.dolly > 0 then track(plan.tracks.dolly, t) else 1,
		orbit = track(plan.tracks.orbit, t),
		card = { alpha = cardAlpha, scale = cardScale },
		sky = sky,
		skipAvailable = plan.skipFrom ~= nil and t >= (plan.skipFrom :: number) and t < plan.total - 0.3,
	}
end

-- Colour (0xRRGGBB) of the splat. rarityColour(id) looks in Config.Rarities; lerp(a, b, t) mixes two ints.
function CinematicTimeline.splatColour(plan: Plan, frame: Frame, tierColour: number, rarityColour: (string) -> number?, lerp: (number, number, number) -> number): number
	local n = #plan.fakeOut
	if n == 0 then
		return tierColour
	end
	local pos = math.clamp(frame.colourPos, 1, n)
	local i = math.floor(pos)
	local j = math.min(n, i + 1)
	local a = rarityColour(plan.fakeOut[i]) or tierColour
	local b = rarityColour(plan.fakeOut[j]) or tierColour
	local mid = lerp(a, b, smooth(pos - i))
	return lerp(mid, tierColour, frame.tierMix)
end

return CinematicTimeline
