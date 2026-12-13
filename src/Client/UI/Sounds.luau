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
		-- world FX (reuse proven assets at a different pitch, see profiles; empty = still to source, README "To source")
		muzzlePop = "rbxassetid://15675055424", -- tameCommon's cute pop, pitched up and short
		bubblePop = "rbxassetid://9112872239", -- bubbleLaunch's asset, pitched up
		fleePuff = "rbxassetid://15675012262", -- orbitWhoosh's asset, pitched up and quiet
		thunder = "rbxassetid://9120018172", -- skyRumble's asset, pitched down a touch
		rainLoop = "rbxassetid://9112854469", -- loop: Rain On Water 1 (ProSoundEffects, 61 s)
		flockSparkle = "rbxassetid://9120750073", -- loop: Wind Chimes 3 (ProSoundEffects, 41 s)
		-- feedback moments (12 Dec). bounceBoing stays empty: no free boing under 1 s from an accepted creator turned up
		-- in search_asset; `fallback` below keeps the old sound so nothing goes silent.
		gateFanfare = "rbxassetid://1844584907", -- Glamour Fanfare 7 (APMOfficial)
		stageBanner = "rbxassetid://1848287311", -- The Little Things - Hit (APMOfficial, 2 s)
		chestOpen = "rbxassetid://9116421639", -- Magic Transformation 8 (SFX) (ProSoundEffects, 1.5 s)
		petLevelUp = "rbxassetid://9116424101", -- Magic Transformation 36 (SFX) (ProSoundEffects, 1.5 s)
		gliderWhoosh = "rbxassetid://9114156829", -- Doppler Whooshes Crackly Airy Bursts 2 (ProSoundEffects, 2.2 s)
		bounceBoing = "",
		-- music: one long library track per island, looped with a faded seam (see Music)
		musicMeadow = "rbxassetid://1839993539",
		musicCandy = "rbxassetid://1842373862",
		musicCrystal = "rbxassetid://9046743045",
		musicStorm = "rbxassetid://9039705206",
	},
	-- A key with no id plays this key instead (one level, no chains).
	fallback = {
		gateFanfare = "goalDone", stageBanner = "goalDone",
		gliderWhoosh = "orbitWhoosh", bounceBoing = "bubbleLaunch",
	} :: { [string]: string },
	-- Default volumes (assets/audio/README.md). Callers may pass their own.
	volumes = {
		music = 0.3, ui = 0.5, coinTick = 0.35, penIncomeTick = 0.25, cinematic = 0.8,
	},
	-- Mix levels. duckDepth: how far music drops during cinematics and rare reveals (0.4 = 40 percent quieter).
	mix = { duckDepth = 0.4, duckAttack = 0.2, duckRelease = 0.8, loopFadeIn = 1.5, loopFadeOut = 1.5 },
	-- Per-key mix. trim multiplies whatever volume the caller passes (the one place to turn a loud asset down);
	-- the AudioMix.Profile fields add variation and combo climbs; maxActive caps concurrent instances of the key;
	-- duck holds the music down for that many seconds when the key plays (rare reveals; cinematics also duck on
	-- the CinematicStarted and CinematicEnded events). Trims are by description only, nobody has listened yet.
	profiles = {
		-- repetitive: jitter so a run never sounds machine-gunned
		blasterFire = { pitchJitter = 0.06, volumeJitter = 0.12, maxActive = 4 },
		paintHit = { pitchJitter = 0.07, volumeJitter = 0.15, comboStep = 0.5, comboMax = 6, comboWindow = 1.1, maxActive = 4 },
		coinTick = { pitchJitter = 0.015, volumeJitter = 0.1, comboStep = 0.5, comboMax = 9, comboWindow = 0.4, maxActive = 4 },
		uiClick = { pitchJitter = 0.04, volumeJitter = 0.1, maxActive = 3 },
		penIncomeTick = { pitchJitter = 0.03, volumeJitter = 0.1, maxActive = 2 },
		flockTick = { pitchJitter = 0.03, maxActive = 2 },
		uiOpen = { pitchJitter = 0.03, maxActive = 2 },
		uiClose = { pitchJitter = 0.03, maxActive = 2 },
		toast = { pitchJitter = 0.02, maxActive = 2 },
		denied = { maxActive = 2 },
		creatureFlee = { pitchJitter = 0.08, volumeJitter = 0.15, maxActive = 3 },
		-- world FX: reused assets at another pitch
		muzzlePop = { pitch = 1.6, pitchJitter = 0.06, volumeJitter = 0.12, trim = 0.5, maxActive = 3 },
		bubblePop = { pitch = 1.35, pitchJitter = 0.12, volumeJitter = 0.2, trim = 0.7, maxActive = 5 },
		bubbleLaunch = { pitchJitter = 0.04, maxActive = 3 },
		fleePuff = { pitch = 1.5, pitchJitter = 0.1, volumeJitter = 0.15, trim = 0.5, maxActive = 3 },
		thunder = { pitch = 0.95, pitchJitter = 0.05, trim = 0.85, maxActive = 2 },
		rainLoop = { trim = 0.25 },
		flockSparkle = { trim = 0.2 },
		-- loud assets and big moments: trimmed, capped, and duck the music
		coinBurst = { trim = 0.85, maxActive = 3 },
		upgradeBuy = { trim = 0.85, maxActive = 2 },
		goalDone = { trim = 0.9, maxActive = 1 },
		-- feedback moments: one at a time each; the fanfare and banner duck the music a little, boing and whoosh repeat
		gateFanfare = { trim = 0.9, maxActive = 1, duck = 2 },
		stageBanner = { trim = 0.9, maxActive = 1, duck = 2.5 },
		chestOpen = { trim = 0.85, maxActive = 2 },
		petLevelUp = { trim = 0.8, maxActive = 2 },
		gliderWhoosh = { trim = 0.8, maxActive = 1 },
		bounceBoing = { pitchJitter = 0.08, volumeJitter = 0.1, trim = 0.8, maxActive = 2 },
		flockWarning = { trim = 0.8, maxActive = 1 },
		flockStart = { trim = 0.85, maxActive = 1 },
		bannerRare = { trim = 0.9, maxActive = 1, duck = 4 },
		splatPop = { maxActive = 2 },
		tameCommon = { maxActive = 1 },
		flashStinger = { trim = 0.9, maxActive = 1 },
		freezeSuck = { trim = 0.9, maxActive = 1, duck = 2.5 },
		riser = { trim = 0.85, maxActive = 1, duck = 3 },
		impact = { trim = 0.8, maxActive = 1, duck = 2 },
		orbitWhoosh = { maxActive = 1 },
		skyRumble = { trim = 0.75, maxActive = 1, duck = 4.5 },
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
