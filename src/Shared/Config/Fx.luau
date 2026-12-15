--!strict
-- In-world gameplay VFX tuning (pass 4, src/Client/Fx). Pure data: no requires, no Roblox globals, so Lune
-- loads it by path and the design pass can tune every number here without touching the runtime.
-- Colours are 0xRRGGBB. Sizes and distances are studs, times are seconds.
-- Not registered in Config/init.luau on purpose (client-only presentation): the client requires
-- ReplicatedStorage.Shared.Config.Fx directly.

local Fx = {}

---------------------------------------------------------------- textures
-- Image ids already uploaded (copied from Blaster/FxAssets, Ambient/AmbientAssets and UI/Assets so this
-- layer stays self-contained). "" = not uploaded yet: the runtime falls back to `fallback`, then to the
-- engine's default particle. New PNGs live in assets/fx/ and wait for the orchestrator to upload them.
Fx.textures = {
	glow_soft = "rbxassetid://104232649234650",
	sparkle_4pt = "rbxassetid://83192469847470",
	vfx_ring = "rbxassetid://75522847875581",
	vfx_paint_droplet = "rbxassetid://101862432438231",
	vfx_splat_burst = "rbxassetid://87205148359759",
	vfx_smoke_puff = "rbxassetid://83241854516944",
	vfx_aurora_ribbon = "rbxassetid://72465618148443",
	vfx_paint_streak = "rbxassetid://133008465933849",
	amb_petal = "rbxassetid://134653847447436",
	amb_sprinkle = "rbxassetid://129131339057200",
	amb_snowflake = "rbxassetid://100697158401716",
	amb_rain_streak = "rbxassetid://102906577146913",
	amb_lightning_bolt = "rbxassetid://112644777216484",
	coin = "rbxassetid://97640140219326", -- the HUD coin icon, used on coin billboards
	-- new in pass 4 (assets/fx/*.png, uploaded as Images 13 Dec 2026)
	fx_confetti = "rbxassetid://137023336689465",
	fx_sky_beam = "rbxassetid://132084941750482",
	fx_rain_sheet = "rbxassetid://132004004620541",
	fx_wind_streak = "rbxassetid://120920243487165",
	fx_guide_chevrons = "rbxassetid://139928571339459",
}

-- When a pass-4 texture has no id yet, draw with this one instead.
Fx.fallback = {
	fx_confetti = "sparkle_4pt",
	fx_sky_beam = "glow_soft",
	fx_rain_sheet = "amb_rain_streak",
	fx_wind_streak = "vfx_paint_streak",
	fx_guide_chevrons = "vfx_paint_streak",
}

---------------------------------------------------------------- budget
-- Live-particle cap for this layer (the older Blaster and Ambient layers keep their own budgets).
Fx.budget = {
	caps = { desktop = 300, tablet = 200, phone = 120 },
	-- A request at a priority may fill the cap up to this share. Lower priorities stop earlier, so a tame
	-- always has room even when the ambience is busy. Continuous emitters (standing loads) are squeezed
	-- first when the room runs out, highest priority served first.
	priorities = { cinematic = 4, tame = 3, reward = 2, ambient = 1 },
	-- ambient 0.45 (pass 9, was 0.35): waterfalls and under-island clouds joined the camera ambience. Standing
	-- ambient loads never block a burst above them (they are squeezed on the next rebalance), so this only lets
	-- the quiet scenes be fuller.
	ceilings = { cinematic = 1.0, tame = 0.9, reward = 0.75, ambient = 0.45 },
	lowScale = 0.5, -- Low effects halves the cap and every burst
	lowAmbient = 0.25, -- and keeps only a quarter of the ambience (layers marked lowOff go entirely)
	minBurst = 1, -- a granted burst is never below this unless the room is zero
}

-- Pools of reusable instances, per kind. Beyond `max` free entries, a released instance is destroyed.
Fx.pools = { burst = 24, ring = 10, orb = 12, coin = 40, beam = 6, light = 4 }

-- Trails and Highlights are not particles: they have their own caps.
Fx.caps = {
	trails = { desktop = 14, tablet = 10, phone = 6 },
	highlights = 10, -- Roblox draws at most 31 Highlights in total; other layers use some
	auras = { desktop = 10, tablet = 8, phone = 5 }, -- creatures that hold an Fx aura at once (nearest first)
	skyBeams = { desktop = 4, tablet = 3, phone = 2 },
	lights = { desktop = 4, tablet = 2, phone = 0 },
}

---------------------------------------------------------------- rarity ladder
Fx.rarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }

-- One profile per rarity. Every number climbs with the rank (a Lune test pins that), so a Secret tame is
-- always the biggest moment. colours: { main, light, deep }. Secret never uses its near-black base colour.
-- splat: burst particles at the creature; ring: shock-ring end size; swirl: orbiting trails and inward
-- particles around the bubble; trail: flight trail width and lifetime; stream: sparkle particles per
-- second behind the bubble; arrive: burst at the pen; light: PointLight brightness (0 = none).
Fx.rarity = {
	Common = { colours = { 0xC9CED6, 0xEEF1F5, 0x9AA2AF }, splat = 10, ring = 8, swirlTrails = 1, swirl = 8,
		trailWidth = 0.8, trailLife = 0.25, stream = 0, arrive = 8, light = 0, shake = 0, prism = false },
	Uncommon = { colours = { 0x5BD46B, 0x93F29F, 0x2C9E40 }, splat = 14, ring = 9, swirlTrails = 1, swirl = 10,
		trailWidth = 1.0, trailLife = 0.3, stream = 0, arrive = 10, light = 0, shake = 0, prism = false },
	Rare = { colours = { 0x3DA5FF, 0x86CCFF, 0x1C6BDB }, splat = 20, ring = 11, swirlTrails = 2, swirl = 14,
		trailWidth = 1.2, trailLife = 0.35, stream = 4, arrive = 14, light = 0, shake = 0, prism = false },
	Epic = { colours = { 0xB45CFF, 0xD9A3FF, 0x7629DB }, splat = 28, ring = 13, swirlTrails = 3, swirl = 20,
		trailWidth = 1.5, trailLife = 0.45, stream = 8, arrive = 20, light = 1.2, shake = 0.1, prism = false },
	Legendary = { colours = { 0xFFB31A, 0xFFE36B, 0xFF8400 }, splat = 40, ring = 16, swirlTrails = 4, swirl = 28,
		trailWidth = 1.9, trailLife = 0.55, stream = 12, arrive = 28, light = 2, shake = 0.2, prism = false },
	Mythic = { colours = { 0xFF4FA3, 0xFF9AD5, 0xA23CFF }, splat = 56, ring = 20, swirlTrails = 5, swirl = 36,
		trailWidth = 2.3, trailLife = 0.7, stream = 18, arrive = 40, light = 3, shake = 0.35, prism = true },
	Secret = { colours = { 0x7A3CFF, 0x3FE0D0, 0xFF4FA3 }, splat = 72, ring = 24, swirlTrails = 6, swirl = 44,
		trailWidth = 2.8, trailLife = 0.85, stream = 24, arrive = 52, light = 4, shake = 0.5, prism = true },
}

-- Someone else's tame nearby plays at this share of the counts (no light, no shake).
Fx.othersScale = 0.4
Fx.othersRange = 160 -- and only when it starts within this many studs of the camera

---------------------------------------------------------------- tame moment
Fx.tame = {
	splatLife = { 0.35, 0.7 },
	splatSpeed = { 12, 26 },
	ringTime = 0.45,
	swirlTime = 0.75, -- orbiting trails spiral in over this long
	swirlRadius = 1.7, -- x bubble radius at the start
	swirlTurns = 1.6,
	arriveLife = { 0.5, 0.9 },
	myWindow = 1.5, -- a TameResult within this many seconds of the bubble marks it as the local player's
}

---------------------------------------------------------------- wild creature auras (spot rare ones)
-- ring: a subtle flat ground ring under the creature; sparkles: rate of slow sparkles around the body;
-- beam: a light column to the sky (Mythic and Secret), seen from across the island.
-- Pass 9: every Rare+ gets a rarity-coloured sky beam so it reads from across the island. beamScale scales the
-- beam's width, height and strength (Rare a thin hint, Secret the full column); the device cap (caps.skyBeams)
-- still applies, rarest first, so a phone never draws more than 2.
Fx.aura = {
	Rare = { ring = true, ringAlpha = 0.65, sparkles = 1.5, beam = true, beamScale = 0.45 },
	Epic = { ring = true, ringAlpha = 0.55, sparkles = 2.5, beam = true, beamScale = 0.6 },
	Legendary = { ring = true, ringAlpha = 0.45, sparkles = 3.5, beam = true, beamScale = 0.8 },
	Mythic = { ring = true, ringAlpha = 0.4, sparkles = 4.5, beam = true, beamScale = 1 },
	Secret = { ring = true, ringAlpha = 0.35, sparkles = 5.5, beam = true, beamScale = 1.15 },
}
Fx.auraRange = 220 -- creatures further away get no ring or sparkles
Fx.beamRange = 900 -- sky beams show this far
Fx.beam = { height = 260, width = 3.2, widthTop = 0.6, alpha = 0.35, pulse = 2.5, textureSpeed = 0.4 }
Fx.ringPulse = 2.2 -- seconds per breathe of the ground ring
Fx.auraRefresh = 0.5 -- seconds between nearest-first re-ranks

---------------------------------------------------------------- variants
-- Saved finish ids and the names players see (Config.RarityTables.variants): WetPaint IS Shiny, Prism IS Gold.
-- Aurora and Stormglass are roll-only variants and get their own shimmer too. A model's variant is read
-- from its PetVariant attribute first, then Finish. Looks follow assets/creatures/pass4_variants.json
-- (art/pets4): rate is particles per second on desktop, phoneRate and lowRate replace it there. The rate
-- also climbs with the variant's RarityTables petMultiplier (rateByPower: rate x (mult / baseMult) ^ 0.5).
Fx.variantOfFinish = { WetPaint = "Shiny", Prism = "Gold", Aurora = "Aurora", Stormglass = "Stormglass",
	Shiny = "Shiny", Gold = "Gold" }
Fx.variantFinish = { Shiny = "WetPaint", Gold = "Prism", Aurora = "Aurora", Stormglass = "Stormglass" }
Fx.variant = {
	Shiny = { kind = "shimmer", colours = { 0xFFFFFF, 0xBFF6FF }, rate = 6, phoneRate = 4, lowRate = 2, life = { 0.6, 1.0 },
		size = 0.35, speed = { 0.4, 0.8 }, light = 0xFFFFFF, lightMin = 0.6, lightMax = 1.2, lightRange = 7, pulseEvery = 3.5,
		pulseTime = 0.5, hueSpeed = 0.25, fill = 0.72, outline = 0.55, prism = true, baseMult = 1.5 },
	Gold = { kind = "sheen", colours = { 0xFFF4C4, 0xFFD86A }, rate = 3, phoneRate = 2, lowRate = 1, life = { 0.4, 0.7 },
		size = 0.45, speed = { 0, 0.2 }, light = 0xFFD86A, lightMin = 0.7, lightMax = 1.1, lightRange = 8, pulseEvery = 4,
		pulseTime = 0.5, colour = 0xFFD54A, glint = 0xFFF3B0, fill = 0.78, fillPeak = 0.5, outline = 0.45,
		sweepEvery = 4.0, sweepTime = 0.35, baseMult = 2.5 },
	Aurora = { kind = "shimmer", colours = { 0x7A3CFF, 0x3FE0D0, 0xFF4FA3 }, rate = 7, phoneRate = 4, lowRate = 2, life = { 0.8, 1.3 },
		size = 0.4, speed = { 0.3, 0.7 }, light = 0x3FE0D0, lightMin = 0.6, lightMax = 1.4, lightRange = 9, pulseEvery = 3,
		pulseTime = 0.6, hueSpeed = 0.12, fill = 0.75, outline = 0.4, prism = true, baseMult = 4 },
	Stormglass = { kind = "sheen", colours = { 0xE1EBFA, 0x9AD8FF }, rate = 6, phoneRate = 4, lowRate = 2, life = { 0.2, 0.4 },
		size = 0.4, speed = { 1, 3 }, light = 0x9AD8FF, lightMin = 0.5, lightMax = 1.6, lightRange = 9, pulseEvery = 2.2,
		pulseTime = 0.25, colour = 0x9CB6D0, glint = 0xFFFFFF, fill = 0.8, fillPeak = 0.5, outline = 0.35,
		sweepEvery = 2.2, sweepTime = 0.25, baseMult = 6 },
}
Fx.variantRange = 120 -- variant FX pause on models further than this from the camera
Fx.variantLights = { desktop = 6, tablet = 3, phone = 0 }

---------------------------------------------------------------- star pips (fusion stars 1..5)
-- Read from the model's Star (or PetStar) attribute, or from EquippedPets for follower pets.
Fx.stars = { max = 5, pip = 0.55, gap = 0.08, above = 1.2, colour = 0xFFD84D, maxDistance = 70, ink = 0x1B1B2F }

---------------------------------------------------------------- pets
Fx.pet = {
	trailLife = 0.3, trailWidth = 0.55, -- x the pet's size
	trailAlpha = 0.55, othersTrails = true, -- other players' pets get trails too (not on Low effects)
	shotSpeed = 260, -- matches the paint glob in Blaster/Effects so the two read as one shot
	shotSize = 0.5, shotTrailLife = 0.14,
	impact = { Common = 6, Uncommon = 7, Rare = 8, Epic = 10, Legendary = 12, Mythic = 14, Secret = 16 },
	levelUp = { sparkles = 18, ringSize = 7, life = 0.9 },
	listenPetShotFx = true, -- Fx is the only drawer of CombatNet.PetShotFx (Blaster keeps hit numbers only)
	shotRange = 150, -- pet shots further than this from the camera are not drawn
	phoneOthersBusy = 0.6, -- on phone, other players' pet shots are dropped once live particles pass this share of the cap
}

Fx.fuse = {
	orbs = 3, orbSize = 1.1, radius = 5, spinTime = 1.3, turns = 2.2, -- orbs circle in and merge
	flashTime = 0.18, flashLight = 8, flashSparkles = 50, revealRing = 18, revealSparkles = 36,
	distance = 9, -- studs in front of the player when no forge is near
	forgeRange = 40,
	actionColours = { Star = 0xFFE36B, Shiny = 0x9AF0FF, Gold = 0xFFC93C },
}

---------------------------------------------------------------- unlock and guide beams
-- unlock: a beam drops from the sky onto something that just unlocked (forge, shrine, gate), then a ring
-- and sparkles. guide: the onboarding guide beam's look (Fx.guideBeam or Fx.styleGuideBeam): a scrolling
-- chevron strip from the player to the target.
Fx.unlockBeam = { height = 120, width = 6, time = 1.6, drop = 0.25, colour = 0xFFE36B, colour2 = 0xFFFFFF, ringSize = 18,
	sparkles = 30 }
Fx.guide = { tex = "fx_guide_chevrons", colour = 0x8FF0D0, colour2 = 0xFFFFFF, width = 1.6, textureLength = 3, speed = 1.2,
	alpha = 0.15, light = 0.6, curve = 6, endRing = 5, endPulse = 1.4 }

---------------------------------------------------------------- player progression
Fx.levelUp = { pillarHeight = 46, pillarWidth = 7, pillarTime = 1.4, ringSize = 26, ringTime = 0.7,
	sparkles = 40, colour = 0xFFE36B, colour2 = 0xFFFFFF }
Fx.nodeUnlock = { sparks = 22, ringSize = 9, colour = 0x8E81FF, life = { 0.4, 0.8 } }
Fx.stageGate = { burst = 40, confetti = 60, ringSize = 30, confettiColours = { 0xFF8FC7, 0xFFE36B, 0x86EE92, 0x86CCFF, 0xD9A3FF },
	life = { 1.6, 2.6 }, height = 6 }

---------------------------------------------------------------- rewards
Fx.coins = {
	max = { desktop = 18, tablet = 14, phone = 9 }, -- coin billboards per burst
	size = 1.4, burstTime = 0.35, burstSpeed = { 14, 24 }, gravity = 50,
	magnetAccel = 160, magnetMax = 90, arriveDist = 2.2, maxTime = 2.4,
	perCoin = 25, -- coins value one billboard stands for before the count caps (log scale above)
}
Fx.chest = { burst = 30, ringSize = 12, colour = 0xFFC93C, coins = 12 }
Fx.offline = { height = 22, spread = 14, waves = 3, waveGap = 0.25, coinsPerWave = { desktop = 8, tablet = 6, phone = 4 },
	joinDelay = 2.5 }

---------------------------------------------------------------- ambient (camera-local)
-- Emitters live in one box that follows the camera; nothing spawns far from it. rate is particles per
-- second on desktop; tablet and phone use deviceScale. lowOff layers are removed on Low effects.
-- legacy = true marks a layer the older src/Client/Ambient already draws; it stays off while that
-- system runs (its AmbientBox exists) so the two never double up.
Fx.ambient = {
	box = { x = 70, y = 26, z = 56, ahead = 26, up = 8 },
	follow = 0.1,
	deviceScale = { desktop = 1, tablet = 0.7, phone = 0.45 },
	crossfade = 1, -- short, so a switch never shows two islands at once for long (Studio review 3)
	islands = {
		-- Hub: fireflies round the home plots. duskFloor keeps a few out in the hub's afternoon light; the full
		-- swarm comes with dusk (ClockTime past `dusk.start`). Pollen over the hub is the older Ambient layer's.
		Home = {
			{ id = "fireflies", tex = "glow_soft", colour = { 0xD9FF7A, 0xFFF59A }, size = { 0.26, 0.38 }, life = { 3, 5 },
				speed = { 0.3, 0.9 }, accel = { 0, 0.15, 0 }, light = 1, rate = 5, dusk = true, duskFloor = 0.45,
				alpha = { 0.1, 1 }, lowOff = true },
		},
		Meadow = {
			{ id = "pollen", tex = "glow_soft", colour = { 0xFFF3B0, 0xFFE38A }, size = { 0.12, 0.22 }, life = { 5, 8 },
				speed = { 0.2, 0.6 }, accel = { 0.2, 0.15, 0 }, light = 0.6, rate = 6, alpha = { 0.3, 1 } },
			{ id = "fireflies", tex = "glow_soft", colour = { 0xD9FF7A, 0xFFF59A }, size = { 0.28, 0.4 }, life = { 3, 5 },
				speed = { 0.4, 1.0 }, accel = { 0, 0.1, 0 }, light = 1, rate = 5, dusk = true, alpha = { 0.1, 1 }, lowOff = true },
			{ id = "petals", tex = "amb_petal", colour = { 0xFFC09A, 0xFFE9A0, 0xFFFFFF }, size = { 0.35, 0.6 }, life = { 6, 9 },
				speed = { 1, 2 }, accel = { 0.6, -0.5, 0.3 }, rotSpeed = { -90, 90 }, rate = 6, legacy = true },
		},
		Candy = {
			{ id = "sugar", tex = "sparkle_4pt", colour = { 0xFFFFFF, 0xFFE6F4 }, size = { 0.25, 0 }, life = { 0.5, 0.9 },
				speed = { 0, 0.3 }, light = 1, rate = 8 },
			{ id = "sprinkles", tex = "amb_sprinkle", colour = { 0xFF8FC7, 0x8FF0D0, 0xFFF1A8, 0x9AD8FF }, size = { 0.22, 0.34 },
				life = { 5, 8 }, speed = { 0.3, 0.8 }, accel = { 0.1, 0.25, 0 }, rotSpeed = { -60, 60 }, rate = 5 },
		},
		Crystal = {
			{ id = "glints", tex = "sparkle_4pt", colour = { 0xE6F4FF, 0xC9B6FF }, size = { 0.35, 0 }, life = { 0.35, 0.6 },
				speed = { 0, 0.1 }, light = 1, rate = 6 },
			{ id = "motes", tex = "glow_soft", colour = { 0xBFE6FF, 0x8FBFF5 }, size = { 0.1, 0.2 }, life = { 6, 9 },
				speed = { 0.2, 0.5 }, accel = { 0.25, 0.05, 0.1 }, light = 0.5, rate = 6, alpha = { 0.4, 1 } },
			-- floating shards: the 4-point sparkle squashed tall reads as a slow-turning crystal sliver
			{ id = "shards", tex = "sparkle_4pt", colour = { 0xE6F4FF, 0x9AD8FF, 0xC9B6FF }, size = { 0.55, 0.4 }, life = { 5, 8 },
				speed = { 0.1, 0.35 }, accel = { 0.05, 0.22, 0.05 }, light = 0.7, rate = 2.5, squash = 1.2, rotSpeed = { -25, 25 },
				alpha = { 0.25, 1 }, lowOff = true },
		},
		Storm = {
			{ id = "sheets", tex = "fx_rain_sheet", colour = { 0xC8D6EA }, size = { 6, 9 }, life = { 0.9, 1.2 },
				speed = { 40, 48 }, dir = { 0.18, -1, 0 }, alpha = { 0.75, 1 }, rate = 3, orient = "VelocityParallel", lowOff = true },
			{ id = "wind", tex = "fx_wind_streak", colour = { 0xE6EEF8 }, size = { 1.6, 2.4 }, life = { 0.6, 0.9 },
				speed = { 34, 44 }, dir = { 1, 0, 0.15 }, alpha = { 0.7, 1 }, rate = 4, orient = "VelocityParallel", squash = 2, lowOff = true },
		},
	},
	-- Distant lightning: a far bolt and a brief glow in the clouds, no screen flash (the older Ambient
	-- layer owns the close strike and its screen flash). Never more than one per minGap seconds.
	lightning = { minGap = 7, maxGap = 16, distance = { 450, 750 }, height = { 160, 260 }, length = { 120, 200 },
		width = 10, glow = 6, glowRange = 160, time = 0.18, flickerAt = 0.08 },
	dusk = { start = 17, full = 19, endFull = 5, stop = 6.5, floor = 0.2 }, -- ClockTime window; floor = share by day
}

---------------------------------------------------------------- pass 9: device quality tiers
-- The device form (phone, tablet, desktop from the screen and touch) is stepped down by the player's own Roblox
-- graphics quality when they set one by hand (Automatic leaves the form alone): quality 1 to `phoneAtOrBelow` draws
-- like a phone, up to `tabletAtOrBelow` like a tablet. Every cap in this file is keyed by that tier.
Fx.quality = { phoneAtOrBelow = 3, tabletAtOrBelow = 6 }

---------------------------------------------------------------- pass 9: under-island cloud wisps
-- Slow, big, soft puffs drifting under the island the camera is near (between the island's underside and the cloud
-- bank far below), so the islands sit in cloud rather than over a void. Standing ambient loads; at most `islands` at
-- once, nearest first within `range` of the camera. depth: studs under the island origin; spread: share of the
-- 640-stud footprint the puffs fill. rate is per second on desktop, deviceScale for the rest. lowOff.
Fx.underClouds = {
	islands = 2, range = 1100, depth = 150, height = 60, spread = 0.85,
	rate = { desktop = 0.9, tablet = 0.6, phone = 0.35 },
	hub = { depth = 85, spread = 0.9 }, -- the hub is 288 studs across, not 640, and its underside is shallower
	spec = { tex = "glow_soft", colour = { 0xFFFFFF, 0xEAF3FF }, size = { 46, 70 }, life = { 16, 22 }, speed = { 0.6, 1.4 },
		accel = { 0.25, 0.05, 0.1 }, alpha = { 0.72, 1 }, light = 0, rotSpeed = { -4, 4 } },
	lowOff = true,
}

---------------------------------------------------------------- pass 9: waterfalls
-- Kit waterfalls (KitPiece models whose KitId contains a `match`) get mist at the foot and spray at the lip; the
-- frozen and toffee falls get their own look. Nearest first within `range`, at most caps[tier] at once. Standing
-- ambient loads, so a busy fight squeezes them first. Rates are per second on desktop (phone x deviceScale).
Fx.waterfalls = {
	range = 200,
	caps = { desktop = 5, tablet = 3, phone = 2 },
	deviceScale = { desktop = 1, tablet = 0.7, phone = 0.5 },
	refresh = 0.75,
	styles = { -- first match wins, so the specific names come first
		{ match = "ToffeeFall", style = "toffee" },
		{ match = "FrozenFall", style = "ice" },
		{ match = "IceFall", style = "ice" },
		{ match = "Waterfall", style = "water" },
	},
	looks = {
		water = {
			mist = { tex = "glow_soft", colour = { 0xFFFFFF, 0xDDF2FF }, size = { 3.5, 7 }, life = { 2.2, 3.2 }, speed = { 1.5, 3 },
				accel = { 0, 1.4, 0 }, drag = 0.8, alpha = { 0.55, 1 }, light = 0.1, rotSpeed = { -20, 20 }, rate = 4.5 },
			spray = { tex = "sparkle_4pt", colour = { 0xFFFFFF, 0xBFE8FF }, size = { 0.35, 0 }, life = { 0.5, 0.9 }, speed = { 4, 8 },
				spread = 50, accel = { 0, -14, 0 }, light = 0.8, rate = 5, lowOff = true },
		},
		ice = {
			mist = { tex = "glow_soft", colour = { 0xE6F4FF, 0xC9E4FF }, size = { 2.5, 4.5 }, life = { 3, 4 }, speed = { 0.3, 0.8 },
				accel = { 0, 0.4, 0 }, alpha = { 0.7, 1 }, light = 0.2, rate = 2.5 },
			spray = { tex = "sparkle_4pt", colour = { 0xFFFFFF, 0xC9B6FF }, size = { 0.45, 0 }, life = { 0.4, 0.7 }, speed = { 0, 0.3 },
				light = 1, rate = 3, lowOff = true },
		},
		toffee = {
			mist = { tex = "glow_soft", colour = { 0xFFE6C4, 0xFFD39A }, size = { 2.5, 4 }, life = { 2, 3 }, speed = { 0.5, 1.2 },
				accel = { 0, 0.8, 0 }, alpha = { 0.75, 1 }, light = 0, rate = 2 },
			spray = { tex = "sparkle_4pt", colour = { 0xFFFFFF, 0xFFE6F4 }, size = { 0.3, 0 }, life = { 0.5, 0.8 }, speed = { 0.2, 0.6 },
				light = 1, rate = 2, lowOff = true },
		},
	},
}

---------------------------------------------------------------- pass 9: rare spawn moments
-- The first time this client sees a Rare+ wild creature within `range`: a rarity-coloured flare shoots up from it
-- (a beam that rises in `rise` seconds and fades by `time`), a ground ring and a sparkle burst, and the
-- Events.client RareSpawnSeen cue (audio hooks it). While it is off screen a soft glint sits on the screen edge in
-- its direction for `edge.seconds` (closest, rarest one only), then lets go.
Fx.rareSpawn = {
	range = 420,
	remember = 200, -- uids kept to tell a new creature from one that streamed back in
	rise = 0.35, time = 3.2, height = 140, width = 5, sparkles = 24, ring = 16,
	edge = {
		seconds = 9, minRank = 3, range = 260,
		size = { desktop = 64, tablet = 56, phone = 44 }, -- px, before UI scale
		inset = 14, -- px from the screen edge (and kept clear of the safe-area insets)
		pulse = 1.1, alpha = 0.25, -- strongest transparency; it breathes from here to 0.6
	},
}

---------------------------------------------------------------- pass 9: gate opening
-- The barrier shatters into paint shards that splat where they land; as the gate card (Present "gate:<stageId>")
-- comes up, the path ahead lights up marker by marker and confetti falls over the gateway. presentWait: the path and
-- confetti wait at most this long for the card. Counts are per tier; Low effects uses `low`.
Fx.gateOpen = {
	presentWait = 2.5,
	shards = { desktop = 18, tablet = 12, phone = 8, low = 4 },
	shardSize = { 0.7, 1.5 }, shardSpeed = { 10, 22 }, shardUp = { 6, 14 }, gravity = 46, shardLife = 1.4,
	splat = { size = { 2.2, 3.6 }, hold = 1.6, fade = 1.0 },
	path = { markers = { desktop = 12, tablet = 10, phone = 8, low = 5 }, step = 4.5, first = 3, interval = 0.07,
		size = 4.5, hold = 2.4, fade = 0.8, sparkles = 3, probe = 24 },
	confetti = { desktop = 70, tablet = 50, phone = 30, low = 14 },
	confettiHeight = 22, confettiArea = 26,
	confettiSpec = { tex = "fx_confetti", size = { 0.55, 0.45 }, life = { 3.2, 4.4 }, speed = { 1, 4 }, accel = { 0, -7, 0 },
		drag = 0.7, rot = { 0, 360 }, rotSpeed = { -300, 300 }, shape = "Box" },
	fallbackDelay = 1.2, -- the StageUnlocked notify plays the old burst only if no barrier opened by then
	-- the beats' spacing (QA pass 9 m4: shatter, path and confetti landed within 0.2 s and read as one hit): the path
	-- starts at least pathAfter s after the shatter (and once the gate card is up), the confetti confettiAfter s later
	beats = { pathAfter = 0.7, confettiAfter = 0.6 },
}

---------------------------------------------------------------- pass 9: coin numbers and income ticks
-- "+n" floats over the player when coins land (chests, offline, rewards) and the small income tick a pen can play
-- (Fx.play("incomeTick", { model | pos, coins })). The number grows with the value on a log scale, capped.
Fx.coinFloat = {
	max = { desktop = 8, tablet = 6, phone = 4 }, -- floats on screen at once; the oldest goes first
	textSize = 26, -- px at scale 1
	minScale = 0.8, perDecade = 0.16, maxScale = 1.7,
	rise = 4.5, time = 1.2, lift = 3.2, -- studs it rises, seconds it lives, studs above the target it starts
	maxDistance = 140,
	colours = { { at = 0, colour = 0xFFE680 }, { at = 1000, colour = 0xFFC93C }, { at = 1000000, colour = 0xFF9A2E } },
	ink = 0x1B1B2F,
}
Fx.incomeTick = { minGap = 0.6, sparkles = 3, scale = 0.7, hop = 2.2, time = 0.7 }

return Fx
