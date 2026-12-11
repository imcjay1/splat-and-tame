--!strict
-- Every player-facing string lives here. The server sends keys, never text.
-- Plain English, UK spelling, no emojis (ASCII only), never the word "bot".
-- {name} placeholders are filled from params by Copy.render; numbers are formatted by the caller.

local Copy = {}

-- Notify keys. tone: "good" | "bad" | "info" | "warn" picks the toast colour.
Copy.toasts = {
	PenFull = { text = "Pen full. Release a creature or buy Pen Space.", tone = "warn", seconds = 3.5 },
	IslandUnlocked = { text = "{island} unlocked", tone = "good", seconds = 3.5 },
	OfflineEarnings = { text = "Welcome back. {coins} coins earned while away.", tone = "good", seconds = 4 },
	NotEnoughCoins = { text = "Not enough coins yet", tone = "bad" },
	MaxLevel = { text = "Already at max level", tone = "info" },
	UpgradeBought = { text = "{upgrade} level {level}", tone = "good" },
	Locked = { text = "Not unlocked yet", tone = "bad" },
	TooFar = { text = "Move closer to the stand", tone = "info" },
	Busy = { text = "Busy, try again in a moment", tone = "info" },
	OutOfStock = { text = "Sold out until the next restock", tone = "bad" },
	EggBought = { text = "Pod bought", tone = "good" },
	DailyGiftClaimed = { text = "Daily gift claimed. Come back tomorrow.", tone = "good", seconds = 3.5 },
	DailyGiftReady = { text = "Your daily gift is ready", tone = "info", seconds = 3.5 },
	AlreadyClaimed = { text = "Already claimed", tone = "info" },
	NotReady = { text = "Not ready yet", tone = "info" },
	Released = { text = "Released for {coins} coins", tone = "good" },
	RebirthDone = { text = "Rebirth {rebirths} complete. Income x{multiplier}", tone = "good", seconds = 4 },
	IndexRewardClaimed = { text = "Set complete. Income boost claimed.", tone = "good", seconds = 3.5 },
	BoostStarted = { text = "{boost} boost started", tone = "good" },
	Tamed = { text = "{creature} tamed", tone = "good", seconds = 2.4 },
	FlockCaught = { text = "Flock creature tamed", tone = "good" },
	SettingSaved = { text = "Saved", tone = "info", seconds = 1.2 },
	PurchaseThanks = { text = "Thank you", tone = "good" },
	NotForSale = { text = "Not on sale yet", tone = "info" },
	RateLimited = { text = "Slow down a little", tone = "info", seconds = 1.5 },
	IslandLocked = { text = "{island} needs {needs}", tone = "bad", seconds = 3.5 },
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
	Invalid = "TooFar", -- the stand distance check is the usual cause of Invalid on BuyUpgrade
}

-- Goal card lines (one line each). ids match Goals.current.
Copy.goals = {
	FirstTame = "Tag the glowing creature",
	Tame3 = "Tame 3 to unlock the Sky Ladder",
	BuyUpgrade = "Buy {upgrade} at the glowing stand",
	PenSpace = "Pen full. Buy Pen Space",
	Ladder = "Take the Sky Ladder to {island}",
	RangeFor = "Raise Range to level {level} for {island}",
	SaveFor = "Save {coins} coins for {island}",
	UnlockReady = "Unlock {island} at its gate",
	Rebirth = "Rebirth is ready",
	Explore = "Tame rarer creatures to grow your income",
}

-- Pieces used by NotifyPrep to build the IslandLocked line.
Copy.needs = {
	tames = "{n} tames",
	range = "Range level {n}",
	join = " and ",
}

Copy.hud = {
	pen = "Pen {count}/{cap}",
	penFull = "Pen full",
	income = "+{rate}/s",
	incomeShort = "+{rate}/s",
	flockIdle = "Golden Flock in {time}",
	flockWarning = "Golden Flock in {seconds}",
	flockActive = "Golden Flock {time}",
	flockUnknown = "Golden Flock soon",
	ladderBanner = "Sky Ladder unlocked. Follow the beam.",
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
	eggs = { action = "Open", object = "Pods" },
	unlock = { action = "Unlock" }, -- object is the island name
	stand = { action = "Buy", object = "{upgrade} Lv {level}" },
}

Copy.cinematic = {
	newEntry = "NEW",
	penFull = "Pen full, released for coins",
	income = "+{rate}/s",
	odds = "{odds}",
	tamedBy = "Tamed by {name}",
	finish = "{finish}",
}

Copy.announce = {
	RareTame = "{name} tamed a {finishPrefix}{creature} ({rarity}). {odds}",
	SkyTakeover = "{name} tamed {creature}. The whole sky changed colour.",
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
	rebirthBody = "Reset coins, upgrades and islands. Keep your pen and index. Income x{next} from then on.",
	rebirthCost = "Cost {cost}",
	rebirthNow = "Rebirth",
	rebirthCurrent = "Rebirths {count}  Income x{multiplier}",
	dailyTitle = "Daily Gift",
	dailyDay = "Day {day}",
	dailyClaimed = "Come back tomorrow",
	dailyReady = "Claim your gift",
	dailyCoins = "{coins} coins",
	dailyLuck = "Luck boost {minutes} min",
	dailyEgg = "{egg}",
	eggsTitle = "Pod Shop",
	eggsRestock = "Restock in {time}",
	eggsStock = "{stock} left",
	eggsEmpty = "No pods right now",
	offlineTitle = "Welcome back",
	offlineBody = "Your pen earned {coins} coins in {away}.",
	offlineClaim = "Collect",
	settingsTitle = "Settings",
	settingsLowEffects = "Low effects",
	settingsMusic = "Music",
	settingsSfx = "Sound effects",
	settingsSkip = "Skip tame cinematics",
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
	unlockTitle = "Unlock island",
	unlockBody = "Open {island} for {cost} coins?",
	unlockFree = "Open {island}?",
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
	dailyClaimDay = "Claim day {day}",
	dailyNext = "Next gift in {time}",
	dailyLuckShort = "{minutes}m", -- tile text: short so it fits one line on the 60 px tiles
	eggsSoldOut = "Sold out",
	offlineAway = "You were away for {away}",
	rebirthHold = "Hold to rebirth",
	rebirthNeed = "Need {coins} more",
	rebirthKeepTitle = "You keep",
	rebirthLoseTitle = "Resets",
	-- Rebirth keeps the pen: it resets coins, upgrades and islands
	rebirthKeep = { "Creatures", "Index", "Rebirth bonus" },
	rebirthLose = { "Coins", "Upgrades", "Islands" },
	rebirthTight = "Keeps creatures and Index. Resets coins, upgrades and islands.",
	settingsReducedMotion = "Reduce motion",
	settingsBuild = "Build {version}",
	-- Index detail popover (second polish pass)
	indexDetailIsland = "Island",
	indexDetailCaught = "Caught",
	indexDetailFirst = "First caught",
	indexDetailIncome = "Earns",
	indexDetailAnyIsland = "Any island",
	indexHintIsland = "Not found yet. Look for it on {island}.",
	indexHintAny = "Not found yet. It can turn up on any island if you are lucky.",
}

Copy.celebrate = {
	rebirth = "REBIRTH",
	islandUnlocked = "New island unlocked",
	levelUp = "Lv {level}",
	flockEnded = "You tagged {count} golden creatures",
}

-- Fill {placeholders}. fmt(name, value) -> string lets the caller abbreviate numbers per field.
function Copy.render(template: string, params: { [string]: any }?, fmt: ((string, any) -> string)?): string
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
}

return Copy
