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
		limit = { perSecond = 12, burst = 16 }, -- max FireRate is 7/s; headroom for jitter
		owner = "Creatures",
		notes = "Server is authoritative: checks fire-rate cooldown from the player's FireRate level, range from BlasterRange, line of sight, and a 6 degree aim cone around targetUid. Applies paint = PaintStrength value per hit.",
	},
	BuyUpgrade = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "upgradeId", type = "string" } },
		limit = { perSecond = 4, burst = 6 },
		owner = "Economy",
		returns = "{ upgradeId: UpgradeId, newLevel: integer, coins: number }",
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
		notes = "Altar egg (Config.Stages[stageId].eggId) on Outpost/Summit stages. Codes: Locked (stage not unlocked), NotEnoughCoins, OutOfStock (Eggs.StageShop.stockPerRestock per restock), PenFull, TooFar (> Eggs.StageShop.altarRadius = 14 studs from the EggAltar), Invalid.",
	},
	-- Chests and the glider use ProximityPrompt/Touched handled on the server by World: no remote. Bounce pads send BounceLaunch (S2C) so the owning client applies the launch.
	BuyEgg = {
		kind = "Function",
		dir = "C2S",
		args = { { name = "slot", type = "integer" } },
		limit = { perSecond = 2, burst = 3 },
		owner = "Economy",
		returns = "TameResult",
		notes = "Codes: OutOfStock, NotEnoughCoins, PenFull, Invalid. The reveal plays the paint-splat tame cinematic, not an egg hatch.",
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
		notes = "Keys: lowEffects, music, sfx, skipCinematics, reducedMotion. Unknown keys ignored.",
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
		notes = "UI-only analytics (OfferShown, OfferClicked, CinematicShown, CinematicSkipped, IndexOpened, ShopOpened). Server whitelists names flagged clientReported in Analytics.Custom. value format: '<number>|<field1>|<field2>|<field3>' = the event's numeric value then its fields in Analytics.Custom order, e.g. '7.0|Mythic' or '9.5|DoubleCoins|PenFull'. Server parses with Analytics.parseClientValue and drops anything malformed.",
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
		notes = "slots: {{eggId: string, stock: integer, price: number, poolIsland: IslandId?, incomeEach: number?}}. poolIsland (the island whose creatures the pod rolls; differs from the egg's own island on the rare slot) and incomeEach (expected coins per second of one creature from this pod with the player's current multipliers, Logic/EggValue) are additive and optional for old clients. Per player (stock is personal). restockAt is os.time() epoch seconds (the restock clock is global), not GetServerTimeNow.",
	},
	Notify = {
		kind = "Event",
		dir = "S2C",
		args = { { name = "key", type = "string" }, { name = "params", type = "table?" } },
		owner = "any server role",
		notes = "Toast. key is a string id in UI's copy table (e.g. PenFull, IslandUnlocked, OfflineEarnings). No raw text from the server. World spec keys (params): StageUnlocked { stageId }, StageFirstEntry { stageId }, ChestFound { stageId, coins }, PetSlotGained { slots } (slots = number the pass adds, not the new total), GateStuckOffer { stageId }, PetLevelUp { uid, level }, AlphaAppeared { stageId, creatureId }, IslandOpensSoon { islandId, opensAt }, IndexMilestone { milestone, species, reward: { kind, coins? | minutes? | amount? } }. 12 Dec quest keys: QuestComplete { questId, kind } (a quest just finished and is ready to claim), QuestsRefreshed { } (the daily set rotated at 00:00 UTC), QuestClaimed { coins, bonusKind? } (sent after a claim, so a claim from any surface shows one toast).",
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
		notes = "Server decides when an offer may show (never before the first pen is full). UI decides how, and prompts the purchase itself with MarketplaceService (no purchase remote; Commerce verifies ownership server-side). reason: PenFull | Pity | Rebirth | GateStuck (and any existing reasons).",
	},
}

-- Remote instances live in ReplicatedStorage.Remotes, named exactly as the keys above.
return Remotes
