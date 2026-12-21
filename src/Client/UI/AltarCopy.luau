--!strict
-- Player-facing words for the egg altar panel (16 Dec rework). Plain English, no emojis.
return {
	openOne = "x1",
	openThree = "x3",
	openMax = "Max",
	openMaxN = "Max x{n}",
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
