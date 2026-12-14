--!strict
-- Achievements and titles (pass 9, long-term goals and social). Pure data; the rules are Shared/Logic/Achievements.
-- Owner: Economy and data tunes the rewards; Interface/Social owns the list. Schema.validateAchievements checks it.
--
-- An achievement is done when the player's `metric` reaches `target`. Every metric is read from the saved profile
-- (Logic/Achievements.metrics), so nothing here needs its own counter except bestCombo (stats.bestCombo, raised by
-- AchievementService.reportCombo: there is no combo system on main yet, so the three Combo entries stay at 0 until
-- the combat owner calls it).
--
-- Rewards are by tier. coins are a share of the player's NEXT gate (the way Retention's milestones pay), so they
-- stay worth claiming at every stage; xp, skill points and luck minutes are flat.
-- Pass 9 economy: the tiers below are sized against Config.EconBudget (source "Achievement", live); the claim path
-- keeps the gateFraction shape (Logic/Achievements.reward).
--
-- title: a Titles id unlocked by claiming. badge: a Config.Badges id awarded when the achievement completes (only ids
-- that already exist there; a robloxId of 0 is skipped).

export type Achievement = { id: string, category: string, tier: string, metric: string, target: number, title: string?, badge: string? }
export type Title = { id: string, name: string, rarity: string }
export type Reward = { gateFraction: number, minCoins: number, xp: number, points: number, luckMinutes: number }

local Achievements = {}

Achievements.categories = { "Catching", "Collection", "Pets", "Fusion", "Islands", "Rebirth", "Combo", "Playtime" }
Achievements.tiers = { "Bronze", "Silver", "Gold" }

Achievements.rewards = {
	-- Pass 9 economy (docs/economy9.md, Config.EconBudget "Achievement"): about 25 achievements land in the first 10
	-- hours, so the average claim is held near 0.3 minutes of progress (a gate is 7 to 14 minutes of income there).
	Bronze = { gateFraction = 0.03, minCoins = 50, xp = 10, points = 0, luckMinutes = 0 },
	Silver = { gateFraction = 0.05, minCoins = 250, xp = 30, points = 0, luckMinutes = 5 },
	Gold = { gateFraction = 0.08, minCoins = 1000, xp = 80, points = 1, luckMinutes = 10 },
} :: { [string]: Reward }

Achievements.list = {
	{ id = "Tames10", category = "Catching", tier = "Bronze", metric = "tames", target = 10 },
	{ id = "Tames100", category = "Catching", tier = "Bronze", metric = "tames", target = 100 },
	{ id = "Tames500", category = "Catching", tier = "Silver", metric = "tames", target = 500, title = "Tamer" },
	{ id = "Tames2500", category = "Catching", tier = "Silver", metric = "tames", target = 2500 },
	{ id = "Tames10000", category = "Catching", tier = "Gold", metric = "tames", target = 10000, title = "MasterTamer" },
	{ id = "Tames50000", category = "Catching", tier = "Gold", metric = "tames", target = 50000 },
	{ id = "Mythics1", category = "Catching", tier = "Bronze", metric = "mythics", target = 1 },
	{ id = "Mythics10", category = "Catching", tier = "Silver", metric = "mythics", target = 10, title = "MythHunter" },
	{ id = "Mythics50", category = "Catching", tier = "Gold", metric = "mythics", target = 50 },
	{ id = "Secrets1", category = "Catching", tier = "Bronze", metric = "secrets", target = 1 },
	{ id = "Secrets5", category = "Catching", tier = "Gold", metric = "secrets", target = 5, title = "SecretKeeper" },
	{ id = "Species5", category = "Collection", tier = "Bronze", metric = "species", target = 5 },
	{ id = "Species15", category = "Collection", tier = "Bronze", metric = "species", target = 15 },
	{ id = "Species30", category = "Collection", tier = "Silver", metric = "species", target = 30 },
	{ id = "Species50", category = "Collection", tier = "Silver", metric = "species", target = 50, title = "Collector" },
	{ id = "Species80", category = "Collection", tier = "Gold", metric = "species", target = 80, title = "Archivist" },
	{ id = "Finishes1", category = "Collection", tier = "Bronze", metric = "finishes", target = 1 },
	{ id = "Finishes10", category = "Collection", tier = "Silver", metric = "finishes", target = 10 },
	{ id = "Finishes30", category = "Collection", tier = "Gold", metric = "finishes", target = 30, title = "ShinyHunter" },
	{ id = "Sets1", category = "Collection", tier = "Bronze", metric = "sets", target = 1 },
	{ id = "Sets2", category = "Collection", tier = "Silver", metric = "sets", target = 2 },
	{ id = "Sets4", category = "Collection", tier = "Gold", metric = "sets", target = 4, title = "Completionist" },
	{ id = "PetLevel10", category = "Pets", tier = "Bronze", metric = "bestPetLevel", target = 10 },
	{ id = "PetLevel25", category = "Pets", tier = "Silver", metric = "bestPetLevel", target = 25 },
	{ id = "PetLevel40", category = "Pets", tier = "Gold", metric = "bestPetLevel", target = 40, title = "Trainer" },
	{ id = "Team1", category = "Pets", tier = "Bronze", metric = "equipped", target = 1 },
	{ id = "Star1", category = "Fusion", tier = "Bronze", metric = "bestStar", target = 1 },
	{ id = "Star3", category = "Fusion", tier = "Silver", metric = "bestStar", target = 3 },
	{ id = "Star5", category = "Fusion", tier = "Gold", metric = "bestStar", target = 5, title = "Forgemaster" },
	{ id = "StarPets5", category = "Fusion", tier = "Bronze", metric = "starPets", target = 5 },
	{ id = "StarPets15", category = "Fusion", tier = "Gold", metric = "starPets", target = 15 },
	{ id = "Stage5", category = "Islands", tier = "Bronze", metric = "highestStage", target = 5 },
	{ id = "Stage20", category = "Islands", tier = "Bronze", metric = "highestStage", target = 20, title = "MeadowChampion", badge = "SummitMeadow" },
	{ id = "Stage40", category = "Islands", tier = "Silver", metric = "highestStage", target = 40, title = "SugarChampion", badge = "SummitCandy" },
	{ id = "Stage60", category = "Islands", tier = "Silver", metric = "highestStage", target = 60, title = "GlassChampion", badge = "SummitCrystal" },
	{ id = "Stage80", category = "Islands", tier = "Gold", metric = "highestStage", target = 80, title = "StormChampion", badge = "SummitStorm" },
	{ id = "Chests5", category = "Islands", tier = "Bronze", metric = "chests", target = 5 },
	{ id = "Chests20", category = "Islands", tier = "Silver", metric = "chests", target = 20 },
	{ id = "Chests50", category = "Islands", tier = "Gold", metric = "chests", target = 50 },
	{ id = "Alphas5", category = "Islands", tier = "Bronze", metric = "alphas", target = 5 },
	{ id = "Alphas20", category = "Islands", tier = "Gold", metric = "alphas", target = 20, title = "AlphaMaster" },
	{ id = "Rebirths1", category = "Rebirth", tier = "Bronze", metric = "rebirths", target = 1, title = "Reborn" },
	{ id = "Rebirths3", category = "Rebirth", tier = "Bronze", metric = "rebirths", target = 3 },
	{ id = "Rebirths5", category = "Rebirth", tier = "Silver", metric = "rebirths", target = 5 },
	{ id = "Rebirths10", category = "Rebirth", tier = "Silver", metric = "rebirths", target = 10, title = "Ascendant" },
	{ id = "Rebirths25", category = "Rebirth", tier = "Gold", metric = "rebirths", target = 25, title = "Eternal" },
	{ id = "Combo10", category = "Combo", tier = "Bronze", metric = "bestCombo", target = 10 },
	{ id = "Combo25", category = "Combo", tier = "Silver", metric = "bestCombo", target = 25 },
	{ id = "Combo50", category = "Combo", tier = "Gold", metric = "bestCombo", target = 50, title = "ComboLegend" },
	{ id = "Play30", category = "Playtime", tier = "Bronze", metric = "playMinutes", target = 30 },
	{ id = "Play120", category = "Playtime", tier = "Bronze", metric = "playMinutes", target = 120 },
	{ id = "Play600", category = "Playtime", tier = "Silver", metric = "playMinutes", target = 600 },
	{ id = "Play1800", category = "Playtime", tier = "Gold", metric = "playMinutes", target = 1800, title = "Veteran" },
	{ id = "Daily3", category = "Playtime", tier = "Bronze", metric = "dailyBest", target = 3 },
	{ id = "Daily7", category = "Playtime", tier = "Bronze", metric = "dailyBest", target = 7 },
	{ id = "Daily14", category = "Playtime", tier = "Silver", metric = "dailyBest", target = 14 },
	{ id = "Daily30", category = "Playtime", tier = "Gold", metric = "dailyBest", target = 30, title = "Devoted" },
	{ id = "Level10", category = "Playtime", tier = "Bronze", metric = "level", target = 10 },
	{ id = "Level25", category = "Playtime", tier = "Silver", metric = "level", target = 25 },
	{ id = "Level50", category = "Playtime", tier = "Gold", metric = "level", target = 50, title = "SkyLegend" },
} :: { Achievement }

-- Titles a player can wear over their head. rarity picks the colour (Config.Rarities). name is shown as it is on the
-- nameplate, the hub boards and the profile card (the server draws the first two, so the name lives here, like
-- Badges.displayName and Stages.displayName).
Achievements.titles = {
	{ id = "Tamer", name = "Tamer", rarity = "Uncommon" },
	{ id = "MasterTamer", name = "Master Tamer", rarity = "Legendary" },
	{ id = "MythHunter", name = "Myth Hunter", rarity = "Mythic" },
	{ id = "SecretKeeper", name = "Secret Keeper", rarity = "Secret" },
	{ id = "Collector", name = "Collector", rarity = "Epic" },
	{ id = "Archivist", name = "Archivist", rarity = "Mythic" },
	{ id = "ShinyHunter", name = "Shiny Hunter", rarity = "Legendary" },
	{ id = "Completionist", name = "Completionist", rarity = "Mythic" },
	{ id = "Trainer", name = "Trainer", rarity = "Epic" },
	{ id = "Forgemaster", name = "Forgemaster", rarity = "Legendary" },
	{ id = "MeadowChampion", name = "Meadow Champion", rarity = "Rare" },
	{ id = "SugarChampion", name = "Sugar Champion", rarity = "Epic" },
	{ id = "GlassChampion", name = "Glass Champion", rarity = "Legendary" },
	{ id = "StormChampion", name = "Storm Champion", rarity = "Mythic" },
	{ id = "AlphaMaster", name = "Alpha Master", rarity = "Legendary" },
	{ id = "Reborn", name = "Reborn", rarity = "Rare" },
	{ id = "Ascendant", name = "Ascendant", rarity = "Legendary" },
	{ id = "Eternal", name = "Eternal", rarity = "Secret" },
	{ id = "ComboLegend", name = "Combo Legend", rarity = "Epic" },
	{ id = "Veteran", name = "Veteran", rarity = "Epic" },
	{ id = "Devoted", name = "Devoted", rarity = "Legendary" },
	{ id = "SkyLegend", name = "Sky Legend", rarity = "Mythic" },
} :: { Title }

-- Hub leaderboards (World.Tags.Leaderboard, attribute Board = the id). store is the OrderedDataStore name.
-- Each board turns through its `pages` (design review, retention9 3.4: an all-time board only ever shows veterans,
-- so every board also has a "this server" page a new player can place on, and Total Tames has a weekly page):
--   "AllTime"  the store, scores only ever rise
--   "Week"     a store per week (store .. "_w<week>", Retention4.weekOf: resets Monday 00:00 UTC with the weekly quests)
--   "Server"   the players in this server right now, no store at all
Achievements.boards = {
	{ id = "TopIncome", store = "HubTopIncome_v1", metric = "income", pages = { "Server", "AllTime" } },
	{ id = "TotalTames", store = "HubTotalTames_v1", metric = "tames", weekMetric = "weekTames", pages = { "Week", "Server", "AllTime" } },
	{ id = "Rebirths", store = "HubRebirths_v1", metric = "rebirths", pages = { "Server", "AllTime" } },
}
Achievements.boardRows = 7 -- three podium rows, then rows 4 to 7 in two columns (readability beats depth)
Achievements.boardTop = 3 -- rows that show the avatar and the title
Achievements.boardPageSeconds = 10 -- how long a board stays on one page
Achievements.boardRefreshSeconds = 60
Achievements.boardWriteGapSeconds = 60
Achievements.profilePets = 3 -- best pets shown on a profile card
Achievements.nameplateDistance = 80

return Achievements
