--!strict
-- Pass 4 feature gating (docs/pass4_design.md section 6). Pure data.
-- A feature is unlocked when its rule holds: stage = PlayerData.highestStage >= that order, level = player level,
-- tames = stats.tames. Unlocked is DERIVED, never saved, so it cannot drift; PlayerData.unlockSeen records that the
-- unlock moment was shown. Until then every button, tab, stand and machine for it shows a padlock and the line
-- built from `lock`: "Stage" -> "Reach <stage name> to unlock", "Level" -> "Reach level N to unlock",
-- "Tames" -> "Tame N creatures to unlock". The server refuses the feature's remotes with code Locked.
-- surface: where the lock is drawn (for the UI and world builders).

export type Feature = { id: string, stage: number?, level: number?, tames: number?, lock: string, surface: string }

local Unlocks: { Feature } = {
	{ id = "StandFireRate", tames = 1, lock = "Tames", surface = "Fire Rate stand" },
	{ id = "StandPaint", stage = 2, lock = "Stage", surface = "Paint Power stand" },
	{ id = "OfflineEarnings", stage = 2, lock = "Stage", surface = "pen board chip" },
	{ id = "Quests", stage = 2, lock = "Stage", surface = "HUD quest button" },
	{ id = "Index", stage = 3, lock = "Stage", surface = "HUD Index button" }, -- first10: with Pets, not with the first gate
	{ id = "StatTree", level = 3, lock = "Level", surface = "HUD Skills button" },
	{ id = "Pets", stage = 3, lock = "Stage", surface = "HUD Pets button" },
	{ id = "StandRange", stage = 3, lock = "Stage", surface = "Range stand" },
	{ id = "PetUpgrade", stage = 4, lock = "Stage", surface = "Pets panel Upgrade button" },
	{ id = "StandPen", stage = 4, lock = "Stage", surface = "Pen Space stand" },
	{ id = "DailyGift", stage = 4, lock = "Stage", surface = "daily gift chest" },
	{ id = "StandPetRange", stage = 5, lock = "Stage", surface = "Pet Range stand" },
	{ id = "StandPetPower", stage = 5, lock = "Stage", surface = "Pet Power stand" },
	{ id = "EggShop", stage = 5, lock = "Stage", surface = "hub egg stands and stage altars" },
	{ id = "TravelMap", stage = 5, lock = "Stage", surface = "HUD map button" },
	{ id = "RushQuests", stage = 6, lock = "Stage", surface = "quest panel Rush row" },
	{ id = "Fusion", stage = 8, lock = "Stage", surface = "Pets panel Fuse tab and the hub Fusion Forge" },
	{ id = "WeeklyQuests", stage = 10, lock = "Stage", surface = "quest panel Weekly tab" },
	{ id = "MakeShiny", stage = 12, lock = "Stage", surface = "Fuse tab Make Shiny" },
	{ id = "MakeGold", stage = 21, lock = "Stage", surface = "Fuse tab Make Gold" },
	{ id = "Rebirth", stage = 36, lock = "Stage", surface = "rebirth stand" },
}

return Unlocks
