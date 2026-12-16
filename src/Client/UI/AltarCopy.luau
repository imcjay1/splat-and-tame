--!strict
-- Player-facing words for the egg altar panel (16 Dec rework). Plain English, no emojis.
return {
	odds = "What can hatch",
	chip = "{rarity} {p}",
	newChance = "New species chance: {p}",
	allFound = "You have found every species here",
	openOne = "Open 1",
	openThree = "Open 3",
	openMax = "Open Max",
	openMaxN = "Open {n}",
	auto = "Auto",
	autoHint = "Keeps opening until you stop it",
	autoOnHint = "Opening... tap the switch to stop",
	luck = "Luck x{luck}",
	intro = "Pick how many eggs to open. Rarer pets glow brighter!",
	skip = "Skip",
	hold = "Hold to speed up",
	coinsPerSec = "{rate}/s",
	autoStopped = {
		Rare = "Auto stopped: something special hatched!",
		NewSpecies = "Auto stopped: a new species!",
		Coins = "Auto stopped: not enough coins",
		PenFull = "Auto stopped: your pen is full",
		TooFar = "Auto stopped: you walked away from the altar",
		Player = "Auto stopped",
		Error = "Auto stopped",
	} :: { [string]: string },
}
