--!strict
-- Every player-facing string lives here. The server sends keys, never text.
-- Plain English, UK spelling, no emojis (ASCII only), never the word "bot".
-- {name} placeholders are filled from params by Copy.render; numbers are formatted by the caller.

local Copy = {}

-- Notify keys. tone: "good" | "bad" | "info" | "warn" picks the toast colour.
Copy.toasts = {
	PenFull = { text = "{capacity}/{capacity}", tone = "warn", seconds = 2.5 }, -- wordless (pass 11): the count only; the beam shows the stand,
	ComboIntro = { text = "Combo! Tame again within {window} seconds for bonus coins", tone = "good", seconds = 4 }, -- pass 9, once ever
	IslandUnlocked = { text = "{island} unlocked", tone = "good", seconds = 3.5 },
	OfflineEarnings = { text = "Welcome back. {coins} coins earned while away.", tone = "good", seconds = 4 },
	NotEnoughCoins = { text = "Not enough coins yet", tone = "bad" },
	MaxLevel = { text = "Already at max level", tone = "info" },
	UpgradeBought = { text = "{upgrade} level {level}", tone = "good" },
	Locked = { text = "Not unlocked yet", tone = "bad" },
	TooFar = { text = "Move closer to the stand", tone = "info" },
	QuestChanged = { text = "That quest has changed. Check your new quests.", tone = "info", seconds = 3 },
	Busy = { text = "Busy, try again in a moment", tone = "info" },
	OutOfStock = { text = "Sold out until the next restock", tone = "bad" },
	EggBought = { text = "Pod bought", tone = "good" },
	DailyGiftClaimed = { text = "Daily gift claimed", tone = "good", seconds = 3.5 },
	DailyGiftReady = { text = "Your daily gift is ready", tone = "info", seconds = 3.5 },
	AlreadyClaimed = { text = "Already claimed", tone = "info" },
	NotReady = { text = "Not ready yet", tone = "info" },
	Released = { text = "Released for {coins} coins", tone = "good" },
	RebirthDone = { text = "Rebirth {rebirths} complete. Income x{multiplier}", tone = "good", seconds = 4 },
	-- Notify IndexMilestone { milestone, species, reward }: NotifyPrep turns reward into text (coins, luck boost, pet XP)
	IndexMilestone = { text = "Index milestone: {species} species found. Reward: {reward}", tone = "good", seconds = 4 },
	PerkMaxed = { text = "That perk is at its top level. Pick another.", tone = "info", seconds = 3 },
	PerkInvalid = { text = "Pick a rebirth perk first", tone = "info", seconds = 2.5 },
	IndexRewardClaimed = { text = "Set complete. Income boost claimed.", tone = "good", seconds = 3.5 },
	BoostStarted = { text = "{boost} boost started", tone = "good" },
	Tamed = { text = "{creature} tamed", tone = "good", seconds = 2.4 },
	TamedMany = { text = "{n} more tamed", tone = "good", seconds = 2.4 },
	-- pass 4: the small toast for every catch after the first of a species or variant (tinted by rarity)
	Collected = { text = "{creature} collected", tone = "good", seconds = 2.2 },
	CollectedVariant = { text = "{variant} {creature} collected", tone = "good", seconds = 2.2 },
	FlockCaught = { text = "Flock creature tamed", tone = "good" },
	SettingSaved = { text = "Saved", tone = "info", seconds = 1.2 },
	PurchaseThanks = { text = "Thank you", tone = "good" },
	NotForSale = { text = "Not on sale yet", tone = "info" },
	RateLimited = { text = "Slow down a little", tone = "info", seconds = 1.5 },
	IslandLocked = { text = "{island} needs {needs}", tone = "bad", seconds = 3.5 },
	-- stages (world spec 3.6, 5 and 8.6)
	StageUnlocked = { text = "{stage} unlocked", tone = "good", seconds = 3 },
	StageFirstEntry = { text = "Welcome to {stage}", tone = "good", seconds = 2.5 },
	ChestFound = { text = "Chest found: {coins} coins", tone = "good", seconds = 3 },
	PetSlotGained = { text = "{slots} new pet {slots|slot|slots}", tone = "good", seconds = 3.5 },
	PetSlotGainedOne = { text = "New pet slot unlocked", tone = "good", seconds = 3.5 }, -- NotifyPrep picks this for slots = 1
	PetSlotEarned = { text = "New pet slot", tone = "good", seconds = 3.5 },
	PetLevelUp = { text = "{pet} is level {level}", tone = "good", seconds = 2.5 },
	AlphaAppeared = { text = "An Alpha {creature} appeared in {stage}", tone = "warn", seconds = 4 },
	IslandOpensSoon = { text = "{island} opens soon", tone = "info", seconds = 3.5 },
	GateStuckOffer = { text = "{stage} is a bit out of reach. A coin boost can help.", tone = "info", seconds = 4 },
	LockedStage = { text = "{stage} is not open yet", tone = "bad", seconds = 3 },
	GateNeedCoins = { text = "Need {cost} coins for this gate", tone = "bad", seconds = 3 },
	GateNeeds = { text = "Gate needs {needs}", tone = "bad", seconds = 3.5 },
	GateLocked = { text = "Open the stage before this one first", tone = "bad", seconds = 3 },
	GateTooFar = { text = "Walk up to the gate to open it", tone = "info", seconds = 2.5 },
	GateAlreadyOpen = { text = "This gate is already open", tone = "info" },
	TravelHere = { text = "You are already here", tone = "info", seconds = 1.5 },
	TravelWalk = { text = "Walk there once to unlock travel", tone = "info", seconds = 3 },
	TravelLocked = { text = "Walk there once to unlock travel", tone = "bad", seconds = 3 },
	TravelBusy = { text = "Travel is cooling down. Try again in a moment.", tone = "info", seconds = 2 },
	FindNone = { text = "None open yet", tone = "info", seconds = 2.5 },
	TravelStageLocked = { text = "Open this stage's gate first", tone = "bad", seconds = 3 },
	InviteFriendJoined = { text = "{friend} joined. Double coins started.", tone = "good", seconds = 4 },
	InviteWelcome = { text = "{friend} invited you. Double coins started.", tone = "good", seconds = 4 },
	InviteUnavailable = { text = "Invites are not available right now", tone = "info", seconds = 2.5 },
	-- pass 9 retention boosts (Notify keys from Social and Retention; the rest of their text is BoostCopy)
	FriendsBonusUp = { text = "{friend} is here. Friends bonus +{percent}% coins.", tone = "good", seconds = 4 },
	GroupPerk = { text = "Thanks for joining the group: +{percent}% luck and a free pod", tone = "good", seconds = 4.5 },
	ComebackBoost = { text = "Welcome back! Double coins for {minutes} minutes and a free pod", tone = "good", seconds = 5 },
	PetNoSlot = { text = "No free pet slot", tone = "bad", seconds = 2.5 },
	PetSlotLocked = { text = "Reach {stage} to open this slot", tone = "info", seconds = 3 },
	PetSlotHint = { text = "Tap a creature below to equip it", tone = "info", seconds = 2.5 },
	PetBestDone = { text = "Best pets equipped", tone = "good", seconds = 2 },
	PetInvalid = { text = "That creature is not in your pen", tone = "bad" },
	StageEggTooFar = { text = "Move closer to the egg altar", tone = "info" },
	StageEggBought = { text = "Egg bought", tone = "good" },
	-- 12 Dec quests (Notify QuestComplete { questId, kind }, QuestClaimed { coins, bonusKind }, QuestsRefreshed)
	QuestComplete = { text = "Quest complete. Tap Quests to claim.", tone = "good", seconds = 3 },
	QuestClaimed = { text = "Quest reward: {coins} coins", tone = "good", seconds = 3 },
	QuestsRefreshed = { text = "New daily quests are ready", tone = "info", seconds = 3 },
	-- pass 9 Team Tame (Notify TeamTame { creatureId, names, assist }): NotifyPrep joins names with Copy.teamTame
	TeamTame = { text = "Team tame! {creature} with {names}", tone = "good", seconds = 3 }, -- the only toast on a team tame (no Collected toast)
	TeamTameAssist = { text = "Team tame! {creature} is yours too, with {names}", tone = "good", seconds = 3.5 },
}

-- Joining words for a list of player names ("Sam", "Sam and Alex", "Sam, Alex and Jo").
Copy.teamTame = {
	sep = ", ",
	andWord = " and ",
}

-- Rotating quests (12 Dec). defs: one line per Config.Quests pool id; {n} is the target, {island} the island name.
Copy.quests = {
	title = "Quests",
	chip = "Quests {done}/{cap}",
	chipClaim = "Claim reward",
	chipAllDone = "All done",
	today = "Today",
	claimedChip = "{done}/{cap} claimed",
	claim = "Claim",
	expired = "Expired",
	progress = "{have} / {need}",
	reward = "{coins} coins",
	luck = "Luck boost {minutes} min",
	petXp = "Pet XP {xp}",
	-- 17 Dec pet reach: the Pets detail card stats (PetMath.attackStats: radius in studs, damageShare = a hit as a multiple of your blaster hit)
	petReach = "Reach {studs} studs",
	petHit = "Hits for {share}x your blaster",
	allDoneTitle = "All done for today",
	allDoneSub = "New quests in {h}h {m}m",
	allDoneSubMinutes = "New quests in {m}m",
	rotates = "New quests every day at 00:00 UTC. A claimed quest is replaced right away.",
	loading = "Loading your quests",
	empty = "New quests are on the way. Keep playing and they appear.",
	expand = "Show quests",
	collapse = "Hide quests",
	defs = {
		TameHere = "Tame {n} creatures on {island}",
		TameMore = "Tame {n} creatures on {island}",
		TameRare = "Tame {n} Rare or better",
		TameEpic = "Tame {n} Epic or better",
		NewSpecies = "Catch {n} new species for your Index",
		OpenChest = "Open a paint chest",
		EquipPet = "Equip a pet",
		EarnCoins = "Earn {n} coins",
		EarnBig = "Earn {n} coins",
		VisitStage = "Visit a new stage",
		LevelPet = "Level up pets {n} times",
		TameAlpha = "Tame an Alpha",
		JoinFlock = "Tame {n} in the Golden Flock",
	},
	-- Wording when the target is exactly 1 (no "1 times"); defs above is used for every other target.
	defsOne = {
		TameRare = "Tame a Rare or better",
		TameEpic = "Tame an Epic or better",
		NewSpecies = "Catch a new species for your Index",
		LevelPet = "Level up a pet",
		TameHere = "Tame a creature on {island}",
	},
}

-- ActionResult.code -> toast key, for results of the C2S Functions.
Copy.codeToKey = {
	NotEnoughCoins = "NotEnoughCoins",
	MaxLevel = "MaxLevel",
	Locked = "Locked",
	PenFull = "PenFull",
	AlreadyClaimed = "AlreadyClaimed",
	NotReady = "NotReady",
	OutOfStock = "OutOfStock",
	Busy = "Busy",
	RateLimited = "RateLimited",
	TooFar = "TooFar", -- BuyEgg's stand distance check (it had no toast, so the buy failed silently)
	Invalid = "TooFar", -- the stand distance check is the usual cause of Invalid on BuyUpgrade
}

-- Goal card lines (one line each). ids match Goals.current.
Copy.goals = {
	FirstTame = "Tag the glowing creature",
	CrossBridge = "Cross the Puff Bridge",
	Tame3 = "Tame {n} to open {stage}",
	EquipPet = "Equip your first pet",
	BuyUpgrade = "Buy {upgrade} {where}",
	PenSpace = "Pen full. Buy Pen Space",
	TamesFor = "Tame {n} {n|creature|creatures} to open {stage}",
	UpgradeFor = "Raise {upgrade} to level {level} for {stage}",
	IndexFor = "Find {n} {island} species for {stage}",
	LevelFor = "Reach level {level} for {stage}",
	RebirthFor = "Rebirth {n} {n|time|times} to open {stage}",
	SaveFor = "Save {coins} coins for {stage}",
	UnlockReady = "Open {stage} at its gate",
	Rebirth = "Rebirth is ready",
	AllStages = "Every stage is open. Chase rarer creatures.",
	Explore = "Tame rarer creatures to grow your income",
}

-- {where} in the Buy goal: says where the glowing stand is (GuideModel.pickStand decides which).
Copy.standWhere = {
	hub = "at the hub plot stand",
	outpost = "at the nearest outpost stand",
}

-- Pieces used by NotifyPrep to build the IslandLocked line.
Copy.needs = {
	tames = "{n} {n|tame|tames}",
	range = "Range level {n}",
	join = " and ",
}

Copy.hud = {
	buffNames = { Coins = "Coins", Luck = "Luck", Paint = "Paint", Speed = "Speed", Reach = "Reach" },
	buffMore = "+{n} more",
	pen = "Pen {count}/{cap}",
	penFull = "Pen full",
	penResting = "{n} resting",
	income = "+{rate}/s",
	incomeShort = "+{rate}/s",
	flockIdle = "Golden Flock in {time}",
	flockWarning = "Golden Flock in {seconds}",
	flockActive = "Golden Flock {time}",
	flockUnknown = "Golden Flock soon",
	ladderBanner = "Follow the beam to the gate.",
	penFullNudge = "Pen full. Follow the beam to Pen Space.",
	flockBanner = "The Golden Flock is here. Tag them fast.",
	coinsLabel = "Coins",
}

Copy.buttons = {
	index = "Index",
	shop = "Shop",
	daily = "Daily",
	rebirth = "Rebirth",
	settings = "Settings",
	eggs = "Pods",
	close = "Close",
	claim = "Claim",
	buy = "Buy",
	skip = "Skip",
	max = "MAX",
	pets = "Pets",
	map = "Map",
	home = "Home",
	continue = "Continue",
	equipBest = "Equip best",
	equip = "Equip",
	unequip = "Unequip",
	open = "Open",
}

-- The walk-up buy panel (16 Dec). toast: one line for a run of buys ({count} levels, {level} the new level).
Copy.buyPanel = {
	buy1 = "Buy 1",
	buy10 = "Buy 10",
	max = "Max",
	toast = "{upgrade} +{count}, now Lv {level}",
}

Copy.stand = {
	level = "Lv {level}",
	max = "MAX LEVEL",
	cost = "{cost} coins",
	prompt = "Buy",
}

-- Walk-up prompt wording: the action is a verb and the object is never empty.
Copy.prompts = {
	daily = { action = "Claim", object = "Daily Gift" },
	rebirth = { action = "Rebirth", object = "Rebirth" },
	index = { action = "Open", object = "Creature Index" },
	luck = { action = "Open", object = "Luck" },
	eggs = { action = "Open", object = "Pods" },
	unlock = { action = "Unlock" }, -- object is the stage name (Unlock panel)
	gate = { action = "Open gate", object = "{name}" }, -- World's gate prompt; name is the stage name
	chest = { action = "Open chest", object = "Paint Chest" }, -- World's chest prompt
	stageEgg = { action = "Buy", object = "{egg}" },
	stand = { action = "Buy", object = "{upgrade} Lv {level}" },
}

-- Pass 9: the walk-up prompt card and the gate approach card (PromptUi, PromptModel).
Copy.promptUi = {
	tap = "Tap", -- the key block on touch: the whole card is the button
	gateKicker = "{island}, stage {n}",
	holdToOpen = "", -- pass 11 QA2: wordless; the button carries a press-and-hold ring (PromptUi.holdRing) and fills as you hold
	needCoins = "{have} / {need}",
	needReq = "{have} / {need}",
	time = { now = "Ready now", seconds = "about {n} s", minutes = "about {n} min", hours = "about {n} h", never = "Tame creatures to earn coins" },
	rate = "Your pen earns {rate}/s",
	needMore = "Need {need} more: {eta} of income",
	orAlt = "{base}, or {alt}",
	needAlt = "Need {need} more: {alt}",
	orTime = "or {eta} of income", -- the small line under a faster route on a long wait
	route = {
		claimQuest = "Claim your quest reward for coins",
		finishQuest = "Finish a quest for coins",
		claimAchievement = "Claim an achievement reward",
		penSpace = "Upgrade Pen Space to earn more",
		skillPoint = "Spend your skill point on a coin skill",
		rebirth = "Rebirth for x{mult} income",
	},
	gateAction = "Open gate",
	ready = "You can open it now",
	hint = {
		tames = "Tame {n} more creatures", tamesOne = "Tame 1 more creature",
		index = "Find {n} more {island} species",
		upgrade = "Upgrade {upgrade} to Lv {level}",
		rebirths = "Rebirth {n} more times", rebirthsOne = "Rebirth once more",
	},
	petSlot = "+1",
	signReady = "Ready!",
}

Copy.cinematic = {
	newEntry = "NEW",
	guaranteed = "Guaranteed!", -- R3: the stamp on a pity Legendary's reveal
	penFull = "Pen full, released for coins",
	income = "+{rate}/s",
	odds = "{odds}",
	tamedBy = "Tamed by {name}",
	finish = "{finish}",
	alphaName = "Alpha {creature}",
	alphaMeta = "Alpha defeated",
}

Copy.announce = {
	RareTame = "{name} tamed a {finishPrefix}{creature} ({rarity}). {odds}",
	SkyTakeover = "{name} tamed {creature}. What a catch!",
	PaintStorm = "Paint Storm! Luck x{luck} for {time}",
}

Copy.panels = {
	indexTitle = "Creature Index",
	indexProgress = "{found} of {total} found",
	indexUnknown = "???",
	indexBoostTotal = "Set bonuses: +{percent} income",
	indexBoostEach = "+{percent} income",
	indexClaim = "Claim set bonus",
	indexClaimed = "Claimed",
	indexFindAll = "Find all {n}",
	indexSeen = "x{count}",
	rebirthTitle = "Rebirth",
	rebirthBody = "Start again for a bigger coin bonus: income x{next} from then on. Your coins and upgrades reset. You keep your pen, index, stages and pets.",
	rebirthCost = "Cost {cost}",
	rebirthNow = "Rebirth",
	rebirthCurrent = "Rebirths {count}  Income x{multiplier}",
	dailyTitle = "Gifts", -- pass 9: the one Gift entry (daily gift, daily spin, playtime gifts)
	dailyTab = "Daily",
	dailyDay = "Day {day}",
	dailyClaimed = "Come back tomorrow",
	dailyReady = "Claim your gift",
	dailyCoins = "{coins} coins",
	dailyLuck = "Luck boost {minutes} min",
	dailyEgg = "{egg}",
	eggsTitle = "Pod Shop",
	eggsRestock = "Restock in {time}",
	eggsStock = "{stock} left",
	eggsEmpty = "Fresh pods are on the way. Check back in a moment.",
	eggsBest = "Best for you",
	eggsEarlierLow = "Earlier island: lower value",
	eggsLocked = "Opens with {island}",
	eggsLockedButton = "Locked",
	eggsIncome = "Makes {rate} coins every second",
	eggsIncomeOne = "Makes 1 coin every second",
	eggsPayback = "Earns back its price in {time}",
	eggsExplain = "Buy a pod, open it, and a creature hatches that makes coins for you.",
	eggsNoIncome = "Earns nothing",
	eggsConfirmTitle = "Buy this pod?",
	eggsConfirmWallet = "This spends most of your coins on a pod that is not your best buy.",
	eggsTooFar = "Walk to the Pod Shop. Follow the arrow!", -- QA pass 9 m9: a Buy away from the shop said nothing
	eggsConfirmPayback = "This one earns back its price in {time}. Your best pod does it in {best}.",
	eggsConfirmBuy = "Buy anyway",
	offlineTitle = "Welcome back",
	offlineBody = "Your pen earned {coins} coins in {away}.",
	offlineClaim = "Collect",
	settingsTitle = "Settings",
	settingsLowEffects = "Low effects",
	settingsUiSize = "UI size",
	settingsUiSmall = "Small",
	settingsUiNormal = "Normal",
	settingsUiLarge = "Large",
	settingsMusic = "Music",
	settingsSfx = "Sound effects",
	-- pass 9 audio: the volume rows (Settings) and their stepper buttons
	volumeMusic = "Music volume",
	volumeSfx = "Effects volume",
	volumeUi = "Menu sounds",
	volumeAmbient = "World sounds",
	volumeDown = "-",
	volumeUp = "+",
	settingsSkip = "Skip tame cinematics",
	settingsRewardsFull = "Full reward pop-ups",
	settingsAutoFire = "Auto fire on touch",
	settingsOn = "On",
	settingsOff = "Off",
	shopTitle = "Shop",
	shopPass = "Pass",
	shopProduct = "Product",
	shopComingSoon = "Coming soon",
	rebirthNowLabel = "Income now",
	rebirthAfterLabel = "After rebirth",
	rebirthTimes = "x{value}",
	rebirthCount = "Rebirths so far: {count}",
	shopOwned = "Owned",
	shopPrice = "{price} Robux",
	unlockTitle = "Open gate",
	unlockBody = "Open {stage} for {cost} coins?",
	unlockFree = "Open {stage}?",
	unlockButton = "Unlock",
	unlockLater = "Not now",
	offerTitle = "Special offer",
	offerNoThanks = "Not now",
	-- overhaul (spec 7.4 plus Builder B's requests)
	tabPasses = "Passes",
	tabBoosts = "Boosts",
	bestValue = "BEST VALUE",
	mostPopular = "MOST POPULAR",
	indexTabRares = "Rares",
	indexNew = "NEW",
	indexSetFound = "{found} / {total} found",
	indexFindNext = "Find {n}", -- before the next milestone's reward in the Index header: "Find 6 [coin] 380"
	indexUnknownChip = "?", -- the corner chip on an undiscovered species
	dailyClaimDay = "Claim day {day}",
	dailyNext = "Next gift in {time}",
	dailyStreakStart = "Claim every day to build a streak",
	dailyToday = "Today",
	dailyLuckShort = "{minutes}m", -- tile text: short so it fits one line on the 60 px tiles
	eggsSoldOut = "Sold out",
	offlineAway = "You were away for {away}",
	rebirthHold = "Hold to rebirth",
	rebirthNeed = "Need {coins} more",
	rebirthKeepTitle = "You keep",
	rebirthLoseTitle = "Resets",
	-- Rebirth keeps the pen: it resets coins and upgrades, except Pen Space (Economy.rebirth.keepUpgrades)
	rebirthKeep = { "Creatures and pets", "Index and stages", "Pen Space" },
	rebirthLose = { "Coins", "Other upgrades" },
	rebirthTight = "Keeps creatures, pets, Index, stages and Pen Space. Resets coins and upgrades.",
	-- QA ui7 N12: keep and reset as two icon lists (short captions under the icons; Rebirth.luau pairs the icons)
	rebirthKeepShort = { "Pets", "Index", "Stages", "Pen Space" },
	rebirthLoseShort = { "Coins", "Upgrades" },
	rebirthProgress = "{have} / {cost}",
	rebirthReady = "Ready!",
	rebirthPerkTitle = "Pick a perk",
	rebirthPerkLevel = "Level {level}/{max}",
	rebirthPerkMaxed = "Maxed",
	rebirthPerkNext = "Next: {effect}",
	rebirthPerkNames = { Income = "Income", Luck = "Luck", Paint = "Paint", Pen = "Pen slots" },
	-- one line on a perk card (polish 8: "+10% paint", not "+10% paint per hit")
	rebirthPerkEffect = { Income = "+{amount}% income", Luck = "+{amount}% luck", Paint = "+{amount}% paint", Pen = "+{amount} pen slot" },
	-- ui8 Rebirth (mock ui8_mock_rebirth.png)
	rebirthMultTitle = "Income multiplier",
	rebirthMultDoubled = "Every coin you earn, doubled",
	rebirthMultTimes = "Every coin you earn, x{ratio}",
	rebirthCostLabel = "Cost",
	rebirthIncomeRow = "Income",
	rebirthPerkRow = "Perk",
	rebirthRate = "{rate}/s",
	rebirthPerkFrom = "{perk} Lv {level}",
	rebirthPerkTo = "Lv {level}, {effect}",
	rebirthPerkCaption = "Added on every rebirth",
	rebirthFills = "Fills as you earn. Hold to rebirth when full.",
	rebirthProgressCoins = "{have} / {cost} coins",
	rebirthPerkLevelOf = "Level {level} / {max}",
	rebirthPerkNow = "Now {effect}",
	rebirthAllMaxed = "Every perk is maxed. Rebirth still doubles your income.",
	-- resting creatures (pen over capacity)
	restingTitle = "Resting",
	restingBody = "{n} resting: not earning until there is room",
	restingChip = "{n} resting",
	restingTag = "Resting",
	settingsReducedMotion = "Reduce motion",
	settingsSkipTutorial = "Skip tutorial",
	settingsBuild = "Build {version}",
	inviteTitle = "Invite friends",
	inviteBody = "When a friend joins, you each earn double coins for {minutes} {minutes|minute|minutes}.",
	inviteMessage = "Come and tame sky creatures with me in Splat and Tame",
	-- Index panel: chest counters and milestones
	indexChests = "Chests {opened}/{total}",
	indexChestsAll = "All chests found",
	indexChestsNext = "Chests {opened}/{total}. Next chest: {coins} coins",
	indexMilestonesTitle = "Milestones",
	indexRewardsTitle = "Rewards",
	indexChestChip = "Chests",
	indexChestChipNext = "Next chest: {coins}",
	indexChipCount = "{have}/{need}",
	indexMilestonesSoon = "Milestone rewards are coming soon",
	indexMilestone = "{label} {have}/{need}",
	indexMilestoneDone = "{need} species: {label}",
	indexMilestoneNext = "Next: {need} species for {label}",
	indexMilestoneAll = "Every milestone reached",
	-- Index detail popover (second polish pass)
	indexDetailIsland = "Island",
	indexDetailCaught = "Caught",
	indexDetailFirst = "First caught",
	indexDetailIncome = "Earns",
	indexDetailAnyIsland = "Any island",
	indexHintIsland = "Not found yet. Look for it on {island}.",
	indexHintAny = "Not found yet. It can turn up on any island if you are lucky.",
	indexHintTop = "Not found yet. It only appears at the very top: {place}.",
}

-- ui8 HUD phone 2: the compact phone's stage pill has room for about ten letters. A name that will not fit at 14 px
-- shows its short form here (the stage number sits beside it), never an ellipsis. Unlisted names fall back to their
-- first word (StageStrip).
Copy.stageShort = {
	["Mushroom Hollow"] = "Mushroom", ["Windmill Rise"] = "Windmill", ["Sunflower Rows"] = "Sunflowers",
	["Beehive Orchard"] = "Beehives", ["Old Oak Glade"] = "Old Oak", ["Hay Bale Farm"] = "Hay Bales",
	["Blossom Hills"] = "Blossoms", ["Waterfall Ledge"] = "Waterfall", ["Cloudberry Bluffs"] = "Cloudberry",
	["Lantern Grove"] = "Lanterns", ["Puff Tree Roots"] = "Tree Roots", ["Puff Tree Crown"] = "Tree Crown",
	["Sprinkle Landing"] = "Sprinkles", ["Gumdrop Garden"] = "Gumdrops", ["Lemonade Lagoon"] = "Lemonade",
	["Licorice Thicket"] = "Licorice", ["Marshmallow Meadow"] = "Mallows", ["Candy Cane Forest"] = "Candy Cane",
	["Rock Candy Caves"] = "Rock Candy", ["Sorbet Slopes"] = "Sorbet", ["Bonbon Bazaar"] = "Bonbons",
	["Caramel Dunes"] = "Caramel", ["Frosting Cliffs"] = "Frosting", ["Lollipop Spires"] = "Lollipops",
	["Sugarloaf Crown"] = "Sugarloaf", ["Frostgate Landing"] = "Frostgate", ["Icicle Terrace"] = "Icicles",
	["Snowdrift Steps"] = "Snowdrift", ["Shard Gardens"] = "Shards", ["Geode Hollows"] = "Geodes",
	["Prism Bridges"] = "Prisms", ["Lilac Ice Fields"] = "Lilac Ice", ["Hoarfrost Woods"] = "Hoarfrost",
	["Frostbell Chapel"] = "Frostbell", ["Lantern Ice Caves"] = "Ice Caves", ["Starfrost Ridge"] = "Starfrost",
	["Squall Landing"] = "Squall", ["Thundercloud Shelf"] = "Cloudshelf", ["Downpour Docks"] = "Downpour",
	["Wind Turbines"] = "Turbines", ["Lightning Lanes"] = "Lightning", ["Nimbus Terraces"] = "Nimbus",
	["Hailstone Hills"] = "Hailstone", ["Eye of the Storm"] = "Storm Eye", ["Skyrender Ridge"] = "Skyrender",
	["Thunder Anvil"] = "Thunder", ["Cupcake Hill"] = "Cupcakes", ["Cocoa Canyon"] = "Cocoa", ["Toffee Falls"] = "Toffee",
	["Burrow Green"] = "Burrows", ["Clover Steps"] = "Clovers", ["Pebble Brook"] = "Pebbles", ["Bramble Maze"] = "Brambles",
}

-- The short form of a stage name: the Copy entry, else the first word.
function Copy.shortStageName(name: string): string
	local s = (Copy.stageShort :: any)[name]
	if s then
		return s
	end
	return string.match(name, "^(%S+)") or name
end

Copy.stage = {
	hudStage = "Stage {n}",
	hudHome = "Home",
	hudIsland = "{island} {n}/20",
	nextGate = "Next gate: {cost}",
	gateReady = "Gate ready: {cost}",
	gateNeeds = "Next gate: needs more",
	allOpen = "All stages open",
	continueTo = "To {stage}",
	continueAhead = "Then walk on to {stage}",
	continueFresh = "Cross the bridge", -- QA ui7b N6: the longer line was cut on the strip
	bannerNew = "NEW STAGE",
	bannerStage = "Stage {n} of 20",
	bannerIsland = "{island}",
	rewardCoins = "{coins} coins",
	rewardEgg = "Free egg",
	rewardLuck = "Luck boost {minutes} min",
	rewardPetSlot = "New pet slot",
	rewardAlpha = "An Alpha is waiting",
	rewardBadge = "New badge",
	rewardPetXp = "Pet XP {xp}",
	finishLuck = "Finish chance x{n}",
	nextRewardNext = "Next gate: {what}",
	nextRewardIn = "{what} in {n} {n|stage|stages}",
	kindName = { Egg = "Free egg", PetSlot = "Pet slot", Alpha = "An Alpha", LuckBoost = "Luck boost", Badge = "New badge", PetXp = "Pet XP" },
	gives = "Gives: ",
	givesTail = "Gives {what}", -- the strip chip and goal card tail: "Next gate: 250  -  Gives 106 coins"
	slotIn = "Pet slot: {n} {n|stage|stages}", -- short: it fits the narrowed phone gate chip (QA pass 9, v144 and v145)
	-- gate sign
	signOpen = "Tap to open",
	signReady = "Ready to open",
	signBeyond = "Beyond this gate",
	signTopRarity = "Up to {rarity}",
	signCoins = "Coins {have}/{need}",
	signTames = "Tames {have}/{need}",
	signIndex = "{island} species {have}/{need}",
	signRebirths = "Rebirths {have}/{need}",
	signUpgrade = "{upgrade} level {have}/{need}",
	signDone = "Done",
	signOpened = "Open",
	-- toast fragments for a failed gate (Locked with the missing list)
	needTames = "{n} {n|tame|tames}",
	needIndex = "{n} {island} species",
	needRebirths = "{n} {n|rebirth|rebirths}",
	needUpgrade = "{upgrade} level {n}",
	needJoin = ", ",
	-- travel map
	mapTitle = "Stage Map",
	mapHere = "You are here",
	mapProgress = "{n} of 20 open",
	mapLegend = { visited = "Travel", here = "Here", open = "Walk there", locked = "Locked" },
	mapNext = "Next gate",
	mapHomeHint = "Back to your pens",
	-- stage egg altar
	eggTitle = "Egg altar",
	eggBody = "Buy a {egg}. Eggs from here start at this stage's strength.",
	eggPrice = "{price} coins",
	eggLuck = "Luck x{luck}",
	eggBuy = "Buy egg",
	eggNeedStage = "Open this stage to buy its egg",
}

Copy.alpha = {
	plate = "Alpha",
	plateName = "Alpha {creature}",
}

Copy.pets = {
	title = "Pets",
	slots = "Slots {used}/{open}",
	slotEmpty = "Empty",
	slotStage = "Stage {n}",
	slotPass = "Pass",
	slotLocked = "Locked",
	slotHint = "Tap a pet below to equip it",
	buffsTitle = "Pet bonuses",
	buffNone = "No pets equipped",
	traitPaint = "Paint",
	traitCoins = "Coins",
	traitLuck = "Luck",
	traitSpeed = "Speed",
	traitReach = "Reach",
	bonus = "+{percent}",
	level = "Lv {level}",
	levelMax = "Lv MAX",
	gridTitle = "Your creatures",
	empty = "Tame your first creature on Puffmeadow to get a pet.",
	passTitle = "+2 Pet Slots",
	passBody = "Two more pets following you, for good.",
	passOwned = "Owned",
	passSoon = "Coming soon",
	noSlotsYet = "Reach Mushroom Hollow to earn your first pet slot.",
}

Copy.celebrate = {
	rebirth = "REBIRTH",
	islandUnlocked = "New island unlocked",
	stageUnlocked = "Gate opened",
	levelUp = "Lv {level}",
	flockEnded = "You tagged {count} golden creatures",
}

-- Pass 10 empty servers: the one card offered to a player who has been alone a while (BusierOffer.luau).
Copy.busier = {
	title = "Join a busier island?",
	body = "More players to tame with. Your progress is saved.",
	join = "Join",
	stay = "Stay",
}

-- Offer card kicker per OfferTrigger reason (Offers.show). Unknown reasons use Copy.panels.offerTitle.
Copy.offerKickers = {
	GateStuck = "Stuck at a gate?",
	PenFull = "Pen full?",
	Pity = "Special offer",
	Rebirth = "Special offer",
}

-- Result code of a failed stage Function -> toast key, per call.
-- ClaimQuest: Invalid means the quest is gone or was replaced (the shared map would say "Move closer to the stand").
Copy.questCodeToKey = { Invalid = "QuestChanged", NotReady = "NotReady", Busy = "Busy", RateLimited = "RateLimited" }
Copy.gateCodeToKey = { NotEnoughCoins = "GateNeedCoins", Locked = "GateLocked", TooFar = "GateTooFar", Invalid = "GateAlreadyOpen", Busy = "Busy", RateLimited = "RateLimited" }
Copy.travelCodeToKey = { Locked = "TravelLocked", Busy = "TravelBusy", Invalid = "TravelLocked", RateLimited = "TravelBusy" }
Copy.petCodeToKey = { NoSlot = "PetNoSlot", Invalid = "PetInvalid", RateLimited = "RateLimited", Busy = "Busy" }
Copy.stageEggCodeToKey = { Locked = "TravelStageLocked", NotEnoughCoins = "NotEnoughCoins", OutOfStock = "OutOfStock", PenFull = "PenFull", TooFar = "StageEggTooFar", Invalid = "StageEggTooFar", Busy = "Busy", RateLimited = "RateLimited" }

-- Fill {placeholders}. fmt(name, value) -> string lets the caller abbreviate numbers per field.
-- Words the blaster floats over a creature (Blaster/CombatCopy reads these).
Copy.combat = {
	dodged = "Dodged",
	crit = "Crit",
	-- pass 9 game feel (src/Client/Blaster)
	newSpecies = "New species", -- the stamp over a creature tamed for the first time (micro caps)
	teamTame = "Team tame!", -- the stamp on a team tame (pass 9 Team Tame), finisher and helpers
	comboStep = "x{n}", -- the combo meter's big number
	comboLabel = "Combo",
	comboCoins = "+{coins}", -- the coin bonus under the meter
	-- creatures/big1: the boss bar pinned top-centre while you fight an Alpha or a big creature
	bossAlpha = "Alpha {creature}",
	bossPercent = "{n}% painted",
}

-- Pass 4: locked features (Locks.luau) and the notification stack (Notify.luau).
Copy.locks = {
	locked = "Locked",
	reach = "Reach {what} to unlock",
	unlocked = "{feature} unlocked",
	unlockedPlain = "New feature unlocked",
	kinds = { Level = "level {n}", Rebirth = "rebirth {n}", Tames = "{n} {n|tame|tames}", Stage = "stage {n}", Pets = "{n} {n|pet|pets}" },
}
Copy.leaderboard = { players = "Players", stage = "Stage", rebirths = "Rebirths" }
Copy.notify = {
	ok = "OK",
	collect = "Collect",
	levelUpTitle = "Level {level}",
	levelUpBody = "You reached level {level}",
	petLevelUp = "{pet} reached level {level}",
	offlineOn = "Pets earn while you are away",
}

-- Only for templates that go through Copy.render, PetsCopy.render or LockModel. Copy.quests has its own renderer
-- (QuestModel.text with defsOne); a plural token there would show raw.
-- Picks the word for a count: "{n|tame|tames}" becomes "tame" when params.n is 1 and "tames" otherwise (0, 2, a
-- missing or non-number value). It writes the word only; put "{n}" in front for the number: "{n} {n|tame|tames}".
function Copy.plural(template: string, params: { [string]: any }?): string
	return (string.gsub(template, "{(%w+)|([^|{}]*)|([^|{}]*)}", function(name: string, one: string, many: string): string
		local n = if params then tonumber(params[name]) else nil
		return if n == 1 then one else many
	end))
end

function Copy.render(template: string, params: { [string]: any }?, fmt: ((string, any) -> string)?): string
	template = Copy.plural(template, params)
	if not params then
		return template
	end
	local out = string.gsub(template, "{(%w+)}", function(name: string): string?
		local v = (params :: any)[name]
		if v == nil then
			return nil
		end
		if fmt then
			return fmt(name, v)
		end
		return tostring(v)
	end)
	return out
end

-- Look up a toast entry by Notify key. Unknown keys return nil: never show a raw key to a player.
function Copy.toast(key: string): { text: string, tone: string, seconds: number? }?
	local e = (Copy.toasts :: any)[key]
	return e
end

-- Every string, flattened, for the lint test.
function Copy.all(): { string }
	local out: { string } = {}
	local function walk(t: any)
		for _, v in t do
			if type(v) == "string" then
				table.insert(out, v)
			elseif type(v) == "table" then
				walk(v)
			end
		end
	end
	walk(Copy)
	return out
end

-- Player-facing product blurbs, keyed by Config.Products id. Written to the player ("you"), never copied from
-- Products.grants, which is a spec for Commerce.
Copy.shopBlurbs = {
	DoubleCoins = "Doubles the coins you earn, for good.",
	AutoTag = "Tags the nearest creature while you stand still.",
	BiggerPen = "Adds 10 slots to your pen.",
	VIP = "A gold chat tag, a gold paint colour and a little extra luck.",
	LuckyLure = "Calls in a Rare or better creature that only you can tag.",
	LuckBoost30 = "Doubles your luck for 30 minutes. Extra time adds on.",
	PetSlots = "Two more pet slots, so more pets follow you and add their bonuses.",
}

-- ui7: HUD and notification flow (brief 2)
Copy.ui7Hud = {
	players = "Players",
	-- ui8 HUD phone 4: what the compact phone's two unlabelled top-row buttons are, the first time each shows
	moreCaption = "More buttons",
	moreTitle = "More", -- the More sheet's title (pass 10, v157)
	goalCaption = "Your goal",
	gateOpen = "GATE OPEN",
	newStage = "NEW STAGE",
	newIsland = "NEW ISLAND",
	stageOf = "{island}, Stage {n} of {total}",
	gateReward = "GATE REWARD",
	entryReward = "ON ENTRY",
	unlocked = "UNLOCKED",
	more = "+{n} more",
	moreSub = "unlocked",
	tapContinue = "Tap to continue",
	tapNext = "Tap to continue. Next: {next}",
	alsoUnlocked = "Also unlocked",
	showMe = "Show me",
	gotIt = "Got it",
	nextGate = "Next gate {cost}",
	flockChip = "Golden Flock {time}",
	flockSoon = "Golden Flock in {time}",
}

-- ui7: kit and panels (brief 1)
Copy.panels.dailyStreakChip = "{n}-day streak"
Copy.ui7 = {
	teamTitle = "Team",
	teamOut = "{n} of {max} out",
	teamChip = "Team {n} / {max}",
	teamBoost = "Team boost",
	owned = "{n} / {max}",
	levelShort = "Lv {n}",
	level = "Level {n}",
	unknown = "?",
	found = "Found {n} / {max}",
	claim = "Claim",
	lockedAt = "Opens at {what}",
	questTabs = { today = "Today", rush = "Rush", weekly = "Weekly" },
	questsInGoals = "These quests are in your Goals.",
	openGoals = "Open Goals",
}

-- ui7: shop and remaining panels (brief 4). Shop card lines follow the mock (ui7_mock_shop_*): one benefit line on
-- PC (two at most), a shorter one on phones.
Copy.ui7shop = {
	tabs = { Passes = "Passes", Boosts = "Boosts", Eggs = "Eggs", Blasters = "Blasters" },
	caption = {
		Blasters = "Bigger blasters paint faster",
		Passes = "Passes are yours for good",
		Boosts = "Boosts stack with your passes",
		Eggs = "Pods restock in {time}",
	},
	blurbs = {
		DoubleCoins = "Double every coin you earn, for good.",
		AutoTag = "Tags the nearest creature for you.",
		BiggerPen = "10 more pen slots.",
		VIP = "Gold tag, gold paint, extra luck.",
		PetSlots = "Bring two more pets with you.",
		LuckyLure = "Calls a Rare or better, just for you.",
		LuckBoost30 = "Double luck for 30 minutes.",
	},
	short = {
		DoubleCoins = "Double coins, for good",
		AutoTag = "Tags creatures for you",
		BiggerPen = "10 more pen slots",
		VIP = "Gold tag, paint and luck",
		PetSlots = "Two more pets",
		LuckyLure = "A Rare or better",
		LuckBoost30 = "2x luck, 30 min",
	},
	owned = "Owned",
	soon = "Coming soon",
	soldOut = "Sold out",
	locked = "Locked",
	opensAt = "Opens at {island}", -- a locked pod of an island not open yet (the shelf's promise cards)
	mostPopular = "MOST POPULAR",
	bestValue = "BEST VALUE",
	bestForYou = "BEST FOR YOU",
	stock = "{stock} left",
	eggsEmpty = "Walk to the Pod Shop at home to see today's pods.",
	thanks = "Thank you!",
}

-- ui7: the other brief 4 panels (welcome back, map, rebirth, settings, unlock, stage egg).
Copy.ui7panels = {
	welcomeTitle = "Welcome back!",
	welcomeBody = "Your pen kept earning while you were away",
	away = "Away {away}",
	earnsFor = "Earns {rate} for up to {hours}", -- display9: Logic/AwayRules, the sum Data pays with
	collect = "Collect",
	mapStages = "{n} / 20 stages",
	mapLockedGate = "Opens at {stage}",
	mapHere = "You are here",
	rebirthNow = "Now",
	rebirthNext = "After rebirth",
	rebirthKeep = "You keep",
	rebirthReset = "Resets",
	settingsOn = "On",
	settingsOff = "Off",
	unlockGate = "Open the gate",
	eggOdds = "Odds",
}

-- ui7: skills (brief 3)
Copy.ui7skills = {
	levelReward = "Level {level} reward",
	levelUpHero = "Level up",
	nice = "Nice!",
}

-- ui8: map (screens-b)
Copy.ui8map = {
	travel = "Travel here",
	stageOf = "{island}, stage {n} of {total}",
	stages = "{n} / {total} stages",
	gateOpen = "Gate open",
	gateNext = "Next gate",
	locked = "Locked",
	visited = "Visited",
	notVisited = "Not visited yet",
	here = "You are here",
	you = "YOU",
	pod = "Pod altar",
	summit = "Summit",
	nextGate = "Next gate: {stage}",
	allOpen = "Every gate is open",
	opensAt = "Opens at {stage}",
	opensAfter = "Open {stage} first",
	walk = "Walk there",
}

-- pass 9: Stage Stamps (docs/retention9.md R5) and the Legendary pity meter (R3)
Copy.toasts.StageStamp = { text = "Stamp earned: {stage}", tone = "good", seconds = 3.5 }
Copy.toasts.StageStampBackfill = { text = "{count} stage stamps added to your stamp book", tone = "good", seconds = 4 }
Copy.toasts.StageStampBackfillPoints = { text = "{count} stage stamps added to your book. +{points} skill points", tone = "good", seconds = 4.5 }
Copy.toasts.PityNear = { text = "Legendary in {n} tames", tone = "info", seconds = 3 }
Copy.toasts.PityDue = { text = "A Legendary is waiting nearby. Find it!", tone = "good", seconds = 4 }
-- pass 10 first session (FirstSession, docs/first_session10.md): the starter nest and the tomorrow preview
Copy.toasts.StarterNestStarter = { text = "A free egg is warming in your nest. Ready in {time}", tone = "good", seconds = 4.5 }
Copy.toasts.StarterNestOvernight = { text = "Overnight egg nested: Rare or better, ready in {time}", tone = "good", seconds = 4.5 }
Copy.toasts.TomorrowGift = { text = "Come back tomorrow for your day {day} gift: {gift}", tone = "info", seconds = 4.5 }
Copy.toasts.TomorrowNest = { text = "Your overnight egg hatches in {time}. See you tomorrow!", tone = "info", seconds = 4.5 }
Copy.firstSession = {
	giftWords = { coins = "a bag of coins", luck = "{minutes} min luck boost", egg = "a free {name}", podFallback = "pod" },
}
-- 16 Dec reward bundling (RewardCard): one "Rewards" card for everything that lands together, chips for minor ones.
Copy.rewards = {
	title = "Rewards",
	continue = "Continue",
	more = "+{n} more",
	less = "Show less",
	totalCoins = "+{coins} coins",
	totalGems = "+{gems} gems",
	chipMore = "{title} and {n} more",
	stampTitle = "Stage stamp",
	stampPoint = "+1 skill point",
	levelTitle = "Level {level}",
	levelLine = "You levelled up",
	achievementLine = "Achievement complete. Claim it in Achievements.",
	questTitle = "Quest reward",
	milestoneTitle = "Index milestone",
	milestoneLine = "{species} species found. {reward}",
	unlockTitle = "Unlocked",
}
Copy.stamps = {
	-- the stamp row folded into the Index header
	headerLine = "{stage}: {have} of {total}",
	headerDone = "{stage}: stamped",
	pointIn = "Skill point in {n} stamps",
	pointInOne = "Skill point in 1 stamp",
	-- the book
	bookButton = "Stamps {n}/{total}",
	bookTitle = "Stamp Book",
	bookSub = "{n} of {total} stamps. Catch every species on a stage to stamp it.",
	bookIsland = "{island}  {n}/{total}",
	-- the moment
	momentTitle = "Stamp earned!",
	momentStage = "{island}, stage {n}",
	momentPoint = "+1 skill point",
	momentNext = "{n} more stamps for a skill point",
	momentNextOne = "1 more stamp for a skill point",
	momentIntro = "Catch every species on a stage to earn its stamp. Every {every} stamps gives a skill point.",
	momentTap = "Tap to continue",
	-- the gate approach card and anything else that wants a stage's stamp goal (StageStamps.hintText)
	hint = "Catch {n} more species here for a stamp",
	hintOne = "Catch 1 more species here for a stamp",
	hintDone = "Stage stamped",
}
Copy.pity = {
	meter = "Legendary in {n} tames",
	meterOne = "Legendary in 1 tame",
	due = "Legendary waiting nearby",
}

-- pass 9 blasters (blasters9): the Blasters shop tab and the new-blaster moment. {mult}, {pct}, {stage}, {name}.
Copy.blasters = {
	names = { -- the same names as Config.Blasters (tests/blasters9_ui pins them)
		SplatPistol = "Splat Pistol", Sprinkler = "Sprinkler", BubbleBlaster = "Bubble Blaster",
		RainbowRepeater = "Rainbow Repeater", StormCannon = "Storm Cannon", PrismLauncher = "Prism Launcher",
	},
	starterStat = "Your first blaster",
	paint = "Paint x{mult}",
	splash = "+{pct}% splash",
	ownedLine = "Yours for good",
	buyLine = "Buy once, keep forever",
	opensAt = "Reach {stage}",
	equip = "Equip",
	confirmBuy = "Buy for {price}?", -- the second tap buys (BlasterShopModel.buyStep)
	confirmShort = "Confirm?", -- the same on a narrow button, without the coin (BlasterShopModel.confirmText)
	equipped = "Equipped",
	locked = "Locked",
	newTag = "NEW",
	intro = "Bigger blasters paint faster. Buy one once and it stays yours, even after a rebirth.",
	boughtToast = "{name} in your hand!",
	equippedToast = "{name} equipped",
	lockedToast = "Reach {stage} to open this blaster",
	revealTitle = "New blaster!",
	revealBody = "x{mult}", -- pass 11 QA2: wordless, the blaster spins above and the number says how much faster
	revealButton = "See blasters",
	revealLater = "Later",
	revealToast = "{name}  x{mult}",
}

-- approach11: the compact world label over each landmark (LandmarkLabels). At most 2 words each (LandmarkModel.words).
Copy.landmarks = {
	shop = "Pod Shop",
	daily = "Free Gift",
	rebirth = "Rebirth",
	index = "Index",
	leaderboard = "Top Players",
	luck = "Luck",
	portal = "Travel",
	skills = "Skills",
	forge = "Fuse",
}

return Copy
