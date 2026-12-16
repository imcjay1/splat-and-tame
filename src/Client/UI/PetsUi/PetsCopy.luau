--!strict
-- Player-facing text for the Pets panel v2 (pets4-ui owns this table; Copy.luau keeps the older pets strings).
-- UK English, plain words, no emojis. {placeholders} are filled by PetsCopy.render. Pure.

local PetsCopy = {}

PetsCopy.tabs = { pets = "All pets", fuse = "Fuse", eggs = "Eggs" }

-- ui7 (Paintbox) Pets panel
PetsCopy.ui7 = {
	teamTitle = "Team",
	teamOut = "{n} of {max} out",
	teamChip = "Team {n} / {max}",
	teamBoost = "Team boost",
	teamBoostNone = "Equip a pet",
	count = "{n} / {max}",
	sort = "Sort: {mode}",
	level = "Level {n}",
	xp = "{have} / {need} XP",
	xpMax = "Max level",
	power = "Pet power",
	ownBoost = "{trait} boost",
	traitLine = "Trait: {trait}",
	levelUp = "Level up",
	levelUpShort = "Lv up {cost}", -- the compact phone button, beside the up-arrow icon
	release = "Release",
	releaseAsk = "Release {name}? It leaves your pen for good and pays you coins.",
	releaseKeep = "Keep",
	released = "Released for {coins} coins",
	slotLevel = "Lv {n}",
	eggsBody = "Hatch new pets from pods.",
	eggsOpen = "Open pods",
	-- the one-page panel (14 Dec 2026)
	getMore = "Get more pets",
	sortTitle = "Sort by",
	showTitle = "Show",
	slotHint = "Pick a pet, then tap Equip",
	slotLocked = "Reach {stage} to open this slot",
}

PetsCopy.team = {
	title = "Team power",
	none = "Equip a pet to boost your stats",
	capped = "Max",
}

PetsCopy.traits = { Paint = "Damage", Coins = "Coins", Luck = "Luck", Speed = "Speed", Reach = "Range" }

PetsCopy.card = {
	power = "{power}",
	powerLabel = "Power",
	level = "Lv {level}/{cap}",
	levelMax = "Lv {level} MAX",
	boost = "+{percent} {trait}",
	allStats = "+{percent} all stats",
	copies = "Copies {have}/{need}",
	copiesMax = "Copies {have}",
	copiesReady = "Ready to fuse",
	equipped = "Equipped",
	shiny = "Shiny",
	gold = "Gold",
	xpReady = "XP ready",
	xpNeeds = "Needs {xp} XP",
	new = "New",
}

PetsCopy.detail = {
	upgrade = "Upgrade",
	upgradeHold = "Hold to buy more",
	equip = "Equip",
	unequip = "Unequip",
	fuse = "Fuse",
	maxLevel = "Max level",
	levelUp = "+{n} Lv",
	powerUp = "+{n}",
	stats = "Boosts",
	-- Equip with no free slot (EquipGate): said on the button tap, never a green button that fails
	noSlotsYet = "Your first pet slot opens at {stage}",
	noSlotsNone = "No pet slots yet",
	slotsFull = "Team full: Swap sends your weakest pet back to the pen",
	slotsFullOne = "Team full: Swap sends your pet back to the pen",
	swap = "Swap",
}

PetsCopy.sort = {
	label = "Sort: {mode}",
	Power = "Power",
	Rarity = "Rarity",
	Level = "Level",
	Copies = "Copies",
	Newest = "Newest",
}

PetsCopy.filter = {
	label = "Show: {mode}",
	All = "All",
	Equipped = "Equipped",
	Ready = "Ready",
	Variant = "Shiny and Gold",
}

PetsCopy.slots = {
	title = "Slots {used}/{open}",
	equipBest = "Equip Best",
	bestDone = "Best pets equipped",
	empty = "Empty",
}

PetsCopy.fuse = {
	title = "Fuse",
	pick = "Pick a pet to fuse",
	pickHint = "Copies come from catching the same creature again.",
	substitute = "Use other {rarity} copies, 3 for 1",
	substituteShort = "Substitutes",
	Star = "Add star",
	Shiny = "Make Shiny",
	Gold = "Make Gold",
	StarBody = "Star {star}: power x{mult}, +5 level cap, boosts every stat",
	-- the ladder's one line (40 characters at most, polish 8 A5)
	StarShort = "Star {star}: power x{mult}, +5 levels",
	ShinyShort = "Power x{mult}, earns x{income}",
	GoldShort = "Power x{mult}, earns x{income}",
	StarStep = "Stars {star}/{max}",
	ShinyStep = "Shiny",
	GoldStep = "Gold",
	fuseFor = "Fuse {coins}",
	allDone = "Fully upgraded",
	allDoneLine = "Every star and finish is done",
	ShinyBody = "Shiny: power x{mult}, earns x{income} in the pen",
	GoldBody = "Gold: power x{mult}, earns x{income} in the pen",
	needCopies = "{have}/{need} copies",
	needCopiesShort = "{have}/{need}", -- the compact phone fuse button, beside its padlock (QA pass 9: "2/5 COPIES" showed as "2...")
	needCoins = "{coins} coins",
	maxStars = "All 5 stars",
	alreadyShiny = "Already Shiny",
	alreadyGold = "Already Gold",
	needShiny = "Make it Shiny first",
	needStars = "Needs {n} {n|star|stars}",
	notFusable = "Cannot be fused",
	done = "{name} fused",
	reveal = "{name}",
	revealStar = "{star} {star|star|stars}",
	revealShiny = "Shiny!",
	revealGold = "Gold!",
	continue = "Nice",
}

PetsCopy.forge = { action = "Fuse pets", object = "Fusion Forge" }

PetsCopy.lock = {
	fuseLocked = "Fusion unlocks at {stage}",
}

-- Server codes for UpgradePet and FusePet -> one toast line.
PetsCopy.codes = {
	Locked = "Not unlocked yet",
	Invalid = "That pet is not available",
	MaxLevel = "Already at the max",
	NotEnoughXp = "Tame more creatures to earn pet XP",
	NotEnoughCoins = "Not enough coins",
	NotEnoughCopies = "Not enough copies",
	NoSlot = "No free pet slot. Unequip a pet first", -- the server's code; with 0 slots EquipGate speaks before it
	RateLimited = "Slow down a little",
	Busy = "Try again in a moment",
}

PetsCopy.toast = {
	-- The collect toast row with Fusion unlocked (design section 7 and 8): "Puff Bun collected. Copies 4/5"
	collectCopies = "{text}. Copies {have}/{need}",
	collectReady = "{text}. Ready to fuse",
}

function PetsCopy.render(template: string, params: { [string]: any }?): string
	if not params then
		return template
	end
	-- "{n|star|stars}": the word for a count (the same rule as UI Copy.plural; this module requires nothing)
	template = string.gsub(template, "{(%w+)|([^|{}]*)|([^|{}]*)}", function(name: string, one: string, many: string): string
		return if tonumber(params[name]) == 1 then one else many
	end)
	return (string.gsub(template, "{(%w+)}", function(k: string): string?
		local v = params[k]
		if v == nil then
			return nil
		end
		return tostring(v)
	end))
end

return PetsCopy
