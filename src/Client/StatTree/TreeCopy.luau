--!strict
-- Every word the stat tree shows (pass 4, docs/pass4_design.md section 4.2). Pure data: no requires, so Lune can
-- check that every Config.StatTree node and stat has its text. UK English, no emojis.

local TreeCopy = {}

TreeCopy.title = "Skills"
TreeCopy.slotLabel = "Skills"
TreeCopy.prompt = { action = "Open", object = "Skill Shrine" }

TreeCopy.branches = {
	Blaster = { name = "Blaster", line = "Hit harder, faster and from further away." },
	Taming = { name = "Taming", line = "Wear down rare creatures and level up quicker." },
	Fortune = { name = "Fortune", line = "More coins, more luck, more while you are away." },
	Companion = { name = "Companion", line = "Stronger pets that fight and grow beside you." },
} :: { [string]: { name: string, line: string } }

-- kind: "percent" shows +12%, "hours" shows +2h, "flag" shows On or Off.
TreeCopy.stats = {
	PaintDamage = { label = "Paint damage", kind = "percent" },
	FireRate = { label = "Fire rate", kind = "percent" },
	Range = { label = "Range", kind = "percent" },
	CritChance = { label = "Crit chance", kind = "percent" },
	CritDamage = { label = "Crit damage", kind = "percent" },
	Splash = { label = "Splash", kind = "percent" },
	TamePower = { label = "Damage to Rare and above", kind = "percent" },
	FleeSlow = { label = "Creatures slowed", kind = "percent" },
	PaintHold = { label = "Paint fades slower", kind = "percent" },
	DodgeDown = { label = "Fewer dodges", kind = "percent" },
	AlphaDamage = { label = "Damage to Alphas", kind = "percent" },
	PlayerXp = { label = "XP gained", kind = "percent" },
	SecondVariantRoll = { label = "Second variant roll", kind = "flag" },
	Coins = { label = "Coins", kind = "percent" },
	Luck = { label = "Luck", kind = "percent" },
	ShinyLuck = { label = "Shiny chance", kind = "percent" },
	OfflineRate = { label = "Away earnings rate", kind = "percent" },
	OfflineHours = { label = "Away earnings time", kind = "hours" },
	RewardCoins = { label = "Reward coins", kind = "percent" },
	PetBoost = { label = "All pet boosts", kind = "percent" },
	PetDamage = { label = "Pet damage", kind = "percent" },
	PetXp = { label = "Pet XP", kind = "percent" },
	PetAttackSpeed = { label = "Pet attack speed", kind = "percent" },
	PetRange = { label = "Pet range", kind = "percent" },
	PetUpgradeDiscount = { label = "Pet upgrades cost less", kind = "percent" },
	FuseDiscount = { label = "Fusing costs less", kind = "percent" },
} :: { [string]: { label: string, kind: string } }

-- icon: a UiKit icon key (Assets or IconShapes).
TreeCopy.nodes = {
	HeavyPaint = { name = "Heavy Paint", line = "Every shot carries more paint.", icon = "paint" },
	QuickTrigger = { name = "Quick Trigger", line = "Fire faster.", icon = "lightning" },
	LongBarrel = { name = "Long Barrel", line = "Reach creatures from further away.", icon = "blaster" },
	SplatCrit = { name = "Splat Crit", line = "More shots land as big splats.", icon = "sparkle" },
	ThickPaint = { name = "Thick Paint", line = "A heavier mix for a lot more damage.", icon = "paint" },
	BigSplat = { name = "Big Splat", line = "Big splats hit even harder.", icon = "star" },
	Splash = { name = "Splash", line = "Part of each hit also paints creatures within 8 studs.", icon = "flock" },
	RapidFire = { name = "Rapid Fire", line = "Fire faster still.", icon = "lightning" },
	Overcharge = { name = "Overcharge", line = "Capstone. A huge jump in paint damage.", icon = "crown" },
	FirmGrip = { name = "Firm Grip", line = "More damage to Rare creatures and above.", icon = "heart" },
	Lasso = { name = "Lasso", line = "Creatures you hit run away slower.", icon = "rebirth" },
	StickyPaint = { name = "Sticky Paint", line = "Paint takes longer to fade when you stop firing.", icon = "paint" },
	QuickStudy = { name = "Quick Study", line = "Earn more XP from everything.", icon = "index" },
	AlphaHunter = { name = "Alpha Hunter", line = "More damage to Alphas.", icon = "trophy" },
	Tracker = { name = "Tracker", line = "Even more damage to Rare creatures and above.", icon = "heart" },
	Patience = { name = "Patience", line = "Creatures dodge your shots less often.", icon = "clock" },
	Scholar = { name = "Scholar", line = "Earn more XP still.", icon = "index" },
	MasterTamer = { name = "Master Tamer", line = "Capstone. Legendary creatures and above roll their variant twice and keep the best.", icon = "crown" },
	CoinSense = { name = "Coin Sense", line = "Your pen earns more coins.", icon = "coin" },
	LuckyStreak = { name = "Lucky Streak", line = "Better luck on every tame.", icon = "luck" },
	NightShift = { name = "Night Shift", line = "Your pen earns at a higher rate while you are away.", icon = "clock" },
	DeepPockets = { name = "Deep Pockets", line = "A lot more coins from your pen.", icon = "coin_stack" },
	LongNap = { name = "Long Nap", line = "Your pen keeps earning for longer while you are away.", icon = "clock" },
	Glint = { name = "Glint", line = "Shiny creatures turn up more often.", icon = "sparkle" },
	TreasureNose = { name = "Treasure Nose", line = "More coins from chests, quests and new stages.", icon = "chest" },
	Fortune = { name = "Fortune", line = "Better luck still.", icon = "luck" },
	GoldenTouch = { name = "Golden Touch", line = "Capstone. A huge jump in coins.", icon = "crown" },
	PackBond = { name = "Pack Bond", line = "Every boost your pets give is stronger.", icon = "heart" },
	Fetch = { name = "Fetch", line = "Your pets hit harder.", icon = "paint" },
	Trainer = { name = "Trainer", line = "Your pets earn XP faster.", icon = "star" },
	Frenzy = { name = "Frenzy", line = "Your pets attack more often.", icon = "lightning" },
	Thrifty = { name = "Thrifty", line = "Pet upgrades cost fewer coins.", icon = "coin" },
	Whistle = { name = "Whistle", line = "Your pets reach creatures from further away.", icon = "note" },
	Forgemaster = { name = "Forgemaster", line = "Fusing pets costs fewer coins.", icon = "pod" },
	PackHunter = { name = "Pack Hunter", line = "Your pets hit a lot harder.", icon = "paint" },
	AlphaPack = { name = "Alpha Pack", line = "Capstone. A huge jump in every pet boost.", icon = "crown" },
} :: { [string]: { name: string, line: string, icon: string } }

-- The pass 7 voxel icon for each node: a key of assets/ui7/icons/manifest.json (its `node` map; the test pins the two
-- together). The view draws it through the Assets table and falls back to `icon` above until the id is uploaded.
TreeCopy.icons7 = {
	HeavyPaint = "node_heavypaint",
	QuickTrigger = "node_quicktrigger",
	LongBarrel = "node_longbarrel",
	SplatCrit = "node_splatcrit",
	ThickPaint = "node_thickpaint",
	BigSplat = "node_bigsplat",
	Splash = "node_splash",
	RapidFire = "node_rapidfire",
	Overcharge = "node_overcharge",
	FirmGrip = "node_firmgrip",
	Lasso = "branch_taming",
	StickyPaint = "node_stickypaint",
	QuickStudy = "stat_xp",
	AlphaHunter = "node_alphahunter",
	Tracker = "node_tracker",
	Patience = "node_patience",
	Scholar = "node_scholar",
	MasterTamer = "node_mastertamer",
	CoinSense = "node_coinsense",
	LuckyStreak = "node_luckystreak",
	NightShift = "node_nightshift",
	DeepPockets = "node_deeppockets",
	LongNap = "node_longnap",
	Glint = "node_glint",
	TreasureNose = "node_treasurenose",
	Fortune = "stat_luck",
	GoldenTouch = "node_goldentouch",
	PackBond = "node_packbond",
	Fetch = "node_fetch",
	Trainer = "node_trainer",
	Frenzy = "node_frenzy",
	Thrifty = "node_thrifty",
	Whistle = "node_whistle",
	Forgemaster = "node_forgemaster",
	PackHunter = "stat_petpower",
	AlphaPack = "node_alphapack",
} :: { [string]: string }

-- Branch tab icons and the skill point token, by the same manifest; `fallback` is the old atlas glyph.
TreeCopy.branchIcons = {
	Blaster = { key = "branch_blaster", fallback = "blaster" },
	Taming = { key = "branch_taming", fallback = "rebirth" },
	Fortune = { key = "branch_fortune", fallback = "coin" },
	Companion = { key = "branch_companion", fallback = "heart" },
} :: { [string]: { key: string, fallback: string } }
TreeCopy.pointIcon = { key = "skillpoint", fallback = "star" }

TreeCopy.ui = {
	points = "Skill points",
	pointsShort = "pts",
	noPoints = "Level up to earn skill points",
	spent = "{spent} spent in {branch}",
	rank = "Rank {rank}/{max}",
	rankShort = "{rank}/{max}",
	maxed = "Maxed",
	buy = "Learn",
	buyCost = "Learn  ({cost} pt)",
	buyCostMany = "Learn  ({cost} pts)",
	buying = "Learning...",
	soon = "Coming soon",
	soonLine = "This skill is being finished. It cannot be learned yet.",
	now = "Now",
	next = "Next",
	on = "On",
	off = "Off",
	total = "Total from skills",
	pick = "Tap a skill to see what it does",
	capstone = "Capstone",
	respec = "Reset",
	respecFree = "Reset skills (free)",
	respecCost = "Reset skills ({coins})",
	respecHold = "Tap again to reset",
	respecWait = "Reset again in {time}",
	respecNothing = "Nothing to reset yet",
	respecDone = "Skills reset. {points} points back",
	learned = "{name} learned",
	xp = "XP",
	level = "LV",
	levelUp = "Level {level}",
	xpGain = "+{amount} XP",
	maxLevel = "Max level",
	-- pass 7 (Paintbox): the left-to-right board and its detail card
	upgrade = "Upgrade",
	upgrading = "Upgrading...",
	rankOf = "Rank {rank} of {max}",
	atMax = "At max rank",
	cost = "Cost",
	costOne = "1 skill point",
	costMany = "{cost} skill points",
	pointsOne = "point",
	pointsMany = "points",
	tier = "Tier {n}",
	gateLevel = "Lv {n}",
	gateStage = "Stage {n}",
	gateTier = "Tier {n}",
	lockLevel = "Level {n}",
	lockStage = "Stage {n}",
	respecShort = "Reset",
	respecSure = "Sure?",
	respecWaitShort = "{time}",
}

-- Why a skill cannot be learned yet. {what} is filled by the view.
TreeCopy.locks = {
	Requires = "Learn {what} first",
	RequiresBoth = "Learn {what} and {other} first",
	Level = "Reach level {what} to unlock",
	Stage = "Reach {what} to unlock",
	Points = "Needs {what} skill points",
	PointsOne = "Needs 1 skill point",
	Feature = "Reach level {what} to open Skills",
}

-- Server refusals (ActionResult.code), shown under the Learn button.
TreeCopy.errors = {
	NotEnoughPoints = "Not enough skill points",
	MaxLevel = "Already maxed",
	Locked = "Not unlocked yet",
	Invalid = "That did not work. Try again",
	Busy = "One moment, try again",
	RateLimited = "Slow down a little",
	NotEnoughCoins = "Not enough coins to reset",
	NotReady = "Still loading. Try again",
}

function TreeCopy.render(template: string, params: { [string]: any }?): string
	if not params then
		return template
	end
	local out = string.gsub(template, "{(%w+)}", function(name: string): string?
		local v = (params :: any)[name]
		return if v == nil then nil else tostring(v)
	end)
	return out
end

return TreeCopy
