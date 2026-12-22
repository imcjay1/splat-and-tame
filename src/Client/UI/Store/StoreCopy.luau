--!strict
-- Every word of the Robux store (docs/robux12.md). Plain and true: what you get, how long it lasts, what it does not do.
-- No hype, no pleading, no hurry. Numbers come from Config through {placeholders} (StoreModel.params), never typed here.
-- short: one line on the card (24 characters or fewer, so it fits a phone card). lines: the item page.

local StoreCopy = {}

StoreCopy.sections = { Animals = "Animals", Boosts = "Boosts", ForGood = "Yours for good" }

StoreCopy.items = {
	StarterSplash = { short = "A pup and a head start", lines = {
		"Dribbles, a pup with paintbrush ears. Earns as much as your best pen animal and takes no pen slot.",
		"{penSlots} more pen slots, for good.",
		"2x coins for {doubleMinutes} minutes, once.",
	} },
	Rollodillo = { short = "Rolls paint as he goes", lines = {
		"An armadillo who curls up into a paint roller.",
		"Earns {share}x your best pen animal and takes no pen slot.",
		"As a pet he boosts your paint.",
	} },
	Sledgehog = { short = "Never gets off his sledge", lines = {
		"A hedgehog with icicle spines, always on his sledge.",
		"Earns {share}x your best pen animal and takes no pen slot.",
		"As a pet he makes you faster.",
		"On sale until {season}. If you have him, you keep him.",
	} },
	MasterpiecePod = { short = "One of three animals", lines = {
		"One animal you do not have yet, every time. They live only in this pod.",
		"Each takes no pen slot and earns more than your best pen animal.",
	} },
	MasterpieceSet = { short = "All three, no luck needed", lines = {
		"All three animals from the Masterpiece Pod at once. Nothing random.",
	} },
	LuckySplat1 = { short = "Gold or better, once", lines = {
		"Your next tag lands Gold or better, with {splatLuck}x luck for something rarer.",
		"Used by itself on the next wild creature you tag.",
	} },
	LuckySplat5 = { short = "Gold or better, 5 times", lines = {
		"Your next 5 tags land Gold or better, each with {splatLuck}x luck for something rarer.",
		"One is used on each wild creature you tag. What is left stays saved.",
	} },
	LuckBoost30 = { short = "2x luck, 30 minutes", lines = {
		"Doubles your luck for 30 minutes. More time adds on, luck does not stack.",
	} },
	LuckBoost120 = { short = "2x luck, 2 hours", lines = {
		"Doubles your luck for 2 hours. More time adds on, luck does not stack.",
	} },
	PaintStorm15 = { short = "2x luck for everyone", lines = {
		"A Paint Storm for everybody on this server: 2x luck for 15 minutes.",
		"Your name is thanked. If the server closes early, the minutes you did not get come back to you.",
	} },
	CoinRush15 = { short = "More coins for everyone", lines = {
		"A Coin Rush for everybody on this server: pens earn {rush}x coins for 15 minutes.",
		"Your name is thanked. If the server closes early, the minutes you did not get come back to you.",
	} },
	CoinHaulS = { short = "A cup of coins", lines = { "{haul} coins, added at once. The amount fits how far you have got." } },
	CoinHaulM = { short = "A bucket of coins", lines = { "{haul} coins, added at once. The amount fits how far you have got." } },
	CoinHaulL = { short = "A cart of coins", lines = { "{haul} coins, added at once. The amount fits how far you have got." } },
	BiggerPen = { short = "10 more pen slots", lines = { "10 more pen slots, for good. More animals earning at once." } },
	DoubleCoins = { short = "2x pen coins, for good", lines = {
		"Your pen earns double, while you play and while you are away, for good.",
	} },
	AutoTag = { short = "Tags while you walk", lines = {
		"Your blaster tags the nearest creature in reach while you walk or stand.",
		"It fires at half speed and leaves Alphas and Golden Flocks to you.",
	} },
	PetSlots = { short = "2 more pets with you", lines = { "2 more pet slots, for good. More pets follow you and add their bonuses." } },
	VIP = { short = "More coins, gold paint", lines = {
		"{vipCoins}% more pen coins.",
		"{vipHours} more hours of coins while you are away.",
		"Gold paint, and a gold name and tag in chat.",
		"No luck: passes never change what you roll.",
	} },
	FullPaintbox = { short = "Five passes in one", lines = {} }, -- the page lists what this player still lacks
} :: { [string]: { short: string, lines: { string } } }

StoreCopy.gold = { -- the premium pod's second round: its own card and page, after the first set is complete
	name = "Gold Masterpiece Pod",
	short = "Gold for one of the three",
	lines = {
		"You have all three animals. That set is complete.",
		"This is extra: a Gold version of one of them, a different one each time. Gold earns a little more.",
	},
}

StoreCopy.ui = {
	yours = "Yours",
	setDone = "Set complete",
	loading = "Loading price",
	retry = "Tap to try again",
	offSale = "Not on sale now",
	stopped = "Plenty for today",
	stoppedNote = "You have bought plenty today. It opens again tomorrow.",
	trying = "Trying it: this visit",
	tryingNote = "This is a free trial. It ends when Roblox says so. Buy it to keep it.",
	season = "Until {date}",
	back = "Back",
	details = "Details",
	odds = "Odds",
	inOrder = "In this order", -- the pod for a player who may not buy random items, and the Set
	oddsOrder = "Not random: you get them in this order.",
	setNote = "Not random: all of these.",
	podLeft = "{n} {n|pod|pods} {n|completes|complete} this set. No repeats.",
	podLeftOne = "The last one is certain: 1 pod completes this set.",
	goldLeft = "{n} Gold {n|version|versions} left to get. No repeats.",
	now = "Now",
	with = "With it",
	rounded = "Rounded. Your luck right now is included.",
	fixedSplat = "Your next tag is Gold. Nothing random.",
	share = "All shop animals together add at most {cap}% to what your pen earns.",
	have = "You have",
	banked = "Saved: {n}",
	bankedMinutes = "Saved: {n} min",
	use = "Use saved {n} min",
	running = "Running now: {time} left",
	boxGet = "You get",
	boxAgain = "You already have these and would pay for them again",
	boxSaves = "Saves {n} Robux against buying the ones you lack one by one, at today's prices.",
	gift = "Gift it",
	giftTitle = "Who is it for?",
	giftNote = "Yours to give: it goes to the friend you pick. If they have it already, you can give it to somebody else.",
	giftNobody = "Nobody else is here right now.",
	giftSaved = "You have a saved one to give. Nothing more to pay.",
	giftGive = "Give",
	empty = "Nothing new here right now.",
	note = "Everything can be earned or played without Robux, except the shop animals.",
	see = "See {item}", -- the hub podium's prompt
	podium = "Shop",
	nice = "Nice",
	thanks = "Thank you!",
	tag = "[VIP]",
}

-- The thank-you card after a purchase, by what the receipt gave (StoreRules.storeGrant kinds).
StoreCopy.thanks = {
	Pass = "{item} is yours.",
	Luck = "{n} minutes of 2x luck started.",
	LuckySplat = "{n} Lucky {n|Splat|Splats} saved. The next tag uses one.",
	PaintStorm = "The Paint Storm is on for everybody here.",
	CoinRush = "The Coin Rush is on for everybody here.",
	Gate = "The gate is open.",
	Coins = "{n} coins added.",
	OfflineDouble = "Saved. Your next welcome back is doubled.",
	Gift = "On its way to {name}.",
	GiftSaved = "Saved. Pick a friend for it on its page in the shop.",
	Pod = "{creature} has moved into your pen.",
	PodGold = "{creature} turned Gold.",
	Saved = "Saved. It waits until you can use it.",
}

-- Why a purchase did not open. Shown at once, so nothing ever fails silently.
StoreCopy.refuse = {
	NotForSale = "Not on sale right now.",
	Owned = "You already have this.",
	Stopped = "You have bought plenty today. It opens again tomorrow.",
	OddsFirst = "Have a look at the odds first.",
	StormFull = "One is already running with a full hour. Try again when it has less left.",
	NoFriend = "They have left. Pick somebody else.",
	FriendOwns = "They already have it.",
	Locked = "That gate needs something else first.",
	NoTicket = "No saved ticket for that gate.",
	Busy = "One moment, then try again.",
	RateLimited = "One moment, then try again.",
	NotReady = "Still loading. Try again in a moment.",
	Invalid = "That did not work. You were not charged.",
	PodsBlocked = "Coin pods are closed for this account.",
}

-- Pop-up offers (docs/robux12.md D): one true line for the moment.
StoreCopy.offers = {
	PenFull = "Your pen is full",
	FullPenRare = "That one had no room",
	GateStuck = "Saving up for a gate",
	VipSession = "Good to see you again",
	SeasonEnding = "On sale until {date}",
	noThanks = "No thanks",
}

StoreCopy.boost = { -- everybody on the server sees these
	PaintStorm = "{name} started a Paint Storm: 2x luck for everybody, {n} min",
	CoinRush = "{name} started a Coin Rush: more coins for everybody, {n} min",
}
StoreCopy.index = { title = "From the shop", note = "Extra. No Index reward needs them." }
StoreCopy.offline = { button = "Double it" }
StoreCopy.gate = { open = "Open this gate", saved = "Use your saved ticket" }

-- {name} and {n|one|many} placeholders. Unknown ones are left out rather than shown raw.
function StoreCopy.fill(text: string, params: { [string]: any }?): string
	local p = params or {}
	local out = string.gsub(text, "{(%w+)|([^|}]*)|([^}]*)}", function(k: string, one: string, many: string): string
		return if p[k] == 1 or p[k] == "1" then one else many
	end)
	out = string.gsub(out, "{(%w+)}", function(k: string): string
		local v = p[k]
		return if v == nil then "" else tostring(v)
	end)
	return out
end

return StoreCopy
