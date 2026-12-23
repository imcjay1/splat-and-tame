--!strict
-- Every client-server message in the game. Orchestrator-owned.
-- Pure data: safe to require from Lune. The runtime wrapper is Contracts/Net.luau.
--
-- kind:
--   "Event"      RemoteEvent (reliable)
--   "Unreliable" UnreliableRemoteEvent (cosmetic, may drop; payload under 900 bytes)
--   "Function"   RemoteFunction (client -> server only; server never invokes a client)
-- dir: "C2S" client to server, "S2C" server to client
-- args: ordered list of {name, type}. Types: "number", "integer", "string", "boolean",
--   "Vector3", "table", and any of these with "?" for optional. The server validates
--   every C2S argument against this list before the handler runs (Net does it).
-- limit: token bucket per player, {perSecond, burst}. Calls over the limit are dropped
--   (Events) or return {ok=false, code="RateLimited"} (Functions). Only C2S has limits.
-- owner: the role that writes the server handler (or the sender for S2C).
-- returns: for Functions, the shape of data inside ActionResult.data.

export type ArgSpec = { name: string, type: string }
export type RemoteSpec = {
	kind: "Event" | "Unreliable" | "Function",
	dir: "C2S" | "S2C",
	args: { ArgSpec },
	limit: { perSecond: number, burst: number }?,
	owner: string,
	returns: string?,
	notes: string,
}

local Remotes: { [string]: RemoteSpec } = {
	---------------------------------------------------------------- client -> server
	FireShot = {
		kind = "Event",
		dir = "C2S",
		args = {
			{ name = "origin", type = "Vector3" }, -- blaster muzzle, server checks within 12 studs of character root
			{ name = "direction", type = "Vector3" }, -- unit aim vector
			{ name = "targetUid", type = "string?" }, -- client's best guess of the creature hit; server re-checks
			{ name = "clientTime", type = "number" }, -- workspace:GetServerTimeNow() on the client
		},
		limit = { perSecond = 12, burst = 16 }, -- max fire rate is 9/s (Config.Combat.fireRateCap); headroom for jitter
		owner = "Creatures",
		notes = "Server is authoritative: checks fire-rate cooldown from the player's FireRate level, range from BlasterRange, line of sight, and a 6 degree aim cone around targetUid. Applies paint = PaintStrength value per hit.",
	},
	BuyUpgrade = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "upgradeId", type = "string" }, { name = "count", type = "integer?" } },
		limit = { perSecond = 8, burst = 12 },
		owner = "Economy",
		returns = "{ upgradeId: UpgradeId, newLevel: integer, coins: number, count: integer, spent: number }",
		-- 16 Dec stand panel: count nil/1 = one level, n > 1 = n levels all or nothing (NotEnoughCoins), 0 = Max
		-- (as many as the coins pay for). Looped and charged once on the server.
		notes = "Codes: NotEnoughCoins, MaxLevel, Invalid. Player must be within 14 studs of that upgrade's stand (server checks).",
	},
	UnlockIsland = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "islandId", type = "string" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "{ islandId: IslandId, coins: number }",
		notes = "DEPRECATED by UnlockStage (an island opens with its <id>_01 stage). Kept until Economy moves unlocking to stage gates; new UI must use UnlockStage. Codes: Locked (requirement not met), NotEnoughCoins, Invalid.",
	},
	UnlockStage = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "stageId", type = "string" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "{ stageId: StageId, coins: number }",
		notes = "Opens the stage's gate: checks every Config.Stages gate requirement and that stage order - 1 is unlocked, spends the Coins requirement, sets stages/highestStage (and islands[<id>] for an _01 stage). Codes: Locked (a requirement unmet, data = { missing = { GateRequirement } }), NotEnoughCoins, TooFar (> Economy.stage.gateRadius = 24 studs from that stage's StageGate), Invalid (unknown or already unlocked).",
	},
	TravelToStage = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "stageId", type = "string" } },
		limit = { perSecond = 1, burst = 2 },
		owner = "World",
		returns = "{ stageId: StageId }",
		notes = "Teleports to the stage Waypoint (or the player's plot Spawn for 'Home'). Codes: Locked (stage not unlocked), Busy (Economy.stage.travelCooldownSeconds = 3 s cooldown, or a cinematic/tame in progress), Invalid.",
	},
	EquipPet = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "uid", type = "string" }, { name = "equip", type = "boolean" } },
		limit = { perSecond = 4, burst = 6 },
		owner = "Pets",
		returns = "{ equipped: { CreatureUid } }",
		notes = "Slots = pets.slots + Config.Pets.passSlots if the PetSlots pass is owned. Codes: NoSlot, Invalid (uid not in pen). Unequip never fails for a valid uid.",
	},
	EquipBestPets = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 1, burst = 2 },
		owner = "Pets",
		returns = "{ equipped: { CreatureUid } }",
		notes = "Fills slots with the highest trait value, one per slot, ties by rarity.",
	},
	BuyStageEgg = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "stageId", type = "string" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "TameResult",
		notes = "Altar egg (Config.Stages[stageId].eggId) on Outpost/Summit stages. 16 Dec: altars never sell out (no OutOfStock). Codes: Locked (stage not unlocked), NotEnoughCoins, PenFull, TooFar (> Eggs.StageShop.altarRadius = 14 studs from the EggAltar), Invalid.",
	},
	BuyStageEggs = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "stageId", type = "string" }, { name = "count", type = "integer" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "{ tames: { TameResult }, stopped: ResultCode? }",
		notes = "16 Dec altar multi-open (Open 3, Open Max, Auto): up to count (1..Config.Eggs.Hatch.maxPerBuy) altar eggs of stageId, each a normal BuyStageEgg. Stops at the first refusal (stopped = its code); refused (Locked, NotEnoughCoins, PenFull, TooFar, Invalid) only when nothing was bought.",
	},
	-- Chests and the glider use ProximityPrompt/Touched handled on the server by World: no remote. Bounce pads send BounceLaunch (S2C) so the owning client applies the launch.
	BuyEgg = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "slot", type = "integer" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "TameResult",
		notes = "Codes: OutOfStock, NotEnoughCoins, PenFull, Invalid. Pass 9: the client plays the egg hatch (UI Hatch) for the result.",
	},
	HatchSeen = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "kind", type = "string" }, { name = "id", type = "string" } },
		limit = { perSecond = 4, burst = 10 },
		owner = "Economy",
		notes = "Pass 9 egg hatch. kind \"pet\": the player looked at a pet that wore NEW (id = its uid; removed from hatch.newUids). kind \"intro\": a one-time intro was shown (id podOdds | autoOpen | nest; set in hatch.intros). Anything else is ignored.",
	},
	NestPod = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "slot", type = "integer" }, { name = "tierId", type = "string" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Economy",
		returns = "{ slot: integer, readyAt: number, tierId: string }",
		notes = "Pass 9 R9 Paint Nest: buys the pod in pod-shop slot `slot` (same price, stock and stand check as BuyEgg) and nests it for Config.Retention.nest tier tierId (Quick, Nap, Overnight) in the first free nest slot. Codes: Invalid, NoSlot (nest full or not open), OutOfStock, NotEnoughCoins, TooFar. readyAt is os.time() epoch seconds. No paid skips.",
	},
	CollectNest = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "nestSlot", type = "integer" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Economy",
		returns = "TameResult (with nestTier)",
		notes = "Pass 9 R9: opens a nested pod once os.time() >= startedAt + tier minutes x 60 (else NotReady). The normal pod roll with the tier's luck multiplied in (global luck cap applies) and its rarity floor (Overnight: Rare). Codes: Invalid, NotReady. The client plays the egg hatch in nest mode.",
	},
	BuyEggs = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "slot", type = "integer" }, { name = "count", type = "integer" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Economy",
		returns = "{ tames: { TameResult }, stopped: ResultCode? }",
		notes = "Pass 9 multi-open: up to count (1..Config.Eggs.Hatch.maxPerBuy) pods of the kind in slot, from that slot and then any other slot that rolled the same pod. Stops at the first refusal (stopped = its code); refused (OutOfStock, NotEnoughCoins, PenFull, TooFar, Invalid) only when nothing was bought. Rolls are the server's; the client plays the egg hatch afterwards.",
	},
	ReleaseCreature = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "uid", type = "string" } },
		limit = { perSecond = 4, burst = 8 },
		owner = "Economy",
		returns = "{ uid: CreatureUid, coinsGained: number }",
		notes = "Removes from pen, pays Config.Economy.releaseValueSeconds x its income. Index entry stays.",
	},
	ClaimDailyGift = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 1, burst = 2 },
		owner = "Economy",
		returns = "{ day: integer, reward: table, nextClaimAt: number }",
		notes = "Codes: AlreadyClaimed.",
	},
	ClaimOfflineEarnings = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 1, burst = 2 },
		owner = "Economy",
		returns = "{ coins: number, seconds: number }",
		notes = "Pending offline coins are computed on join and held until claimed (or auto-claimed after 60 s). Codes: NotReady when nothing pending.",
	},
	ClaimIndexReward = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "islandId", type = "string" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "{ islandId: IslandId, boost: number }",
		notes = "Island set complete (all its Common to Legendary creatures in the index) gives a permanent income boost. Codes: NotReady, AlreadyClaimed.",
	},
	Rebirth = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "perkId", type = "string?" } }, -- 12 Dec: the perk this rebirth levels (Config.Economy.rebirth.perks); nil = defaultPerk
		limit = { perSecond = 1, burst = 1 },
		owner = "Economy",
		returns = "{ rebirths: integer, multiplier: number, perkId: string?, perkLevel: integer? }",
		notes = "Codes: Locked (below Economy.rebirth.minHighestStage), NotEnoughCoins, Invalid (unknown perkId), MaxLevel (that perk is maxed). Keeps Pen Space (Economy.rebirth.keepUpgrades).",
	},
	ClaimQuest = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "questId", type = "string" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Economy",
		returns = "{ questId: string, coins: number, bonus: { kind: string, minutes: number?, amount: number? }?, claimedToday: integer, remaining: integer }",
		notes = "12 Dec quests. Claims a finished quest in PlayerData.quests.active: pays coins (a fraction of the next gate, Logic/Quests) plus the occasional LuckBoost or PetXp bonus, then draws the slot's replacement while the daily claim cap (Config.Quests.dailyClaimCap) allows. Codes: Invalid (unknown quest id), NotReady (not finished yet), AlreadyClaimed (already paid; the id is gone).",
	},
	-- pass 9: long-term goals and social (owner: Social)
	ClaimAchievement = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "achievementId", type = "string" } },
		limit = { perSecond = 3, burst = 6 },
		owner = "Social",
		returns = "{ achievementId: string, coins: number, xp: number, points: integer, luckMinutes: number, title: string? }",
		notes = "Pass 9. Pays a finished achievement (Config.Achievements; the server re-checks the metric on the saved profile). Coins are a share of the next gate by tier. Codes: Invalid (unknown id), MaxLevel (already claimed), Locked (not finished), NotReady (profile loading).",
	},
	EquipTitle = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "titleId", type = "string" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Social",
		returns = "{ title: string }",
		notes = "Pass 9. Wears a title the player owns (the title of a claimed achievement), or \"\" for none. The server sets the Title player attribute and redraws the nameplate. Codes: Invalid, Locked (not owned), NotReady.",
	},
	BlasterAction = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "action", type = "string" }, { name = "tierId", type = "string" } },
		limit = { perSecond = 3, burst = 6 },
		owner = "Creatures",
		returns = "{ blasters: PlayerData.BlasterState, price: number? }",
		notes = "Pass 9 blasters. action = buy (coins; Config.Blasters, Logic/BlasterTiers.canBuy: the tier must be open at the player's highest stage), equip (an owned tier) or seen (the new-tier moment was shown). Buying also equips. The server sets the BlasterTier player attribute and swaps the held model. Codes: Invalid, Locked, Owned, NotEnoughCoins, NotReady.",
	},
	GetProfile = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "userId", type = "number" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Social",
		returns = "{ userId: number, name: string, title: string, rebirths: integer, level: integer, indexPercent: integer, species: integer, tames: integer, claimed: integer, pets: { { creatureId, rarity, finish, petLevel, star } } }",
		notes = "Pass 9 profile card. Only for a player in this server (never a DataStore read); never coins or purchases. Codes: Invalid (not in this server), NotReady (their profile is loading).",
	},
	RequestSnapshot = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 1, burst = 3 },
		owner = "Economy",
		returns = "ClientState (see PlayerData.toClientState)",
		notes = "Client calls once on start, and again after any desync. Codes: NotReady while data is loading.",
	},
	SetSetting = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "key", type = "string" }, { name = "value", type = "boolean" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Economy",
		notes = "Keys: lowEffects, music, sfx, skipCinematics, reducedMotion, rewardsFull (16 Dec: Full vs Compact reward pop-ups), uiSmall, uiLarge (pass 9, additive: the UI size option; both off is Normal and the server never leaves both on), autoFire (aim11, additive, default true: touch fires by itself while a pet is locked), alwaysSprint, autoRun (v4, 14 Dec movement: the sprint toggle, and whether the player uses auto-run, which highlights its tile; a join never starts a run). The value must be a boolean (Net checks it); unknown keys are ignored.",
	},
	SetVolume = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "key", type = "string" }, { name = "value", type = "number" } },
		limit = { perSecond = 4, burst = 8 },
		owner = "Economy",
		notes = "Pass 9 audio (PlayerData pass 9, additive). Keys: volMusic, volSfx, volUi, volAmbient. value 0..1, snapped to quarters (PlayerData.cleanVolume); unknown keys are ignored. The client applies it locally at once (ClientState.setLocal) and SoundService sets the group volume.",
	},
	TutorialStep = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "step", type = "integer" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Analytics",
		notes = "Client-only funnel steps (e.g. goal card seen). Server accepts only steps flagged clientReported in Analytics.Funnel and only moving forward.",
	},
	ClientEvent = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "name", type = "string" }, { name = "value", type = "string?" } },
		limit = { perSecond = 2, burst = 5 },
		owner = "Analytics",
		notes = "UI-only analytics (OfferShown, OfferClicked, CinematicShown, CinematicSkipped, IndexOpened, ShopOpened, UiSizeChanged; pass 9: StampBookOpened, PityMeterSeen, GroupBoardUsed). Server whitelists names flagged clientReported in Analytics.Custom. value format: '<number>|<field1>|<field2>|<field3>' = the event's numeric value then its fields in Analytics.Custom order, e.g. '7.0|Mythic' or '9.5|DoubleCoins|PenFull'. Server parses with Analytics.parseClientValue and drops anything malformed.",
	},

	---------------------------------------------------------------- pass 4, client -> server (docs/pass4_design.md)
	UpgradePet = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "uid", type = "string" }, { name = "levels", type = "integer" } },
		limit = { perSecond = 4, burst = 6 },
		owner = "Pets",
		returns = "{ uid: CreatureUid, petLevel: integer, coins: number }",
		notes = "Buys up to `levels` (1..10) pet levels. Each needs banked petXp for that level and the coin cost (Logic/Design4.petUpgradeCost, less tree PetUpgradeDiscount); stops at the first it cannot buy and reports the level reached. Codes: Locked (feature PetUpgrade), Invalid (uid not in pen, levels out of range), MaxLevel (at the cap for its rarity and stars), NotEnoughXp, NotEnoughCoins (when not even one level was bought).",
	},
	FusePet = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "uid", type = "string" }, { name = "action", type = "string" }, { name = "substitute", type = "boolean" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Pets",
		returns = "{ uid: CreatureUid, star: integer, finish: FinishId, copies: { [CreatureId]: number }, coins: number, power: number }",
		notes = "action: Star | Shiny | Gold (Types.FuseAction; Config.PetPower). Spends that species' copies, then, only when substitute is true, other species' copies of the same rarity at substituteRatio to 1 (fewest-owned first is NOT used: most copies first). Coins less tree FuseDiscount. Codes: Locked (Fusion, MakeShiny or MakeGold), Invalid (uid, action, Shiny on a pet that is not normal, Gold on a pet that is not Shiny or below goldMinStar stars), MaxLevel (5 stars), NotEnoughCopies (data = { need, have }), NotEnoughCoins.",
	},
	-- Pass 10 Pets panel multi-select. One call does one operation on up to 50 pets; each pet is cleared on its own
	-- (Server/Pets/PetBatch), so a pet that is not allowed is skipped with a code and the rest still go through.
	BatchPets = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "op", type = "string" }, { name = "uids", type = "table" }, { name = "action", type = "string" }, { name = "levels", type = "integer" }, { name = "substitute", type = "boolean" } },
		limit = { perSecond = 1, burst = 4 },
		owner = "Pets",
		returns = "{ op: string, done: integer, skipped: { [CreatureUid]: string }, coins: number, equipped: { CreatureUid } }",
		notes = "op: FuseAll | LevelAll (23 Dec: one press does the whole pen; uids is ignored, send {}; every Star, Shiny and Gold fusion, or every level, that the copies, XP and coins allow, the team first and then the strongest; the reply is { op, done = fusions or levels, pets, coins, short = more coins would do more }) or Release | Fuse | Upgrade | Equip | Unequip | Favourite | Unfavourite (PlayerData.pets.locked: a favourite is never released, singly or in a batch; ReleaseCreature answers Favourite). uids: 1..50 distinct pet uids. action: Star | Shiny | Gold for Fuse (\"\" otherwise). levels: 1..10 per pet for Upgrade. substitute: as FusePet. Release skips pets not in the pen (Invalid), equipped (Equipped) and favourites (Favourite); coins = what the release paid. Upgrade and Fuse run the UpgradePet and FusePet rules per pet, stop at the first NotEnoughCoins, and report that code for every pet left. Equip fills free slots with the strongest listed pets; Unequip skips pets that are not out (NotEquipped). Favourite and Unfavourite never fail for a pet in the pen. Codes: Locked (the feature), Invalid (bad op, list or action, or a uid not in the pen: skipped).",
	},
	BuyNode = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "nodeId", type = "string" } },
		limit = { perSecond = 4, burst = 8 },
		owner = "StatTree",
		returns = "{ nodeId: string, rank: integer, pointsLeft: integer }",
		notes = "One rank of a Config.StatTree node. Codes: Locked (feature StatTree, a required node has no rank, player level or highestStage too low; data = { reason = 'Feature' | 'Requires' | 'Level' | 'Stage' }), MaxLevel, NotEnoughPoints, Invalid.",
	},
	RespecTree = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 0.2, burst = 1 },
		owner = "StatTree",
		returns = "{ pointsLeft: integer, coins: number, respecs: integer }",
		notes = "Refunds every rank. Free for the first Config.StatTree.respec.freeCount, then gateFraction of the next gate. Codes: NotEnoughCoins, Busy (cooldown; data = { readyAt }), Invalid (nothing spent).",
	},
	ClaimMilestone = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "milestoneId", type = "string" } },
		limit = { perSecond = 2, burst = 4 },
		owner = "Retention",
		returns = "{ milestoneId: string, coins: number, xp: number, points: integer? }",
		notes = "milestoneId = '<track>:<threshold>' with track tames | species | shinies | stars (Config.Retention.milestones). Codes: NotReady, AlreadyClaimed, Invalid.",
	},
	ClaimIndexSet = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "islandId", type = "string" }, { name = "step", type = "string" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Retention",
		returns = "{ islandId: IslandId, step: string, bonus: table }",
		notes = "step: '25' | '50' | '75' | 'Shiny' | 'Gold' (Config.Retention.indexSets). The 100 percent step stays ClaimIndexReward. Claimed steps are saved in PlayerData.indexRewards under '<islandId>:<step>'. Codes: NotReady, AlreadyClaimed, Invalid.",
	},
	RushQuest = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "action", type = "string" } },
		limit = { perSecond = 1, burst = 2 },
		owner = "Retention",
		returns = "{ def: string, target: number, endsAt: number, coins: number?, xp: number? }",
		notes = "action: Accept (starts the timer on the offered rush) | Claim (pays a finished one). Codes: Locked (RushQuests), NotReady (no offer, or not finished), Invalid, AlreadyClaimed.",
	},
	ClaimWeekly = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "objectiveId", type = "string" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Retention",
		returns = "{ objectiveId: string, coins: number?, xp: number?, pod: string?, points: integer? }",
		notes = "objectiveId from Config.Retention.weekly.objectives, or 'Chest' once all are claimed. Codes: Locked (WeeklyQuests), NotReady, AlreadyClaimed, Invalid.",
	},
	OnboardingEvent = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "event", type = "string" } },
		limit = { perSecond = 2, burst = 5 },
		owner = "Onboarding",
		notes = "Only the client-side completions: PopupClosed and PanelOpened:<Quests|Skills|Pets>. The server accepts one only when it is the `done` of the player's CURRENT step; every other step is completed by server events. Anything else is dropped.",
	},
	SkipOnboarding = {
		kind = "Event",
		dir = "C2S",
		args = {},
		limit = { perSecond = 0.5, burst = 1 },
		owner = "Onboarding",
		notes = "Settings: ends the flow (onboarding.done = true). Grants nothing and unlocks nothing early.",
	},
	UnlockSeen = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "featureId", type = "string" } },
		limit = { perSecond = 2, burst = 6 },
		owner = "Retention",
		notes = "The client showed the unlock moment for a Config.Unlocks feature. The server sets PlayerData.unlockSeen only if the feature really is unlocked.",
	},
	SetSprint = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "on", type = "boolean" } },
		limit = { perSecond = 5, burst = 10 }, -- the client sends only on change, at most every Movement.sendInterval (0.25 s)
		owner = "World",
		notes = "14 Dec movement: the player wants to sprint (hold LeftShift, an L3 click, the touch sprint toggle or Always sprint). The server alone writes Humanoid.WalkSpeed = Config.Movement base x (1 + Speed pet buff, capped) x sprintMultiplier while sprinting, clamped to min/max (src/Server/World/WalkSpeed). No stamina. Auto-run is client only (it moves the character with the player's own WalkSpeed).",
	},
	-- pass 9 retention boosts (docs/retention9.md R4, R8)
	RedeemCode = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "code", type = "string" } },
		limit = { perSecond = 1 / 3, burst = 2 },
		owner = "Social",
		returns = "{ code: string, reward: { coins: number?, luckMinutes: number?, pod: string? } }",
		notes = "Pass 9 codes box (Settings). The server normalises the text (upper case, no spaces) and checks Config.Codes: expiry, minStage, one redeem per player (PlayerData.codesRedeemed), then pays through DataService.grantReward. Codes: Invalid, Expired, AlreadyRedeemed, TooEarly, TooManyTries (5 wrong codes in 10 min lock the box for 10 min; data.seconds = time left), NotReady.",
	},
	CheckGroup = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 0.1, burst = 1 },
		owner = "Social",
		returns = "{ member: boolean, podGranted: boolean }",
		notes = "Pass 9 group perk: the Settings \"Check again\" button after joining the Kaizen Games group. The server re-reads Player:IsInGroup(Config.Boosts.group.groupId) (fresh, not cached), sets the GroupMember attribute and the +luck, and grants the one-time pod. Codes: Off (groupId is 0), NotReady.",
	},
	BusierOffer = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "players", type = "integer" } }, -- players in the server the card would send them to (0 = unknown)
		owner = "Social",
		notes = "Pass 10 empty servers: the player has been alone for Config.Alone.offer.aloneSeconds and a busier server (3 to 7 players) exists; the client queues one small dismissible card (Join a busier island?) through Present. It leaves by itself after offer.answerSeconds.",
	},
	BusierReply = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "choice", type = "string" } }, -- "Join" | "Stay" | "Gone" (the card timed out or was dropped; counts as nothing)
		limit = { perSecond = 0.5, burst = 2 },
		owner = "Social",
		notes = "Pass 10: the answer to BusierOffer. Join: the server flushes the save, then TeleportService:TeleportToPlaceInstance to a registry server (it re-checks the pick; the client names none). Stay: counts toward the two-Stay limit (PlayerData.bonuses.busierStays). Unknown choices and replies with no offer pending are ignored.",
	},
	LifeSign = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "text", type = "string" } },
		owner = "Social",
		notes = "Pass 10: one ticker line about something that happened on another server (a Rare+ tame, a rebirth, a Thunderhead stage reached). Built on the server from fixed templates (Logic/Alone.TEXT) with a display name only; at most one per Config.Alone.life.tickerGapSeconds and only while the server has Config.Alone.life.maxPlayers players or fewer. The client shows it as a low-priority info toast.",
	},
	BoostSeen = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "key", type = "string" }, { name = "accepted", type = "boolean?" } },
		limit = { perSecond = 0.2, burst = 2 },
		owner = "Social",
		notes = "Pass 9 one-time moments, saved so no device shows them again. key \"Favourite\": the client showed the one favourite prompt (AvatarEditorService:PromptSetFavorite); accepted = the player favourited; the server sets PlayerData.bonuses.favouriteAsked and logs FavouritePrompted. Nothing is ever granted for favouriting (Roblox rules). key \"FriendsTip\": the \"Play with friends for bonus coins\" coach tip was shown; sets bonuses.friendsTipSeen. Other keys are ignored.",
	},

	---------------------------------------------------------------- server -> client
	StatePatch = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "patches", type = "table" } },
		owner = "Economy",
		notes = "List of {path: {string}, value: any}. Applied in order to the client's ClientState copy. Paths use ClientState field names. Maps (string keys) may be patched per key, e.g. {'upgrades','FireRate'}. Arrays (pen) are NEVER patched per index: always send the whole array at its own path, e.g. {'pen'} = full list.",
	},
	CoinsSync = {
		kind = "Unreliable",
		dir = "S2C",
		args = {
			{ name = "coins", type = "number" },
			{ name = "incomePerSecond", type = "number" },
			{ name = "serverTime", type = "number" },
		},
		owner = "Economy",
		notes = "Sent once a second. UI interpolates coins between syncs. Authoritative coins also arrive in StatePatch on any spend.",
	},
	-- Pass 11 luck tiers (W3)
	BuyLuckStand = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 4, burst = 6 },
		owner = "Economy",
		returns = "{ level: integer, spent: number, coins: number }",
		notes = "One Luck stand level (Config.LuckTiers.stand). Codes: NotEnoughCoins, MaxLevel, NotReady. Sold from the odds panel and LuckStand-tagged parts.",
	},
	LuckState = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "state", type = "table" }, { name = "open", type = "boolean?" } },
		owner = "Economy",
		notes = "{ luck, chances { Normal, Gold, Rainbow, Cosmic }, stand, standMax, standCost, standPer, boostUntil, upgrades }. Sent on join, after a tame or stand buy, and when the tier luck changes (boost ends, pets swapped). open = true: a LuckStand prompt asked to open the odds panel.",
	},
	TameResult = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "result", type = "table" } },
		owner = "Creatures",
		notes = "To the tamer only. Payload is Types.TameResult. Client plays the tier cinematic from Config.Rarities[rarity].cinematic.",
	},
	ShotFx = {
		kind = "Unreliable",
		dir = "S2C",
		args = {
			{ name = "shooterUserId", type = "integer" },
			{ name = "origin", type = "Vector3" },
			{ name = "hitPos", type = "Vector3" },
			{ name = "colour", type = "integer" }, -- 0xRRGGBB paint colour
			{ name = "hit", type = "boolean" }, -- true when the shot painted a creature (drives the hit sound/splat)
		},
		owner = "Creatures",
		notes = "To all clients except the shooter (who predicts locally). Cosmetic only.",
	},
	Announcement = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "kind", type = "string" }, { name = "data", type = "table" } },
		owner = "Creatures",
		notes = "To all clients. Kinds and data in Events.Announcements.",
	},
	FlockState = {
		kind = "Event",
		dir = "S2C",
		args = {
			{ name = "phase", type = "string" }, -- "Idle" | "Warning" | "Active"
			{ name = "phaseEndsAt", type = "number" }, -- server time
			{ name = "nextFlockAt", type = "number" }, -- server time
		},
		owner = "Creatures",
		notes = "Sent on every phase change and to each player on join.",
	},
	EggShopState = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "slots", type = "table" }, { name = "restockAt", type = "number" } },
		owner = "Economy",
		notes = "slots: {{eggId: string, stock: integer, price: number, poolIsland: IslandId?, incomeEach: number?, odds: {{r: RarityId, p: number, s: {CreatureId}}}?}}. odds (pass 9) is the pod's drop table: chance p of each rarity r on one open at the player's steady luck and the species s it can be (Logic/PodOdds). poolIsland (the island whose creatures the pod rolls; differs from the egg's own island on the rare slot) and incomeEach (expected coins per second of one creature from this pod with the player's current multipliers, Logic/EggValue) are additive and optional for old clients. Per player (stock is personal). restockAt is os.time() epoch seconds (the restock clock is global), not GetServerTimeNow.",
	},
	ComboState = {
		kind = "Event",
		dir = "S2C",
		args = {
			{ name = "combo", type = "integer" }, -- the tame combo after this tame: 1 = none yet, then 2, 3, ... (the bonus stops growing at Config.Combat.combo.maxStep)
			{ name = "coins", type = "number" }, -- the bonus this tame paid (0 below x2), already added as Combo coins
			{ name = "banked", type = "number" }, -- coins banked in this combo so far (never lost when it breaks)
			{ name = "window", type = "number" }, -- seconds the combo stays alive without another tame
		},
		owner = "Feel",
		notes = "Pass 9: sent to the tamer after every blaster tame (sources in Config.Combat.combo.sources) by src/Server/Feel/ComboService, from the CreatureTamed bus event. The client draws the combo meter and, when the window runs out, the peak and the banked total (no loss feedback).",
	},
	Notify = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "key", type = "string" }, { name = "params", type = "table?" } },
		owner = "any server role",
		notes = "Toast. key is a string id in UI's copy table (e.g. PenFull, IslandUnlocked, OfflineEarnings). No raw text from the server. World spec keys (params): StageUnlocked { stageId }, StageFirstEntry { stageId }, ChestFound { stageId, coins }, PetSlotGained { slots } (slots = number the pass adds, not the new total), GateStuckOffer { stageId }, PetLevelUp { uid, level }, AlphaAppeared { stageId, creatureId }, IslandOpensSoon { islandId, opensAt }, IndexMilestone { milestone, species, reward: { kind, coins? | minutes? | amount? } }. robux12 keys: StoreTrialEnded { productId } (once), StoreGiftIn { productId, name }, StoreGiftSent { productId, name }, StoreGiftBack { productId, name } (the friend had it already), StoreAnimal { creatureId }, LuckySplatUsed { left }. Pass 4 keys: Collected { creatureId, rarity, finish, count, copies } (the small collect toast; count = merged tames), PetUpgraded { uid, level }, PetFused { uid, action, star }, StreakKept { streak, grace: boolean }, StreakTier { days }, MilestoneReady { milestoneId }, RushDone { def }, RushFailed { def }, WeeklyReady { objectiveId }, OfflineReminder { hours }, FeatureLocked { featureId } (a locked surface was used). 12 Dec quest keys: QuestComplete { questId, kind } (a quest just finished and is ready to claim), QuestsRefreshed { } (the daily set rotated at 00:00 UTC), QuestClaimed { coins, bonusKind? } (sent after a claim, so a claim from any surface shows one toast). Pass 9 Team Tame: TeamTame { creatureId, rarity, names: {string} (the other players' display names), assist: boolean } to every player on a team tame. Pass 9 Stage Stamps: StageStamp { stageId, total, points, coins, xp, untilPoint } (a Stage Stamp landed on a tame; the UI plays the stamp moment), StageStampBackfill { count, total, points } (stamps an older save already qualified for, claimed on load: one toast). Pass 9: ComboIntro { window } (the first tame combo of a player's life, once, from Feel/ComboService).",
	},
	BounceLaunch = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "velocity", type = "Vector3" } },
		owner = "World",
		notes = "To the player who just touched a BouncePad (13 Dec QA round 2). The client owns its character physics, so a server write of AssemblyLinearVelocity does nothing; the server validates (on the pad, per-player cooldown, velocity clamped to 150) and sends the launch here. The client applies it to its own root and holds the horizontal part against Humanoid air control until it lands or about 1.5 s pass.",
	},
	OfferTrigger = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "offerId", type = "string" }, { name = "reason", type = "string" } },
		owner = "Commerce",
		notes = "A pop-up offer (docs/robux12.md D; every timing rule is the server's, Commerce/OfferLogic). reason = the moment: PenFull | FullPenRare | GateStuck | VipSession | SeasonEnding. The card buys through StorePrompt and answers \"No thanks\" with OfferAnswer.",
	},
	-- robux12, the Robux store (docs/robux12.md E)
	StorePrompt = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "itemId", type = "string" }, { name = "source", type = "string" }, { name = "target", type = "table?" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Commerce",
		returns = "{ banked: boolean? } -- banked: something already paid for was used, no prompt opened",
		notes = "Asks the server to open the Roblox purchase prompt for a Config.Products id. source = where it was pressed (letters, digits, _). target: { toUserId } for Gift_<pass>, { stageId } for GateTicket<Island>. Codes: Invalid, NotReady, NotForSale (hidden, off sale, out of season, or a random item this player may not buy), Owned, Stopped (plenty for today), OddsFirst (call StoreOdds first), StormFull, NoFriend, FriendOwns, Locked, Busy.",
	},
	StoreOdds = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "itemId", type = "string" } },
		limit = { perSecond = 3, burst = 6 },
		owner = "Commerce",
		returns = "{ kind: 'Pod' | 'Splat' | 'Luck', rows: { { id, p, gold?, now? } }, fixed: boolean?, ... } (Server/Data/StoreRules.storeOdds)",
		notes = "The live odds of a random item, from the maths the roll uses, and the server's note that this player has been shown them: StorePrompt refuses a random item without it. A pod's note is cleared after every pull, because its odds change.",
	},
	StoreUse = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "token", type = "string" }, { name = "target", type = "table?" } },
		limit = { perSecond = 1, burst = 3 },
		owner = "Commerce",
		returns = "{ minutes: integer? }",
		notes = "Uses something bought earlier and still saved: PaintStorm | CoinRush | Gate (target.stageId). Codes: StormFull, NoTicket, Locked, Invalid.",
	},
	OfferAnswer = {
		kind = "Event",
		dir = "C2S",
		args = { { name = "itemId", type = "string" }, { name = "answer", type = "string" } },
		limit = { perSecond = 1, burst = 2 },
		owner = "Commerce",
		notes = "answer 'no' = No thanks on a pop-up offer: that item rests (3 days, then 14, then for good).",
	},
	StoreGrant = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "productId", type = "string" }, { name = "result", type = "table" }, { name = "saved", type = "boolean" } },
		owner = "Commerce",
		notes = "A purchase has reached the save: the thank-you moment. result = StoreRules.storeGrant data (kind, and token + count, minutes, coins, pulls { { creatureId, gold, uid } }, toName). saved = it waits in the store until it can be used. Never sent for a free trial.",
	},
	ServerBoost = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "kind", type = "string" }, { name = "endsAt", type = "number" }, { name = "buyer", type = "string" }, { name = "fresh", type = "boolean" } },
		owner = "Commerce",
		notes = "A bought boost for the whole server: PaintStorm (luck x2) or CoinRush (coins). endsAt os.time(), in the past = over. buyer = the display name to thank. fresh = just started or extended (show the thank-you banner). Also to a player who joins while one runs.",
	},
	---------------------------------------------------------------- pass 4, server -> client
	XpGained = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "amount", type = "number" }, { name = "reason", type = "string" }, { name = "level", type = "integer" }, { name = "xp", type = "number" }, { name = "xpToNext", type = "number" } },
		owner = "Economy",
		notes = "To the player, at most 4 a second (tames inside the same 0.25 s are summed). reason: Tame | FirstCatch | Stage | Quest | Rush | Chest | Alpha | Daily | Milestone. Drives the XP bar; the saved values also arrive in StatePatch (level, xp).",
	},
	LevelUp = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "level", type = "integer" }, { name = "points", type = "integer" }, { name = "rewards", type = "table" } },
		owner = "Economy",
		notes = "The level-up moment. points = unspent skill points now. rewards: list of { kind = 'Egg' | 'LuckBoost', eggId?, minutes? } (Config.Progression.levelRewards). One per level gained, in order.",
	},
	ShotResult = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "uid", type = "string" }, { name = "result", type = "string" }, { name = "drops", type = "integer" }, { name = "paint", type = "number" }, { name = "crit", type = "boolean" } },
		owner = "Creatures",
		notes = "To the shooter only, once per shot that reached the server. result: Hit | Crit | Dodged | Miss | Tamed. drops = the damage number shown (Config.Combat.hp.dropsPerHp per hp), paint = the bar after the hit (0..1). Moved here from ReplicatedStorage.CombatNet (combat/feel4): the orchestrator switches Server/Creatures/CombatNet and Client/Blaster/CombatLink to Net when it wires this.",
	},
	PetShotFx = {
		kind = "Unreliable",
		dir = "S2C",
		args = { { name = "ownerUserId", type = "integer" }, { name = "fromPos", type = "Vector3" }, { name = "uid", type = "string" }, { name = "drops", type = "integer" } },
		owner = "Creatures",
		notes = "To all clients when a pet hit lands (CombatService.applyDamage kind 'pet' with opts.fromPos). Cosmetic: the pet's lunge, the paint blob and the small number. Also from CombatNet, same move.",
	},
	OfflineSummary = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "coins", type = "number" }, { name = "seconds", type = "number" }, { name = "capSeconds", type = "number" }, { name = "rate", type = "number" }, { name = "capped", type = "boolean" } },
		owner = "Economy",
		notes = "Once on join when seconds away >= Config.Retention.offline.welcomeBackMinSeconds: the welcome-back popup. coins are already in offline.pendingCoins; ClaimOfflineEarnings pays them. capped = the cap cut the stay short (the popup then points at Night Shift and the streak).",
	},
	OnboardingStep = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "step", type = "integer" }, { name = "id", type = "string" }, { name = "done", type = "boolean" } },
		owner = "Onboarding",
		notes = "The step the player is on (Config.Onboarding.steps[step].id), on join and on every change. done = the flow is over.",
	},
	FeatureUnlocked = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "featureId", type = "string" } },
		owner = "Retention",
		notes = "A Config.Unlocks feature just opened for this player (never sent for features inside PlayerData.unlockBaseline). The client plays the unlock moment, then sends UnlockSeen.",
	},
	RushOffer = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "def", type = "string" }, { name = "target", type = "number" }, { name = "seconds", type = "integer" }, { name = "offerEndsAt", type = "number" }, { name = "coins", type = "number" } },
		owner = "Retention",
		notes = "A rush quest is on offer until offerEndsAt (os.time()). RushQuest('Accept') starts it; progress then arrives in StatePatch (rush).",
	},
	---------------------------------------------------------------- pass 9 session retention (Retention)
	SpinWheel = {
		kind = "Function",
		dir = "C2S",
		args = {},
		limit = { perSecond = 1, burst = 2 },
		owner = "Retention",
		returns = "{ segment: integer, segmentId: string, kind: string, coins: number?, luckMinutes: number?, points: integer?, pod: string?, spin: table }",
		notes = "One spin of the daily wheel: today's free spin first, then a banked extra. The server rolls (Config.Sessions.spin weights) and pays; the client turns the wheel to `segment`. Codes: NoSpins.",
	},
	GiftsState = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "startedAt", type = "number" }, { name = "claimed", type = "table" }, { name = "granted", type = "table" } },
		owner = "Retention",
		notes = "On join and whenever a playtime gift comes due: the session start (workspace:GetServerTimeNow() seconds), the gift ids already paid, and what was just paid ({ id, coins?, luckMinutes?, points?, pod?, spins? }, empty on join). Gifts pay themselves (design review 3.2); the client only shows them.",
	},
	ServerEvent = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "id", type = "string" }, { name = "endsAt", type = "number" }, { name = "nextId", type = "string" }, { name = "nextAt", type = "number" }, { name = "source", type = "string" } },
		owner = "Retention",
		notes = "The server event now (id \"\" = none, endsAt os.time()), the next one this server will run, global or its own pre-rolled mini event (nextAt os.time()), and the source of the current one (Global | Mini | None). On join, at every change, and once a minute. The Golden Flock keeps its own FlockState.",
	},
	AchievementDone = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "achievementId", type = "string" } },
		owner = "Social",
		notes = "Pass 9. An achievement has just been completed (its reward is waiting in the Achievements panel). Sent once per achievement, ever. The client shows one toast through ToastQueue.",
	},
	TreeState = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "stats", type = "table" }, { name = "pointsLeft", type = "integer" } },
		owner = "StatTree",
		notes = "The summed tree stats (Types.StatTotals) and unspent points, on join and after BuyNode or RespecTree, so no client re-derives them.",
	},
}

-- Remote instances live in ReplicatedStorage.Remotes, named exactly as the keys above.
return Remotes
