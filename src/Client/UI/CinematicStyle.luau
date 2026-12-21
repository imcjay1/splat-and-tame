--!strict
-- The few looks of the unlock moment that are not per rank (those are in CinematicTimeline). Pure data.

local CinematicStyle = {
	-- How far the colour is held back before a Mythic or Secret burst (ColorCorrection saturation). A hint, not a grade.
	drain = 0.16,
	-- The tint UI/Sky puts on for another player's Secret (Banners), and the owner's own. 21 Dec: these were 0.55,
	-- -0.08 and 0.25 and turned the whole world red. The sky is not the show; the animal is.
	skyTakeover = {
		tintStrength = 0.04,
		brightnessDip = 0,
		saturationBoost = 0.02,
	},
	gap = 0.15, -- seconds between two queued moments
}

return CinematicStyle
