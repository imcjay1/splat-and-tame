--!strict
-- Player-facing text for the retention features (pass 4). UK English, plain words, no emojis. Templates use
-- {name} fields (Copy.render). Section 7 of docs/pass4_design.md is the source for the unlock cards and the
-- welcome-back card.

local RetentionCopy = {}

-- Display names of Config.Unlocks features, for "<feature> unlocked" and the goal chip's next-unlock line.
RetentionCopy.features = {
	StandFireRate = "Fire Rate",
	StandPaint = "Paint Power",
	OfflineEarnings = "Away earnings",
	Quests = "Quests",
	Index = "Index",
	StatTree = "Skill tree",
	Pets = "Pets",
	StandRange = "Range",
	PetUpgrade = "Pet upgrades",
	StandPen = "Pen Space",
	DailyGift = "Daily gift",
	EggShop = "Pods",
	TravelMap = "Map",
	RushQuests = "Rush quests",
	Fusion = "Fusion",
	WeeklyQuests = "Weekly quests",
	MakeShiny = "Make Shiny",
	MakeGold = "Make Gold",
	Rebirth = "Rebirth",
}

-- Unlock cards live in Onboarding/OnboardingCopy (UnlockCards.show); retention only triggers them.
RetentionCopy.unlockedSide = "{feature} unlocked"

-- The goal chip's second line.
RetentionCopy.nextUnlock = {
	Stage = "{feature} unlocks at {stage}",
	Level = "{feature} unlocks at level {n}",
	Tames = "{feature} unlocks after {n} {n|tame|tames}",
	Tames1 = "{feature} unlocks after your first tame",
}

-- Goal chip lines from the retention layer (section 5.6).
RetentionCopy.goals = {
	Onboarding = "Follow the arrow",
	Offline = "Collect your away earnings",
	Milestone = "Claim your milestone reward",
	MilestoneMany = "Claim {n} milestone rewards",
	Weekly = "Claim your weekly reward",
	Rush = "Claim your rush reward",
	IndexSet = "Claim your Index set bonus",
	SpendPoints = "Spend {n} skill points",
	SpendPoint = "Spend your skill point",
}

-- Welcome back (section 7).
RetentionCopy.welcome = {
	title = "Welcome back",
	body = "Your pen earned {coins} coins in {away}.",
	capped = "Your pen stopped after {cap}. Night Shift and your streak make it longer.",
	button = "Collect",
}

-- Away earnings notifier (section 5.1).
RetentionCopy.away = {
	firstEarn = "Your pen earns for {hours}h while away",
	reminder = "Leaving soon? Your pen earns for {hours}h while you are away",
	chip = "Earns {hours}h while away",
}

-- Level-up moments (section 5.7).
RetentionCopy.level = {
	title = "LEVEL {level}",
	point = "+1 skill point",
	points = "+{n} skill points",
	pod = "A free pod",
	luck = "{minutes} {minutes|minute|minutes} of luck",
	body = "You reached level {level}",
}

-- Milestones, weekly quests, index sets and the rush.
RetentionCopy.panel = {
	title = "Goals",
	slot = "Goals",
	tabs = { "Milestones", "Weekly", "Sets" },
	claim = "Claim",
	claimed = "Done",
	locked = "Locked",
	weeklyLocked = "Weekly quests unlock at {stage}",
	resetsIn = "New goals in {time}",
	chest = "Open the weekly chest",
	chestBody = "A skill point and a pod with a 1 in {n} Gold chance",
	reward = "{coins} coins and {xp} XP",
	chestOdds = "1 in {n} Gold",
	setReward = "+{percent} coins forever",
	setLuck = "+{percent} luck forever",
	setDamage = "+{percent} paint damage forever",
	setPending = "Set bonuses open soon",
	noSets = "Find creatures to fill your Index sets",
}
RetentionCopy.milestones = {
	tames = "Tame {n} {n|creature|creatures}",
	species = "Find {n} species",
	shinies = "Own {n} Shiny {n|pet|pets}",
	stars = "Earn {n} pet {n|star|stars}",
}
RetentionCopy.weekly = {
	WeekTames = "Tame {n} {n|creature|creatures}",
	WeekQuests = "Claim {n} {n|quest|quests}",
	WeekStages = "Open {n} {n|stage|stages}",
	WeekFuse = "Fuse pets {n} {n|time|times}",
	WeekLogin = "Claim {n} daily {n|gift|gifts}",
}
RetentionCopy.sets = {
	["25"] = "Find a quarter of {island}",
	["50"] = "Find half of {island}",
	["75"] = "Find three quarters of {island}",
	Shiny = "Catch every {island} species Shiny",
	Gold = "Catch every {island} species Gold",
}
RetentionCopy.milestoneReady = "Milestone ready: {text}"
RetentionCopy.rush = {
	title = "Rush quest",
	accept = "Accept",
	later = "Not now",
	claim = "Claim",
	RushTame = "Tame {n} {n|creature|creatures}",
	RushRare = "Tame {n} Rare or better",
	RushCoins = "Earn {n} {n|coin|coins}",
	offer = "{task} in {minutes} minutes for {coins} coins",
	progress = "Rush: {have}/{need}  {time}",
	done = "Rush complete",
	failed = "Rush missed. Another comes soon.",
}

-- Daily streak (section 5.2).
RetentionCopy.streak = {
	line = "Streak {n} {n|day|days}",
	next = "Next bonus at {days} days: +{coins} coins, +{hours}h away",
	top = "Top streak bonus: +{coins} coins, +{hours}h away",
	active = "Streak bonus: +{coins} coins, +{hours}h away",
	-- moments on a claim (Engine sends StreakChanged on the server; the client sees it in state.daily)
	kept = "Streak {n} {n|day|days}. Keep it going",
	keptGrace = "Streak saved. You missed a day, so it used your grace day. {n} {n|day|days}",
	tier = "{days}-day streak bonus: +{coins} coins, +{hours}h away",
}

return RetentionCopy
