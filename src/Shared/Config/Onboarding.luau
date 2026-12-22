--!strict
-- Pass 4 onboarding flow, the first 10 minutes (docs/pass4_design.md section 7 has the copy). Pure data.
-- One step is active at a time; PlayerData.onboarding.step is the index of the step the player is ON (#steps + 1
-- and done = true when finished). The server advances it on `done` and sends the new step; the client only draws.
-- guide: what the beam and bouncing arrow point at. popup: a modal card (copy key in UI Copy.onboarding[id]) shown
-- when the step starts; hint: a one-line chip while it is active. A returning player past a step's `skipIf`
-- never sees it. Players may skip the whole flow from Settings (SkipOnboarding remote).

export type Step = {
	id: string,
	guide: string, -- "None" | "FirstCreature" | "Bridge" | "Creatures" | "Stand:<UpgradeId>" | "Gate:<StageId>" | "Hud:<button>"
	popup: boolean,
	hint: boolean,
	done: string, -- the server event that completes it
	skipIf: string?, -- already true on load: skip
	targetMinute: number, -- when a typical player reaches it
}

local Onboarding = {
	steps = {
		-- R1 Quiet first minute (docs/retention9.md): no card before the first tame. Welcome is the "Tap to paint it" chip
		-- and finishes on the first paint, with FirstShot (the machine remembers the paint for both).
		{ id = "Welcome", guide = "FirstCreature", popup = false, hint = true, done = "CreaturePainted", skipIf = "tames>=1", targetMinute = 0 },
		{ id = "FirstShot", guide = "FirstCreature", popup = false, hint = true, done = "CreaturePainted", skipIf = "tames>=1", targetMinute = 0.2 },
		{ id = "FirstTame", guide = "FirstCreature", popup = false, hint = true, done = "CreatureTamed", skipIf = "tames>=1", targetMinute = 0.4 },
		{ id = "PenIntro", guide = "None", popup = false, hint = true, done = "PopupClosed", skipIf = "tames>=2", targetMinute = 0.6 },
		-- 22 Dec: before the bridge, while the player is still at home: the UPGRADES area is just across the street (Config.HubLayout)
		{ id = "FirstUpgrade", guide = "Stand:FireRate", popup = false, hint = true, done = "UpgradeBought", skipIf = "upgrade:FireRate>=2", targetMinute = 0.9 },
		-- 22 Dec: two animals come to the pad (FirstSession.home), then the arrow leads into Puffmeadow's portal
		-- (hub13: beside the pens; it was the long bridge before): the rest live on the islands
		{ id = "CrossBridge", guide = "Bridge", popup = false, hint = true, done = "StageEntered:Meadow_01", skipIf = "tames>=6", targetMinute = 1.2 },
		{ id = "TameFive", guide = "Creatures", popup = false, hint = true, done = "Tames:6", skipIf = "tames>=6", targetMinute = 1.7 },
		-- pass 11 QA2: the tutorial gate opens from home through the HUD goal card (Logic/HomeStart), not a ~212 stud walk
		{ id = "OpenGate", guide = "Hud:Goal", popup = false, hint = true, done = "StageUnlocked:Meadow_02", skipIf = "stage>=2", targetMinute = 2.5 },
		-- 22 Dec: the goal card opens the gate from anywhere, so lead the player through it before anything else is pointed at
		{ id = "EnterGate", guide = "Gate:Meadow_02", popup = false, hint = true, done = "StageEntered:Meadow_02", skipIf = "stage>=3", targetMinute = 2.6 },
		-- R1: four cards in the first ten minutes (PenIntro, FirstUpgrade, SkillsIntro, PetsIntro); the rest are chips. A
		-- chip step that ends on PopupClosed is closed by the client once its line has been read.
		{ id = "AwayEarnings", guide = "None", popup = false, hint = true, done = "PopupClosed", skipIf = "stage>=3", targetMinute = 2.7 },
		{ id = "QuestsIntro", guide = "Hud:Quests", popup = false, hint = true, done = "PanelOpened:Quests", skipIf = "stage>=3", targetMinute = 3.0 },
		{ id = "SkillsIntro", guide = "Hud:Skills", popup = false, hint = true, done = "NodeBought", skipIf = "nodes>=1", targetMinute = 4.5 },
		{ id = "OpenGate3", guide = "Gate:Meadow_03", popup = false, hint = true, done = "StageUnlocked:Meadow_03", skipIf = "stage>=3", targetMinute = 5.0 },
		{ id = "PetsIntro", guide = "Hud:Pets", popup = false, hint = true, done = "PetEquipped", skipIf = "equipped>=1", targetMinute = 5.3 },
		{ id = "PetHelps", guide = "Creatures", popup = false, hint = true, done = "PetHit", skipIf = "stage>=4", targetMinute = 5.8 },
		{ id = "OpenGate4", guide = "Gate:Meadow_04", popup = false, hint = true, done = "StageUnlocked:Meadow_04", skipIf = "stage>=4", targetMinute = 8.0 },
		{ id = "PetUpgradeIntro", guide = "Hud:Pets", popup = false, hint = true, done = "PetUpgraded", skipIf = "stage>=5", targetMinute = 8.3 },
		{ id = "GoalChip", guide = "None", popup = false, hint = true, done = "PopupClosed", skipIf = "stage>=5", targetMinute = 9.5 },
	} :: { Step },
	-- Guide visuals (the VFX builder draws them; numbers so they stay consistent).
	beam = { width = 1.6, bobStuds = 1.2, bobSeconds = 0.9, arrowHeight = 7, fadeDistance = 10 },
	hintIdleSeconds = 8, -- the hint chip pulses again if the player does nothing for this long
	-- Pass 11 (docs/ftue11.md): no cards at all. The tutorial (Welcome to OpenGate) is wordless and nothing takes the
	-- centre of the screen until it ends (Logic/FeatureGate.tutorialDone: the second stage is open); the feature intros
	-- after it are FeatureGate reveal cards. The step the tutorial ends on:
	tutorialEnd = "OpenGate",
}

return Onboarding
