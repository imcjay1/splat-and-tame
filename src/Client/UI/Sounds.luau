--!strict
-- Every sound id in the UI, in one table. Empty string = no asset yet: Audio.play skips it silently.
-- The art lead delivers audio; paste the "rbxassetid://..." ids here and nothing else changes.

local Sounds = {
	ids = {
		uiClick = "",
		uiOpen = "",
		uiClose = "",
		toast = "",
		coinTick = "",
		coinBurst = "",
		upgradeBuy = "",
		denied = "",
		goalDone = "",
		-- cinematic beats
		splatPop = "",
		tameCommon = "", -- the big first-tame sound
		flashStinger = "",
		freezeSuck = "",
		riser = "",
		impact = "",
		orbitWhoosh = "",
		skyRumble = "",
		bannerRare = "",
		flockWarning = "",
		flockStart = "",
	},
	-- Cinematic id -> ordered cue list { time in seconds, sound key, volume }. Times match CinematicTimeline.
	cues = {
		Card = { { 0.05, "splatPop", 0.8 } },
		Pop = { { 0.1, "splatPop", 0.9 }, { 0.2, "tameCommon", 0.8 } },
		Flash = { { 0.05, "splatPop", 0.9 }, { 0.5, "flashStinger", 1 } },
		Reveal = { { 0.05, "splatPop", 1 }, { 1.4, "freezeSuck", 0.9 }, { 2.2, "flashStinger", 1 }, { 2.3, "impact", 1 } },
		Mythic = { { 0.05, "freezeSuck", 1 }, { 1.0, "riser", 1 }, { 3.0, "impact", 1 }, { 4.0, "orbitWhoosh", 0.9 } },
		Secret = { { 0.05, "freezeSuck", 1 }, { 1.0, "riser", 1 }, { 3.4, "impact", 1 }, { 4.4, "skyRumble", 1 }, { 4.5, "orbitWhoosh", 0.9 } },
	},
	-- Volume group names for the music / sfx settings.
	groups = { music = "music", sfx = "sfx" },
}

return Sounds
