--!strict
-- Combat tuning: blaster feel, creature health, evasion tiers, aim assist, server shot validation, hit
-- feedback and the pet damage hook. Pure data, no requires.
--
-- Owner: Creatures and combat (branch combat/feel4). The design director tunes the NUMBERS here
-- (branch design/pass4); new fields go through Creatures and combat so the runtime reads them.
-- Read by: Server/Creatures (CombatMath, EvasionLogic, CreatureService, CombatService) and
-- Client/Blaster (AimAssist, BlasterController, Effects, Reticle, HitNumbers, HealthRing, CameraBounce).
-- Lune: tests/combat_config.spec.luau pins the shape and the sane ranges.
--
-- Units: "hp" is hits at damage 1. A player's damage per shot is their PaintStrength upgrade value
-- (1 at level 1), times any stat-tree, pet or skin multipliers, times critMultiplier on a crit.

local Combat = {}

-------------------------------------------------------------------------------- blaster
-- Fire rate and range still come from the Upgrades stands (FireRate, BlasterRange) and damage from
-- PaintStrength. Later sources (stat tree, pets, blaster skins) add modifiers through
-- CombatService.registerStatProvider: stat = (base + flat) * (1 + percent), then clamped to caps.
Combat.blaster = {
	baseCritChance = 0.08, -- 8 percent of shots crit
	critMultiplier = 2, -- crit damage multiplier
	caps = {
		critChance = 0.6,
		critMultiplier = 5,
		fireRate = 10, -- shots per second; Remotes.FireShot allows 12/s with a burst of 16
		range = 160, -- studs
		damage = 1e7,
	},
	-- Per-target stats (pass 4b, stat tree Taming and Blaster nodes). Providers return them like the others,
	-- { flat?, percent? } under these lowercase keys; the value used is flat + percent (fractions), summed over
	-- providers and clamped here. tamePower: extra damage to Rare and above. alphaDamage: extra damage to Alphas.
	-- splash: share of a blaster hit that also paints other creatures within splashRadius. fleeSlow: creatures
	-- this player hits run slower for slowSeconds. paintHold: their paint fades slower. dodgeDown: they dodge
	-- this player's shots less often.
	targetCaps = { tamePower = 2, alphaDamage = 2, splash = 0.5, fleeSlow = 0.5, paintHold = 0.9, dodgeDown = 0.8 },
	splashRadius = 8, -- studs (StatTree.splashRadius)
	splashMax = 4, -- creatures painted by one splash
	slowSeconds = 3,
	tamePowerMinRank = 3, -- Rare
	projectileSpeed = 190, -- studs per second; the server lands the hit after the same travel time
	maxTravelSeconds = 0.6, -- longest flight the server waits for (very long shots land at this)
	arcPerStud = 0.03, -- visual lob: arc height per stud of distance (0 = dead straight)
	arcMax = 3, -- studs
	-- No recoil (14 Dec): no spread, no bloom and no kick. Every shot flies exactly where the crosshair points.
}

-------------------------------------------------------------------------------- creature health
-- Hits to tame at damage 1 = Rarities.hitsToTame x hpMultiplier[rarity] x speciesMultiplier x stage
-- toughness (x3 Alpha, x0.5 flock member, from Economy). Before pass 4 a Common took ONE hit.
Combat.hp = {
	-- Design pass (13 Dec, docs/pass4_design.md section 1): hits at damage 1 on Meadow_01 are Common 4,
	-- Uncommon 7, Rare 14, Epic 24, Legendary 45, so a Legendary is a boss fight, not three Commons.
	hpMultiplier = {
		Common = 4, -- 4 hits
		Uncommon = 3.5, -- 7 hits
		Rare = 14 / 3, -- 14 hits
		Epic = 6, -- 24 hits
		Legendary = 7.5, -- 45 hits
		Mythic = 45 / 8, -- 45 hits (rolled at tame time, so only seen on forced spawns)
		Secret = 45 / 8,
	},
	speciesMultiplier = {} :: { [string]: number }, -- [creatureId] = extra multiplier (tankier species)
	firstTameHits = 2, -- the reserved first-ever tame: quick, but teaches "hold to keep painting"
	-- Pass 10 (docs/first_session10.md): while a player has tamed fewer than `tames` creatures, their blaster paint
	-- counts x`damageMul` (the 2nd and 3rd tame take half the shots), so the first minute is three quick wins.
	earlyTames = { tames = 3, damageMul = 2 },
	-- Paint wears off when nobody hits a creature for a while, so tag-and-walk-away does not work.
	decayDelay = 4, -- seconds without a hit before the paint starts to fade
	decayPerSecond = 0.1, -- fraction of the full bar lost per second after that
	dropsPerHp = 10, -- damage numbers read as paint drops: damage 1 shows "10"
}

-------------------------------------------------------------------------------- team tame (pass 9, R7)
-- Assist credit (src/Server/Creatures/AssistLogic): the finishing hit still tames, and every other player whose
-- share of the paint on the creature is at least `share` also gets the creature (their own finish roll at their
-- own luck, no Mythic or Secret upgrade roll). A player's own paint fades once they stop painting it, and only
-- active painting counts towards qualifying, so an idle or AFK player cannot qualify with one stray shot.
Combat.assist = {
	enabled = true,
	share = 0.25, -- share of the paint on the creature (0..1) a helper needs
	minPaint = 0.1, -- and at least this much of the full bar painted themselves
	minHits = 3, -- active hits on this creature (blaster or splash while active; pets never count as hits)
	recentSeconds = 8, -- last active hit on this creature no longer ago than this at the tame
	activeSeconds = 15, -- a hit is active when the player fired by hand within 1.5 s, or moved within this
	graceSeconds = 3, -- a helper's own paint holds this long after their last hit...
	halfLifeSeconds = 4, -- ...then halves every this many seconds until they paint again
	rangeStuds = 150, -- helper's character within this of the creature when it is tamed
	maxPlayers = 3, -- helpers per tame (with share 0.25 at most 3 can qualify anyway)
	maxPlayersRare = 7, -- Rare and above, and Golden Flock members: everyone who qualifies
	rareMinRank = 3, -- Rare
	flockCoinScale = 1, -- share of the flock tame coin bonus a helper gets (1 = same as the finisher)
}

-------------------------------------------------------------------------------- evasion
-- Tier = byRarity + islandBonus + (alphaBonus on an Alpha), capped at maxTier; a speciesTier entry
-- replaces the rarity part. The reserved first tame is always tier 0. Flock members use flockTier.
--
-- alertSeconds   how long a creature stays wary after a shot at it or a hit (strafing, flock alert)
-- strafeSpeedMul sidestep speed while wary, x its walkSpeed (0 = no strafing)
-- strafeSwitch   seconds between strafe direction changes, { min, max }
-- dodgeChance    chance per incoming shot to dash aside; the shot misses if the dash starts before it lands
-- dodgeCooldown  seconds between dashes
-- reaction       seconds from the shot arriving at the server to the dash starting
-- dashSpeed      studs per second during a dash; dashSeconds how long it lasts
-- burstAtPaint   when the paint bar reaches this (0..1) the creature sprints away once (0 = never)
-- burstSpeedMul  x max(walkSpeed, fleeSpeed) during the burst; burstSeconds how long
-- fleeSpeedMul   x the species fleeSpeed when it runs from a painter
-- fleeMin        minimum flee speed for creatures whose species never fled before (0 = keep species value)
Combat.evasion = {
	byRarity = { Common = 1, Uncommon = 1, Rare = 2, Epic = 3, Legendary = 3, Mythic = 4, Secret = 4 },
	islandBonus = { Meadow = 0, Candy = 0, Crystal = 1, Storm = 1 },
	speciesTier = {} :: { [string]: number },
	alphaBonus = 1,
	flockTier = 1, -- Golden Flock members follow their sweep path; tier 1 only makes them wary
	maxTier = 4,
	tiers = {
		[0] = { name = "Calm", alertSeconds = 0, strafeSpeedMul = 0, strafeSwitch = { 1, 1 }, dodgeChance = 0, dodgeCooldown = 99,
			reaction = 0.1, dashSpeed = 0, dashSeconds = 0, burstAtPaint = 0, burstSpeedMul = 1, burstSeconds = 0, fleeSpeedMul = 1, fleeMin = 0 },
		[1] = { name = "Skittish", alertSeconds = 3, strafeSpeedMul = 0.7, strafeSwitch = { 0.9, 1.6 }, dodgeChance = 0, dodgeCooldown = 99,
			reaction = 0.1, dashSpeed = 0, dashSeconds = 0, burstAtPaint = 0, burstSpeedMul = 1, burstSeconds = 0, fleeSpeedMul = 1, fleeMin = 0 },
		[2] = { name = "Nimble", alertSeconds = 4, strafeSpeedMul = 1.0, strafeSwitch = { 0.7, 1.3 }, dodgeChance = 0.2, dodgeCooldown = 2.5,
			reaction = 0.06, dashSpeed = 24, dashSeconds = 0.22, burstAtPaint = 0.75, burstSpeedMul = 1.6, burstSeconds = 1.2, fleeSpeedMul = 1.1, fleeMin = 6 },
		[3] = { name = "Slippery", alertSeconds = 5, strafeSpeedMul = 1.2, strafeSwitch = { 0.55, 1.1 }, dodgeChance = 0.3, dodgeCooldown = 2.0,
			reaction = 0.05, dashSpeed = 28, dashSeconds = 0.24, burstAtPaint = 0.7, burstSpeedMul = 1.8, burstSeconds = 1.5, fleeSpeedMul = 1.2, fleeMin = 8 },
		[4] = { name = "Elusive", alertSeconds = 6, strafeSpeedMul = 1.4, strafeSwitch = { 0.45, 0.9 }, dodgeChance = 0.38, dodgeCooldown = 1.6,
			reaction = 0.04, dashSpeed = 32, dashSeconds = 0.26, burstAtPaint = 0.6, burstSpeedMul = 2.0, burstSeconds = 1.8, fleeSpeedMul = 1.35, fleeMin = 10 },
	},
	-- Flock behaviour: on higher islands a creature that is shot at warns its stage-mates within this
	-- radius, and they turn wary and scatter too. 0 = off.
	flockAlertRadius = { Meadow = 0, Candy = 14, Crystal = 20, Storm = 26 },
	flockAlertMax = 6, -- neighbours warned per alert
	flockAlertDelay = { 0.1, 0.45 }, -- seconds, so the scatter ripples outwards
	-- Knockback: each hit shoves the creature along the shot, a crit shoves it further.
	knockbackStuds = 0.9,
	critKnockbackStuds = 2.0,
	knockbackSeconds = 0.15,
}

-------------------------------------------------------------------------------- aim assist (client)
-- radiusFrac x the viewport's short side = the snap radius in pixels (never under minRadiusPx).
-- magnet: how far the reticle slides towards the locked creature (0 none, 1 sits on it).
-- stickiness: the locked creature keeps the lock out to radius x stickiness.
-- distanceWeight: pixels added to a candidate's score per stud of distance (nearer wins ties).
Combat.aim = {
	Touch = { radiusFrac = 0.13, minRadiusPx = 44, magnet = 0.8, stickiness = 1.45 },
	Gamepad = { radiusFrac = 0.12, minRadiusPx = 40, magnet = 0.4, stickiness = 1.4 },
	Mouse = { radiusFrac = 0.05, minRadiusPx = 26, magnet = 0, stickiness = 1.25 },
	distanceWeight = 0.15,
	crosshairY = 0.42, -- crosshair height (fraction from the top) on touch and gamepad: just above centre
	-- Touch: a press that starts on (or near) a creature paints it and follows the finger; a press on
	-- empty sky or ground is a camera drag and never fires. A quick tap on nothing fires one shot.
	touchStartRadiusFrac = 0.09,
	tapMaxSeconds = 0.22,
	tapMaxMovePx = 16,
	fireButton = true, -- touch: a hold-to-fire button that shoots at the crosshair
	-- Pass 9: phones (touch, short side under 600 px) get light magnetism and a larger pick radius than tablets.
	-- Only the CLIENT's pick changes: the shot still aims at the picked creature, inside the server's 6 degree cone.
	TouchPhone = { radiusFrac = 0.16, minRadiusPx = 52, magnet = 0.85, stickiness = 1.55 },
}

-------------------------------------------------------------------------------- server validation
-- Lag compensation rewinds a creature up to maxRewindSeconds (its position history at historyHz) and
-- accepts the shot if any sampled position fits the cone. Exploit limits: the cooldown from the
-- player's own fire rate, range from their own range, muzzle within maxOriginOffset of the root, and
-- line of sight from the muzzle to the target (clear if any probe height is clear).
Combat.validation = {
	coneDeg = 6, -- Remotes.FireShot contract
	maxOriginOffset = 12, -- Remotes.FireShot contract
	rangeSlack = 4, -- studs
	speedSlackSeconds = 0.25, -- extra target radius = creature speed x this
	maxRewindSeconds = 0.35,
	historyHz = 20,
	losProbes = { 0, 0.5, -0.4 }, -- probe heights in creature radii above the aim point
	cooldownTolerance = 0.12, -- seconds of burst allowance (network jitter)
}

-------------------------------------------------------------------------------- feedback (client)
Combat.feedback = {
	-- Camera bounce per shot: a tiny dip along the camera's up axis and back (translation only, never a
	-- rotation or FOV change, so the aim point never moves). Off with reduced motion.
	cameraBounceStuds = 0.06,
	cameraBounceCritStuds = 0.11,
	cameraBounceSeconds = 0.1,
	hitMarkerSeconds = 0.16,
	critMarkerSeconds = 0.28,
	numberSeconds = 0.75,
	numberRiseStuds = 2.6,
	maxNumbers = 10,
	ringSegments = 20,
	ringShowSeconds = 2.5, -- a hit creature keeps its ring this long after the last hit
	maxRings = 6,
	-- Pass 9 game feel (feel/juice9)
	maxNumbersPhone = 6, -- floaty numbers live at once on a phone (maxNumbers elsewhere; both halve in low effects)
	hitStopSeconds = 0.04, -- crit hit-stop: the creature's pose and wobble hold this long (30 to 50 ms)
	critFovPunch = 2.5, -- degrees the camera widens on a crit, eased back (none with reduced motion)
	critFovSeconds = 0.2,
	flinchDeg = 9, -- the creature tilts away from the shot this much at the wobble's peak (crit x1.6)
	-- Paint splats build up as a creature's paint bar fills: per-creature splats = base + paint x perPaint[form]
	stickersBase = 2,
	stickersPerPaint = { phone = 4, tablet = 6, desktop = 8 },
	stickerGrowth = 0.6, -- a splat on a nearly full creature is this much bigger than on a fresh one
	-- Tame moment (client, in the world, before the bubble): spin and glow, then a paint burst sized by rarity
	tameSpinSeconds = 0.45,
	tameSpinTurns = 1.25,
	tameBurstBase = 14, -- particles at Common; + tameBurstPerRank per rarity rank above Common
	tameBurstPerRank = 10,
	tameBigRank = 3, -- Rare and up: a shockwave ring and a sparkle shower on top
	newSpeciesSeconds = 1.8, -- the NEW SPECIES stamp over a creature tamed for the first time
}

-------------------------------------------------------------------------------- combo (pass 9)
-- Tames within windowSeconds of the last one build a combo (x2, x3, ...). Every tame at step k >= 2 pays a coin
-- bonus of the tamed creature's incomePerSecond x min(bonusIncomeSecondsPerStep x (k - 1), maxBonusIncomeSeconds),
-- at least minBonusCoins, banked at once (a break never costs anything). Server-validated: Feel/ComboService keeps
-- the clock and the count (ComboLogic) from the CreatureTamed bus event.
-- TODO(economy, pass 9): move the bonus amounts to EconBudget once it lands on main; these are first numbers.
Combat.combo = {
	windowSeconds = 12,
	maxStep = 10, -- the bonus stops growing here (the meter and the count go on: the Combo25 and Combo50 achievements)
	chainCap = 999, -- the count itself stops here (a safety cap)
	bonusIncomeSecondsPerStep = 1.5,
	maxBonusIncomeSeconds = 12,
	minBonusCoins = 1,
	-- tames from the world (coordinator, pass 9: Lure and Pity count too; Team Tame helpers get the source of the
	-- creature itself, so they build combos as well); eggs and rewards never count
	sources = { Tag = true, Flock = true, Alpha = true, Lure = true, Pity = true },
	analyticsSteps = { 3, 5, 10, 25, 50 }, -- ComboReached is logged when a combo first reaches each of these
}

-- Sound keys come from UI.Sounds (the audio library); pitch multiplies the profile's own.
Combat.sounds = {
	shoot = { key = "blasterFire", volume = 0.55, pitch = 1 },
	shootLayer = { key = "muzzlePop", volume = 0.45, pitch = 1 },
	hit = { key = "paintHit", volume = 0.7, pitch = 1 },
	crit = { key = "splatPop", volume = 0.75, pitch = 1.45 },
	tame = { key = "bubblePop", volume = 0.85, pitch = 0.8 },
	dodge = { key = "fleePuff", volume = 0.65, pitch = 1.2 },
}

-- Pass 9: one SoundService key per game-feel moment, for the audio agent to fill in UI.Sounds.ids. Until a key
-- has an asset, Sfx plays `fallback` (a sound that already exists) with this volume and pitch.
Combat.feelSounds = {
	critStop = { key = "critStop", fallback = "impact", volume = 0.45, pitch = 1.35 }, -- the crit hit-stop
	tameSpin = { key = "tameSpin", fallback = "orbitWhoosh", volume = 0.55, pitch = 1.25 },
	tameBurst = { key = "tameBurst", fallback = "splatPop", volume = 0.8, pitch = 0.9 },
	tameBurstBig = { key = "tameBurstBig", fallback = "flashStinger", volume = 0.75, pitch = 1 }, -- Rare and up
	newSpecies = { key = "newSpeciesStamp", fallback = "goalDone", volume = 0.8, pitch = 1 },
	teamTame = { key = "teamTameStamp", fallback = "flockSparkle", volume = 0.75, pitch = 1.1 }, -- the TEAM TAME stamp
	comboStep = { key = "comboStep", fallback = "coinTick", volume = 0.7, pitch = 1 }, -- pitch climbs per step
	comboCoins = { key = "comboCoins", fallback = "coinBurst", volume = 0.55, pitch = 1.1 },
	comboBreak = { key = "comboBreak", fallback = "uiClose", volume = 0.35, pitch = 0.9 }, -- soft, never a fail sound
}

-------------------------------------------------------------------------------- pets
-- CombatService.applyDamage(owner, creature, amount, "pet"): pets paint wild creatures slower than
-- the blaster and never crit or trigger dodges unless the caller says so.
Combat.pets = {
	minIntervalPerOwner = 0.15, -- seconds between pet hits per owner (all their pets together)
	maxDamageFraction = 0.25, -- one pet hit never takes more than this share of a creature's full bar
	range = 220, -- studs from the owner's character to the creature (hard limit the server enforces)
	rangeMax = 220, -- PetAttack.range never goes past this
	alertsCreature = true, -- a pet hit makes the creature wary (strafe), like a blaster hit
}

return Combat
