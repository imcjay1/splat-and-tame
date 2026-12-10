--!strict
-- Per-tier celebration presets (spec 5.1 and 5.2): how loud each rarity is, as plain numbers. Pure.
-- Each tier is at least as loud as the one below in every column (tests assert it), so a Rare never out-shouts an Epic.
-- Rank is Config.Rarities rank: 1 Common, 2 Uncommon, 3 Rare, 4 Epic, 5 Legendary, 6 Mythic, 7 Secret.

local Celebration = {}

export type Preset = {
	rank: number,
	coins: number, -- Motion.flyTo icons
	confetti: number, -- pieces from the card (0 = none)
	edgeGlow: number, -- 0..1 screen-edge glow strength at its peak
	edgeSeconds: number, -- in and out time of that glow
	vignette: number, -- 0..1 darkening at the screen edges
	flashPeak: number, -- multiplier on the timeline's flash alpha
	rays: number, -- 0 none, 0.5 soft, 1 full
	shine: boolean, -- a shine pass sweeps the card
	shineEvery: number?, -- seconds between passes while the card is held (nil = once)
	iconPop: boolean, -- the creature icon pops in (Rare and up)
	cardEntry: string, -- "slide" (from above) | "scale"
	cardFrom: number, -- start scale for "scale" entries
	tierSlam: boolean, -- the tier word slams in (Legendary and up); Epic pops instead
	slamShake: number, -- px of landing shake
	hudHidden: boolean,
	letterbox: boolean,
	slowMo: boolean,
	big: boolean, -- Mythic and Secret: the full reveal
}

local COINS = { 5, 6, 8, 10, 16, 20, 20 }
local CONFETTI = { 0, 8, 12, 24, 40, 50, 70 }
local EDGE = { 0, 0, 0.3, 0.5, 0.4, 0.6, 0.6 }
local EDGE_SECONDS = { 0, 0, 0.5, 0.8, 1.0, 1.0, 1.0 }
local VIGNETTE = { 0, 0, 0, 0.6, 0.5, 0.55, 0.7 }
local FLASH = { 0, 0, 0, 0.5, 0.7, 1.0, 1.0 }
local RAYS = { 0, 0, 0, 0.5, 1, 1, 1 }

-- opts: lowEffects (fewer particles, no rays), reduced (no shake, no slam, no confetti, no slow motion),
-- isFirst (the first tame gets Rare-level extras and the big coin count).
function Celebration.forRank(rankIn: number, opts: { lowEffects: boolean?, reduced: boolean?, isFirst: boolean? }?): Preset
	local o = opts or {}
	local rank = math.clamp(math.floor(rankIn), 1, 7)
	local p: Preset = {
		rank = rank,
		coins = COINS[rank],
		confetti = CONFETTI[rank],
		edgeGlow = EDGE[rank],
		edgeSeconds = EDGE_SECONDS[rank],
		vignette = VIGNETTE[rank],
		flashPeak = FLASH[rank],
		rays = RAYS[rank],
		shine = rank >= 3,
		shineEvery = if rank >= 5 then 1.5 else nil,
		iconPop = rank >= 3,
		cardEntry = if rank >= 4 then "scale" else "slide",
		cardFrom = if rank >= 6 then 0.7 else 0.6,
		tierSlam = rank >= 5,
		slamShake = if rank >= 6 then 6 elseif rank == 5 then 4 else 0,
		hudHidden = rank >= 5,
		letterbox = rank >= 5,
		slowMo = rank >= 5,
		big = rank >= 6,
	}
	if o.isFirst and rank <= 2 then
		-- onboarding: the first Common feels like a Rare (shine, 12 confetti) with 18 coins
		p.shine, p.iconPop, p.confetti, p.coins = true, true, 12, 18
	end
	if o.lowEffects then
		p.confetti = math.floor(p.confetti / 2)
		p.coins = math.min(p.coins, 5)
		p.rays = 0
	end
	if o.reduced then
		p.confetti = 0
		p.slamShake = 0
		p.slowMo = false
		p.shineEvery = nil
		p.tierSlam = false
		p.flashPeak = math.min(p.flashPeak, 0.35)
	end
	return p
end

return Celebration
