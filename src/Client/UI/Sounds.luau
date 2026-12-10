--!strict
-- Every sound id in the game, in one table (ids from assets/audio/sounds.json). An empty string = no asset:
-- Audio.play skips it silently. Creatures' client reads the gameplay keys from here.

local Sounds = {
	ids = {
		-- UI
		uiClick = "rbxassetid://15675032796",
		uiOpen = "rbxassetid://15675024286",
		uiClose = "rbxassetid://15675037413",
		toast = "rbxassetid://9119802009",
		coinTick = "rbxassetid://9126073064",
		coinBurst = "rbxassetid://9113704271",
		upgradeBuy = "rbxassetid://9040476898",
		denied = "rbxassetid://15675075163",
		goalDone = "rbxassetid://9045808250",
		flockTick = "rbxassetid://15675059323", -- same asset as penIncomeTick (golden flock warning tick)
		-- cinematic beats
		splatPop = "rbxassetid://12222152",
		tameCommon = "rbxassetid://15675055424",
		flashStinger = "rbxassetid://15675043410",
		freezeSuck = "rbxassetid://9120768247",
		riser = "rbxassetid://9119816710",
		impact = "rbxassetid://9113551983",
		orbitWhoosh = "rbxassetid://15675012262",
		skyRumble = "rbxassetid://9120018172",
		bannerRare = "rbxassetid://9038514384",
		flockWarning = "rbxassetid://9113652301",
		flockStart = "rbxassetid://9120769674",
		-- gameplay (the Creatures client reads these too)
		blasterFire = "rbxassetid://9119669618",
		paintHit = "rbxassetid://9120589933",
		creatureFlee = "rbxassetid://9119198140",
		bubbleLaunch = "rbxassetid://9112872239",
		penIncomeTick = "rbxassetid://15675059323",
		-- music: one long library track per island, looped with a faded seam (see Music)
		musicMeadow = "rbxassetid://1839993539",
		musicCandy = "rbxassetid://1842373862",
		musicCrystal = "rbxassetid://9046743045",
		musicStorm = "rbxassetid://9039705206",
	},
	-- Default volumes (assets/audio/README.md). Callers may pass their own.
	volumes = {
		music = 0.3, ui = 0.5, coinTick = 0.35, penIncomeTick = 0.25, cinematic = 0.8,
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
