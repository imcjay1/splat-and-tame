--!strict
-- Every sound in the game, in one table (pass 9 audio). Client/Audio/SoundService plays from here; UI/Sounds is the
-- older view of the same data (ids, profiles, cues) built by Client/Audio/SoundTable, so existing callers of
-- UI.Audio.play and Blaster.Sfx.play keep working. Asset sources, creators and why each was picked: docs/audio9.md
-- and assets/audio/README.md. Pure data: Schema.validateSounds checks it, tests/audio9_*.spec.luau pin it.
--
-- Sources (rule, 14 Dec): only audio free to use in any Roblox experience. That is Roblox's own uploads (creator
-- "Roblox") and the licensed libraries Roblox hosts in the Creator Store audio library: APM Music ("APMOfficial",
-- "Courtesy of APM Music") and Pro Sound Effects ("ProSoundEffects", "Courtesy of Pro Sound Effects"). Nothing paid,
-- nothing from other creators. Since 21 Dec the 27 "SnT11" sounds are our own (made with ElevenLabs, approved by Cameron,
-- uploaded free to his account 442654982, sources in assets/audio/sfx11).
--
-- Key fields (all but id optional):
--   id          "rbxassetid://<n>"; "" = none yet (then `fallback` plays, or nothing)
--   group       "Music" | "SFX" | "UI" | "Ambient" (which SoundGroup and which Settings volume row)
--   volume      default play volume when the caller passes none (0..1)
--   trim        multiplies every play of this key: the one place to turn a loud asset down (0..1]
--   pitch       base playback speed (reuse one asset as another sound)
--   pitchVar    plus or minus this fraction of speed per play (0.05 = 5 percent)
--   volVar      volume dips by up to this fraction per play (never louder than asked)
--   comboStep   semitones climbed per play while plays keep coming inside comboWindow seconds (comboMax steps)
--   maxActive   most live copies of this key at once
--   cooldown    least seconds between two plays of this key (on top of the 8 a second limit)
--   duck        seconds the music is held down when this key plays (centre moments)
--   loop        a looping bed (Audio.loop / SoundService.loop only)
--   fallback    key to play while this one has no id (one level, no chains)

export type Group = "Music" | "SFX" | "UI" | "Ambient"
export type Entry = {
	id: string,
	group: Group,
	volume: number?,
	trim: number?,
	pitch: number?,
	pitchVar: number?,
	volVar: number?,
	comboStep: number?,
	comboMax: number?,
	comboWindow: number?,
	maxActive: number?,
	cooldown: number?,
	duck: number?,
	loop: boolean?,
	fallback: string?,
}

local Sounds = {}

-- The four mix groups, their SoundGroup names (SplatSfx and SplatMusic predate pass 9; other code may parent to
-- them) and the PlayerData.settings field holding each volume (pass 9, additive). The on/off switches stay as they were:
-- settings.music silences Music, settings.sfx silences SFX, UI and Ambient.
Sounds.groups = { "Music", "SFX", "UI", "Ambient" } :: { Group }
Sounds.groupInstance = { Music = "SplatMusic", SFX = "SplatSfx", UI = "SplatUi", Ambient = "SplatAmbient" } :: { [string]: string }
Sounds.volumeSetting = { Music = "volMusic", SFX = "volSfx", UI = "volUi", Ambient = "volAmbient" } :: { [string]: string }
Sounds.switchSetting = { Music = "music", SFX = "sfx", UI = "sfx", Ambient = "sfx" } :: { [string]: string }
-- The Settings volume rows step through these (0 = muted, 1 = as mixed).
Sounds.volumeSteps = { 0, 0.25, 0.5, 0.75, 1 }
Sounds.defaultVolume = 1

-- Mix levels. duckDepth: how far music drops under centre moments (0.4 = 40 percent quieter).
Sounds.mix = { duckDepth = 0.4, duckAttack = 0.2, duckRelease = 0.8, loopFadeIn = 1.5, loopFadeOut = 1.5, perSecond = 8 }

-- Default volumes callers use (kept from the 12 Dec README).
Sounds.volumes = { music = 0.3, ui = 0.5, coinTick = 0.35, penIncomeTick = 0.25, cinematic = 0.8 }

Sounds.keys = {
	------------------------------------------------------------------ UI
	uiClick = { id = "rbxassetid://105685404978579", group = "UI", volume = 0.5, pitchVar = 0.04, volVar = 0.1, maxActive = 3, cooldown = 0.03 },
	uiOpen = { id = "rbxassetid://111691940434158", group = "UI", volume = 0.6, pitchVar = 0.03, maxActive = 2 },
	uiClose = { id = "rbxassetid://82464881988881", group = "UI", volume = 0.6, pitchVar = 0.03, maxActive = 2 },
	-- pass 9: a tab change is its own small sound, so it does not read as "a button did something"
	uiTab = { id = "rbxassetid://110891682599853", group = "UI", volume = 0.45, pitchVar = 0.03, maxActive = 2, cooldown = 0.05 },
	-- pass 9: switches. Played at pitch 1.12 for on and 0.9 for off (SoundService.toggle)
	uiToggle = { id = "rbxassetid://71077962678764", group = "UI", volume = 0.55, maxActive = 2, cooldown = 0.05 },
	toast = { id = "rbxassetid://100704220745978", group = "UI", volume = 0.6, pitchVar = 0.02, maxActive = 2 },
	coinTick = { id = "rbxassetid://84195470196038", group = "UI", volume = 0.35, pitchVar = 0.015, volVar = 0.1, comboStep = 0.5, comboMax = 9, comboWindow = 0.4, maxActive = 4 },
	coinBurst = { id = "rbxassetid://94939931069574", group = "SFX", volume = 0.9, trim = 0.85, maxActive = 3 },
	upgradeBuy = { id = "rbxassetid://105680684754065", group = "UI", volume = 0.85, trim = 0.85, maxActive = 2 },
	denied = { id = "rbxassetid://102104615523711", group = "UI", volume = 0.5, maxActive = 2, cooldown = 0.15 },
	goalDone = { id = "rbxassetid://94284383954813", group = "SFX", volume = 0.8, trim = 0.9, maxActive = 1 },
	flockTick = { id = "rbxassetid://15675059323", group = "UI", volume = 0.5, pitchVar = 0.03, maxActive = 2 },
	penIncomeTick = { id = "rbxassetid://15675059323", group = "UI", volume = 0.25, pitchVar = 0.03, volVar = 0.1, maxActive = 2 },
	-- pass 9: a generic "you got something" (a redeemed code, BoostRows); plays goalDone's sting until it has its own
	reward = { id = "rbxassetid://101327032997756", group = "SFX", volume = 0.7, trim = 0.85, maxActive = 1, cooldown = 0.3, fallback = "goalDone" },
	-- pass 9 (coordinator list, 14 Dec): achievement complete, a Team Tame toast, the Stage Stamp thud, the gate card's
	-- "Hold to open" charge (stops if the hold is let go), and keys reserved for retention9's gift, spin and event start
	achievementDone = { id = "rbxassetid://100992821078873", group = "SFX", volume = 0.75, trim = 0.85, maxActive = 1, cooldown = 1, duck = 3, fallback = "goalDone" },
	teamTame = { id = "rbxassetid://9045808250", group = "SFX", volume = 0.5, trim = 0.8, pitch = 1.08, maxActive = 1, cooldown = 2, fallback = "goalDone" },
	stampThud = { id = "rbxassetid://9119909107", group = "SFX", volume = 0.75, pitch = 0.9, pitchVar = 0.03, maxActive = 1, cooldown = 0.2, fallback = "impact" },
	gateHold = { id = "rbxassetid://9119816710", group = "SFX", volume = 0.45, pitch = 1.8, trim = 0.85, maxActive = 1, cooldown = 0.2 },
	giftOpen = { id = "rbxassetid://9116422213", group = "SFX", volume = 0.8, trim = 0.85, maxActive = 1, cooldown = 0.3, fallback = "chestOpen" },
	spinTick = { id = "rbxassetid://15675032796", group = "UI", volume = 0.4, pitch = 1.3, pitchVar = 0.02, maxActive = 4, cooldown = 0.03 },
	spinWin = { id = "", group = "SFX", volume = 0.85, maxActive = 1, duck = 3, fallback = "jingleEpic" },
	eventStart = { id = "", group = "SFX", volume = 0.85, maxActive = 1, cooldown = 2, duck = 2, fallback = "gateFanfare" },
	-- pass 9: the player's level-up celebration (Notify's staged LevelUp); ducks the music for its length
	levelUpFanfare = { id = "rbxassetid://88910269486290", group = "SFX", volume = 0.85, trim = 0.85, maxActive = 1, cooldown = 1, duck = 4, fallback = "goalDone" },

	------------------------------------------------------------------ cinematic beats
	splatPop = { id = "rbxassetid://12222152", group = "SFX", volume = 0.9, maxActive = 2 },
	tameCommon = { id = "rbxassetid://113055859242379", group = "SFX", volume = 0.8, maxActive = 1 },
	flashStinger = { id = "rbxassetid://15675043410", group = "SFX", volume = 0.9, trim = 0.9, maxActive = 1 },
	freezeSuck = { id = "rbxassetid://9120768247", group = "SFX", volume = 0.9, trim = 0.9, maxActive = 1, duck = 2.5 },
	riser = { id = "rbxassetid://9119816710", group = "SFX", volume = 1, trim = 0.85, maxActive = 1, duck = 3 },
	impact = { id = "rbxassetid://9113551983", group = "SFX", volume = 1, trim = 0.8, maxActive = 1, duck = 2 },
	orbitWhoosh = { id = "rbxassetid://15675012262", group = "SFX", volume = 0.9, maxActive = 1 },
	skyRumble = { id = "rbxassetid://9120018172", group = "SFX", volume = 1, trim = 0.75, maxActive = 1, duck = 4.5 },
	bannerRare = { id = "rbxassetid://9038514384", group = "SFX", volume = 0.8, trim = 0.9, maxActive = 1, duck = 4 },
	flockWarning = { id = "rbxassetid://9113652301", group = "SFX", volume = 0.8, trim = 0.8, maxActive = 1 },
	flockStart = { id = "rbxassetid://9120769674", group = "SFX", volume = 0.9, trim = 0.85, maxActive = 1 },

	------------------------------------------------------------------ tame jingle (pass 9): one note per rarity step
	-- jingleNote climbs a major arpeggio, one more note per rarity rank (Sounds.jingle); Epic and up end on a sting.
	jingleNote = { id = "rbxassetid://9119802009", group = "SFX", volume = 0.45, maxActive = 8 },
	jingleEpic = { id = "rbxassetid://77084779232879", group = "SFX", volume = 0.8, trim = 0.85, maxActive = 1, duck = 3 },
	jingleLegendary = { id = "rbxassetid://136728211694563", group = "SFX", volume = 0.85, trim = 0.85, maxActive = 1, duck = 5 },

	------------------------------------------------------------------ gameplay
	blasterFire = { id = "rbxassetid://9119669618", group = "SFX", volume = 0.55, pitchVar = 0.06, volVar = 0.12, maxActive = 4 },
	paintHit = { id = "rbxassetid://9120589933", group = "SFX", volume = 0.7, pitchVar = 0.07, volVar = 0.15, comboStep = 0.5, comboMax = 6, comboWindow = 1.1, maxActive = 4 },
	creatureFlee = { id = "rbxassetid://9119198140", group = "SFX", volume = 0.7, pitchVar = 0.08, volVar = 0.15, maxActive = 3 },
	bubbleLaunch = { id = "rbxassetid://9112872239", group = "SFX", volume = 0.8, pitchVar = 0.04, maxActive = 3 },
	muzzlePop = { id = "rbxassetid://15675055424", group = "SFX", pitch = 1.6, pitchVar = 0.06, volVar = 0.12, trim = 0.5, maxActive = 3 },
	bubblePop = { id = "rbxassetid://9112872239", group = "SFX", pitch = 1.35, pitchVar = 0.12, volVar = 0.2, trim = 0.7, maxActive = 5 },
	fleePuff = { id = "rbxassetid://15675012262", group = "SFX", pitch = 1.5, pitchVar = 0.1, volVar = 0.15, trim = 0.5, maxActive = 3 },
	-- pass 9: coins landing on the player (chest coins and others' coin bursts): a quick bright tick that climbs
	coinPickup = { id = "rbxassetid://84195470196038", group = "SFX", volume = 0.4, pitchVar = 0.02, volVar = 0.1, comboStep = 1, comboMax = 6, comboWindow = 0.35, maxActive = 4, cooldown = 0.04 },
	-- pass 9: a pet's attack lands (PetShotFx from your own pets): an airy flick, quiet so a team of four never nags
	petAttack = { id = "rbxassetid://15674975792", group = "SFX", volume = 0.35, pitch = 1.4, pitchVar = 0.1, volVar = 0.2, trim = 0.8, maxActive = 3, cooldown = 0.12 },
	-- pass 9: a Rare or better creature spawns near you (positional, from the creature)
	rareSpawn = { id = "rbxassetid://97752120126845", group = "SFX", volume = 0.8, pitchVar = 0.04, maxActive = 2, cooldown = 3 },
	-- pass 9: the egg hatch (UI/Hatch plays these by name from HatchModel.SOUNDS; each falls back to an older key if
	-- removed). Cracks climb while they keep coming; the reveal escalates by rarity (hatchReveal<Rarity>).
	hatchDrop = { id = "rbxassetid://15675028888", group = "SFX", volume = 0.6, pitch = 1.1, pitchVar = 0.04, maxActive = 3 },
	hatchWobble = { id = "rbxassetid://15675032796", group = "SFX", volume = 0.4, pitch = 0.75, pitchVar = 0.08, maxActive = 3, cooldown = 0.05 },
	hatchCrack = { id = "rbxassetid://74272529834510", group = "SFX", volume = 0.7, pitchVar = 0.04, trim = 0.85, comboStep = 2, comboMax = 3, comboWindow = 1.2, maxActive = 3 },
	hatchRiser = { id = "rbxassetid://9119816710", group = "SFX", volume = 0.7, trim = 0.85, maxActive = 1, duck = 3 },
	hatchBurst = { id = "rbxassetid://9116420738", group = "SFX", volume = 0.8, trim = 0.85, maxActive = 3, duck = 2.5 },
	hatchNew = { id = "rbxassetid://15675016548", group = "SFX", volume = 0.7, maxActive = 1 },
	hatchRevealCommon = { id = "rbxassetid://113055859242379", group = "SFX", volume = 0.8, maxActive = 3 },
	hatchRevealUncommon = { id = "rbxassetid://15675055424", group = "SFX", volume = 0.8, pitch = 1.12, maxActive = 3 },
	hatchRevealRare = { id = "rbxassetid://97752120126845", group = "SFX", volume = 0.8, maxActive = 3 },
	hatchRevealEpic = { id = "rbxassetid://77084779232879", group = "SFX", volume = 0.8, trim = 0.85, maxActive = 1, duck = 3 },
	hatchRevealLegendary = { id = "rbxassetid://136728211694563", group = "SFX", volume = 0.85, trim = 0.85, maxActive = 1, duck = 5 },
	hatchRevealMythic = { id = "rbxassetid://9038514384", group = "SFX", volume = 0.85, trim = 0.9, maxActive = 1, duck = 4 },
	hatchRevealSecret = { id = "rbxassetid://9038514384", group = "SFX", volume = 0.9, pitch = 0.9, trim = 0.9, maxActive = 1, duck = 5 },
	-- pass 9: fuse success (Notify PetFused) and rebirth (the rebirths count going up)
	fuseSuccess = { id = "rbxassetid://9116426727", group = "SFX", volume = 0.8, trim = 0.85, maxActive = 1, cooldown = 0.5, duck = 3 },
	rebirthSwell = { id = "rbxassetid://9116426815", group = "SFX", volume = 0.85, trim = 0.85, maxActive = 1, cooldown = 2, duck = 4 },

	-- pass 9 game feel (Config.Combat.feelSounds, played by Blaster.Sfx.cue: a key with no id plays its fallback). Three
	-- get their own asset now; the rest keep the sound feel/juice9 picked, through the fallback.
	critStop = { id = "", group = "SFX", maxActive = 2, fallback = "impact" },
	tameSpin = { id = "", group = "SFX", maxActive = 2, fallback = "orbitWhoosh" },
	tameBurst = { id = "", group = "SFX", maxActive = 3, fallback = "splatPop" },
	tameBurstBig = { id = "rbxassetid://9116420738", group = "SFX", trim = 0.85, maxActive = 1, duck = 2 },
	newSpeciesStamp = { id = "rbxassetid://9119909107", group = "SFX", pitchVar = 0.03, maxActive = 1, cooldown = 0.3 },
	comboStep = { id = "rbxassetid://9119802009", group = "SFX", volVar = 0.08, maxActive = 3, cooldown = 0.04 },
	comboCoins = { id = "", group = "SFX", maxActive = 2, fallback = "coinBurst" },
	-- feel/juice9b: the TEAM TAME stamp; the same wood smack as the other stamps, a touch brighter
	teamTameStamp = { id = "rbxassetid://9119909107", group = "SFX", pitch = 1.1, pitchVar = 0.03, maxActive = 1, cooldown = 0.3, fallback = "flockSparkle" },
	comboBreak = { id = "", group = "SFX", maxActive = 1, fallback = "uiClose" },

	------------------------------------------------------------------ world FX and feedback moments
	thunder = { id = "rbxassetid://9120018172", group = "Ambient", pitch = 0.95, pitchVar = 0.05, trim = 0.85, maxActive = 2 },
	gateFanfare = { id = "rbxassetid://1844584907", group = "SFX", volume = 0.9, trim = 0.9, maxActive = 1, duck = 2, fallback = "goalDone" },
	stageBanner = { id = "rbxassetid://1848287311", group = "SFX", volume = 0.9, trim = 0.9, maxActive = 1, duck = 2.5, fallback = "goalDone" },
	chestOpen = { id = "rbxassetid://117547454204337", group = "SFX", volume = 0.9, trim = 0.85, maxActive = 2 },
	petLevelUp = { id = "rbxassetid://9116424101", group = "SFX", volume = 0.7, trim = 0.8, maxActive = 2 },
	gliderWhoosh = { id = "rbxassetid://9114156829", group = "SFX", volume = 0.9, trim = 0.8, maxActive = 1, fallback = "orbitWhoosh" },
	-- no free boing under 1 s from an accepted creator turned up; the fallback keeps it audible
	bounceBoing = { id = "", group = "SFX", volume = 0.9, pitchVar = 0.08, volVar = 0.1, trim = 0.8, maxActive = 2, fallback = "bubbleLaunch" },

	-- pass 9: the gate-opening sequence's beats (World VFX's GateFxBeat): the barrier shatters, the path sweeps open,
	-- the confetti pops. The gateFanfare (music) plays over them from the unlock itself.
	gateShatter = { id = "rbxassetid://9114592102", group = "SFX", volume = 0.7, pitch = 1.15, pitchVar = 0.04, trim = 0.7, maxActive = 1, cooldown = 0.5 },
	gatePath = { id = "rbxassetid://15675046931", group = "SFX", volume = 0.7, maxActive = 1, cooldown = 0.5 },
	gateConfetti = { id = "rbxassetid://15675055424", group = "SFX", volume = 0.7, pitch = 1.25, pitchVar = 0.05, maxActive = 1, cooldown = 0.5 },

	------------------------------------------------------------------ pass 11 (sfx11): ElevenLabs family, C major marimba/bell. id "" until the
	-- upload lands (docs: briefs/sfx11_inventory.md); each plays its fallback meanwhile. Paste ids into these rows.
	LuckSpin = { id = "rbxassetid://108943485939258", group = "SFX", volume = 0.8, maxActive = 1, fallback = "orbitWhoosh" },
	LuckLand_Gold = { id = "rbxassetid://130988155227578", group = "SFX", volume = 0.9, maxActive = 1, duck = 2, fallback = "jingleEpic" },
	LuckLand_Rainbow = { id = "rbxassetid://84051200723063", group = "SFX", volume = 0.95, maxActive = 1, duck = 3, fallback = "jingleLegendary" },
	TreeNodeBuy = { id = "rbxassetid://111128090074440", group = "UI", volume = 0.7, maxActive = 2, fallback = "upgradeBuy" },
	TreeBranchUnlock = { id = "rbxassetid://87581506666707", group = "SFX", volume = 0.8, maxActive = 1, duck = 1.5, fallback = "goalDone" },
	Reveal = { id = "rbxassetid://114717652810335", group = "SFX", volume = 0.9, maxActive = 1, duck = 2.5, fallback = "flashStinger" },
	Jackpot = { id = "rbxassetid://115491275059320", group = "SFX", volume = 1, maxActive = 1, duck = 5, fallback = "jingleLegendary" },

	------------------------------------------------------------------ loops (beds)
	rainLoop = { id = "rbxassetid://9112854469", group = "Ambient", trim = 0.25, loop = true },
	flockSparkle = { id = "rbxassetid://9120750073", group = "SFX", trim = 0.2, loop = true },
	-- pass 9: one ambient bed per island plus the hub (Sounds.beds), and the waterfall emitters (Sounds.waterfall)
	bedHub = { id = "rbxassetid://9112832288", group = "Ambient", trim = 0.6, loop = true },
	bedMeadow = { id = "rbxassetid://9112779471", group = "Ambient", trim = 0.5, loop = true },
	bedCandy = { id = "rbxassetid://9112832297", group = "Ambient", trim = 0.5, loop = true },
	bedCrystal = { id = "rbxassetid://9112761455", group = "Ambient", trim = 0.55, loop = true },
	bedStorm = { id = "rbxassetid://9125443744", group = "Ambient", trim = 0.4, loop = true },
	waterfallLoop = { id = "rbxassetid://9120552418", group = "Ambient", trim = 0.7, loop = true },

	------------------------------------------------------------------ music (one long library track per island)
	musicHub = { id = "rbxassetid://9038622067", group = "Music", loop = true },
	musicMeadow = { id = "rbxassetid://1839993539", group = "Music", loop = true },
	musicCandy = { id = "rbxassetid://1842373862", group = "Music", loop = true },
	musicCrystal = { id = "rbxassetid://9046743045", group = "Music", loop = true },
	musicStorm = { id = "rbxassetid://9039705206", group = "Music", loop = true },
} :: { [string]: Entry }

-- Tame jingle (pass 9). The reveal moment of every tame plays `notes[rank]` notes of jingleNote, climbing `scale`
-- (semitones over the asset's own pitch) `gap` seconds apart, each a little louder; ranks with a sting play it
-- after the last note. Starts at the cinematic's reveal (its Flash, else its Card or Pop phase).
Sounds.jingle = {
	key = "jingleNote",
	scale = { 0, 4, 7, 12, 16, 19, 24 }, -- a major arpeggio, two octaves
	notes = { 1, 2, 3, 4, 5, 6, 7 }, -- by rarity rank: Common 1 .. Secret 7
	gap = 0.085,
	volume = 0.4,
	volumeStep = 0.04,
	stings = { [4] = "jingleEpic", [5] = "jingleLegendary", [6] = "jingleLegendary", [7] = "jingleLegendary" } :: { [number]: string },
	stingGap = 0.12, -- after the last note
	revealPhases = { "Flash", "Card", "Pop" },
}

-- Ambient beds by island (AmbientZone ids; "Home" is the hub). Crossfaded over `fade` seconds at `volume`.
Sounds.beds = {
	byIsland = { Home = "bedHub", Meadow = "bedMeadow", Candy = "bedCandy", Crystal = "bedCrystal", Storm = "bedStorm" } :: { [string]: string },
	volume = 0.35,
	fade = 2.5,
}

-- Waterfalls (pass 9): kit pieces (tag KitPiece) whose KitId contains a pattern get a looping positional emitter;
-- only the `maxEmitters` nearest within `radius` studs play at once. Frozen falls stay silent on purpose.
Sounds.waterfall = {
	key = "waterfallLoop",
	patterns = { Waterfall = 1, ToffeeFall = 0.8 } :: { [string]: number }, -- pattern -> playback speed (toffee is slower)
	silent = { "IceFall", "FrozenFall" },
	maxEmitters = 3,
	radius = 110,
	rollOffMin = 12,
	rollOffMax = 90,
	volume = 0.7,
	refresh = 1, -- seconds between nearest-emitter picks
}

-- Rare spawn cue (pass 9): a wild creature of `minRank` or better appearing within `radius` studs. World VFX's
-- RareSpawnSeen event (first sight, by Uid) drives it; Moments only watches LiveCreature itself without that event.
Sounds.rareSpawn = { key = "rareSpawn", minRank = 3, radius = 180, loudRank = 5, loudVolume = 1, volume = 0.7 }

-- Gate-opening beats (World VFX's GateFxBeat beat name -> key).
Sounds.gateBeats = { shatter = "gateShatter", path = "gatePath", confetti = "gateConfetti" } :: { [string]: string }

-- Cinematic id -> ordered cue list { time in seconds, sound key, volume }. Times match CinematicTimeline.
Sounds.cues = {
	Card = { { 0.05, "splatPop", 0.8 } },
	Pop = { { 0.1, "splatPop", 0.9 }, { 0.2, "tameCommon", 0.8 } },
	Flash = { { 0.05, "splatPop", 0.9 }, { 0.5, "flashStinger", 1 } },
	Reveal = { { 0.05, "splatPop", 1 }, { 1.4, "freezeSuck", 0.9 }, { 2.2, "flashStinger", 1 }, { 2.3, "impact", 1 } },
	Mythic = { { 0.05, "freezeSuck", 1 }, { 1.0, "riser", 1 }, { 3.0, "impact", 1 }, { 4.0, "orbitWhoosh", 0.9 } },
	Secret = { { 0.05, "freezeSuck", 1 }, { 1.0, "riser", 1 }, { 3.4, "impact", 1 }, { 4.4, "skyRumble", 1 }, { 4.5, "orbitWhoosh", 0.9 } },
} :: { [string]: { { any } } }

return Sounds
