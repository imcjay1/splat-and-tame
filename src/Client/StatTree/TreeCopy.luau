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
	Luck = { name = "Luck", line = "Gold and Rainbow tames come more often." },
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
	TierLuck = { label = "Gold luck", kind = "percent" },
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

-- line: one line, 40 characters or fewer (polish pass 8; the test holds it). icon: a UiKit icon key (Assets or IconShapes).
TreeCopy.nodes = {
	HeavyPaint = { name = "Heavy Paint", line = "Every shot carries more paint.", icon = "node_heavypaint" },
	QuickTrigger = { name = "Quick Trigger", line = "Fire faster.", icon = "node_quicktrigger" },
	LongBarrel = { name = "Long Barrel", line = "Reach creatures from further away.", icon = "node_longbarrel" },
	SplatCrit = { name = "Splat Crit", line = "More shots land as big splats.", icon = "node_splatcrit" },
	ThickPaint = { name = "Thick Paint", line = "A heavier mix for a lot more damage.", icon = "node_thickpaint" },
	BigSplat = { name = "Big Splat", line = "Big splats hit even harder.", icon = "node_bigsplat" },
	Splash = { name = "Splash", line = "Each hit splashes creatures nearby.", icon = "node_splash" },
	RapidFire = { name = "Rapid Fire", line = "Fire faster still.", icon = "node_rapidfire" },
	Overcharge = { name = "Overcharge", line = "A huge jump in paint damage.", icon = "node_overcharge" },
	FirmGrip = { name = "Firm Grip", line = "More damage to Rare creatures and above.", icon = "node_firmgrip" },
	Lasso = { name = "Lasso", line = "Creatures you hit run away slower.", icon = "branch_taming" },
	StickyPaint = { name = "Sticky Paint", line = "Paint fades slower when you stop firing.", icon = "node_stickypaint" },
	QuickStudy = { name = "Quick Study", line = "Earn more XP from everything.", icon = "stat_xp" },
	AlphaHunter = { name = "Alpha Hunter", line = "More damage to Alphas.", icon = "node_alphahunter" },
	Tracker = { name = "Tracker", line = "Even more damage to Rare and above.", icon = "node_tracker" },
	Patience = { name = "Patience", line = "Creatures dodge your shots less often.", icon = "node_patience" },
	Scholar = { name = "Scholar", line = "Earn more XP still.", icon = "node_scholar" },
	MasterTamer = { name = "Master Tamer", line = "Legendary and above roll variants twice.", icon = "node_mastertamer" },
	CoinSense = { name = "Coin Sense", line = "Your pen earns more coins.", icon = "node_coinsense" },
	LuckyStreak = { name = "Lucky Streak", line = "Better luck on every tame.", icon = "node_luckystreak" },
	NightShift = { name = "Night Shift", line = "Your pen earns faster while away.", icon = "node_nightshift" },
	DeepPockets = { name = "Deep Pockets", line = "A lot more coins from your pen.", icon = "node_deeppockets" },
	LongNap = { name = "Long Nap", line = "Your pen earns for longer while away.", icon = "node_longnap" },
	Glint = { name = "Glint", line = "Shiny creatures turn up more often.", icon = "node_glint" },
	TreasureNose = { name = "Treasure Nose", line = "More chest, quest and new stage coins.", icon = "node_treasurenose" },
	Fortune = { name = "Fortune", line = "Better luck still.", icon = "stat_luck" },
	GoldenTouch = { name = "Golden Touch", line = "A huge jump in coins.", icon = "node_goldentouch" },
	PackBond = { name = "Pack Bond", line = "Every boost your pets give is stronger.", icon = "node_packbond" },
	Fetch = { name = "Fetch", line = "Your pets hit harder.", icon = "node_fetch" },
	Trainer = { name = "Trainer", line = "Your pets earn XP faster.", icon = "node_trainer" },
	Frenzy = { name = "Frenzy", line = "Your pets attack more often.", icon = "node_frenzy" },
	Thrifty = { name = "Thrifty", line = "Pet upgrades cost fewer coins.", icon = "node_thrifty" },
	Whistle = { name = "Whistle", line = "Your pets reach creatures further away.", icon = "node_whistle" },
	Forgemaster = { name = "Forgemaster", line = "Fusing pets costs fewer coins.", icon = "node_forgemaster" },
	PackHunter = { name = "Pack Hunter", line = "Your pets hit a lot harder.", icon = "stat_petpower" },
	AlphaPack = { name = "Alpha Pack", line = "A huge jump in every pet boost.", icon = "node_alphapack" },
	LuckyCharm = { name = "Lucky Charm", line = "Luckier tames.", icon = "stat_luck" },
	FourLeaf = { name = "Four Leaf", line = "Shiny creatures show up more.", icon = "shiny" },
	GoldRush = { name = "Gold Rush", line = "Gold tames come more often.", icon = "golden" },
	RainbowEye = { name = "Rainbow Eye", line = "Even more shiny creatures.", icon = "sparkle" },
	Clover = { name = "Clover", line = "A little more luck on every tame.", icon = "stat_luck" },
	Jackpot = { name = "Jackpot", line = "Gold and Rainbow tames a lot more often.", icon = "golden" },
} :: { [string]: { name: string, line: string, icon: string } }

-- Pass 7 icons come from Shared/Ui/Icons7 (the uploaded voxel set: Icons7.node, Icons7.branch). These are the old
-- atlas glyphs drawn instead if an id is ever missing; a node's own fallback is its `icon` above.
TreeCopy.branchFallback = { Blaster = "branch_blaster", Taming = "branch_taming", Fortune = "branch_fortune", Companion = "branch_companion", Luck = "stat_luck" } :: { [string]: string }
TreeCopy.pointIcon = { key = "skillpoint", fallback = "star" }

-- Pass 11 one-page tree: short branch tags drawn by each branch's root (a 7-year-old reads icons; one word helps).
TreeCopy.radial = { Blaster = "Splat", Taming = "Tame", Fortune = "Coins", Companion = "Pets", Luck = "Luck" } :: { [string]: string }

TreeCopy.ui = {
	points = "Skill points",
	pointsShort = "pts",
	lockedLevel = "Level {level}", -- a tap on the level badge before Skills opens
	lockedGate = "Gate first",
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
	-- polish pass 8: the card says what a locked skill needs in words; costs and ranks are chips
	needs = "Needs {what}",
	needsBoth = "Needs {what} and {other}",
	rankChip = "Rank {rank} / {max}",
	respecFreeShort = "Reset skills",
	-- 23 Dec: the card beside a node
	cardRank = "Rank {rank} of {max}",
	cardNext = "Next rank",
	cardFull = "Now",
	cardCostOne = "Costs 1 point",
	cardCost = "Costs {cost} points",
	cardClick = "Click to upgrade",
	cardTap = "Tap to upgrade",
	cardShortOne = "Need 1 more point",
	cardShort = "Need {n} more points",
	cardLevel = "Reach level {what}",
	cardStage = "Unlock area {what}",
	cardNeeds = "Learn {what} first",
	cardMax = "Fully upgraded",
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
