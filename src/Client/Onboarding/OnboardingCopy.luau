--!strict
-- Player-facing text for the onboarding flow and the unlock cards (docs/pass4_design.md section 7). Pure data.
-- UK English, plain words, no emojis. {placeholders} are filled by OnboardingModel.fill.

local Copy = {}

-- Centre cards (Notify.popup). Keys are Config.Onboarding step ids.
Copy.cards = {
	Welcome = { title = "Welcome to Splat and Tame", body = "Paint sky creatures to tame them. Tamed creatures live in your pen and earn coins.", button = "Let's go" },
	PenIntro = { title = "Your first creature", body = "{name} earns coins every second, even while you explore.", button = "Nice" },
	FirstUpgrade = { title = "Get stronger", body = "Spend coins at stands to upgrade your blaster.", button = "Show me" },
	AwayEarnings = { title = "Earn while you are away", body = "Your pen keeps earning for 2 hours after you leave. Come back to collect.", button = "Got it" },
	QuestsIntro = { title = "Quests unlocked", body = "Finish quests for coins and XP. New ones every day.", button = "Open quests" },
	SkillsIntro = { title = "Skill tree unlocked", body = "Every level gives you a skill point. Spend it to build your own style.", button = "Spend a point" },
	PetsIntro = { title = "Pets unlocked", body = "Equip a creature from your pen. It follows you, boosts you and helps you paint.", button = "Choose a pet" },
	PetUpgradeIntro = { title = "Level up your pet", body = "Pets earn XP when you tame. Spend coins to turn XP into levels.", button = "Upgrade" },
	GoalChip = { title = "You are on your own now", body = "Your next goal is always shown here. Fusion unlocks at {fusionStage}.", button = "Play" },
} :: { [string]: { title: string, body: string, button: string } }

-- One line in the coach pill while a step is active.
Copy.hints = {
	FirstShotTouch = "Hold the paint button to fire",
	FirstShotMouse = "Hold click to fire",
	FirstShotPad = "Hold the right trigger to fire",
	FirstTame = "Keep painting until the ring is full",
	CrossBridge = "Go in the portal to Puffmeadow",
	TameFive = "Tame 5 more creatures ({have}/5)",
	FirstUpgrade = "Buy Fire Rate at the stand",
	OpenGate = "Open the gate to {stage}",
	QuestsIntro = "Tap Quests to see today's quests",
	SkillsIntro = "Pick your first skill",
	PetsIntro = "Equip your first pet",
	PetHelps = "Paint a creature and watch your pet join in",
	PetUpgradeIntro = "Upgrade your pet",
	-- R1 Quiet first minute: these were cards; now one line each
	AwayEarnings = "Your pen keeps earning for 2 hours while you are away",
	GoalChip = "Your next goal is always shown at the top",
	WaitLevel = "Keep taming to reach level {level}",
	WaitStage = "Open the next gate to keep going",
} :: { [string]: string }

-- One-off lines.
Copy.tipCopies = "Caught one before? You keep a copy. Copies power up pets later."
Copy.petCallout = "Your pet helps!"
Copy.stepDone = "" -- pass 11: wordless; the green tick, confetti and chime say it
Copy.ready = { title = "You're ready!", sub = "Go and tame the sky" }
Copy.firstCreatureName = "Puff Bun"

-- Unlock cards for the features that open after the flow (section 7, second table). Shown by UnlockCards.show,
-- which retention4's FeatureUnlocked moment calls; keys are Config.Unlocks ids.
Copy.unlockCards = {
	DailyGift = { title = "Daily gift", body = "Open the chest at home once a day. Keep your streak for bigger bonuses." },
	EggShop = { title = "Pods unlocked", body = "Buy pods for a chance at creatures you have not found yet." },
	TravelMap = { title = "Map unlocked", body = "Jump to any stage you have opened." },
	RushQuests = { title = "Rush quests", body = "A timed challenge appears as you play. Beat the clock for a big reward." },
	Fusion = { title = "Fusion unlocked", body = "Spend spare copies of a pet to give it stars. Stars make that pet stronger." },
	WeeklyQuests = { title = "Weekly quests", body = "Five goals a week. Finish them all for a special pod." },
	MakeShiny = { title = "Make Shiny", body = "Enough copies turn a pet Shiny. Shiny pets are much stronger." },
	MakeGold = { title = "Make Gold", body = "A Shiny pet with 2 stars can turn Gold. Gold pets earn the most coins." },
	Rebirth = { title = "Rebirth unlocked", body = "Start your coins again for double income and a permanent perk." },
} :: { [string]: { title: string, body: string } }
-- The one line every other feature says in a gate's unlock beat (UI pass 7, QA ui7b N5). These features open at a
-- gate (or have their own onboarding card), so they never get a separate unlock card: only this beat.
Copy.featureLines = {
	StandFireRate = { title = "Fire Rate stand", body = "Spend coins at the stand to paint faster." },
	StandPaint = { title = "Paint Power", body = "Every hit paints more, so tough creatures fall faster." },
	OfflineEarnings = { title = "Away earnings", body = "Your pen keeps earning for 2 hours after you leave." },
	Quests = { title = "Quests", body = "Finish quests for coins and XP. New ones every day." },
	Index = { title = "Index", body = "Every species you find is recorded here." },
	StatTree = { title = "Skill tree", body = "Every level gives a skill point to spend on your style." },
	Pets = { title = "Pets", body = "Equip a creature. It follows you, boosts you and helps you paint." },
	StandRange = { title = "Range stand", body = "Spend coins to reach creatures further away." },
	PetUpgrade = { title = "Pet upgrades", body = "Spend coins to turn your pet's XP into levels." },
	StandPetRange = { title = "Pet Range stand", body = "Spend coins so your pets reach creatures from further away." },
	StandPetPower = { title = "Pet Power stand", body = "Spend coins so your pets hit harder." },
	StandPen = { title = "Pen Space", body = "A bigger pen holds more creatures and earns more coins." },
} :: { [string]: { title: string, body: string } }
Copy.unlockButton = "Got it"
Copy.showMe = "Show me"

-- Lock lines (Locks draws these; kept here so the copy of section 7 lives in one table).
Copy.locks = {
	Stage = "Reach {stage} to unlock",
	Level = "Reach level {n} to unlock",
	Tames = "Tame {n} creatures to unlock",
}

Copy.skip = "Skip tutorial"

return Copy
