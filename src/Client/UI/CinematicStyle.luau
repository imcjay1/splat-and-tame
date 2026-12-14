--!strict
-- Per-tier look for the tame cinematics, in one table so the art lead's colours and audio plug in without
-- touching code. Rarity colours always come from Config.Rarities; this holds the extras. Pure data.
-- Audio: cue lists live in Sounds.cues, ids in Sounds.ids.

local CinematicStyle = {
	flashFrom = 0xFFFFFF, -- the flash starts white and ends on the tier colour
	-- Paintbox (pass 7): the card is white paper with ink text; odds read in gold's text tone (Theme7 gold.onLight)
	card = {
		panel = 0xFFF8EA,
		panelAlpha = 0, -- transparency of the card fill (0 = solid)
		title = 0x1B1D42,
		oddsText = 0x8A5200,
	},
	camera = {
		baseFov = 70,
		-- orbit radius = max(minDistance, creature extent * distanceScale); height as a fraction of extent
		minDistance = 9,
		distanceScale = 2.0,
		maxDistance = 28, -- a 13-stud Secret still frames inside this; farther just shrinks the creature
		heightScale = 0.45,
		minHeight = 2.5,
		lookAtHeightScale = 0.4,
		fallbackDistance = 12,
	},
	skyTakeover = {
		tintStrength = 0.55, -- ColorCorrection tint blend at full strength
		brightnessDip = -0.08,
		saturationBoost = 0.25,
	},
	-- Particle counts for the splat burst; low effects uses the second column.
	burst = { full = 28, low = 10 },
	coinBurst = { first = 18, normal = 8, low = 5 },
	-- Seconds a tame card needs before the next cinematic may start (queue spacing).
	gap = 0.15,
}

return CinematicStyle
