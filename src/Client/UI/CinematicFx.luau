--!strict
-- Pure screen-layer tracks and one-off events for the tame cinematics (spec 5.1 and 5.2): letterbox, vignette,
-- saturation, edge glow, the centre tier word, the Secret double flash, card pose, and a sorted event list the runtime
-- fires as time passes. Builds on CinematicTimeline's Plan (phase times, fake-out) and Celebration's Preset.
-- No Roblox types and no requires, so Lune tests it.

local CinematicFx = {}

export type Event = { t: number, kind: string, arg: any? }
export type Layers = {
	letterbox: number, -- 0 off .. 1 fully in
	vignette: number, -- 0..1 darkness at the edges
	saturation: number, -- ColorCorrection saturation delta (0 or negative)
	skyDim: number, -- Sky brightness delta (Secret pre-darken)
	edge: { amount: number, rarity: string? }, -- screen-edge glow; rarity = which tier colour
	flash: { alpha: number, mode: string, mix: number }?, -- own flash curve (Mythic, Secret); nil = use Timeline.sample
	title: { alpha: number, scale: number, shake: number }, -- the big centre tier word
	slamDone: boolean,
}
export type CardPose = { alpha: number, scale: number, dy: number }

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
local function outBack(x: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end
local function inBack(x: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return c3 * x * x * x - c1 * x * x
end
local function outQuad(x: number): number
	return 1 - (1 - x) * (1 - x)
end
local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end
CinematicFx.outBack, CinematicFx.inBack = outBack, inBack

local function isBig(plan: any): boolean
	return plan.id == "Mythic" or plan.id == "Secret"
end

-- Slam: scale `from` -> 1 over `dur` with backIn, then a decaying shake of `shakePx` for 0.2 s. t is time since the slam
-- began. Reduced motion: no scale travel and no shake, the caller fades alpha instead.
function CinematicFx.slam(t: number, from: number, dur: number, shakePx: number, reduced: boolean): (number, number)
	if reduced then
		return 1, 0
	end
	local k = seg(t, 0, dur)
	local scale = lerp(from, 1, inBack(k))
	local shake = 0
	if t >= dur and t < dur + 0.2 then
		local life = 1 - (t - dur) / 0.2
		shake = shakePx * life * math.sin((t - dur) * 90)
	end
	return scale, shake
end

-- Times of the fake-out colour changes: one per colour, spread across the fake-out (Mythic 3, Secret 5).
function CinematicFx.ticks(plan: any): { number }
	local n = #plan.fakeOut
	local out: { number } = {}
	if n == 0 or not plan.flashStart then
		return out
	end
	local span = (plan.flashStart :: number) - 1.0
	for i = 1, n do
		table.insert(out, 1.0 + (i - 1) * span / n)
	end
	return out
end

-- 1-based index of the fake-out colour showing at t (0 before the first tick).
function CinematicFx.tickIndex(plan: any, t: number): number
	local idx = 0
	for i, at in CinematicFx.ticks(plan) do
		if t >= at then
			idx = i
		end
	end
	return idx
end

-- Sorted one-off events. preset = Celebration.Preset, oddsTarget = odds shown on the card (rank 4 and up), or nil.
function CinematicFx.events(plan: any, preset: any, oddsTarget: number?): { Event }
	local ev: { Event } = {}
	local function add(t: number, kind: string, arg: any?)
		table.insert(ev, { t = math.clamp(t, 0, plan.total), kind = kind, arg = arg })
	end
	local id: string = plan.id
	local cs: number = plan.cardStart
	if id ~= "Mythic" and id ~= "Secret" then
		add(0.2, "coins", preset.coins)
	end
	if id == "Mythic" or id == "Secret" then
		add(0, "hudHide")
		for i, at in CinematicFx.ticks(plan) do
			add(at, "tick", i)
			if id == "Secret" and i >= 4 then
				add(at + 0.05, "crackle", i)
			end
		end
		local fs: number = plan.flashStart
		add(fs + 0.05, "blobs")
		add(fs + 0.1, "slam")
		add(plan.flashEnd, "rays", preset.rays)
		add(cs, "cardTitle")
		add(cs + 0.1, "odds", oddsTarget)
		add(plan.flashEnd + 0.7, "confetti", preset.confetti)
		add(cs + 0.7, "shine")
		add(plan.total - 0.4, "hudShow")
		add(plan.total - 0.4, "coins", preset.coins) -- the big reveals pay out at shot 5, from the creature
	elseif id == "Reveal" then
		add(0, "hudHide")
		add(cs + 0.05, "slam")
		add(cs, "rays", preset.rays)
		add(cs + 0.1, "confetti", preset.confetti)
		add(cs + 0.1, "iconPop")
		local at = cs + 0.3
		while at < plan.total - 0.4 do
			add(at, "shine")
			at += preset.shineEvery or 1.5
		end
		add(plan.total - 0.35, "hudShow")
	elseif id == "Flash" then
		add(cs, "rays", preset.rays)
		add(cs + 0.1, "tierPop")
		add(cs + 0.1, "iconPop")
		add(cs + 0.12, "confetti", preset.confetti)
		add(cs + 0.3, "shine")
	else -- Pop and Card
		if preset.iconPop then
			add(cs + 0.1, "iconPop")
		end
		if preset.confetti > 0 then
			add(cs + 0.12, "confetti", preset.confetti)
		end
		if preset.shine then
			add(cs + 0.3 - 0.08, "shine") -- 0.3 s after the card starts moving
		end
	end
	table.sort(ev, function(a, b)
		if a.t == b.t then
			return a.kind < b.kind
		end
		return a.t < b.t
	end)
	return ev
end

-- The Secret double flash and the Mythic fast flash, as time since flashStart. Reduced: one capped aurora flash.
local function bigFlash(plan: any, dt: number, reduced: boolean): { alpha: number, mode: string, mix: number }
	if plan.id == "Secret" then
		if reduced then
			local a = if dt < 0.1 then seg(dt, 0, 0.1) * 0.35 else 0.35 * (1 - seg(dt, 0.1, 0.7))
			return { alpha = a, mode = "aurora", mix = 1 }
		end
		if dt < 0.06 then
			return { alpha = seg(dt, 0, 0.06), mode = "white", mix = 0 }
		elseif dt < 0.12 then
			return { alpha = 1, mode = "white", mix = 0 }
		elseif dt < 0.2 then
			return { alpha = 0.6, mode = "black", mix = 0 }
		end
		return { alpha = 1 - seg(dt, 0.2, 0.8), mode = "aurora", mix = 1 }
	end
	-- Mythic: white in 0.06, held 0.06, then fading into the tier colour and gone by 0.6
	local peak = if reduced then 0.35 else 1
	if dt < 0.06 then
		return { alpha = seg(dt, 0, 0.06) * peak, mode = "white", mix = 0 }
	elseif dt < 0.12 then
		return { alpha = peak, mode = "white", mix = 0 }
	end
	return { alpha = peak * (1 - seg(dt, 0.12, 0.6)), mode = "tier", mix = seg(dt, 0.12, 0.45) }
end

-- Continuous tracks at time t. preset = Celebration.Preset.
function CinematicFx.layers(plan: any, preset: any, tIn: number, reduced: boolean): Layers
	local t = math.clamp(tIn, 0, plan.total)
	local id: string = plan.id
	local total: number = plan.total
	local L: Layers = {
		letterbox = 0, vignette = 0, saturation = 0, skyDim = 0, edge = { amount = 0, rarity = nil }, flash = nil,
		title = { alpha = 0, scale = 1, shake = 0 }, slamDone = false,
	}
	local outK = 1 - smooth(seg(t, total - 0.4, total - 0.1))
	if id == "Mythic" or id == "Secret" then
		local secret = id == "Secret"
		local fs: number, fe: number = plan.flashStart, plan.flashEnd
		L.letterbox = outQuad(seg(t, 0, 0.3)) * outK
		L.vignette = (if secret then 0.7 else 0.55) * smooth(seg(t, 0, 1.0)) * outK
		local sat = if secret then -0.6 else -0.35
		L.saturation = sat * smooth(seg(t, 0, 1.0)) * (1 - smooth(seg(t, fs, fs + 0.25)))
		if secret then
			L.skyDim = -0.05 * smooth(seg(t, 0.5, 1.5)) * outK
		end
		-- edge glow: switches colour with the fake-out at 0.6, then settles on the tier at 0.4
		local idx = CinematicFx.tickIndex(plan, t)
		if t < fs then
			if idx > 0 then
				L.edge = { amount = 0.6, rarity = plan.fakeOut[idx] }
			end
		else
			L.edge = { amount = 0.4 * outK * (1 - 0.5 * seg(t, fe, fe + 1.0)), rarity = id }
		end
		if t >= fs and t < fs + 0.8 then
			L.flash = bigFlash(plan, t - fs, reduced)
		end
		-- the big centre tier word: slams in just after the flash and hands over to the card
		local slamAt = fs + 0.1
		if t >= slamAt then
			local scale, shake = CinematicFx.slam(t - slamAt, 2.4, 0.18, preset.slamShake or 6, reduced)
			local alpha = if reduced then seg(t - slamAt, 0, 0.2) else 1
			-- the word is gone by the time the card's own tier plate arrives, so the tier is never shown twice
			-- (QA 11 Dec issue 5); the card fades in from cardStart
			alpha *= 1 - seg(t, plan.cardStart - 0.3, plan.cardStart)
			L.title = { alpha = alpha, scale = scale, shake = shake }
			L.slamDone = t - slamAt >= 0.18
		end
	elseif id == "Reveal" then
		L.letterbox = outQuad(seg(t, 0, 0.3)) * outK
		L.vignette = preset.vignette * smooth(seg(t, 0, 0.5)) * outK
		local fs: number = plan.flashStart
		L.edge = { amount = preset.edgeGlow * smooth(seg(t, fs, fs + 0.4)) * outK, rarity = "Legendary" }
	elseif id == "Flash" then
		local fs: number = plan.flashStart
		-- vignette and edge glow come in with the flash and ease out over preset.edgeSeconds
		local pulse = smooth(seg(t, fs, fs + 0.15)) * (1 - smooth(seg(t, fs + 0.15, fs + 0.15 + preset.edgeSeconds)))
		L.vignette = preset.vignette * pulse
		L.edge = { amount = preset.edgeGlow * pulse, rarity = "Epic" }
	elseif preset.edgeGlow > 0 then
		-- Rare: edge glow 0.5 s in, 0.5 s out around the card entrance
		local a = plan.cardStart
		local k = smooth(seg(t, a, a + preset.edgeSeconds)) * (1 - smooth(seg(t, a + preset.edgeSeconds, a + preset.edgeSeconds * 2)))
		L.edge = { amount = preset.edgeGlow * k, rarity = "Rare" }
	end
	return L
end

-- Card pose: alpha, scale and a vertical offset in design px. Pop tiers slide down from above (y -40 to 0, 0.24 s
-- back), Epic and up scale in (0.6 or 0.7 to 1, back). Exit: Pop 0.18 s fade, others scale to 0.9 and fade 0.25 s.
function CinematicFx.cardPose(plan: any, preset: any, tIn: number, reduced: boolean): CardPose
	local t = math.clamp(tIn, 0, plan.total)
	local cs: number = plan.cardStart
	local slide = preset.cardEntry == "slide"
	local exitLen = if slide then 0.18 else 0.25
	local out = seg(t, plan.total - exitLen, plan.total)
	local pose: CardPose = { alpha = 0, scale = 1, dy = 0 }
	if slide then
		local k = seg(t, cs, cs + 0.24)
		local move = if reduced then smooth(k) else outBack(k)
		pose.alpha = math.min(clamp01((t - cs) / 0.12), 1 - out)
		pose.dy = -40 * (1 - move) - 10 * out
	else
		local len = if plan.id == "Mythic" or plan.id == "Secret" then 0.32 else 0.3
		local k = seg(t, cs, cs + len)
		local move = if reduced then smooth(k) else outBack(k)
		pose.alpha = math.min(smooth(seg(t, cs, cs + 0.15)), 1 - out)
		pose.scale = lerp(preset.cardFrom, 1, move) * lerp(1, 0.9, smooth(out))
	end
	return pose
end

return CinematicFx
