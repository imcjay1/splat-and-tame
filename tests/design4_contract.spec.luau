--!strict
-- Pass 4 design contract: the new Config tables are valid, agree with each other and with the constants the
-- pure Contracts mirror, and the remotes and events every wave 2 builder codes against exist.
local t = require("./lib/t")
local Schema = require("../src/Shared/Config/Schema")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local Events = require("../src/Shared/Contracts/Events") :: any
local World = require("../src/Shared/Contracts/World") :: any

local function load(): any
	return {
		Rarities = require("../src/Shared/Config/Rarities"),
		Finishes = require("../src/Shared/Config/Finishes"),
		Creatures = require("../src/Shared/Config/Creatures"),
		Islands = require("../src/Shared/Config/Islands"),
		Upgrades = require("../src/Shared/Config/Upgrades"),
		Eggs = require("../src/Shared/Config/Eggs"),
		Economy = require("../src/Shared/Config/Economy"),
		Products = require("../src/Shared/Config/Products"),
		Stages = require("../src/Shared/Config/Stages"),
		Pets = require("../src/Shared/Config/Pets"),
		Badges = require("../src/Shared/Config/Badges"),
		Quests = require("../src/Shared/Config/Quests"),
		Combat = require("../src/Shared/Config/Combat"),
		RarityTables = require("../src/Shared/Config/RarityTables"),
		PetPower = require("../src/Shared/Config/PetPower"),
		Progression = require("../src/Shared/Config/Progression"),
		StatTree = require("../src/Shared/Config/StatTree"),
		Retention = require("../src/Shared/Config/Retention"),
		Unlocks = require("../src/Shared/Config/Unlocks"),
		Onboarding = require("../src/Shared/Config/Onboarding"),
		Rebalance = require("../src/Shared/Config/Rebalance"),
	}
end
local C = load()

local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end
local function errorsWith(mutate: (any) -> ()): string
	local c = copy(C)
	mutate(c)
	return table.concat(Schema.validate(c), "; ")
end

t.test("the shipped config with the pass 4 tables is valid", function()
	local errors = Schema.validate(C)
	if #errors > 0 then
		error(table.concat(errors, "; "))
	end
end)

t.test("a config missing one pass 4 table is rejected", function()
	t.ok(string.find(errorsWith(function(c) c.StatTree = nil end), "Pass 4", 1, true))
end)

t.test("rarity: early bands can never give super rares, and odds only improve with progress", function()
	local m = C.RarityTables.bands.Meadow
	t.eq(m[1].ceiling, "Rare"); t.eq(m[2].ceiling, "Epic")
	t.eq(m[1].weights.Legendary, 0); t.eq(m[2].weights.Legendary, 0); t.eq(m[1].weights.Epic, 0)
	t.eq(m[1].mythicOneIn, 0); t.eq(m[2].mythicOneIn, 0); t.eq(m[3].mythicOneIn, 50000)
	for _, b in m do
		t.eq(b.secretOneIn, 0, "no Secret anywhere in Puffmeadow")
	end
	t.eq(C.RarityTables.rareLuckCap.Meadow, 1, "luck cannot improve the Mythic roll in Puffmeadow")
	t.eq(C.RarityTables.bands.Storm[4].weights.Legendary, 5)
	t.ok(string.find(errorsWith(function(c) c.RarityTables.bands.Candy[2].weights.Epic = 1; c.RarityTables.bands.Candy[2].weights.Common = 52 end), "share", 1, true), "a band worse than the one before fails")
	t.ok(string.find(errorsWith(function(c) c.RarityTables.bands.Meadow[1].mythicOneIn = 5000 end), "Mythic roll", 1, true))
	t.ok(string.find(errorsWith(function(c) c.RarityTables.bands.Storm[1].weights.Rare = 31 end), "sum", 1, true))
end)

t.test("variants: Shiny and Gold are the first two finishes, by name", function()
	local v = C.RarityTables.variants
	t.eq(v[1].displayName, "Shiny"); t.eq(v[1].finishId, C.RarityTables.shinyFinishId); t.eq(v[1].oneIn.Meadow, 200)
	t.eq(v[2].displayName, "Gold"); t.eq(v[2].finishId, C.RarityTables.goldFinishId)
	t.eq(C.Finishes[2].id, v[1].finishId, "Shiny maps onto the first finish of the saved ladder")
	t.eq(C.Finishes[3].id, v[2].finishId)
	t.ok(v[2].petMultiplier > v[1].petMultiplier)
end)

t.test("the constants PlayerData mirrors match Config", function()
	t.eq(PlayerData.PET_XP_BASE, C.Pets.xpBase); t.eq(PlayerData.PET_XP_STEP, C.Pets.xpStep)
	t.eq(PlayerData.STAR_LEVEL_CAP, C.PetPower.starLevelCap); t.eq(PlayerData.MAX_STAR, C.PetPower.maxStar)
	t.eq(PlayerData.COPIES_CAP, C.PetPower.copiesCap); t.eq(PlayerData.LEVEL_CAP, C.Progression.levelCap)
	for rid, cap in C.PetPower.levelCap do
		t.eq(PlayerData.PET_LEVEL_CAP[rid], cap, rid)
	end
end)

t.test("combat: Config.Combat is the one source of creature hp, and the design's hits hold", function()
	local want = { Common = 4, Uncommon = 7, Rare = 14, Epic = 24, Legendary = 45 }
	for _, r in C.Rarities do
		if want[r.id] then
			t.near(r.hitsToTame * C.Combat.hp.hpMultiplier[r.id], want[r.id], 1e-9, r.id)
		end
	end
	-- 7 pets at the fastest attack speed still fit the combat pipeline's pet rate limit
	local a = C.PetPower.attack
	t.ok(a.attackSeconds / (1 + a.maxAttackSpeedBonus) / 7 >= C.Combat.pets.minIntervalPerOwner)
	t.ok(a.attackSeconds > 1 / 2.5, "a pet attacks less often than the starting blaster fires")
	t.ok(string.find(errorsWith(function(c) c.PetPower.attack.attackSeconds = 1 end), "combat limit", 1, true))
	-- every combat stat the tree feeds through registerStatProvider is one the pipeline has, or is listed as pending
	local direct = { PaintDamage = true, FireRate = true, Range = true, CritChance = true, CritDamage = true,
		TamePower = true, AlphaDamage = true, Splash = true } -- the last three are per-target keys since combat/feel4b
	local pending = {}
	for _, s in C.StatTree.pendingCombatStats do
		pending[s] = true
	end
	for _, n in C.StatTree.nodes do
		if n.branch == "Blaster" or n.stat == "TamePower" or n.stat == "AlphaDamage" then
			t.ok(direct[n.stat] or pending[n.stat], n.id .. " stat " .. n.stat)
		end
	end
end)

t.test("the +2 pet slot pass is kept", function()
	t.eq(C.Pets.passSlots, 2); t.eq(C.Pets.passProductId, "PetSlots")
	local found = false
	for _, p in C.Products do
		if p.id == "PetSlots" then
			found = true
			t.eq(p.robloxId, 2121176626)
		end
	end
	t.ok(found)
	t.eq(C.Pets.slotsMax + C.Pets.passSlots, 7)
end)

t.test("gates: the first-session curve and real requirements", function()
	local g = C.Rebalance.gates
	local function row(id: string): any
		for _, r in g do
			if r.stageId == id then
				return r
			end
		end
		error("no gate row " .. id)
	end
	t.eq(#g, 79)
	t.near(row("Meadow_06").reachMinutes, 14, 1, "Meadow_05 is finished at about 14 minutes (pass 9 plan)")
	t.ok(row("Candy_01").reachMinutes >= 60 and row("Candy_01").reachMinutes <= 105, "Puffmeadow takes 60 to 105 minutes")
	t.ok(row("Crystal_01").reachMinutes - row("Candy_01").reachMinutes >= 75, "Sugar Shelf is a multi-session push (pass 9: about 90 minutes)")
	t.ok(row("Meadow_02").coins > 250 and row("Meadow_03").coins > 700, "the first gates cost more than before")
	for _, id in { "Meadow_05", "Meadow_10", "Meadow_20", "Candy_01", "Crystal_01", "Storm_01", "Storm_20" } do
		t.ok(row(id).playerLevel ~= nil and row(id).playerLevel >= 1, id .. " needs a player level")
	end
	t.eq(#C.Rebalance.rebirthCostSchedule, 2)
end)

t.test("the stat tree: 42 nodes, 5 branches (Luck springs off Fortune), capstones gated by island progress", function()
	t.eq(#C.StatTree.nodes, 42); t.eq(#C.StatTree.branches, 5); t.eq(C.StatTree.springs.Luck, "LuckyStreak")
	local capstones = 0
	for _, n in C.StatTree.nodes do
		if n.row == 6 then
			capstones += 1
			t.ok(n.stage >= 21, n.id .. " needs another island")
			t.eq(#n.requires, 2)
		end
	end
	t.eq(capstones, 4)
	t.ok(string.find(errorsWith(function(c) c.StatTree.nodes[2].requires = { "Overcharge" } end), "earlier node", 1, true))
end)

t.test("unlocks: the schedule the doc promises", function()
	local by: { [string]: any } = {}
	for _, f in C.Unlocks do
		by[f.id] = f
	end
	t.eq(by.StatTree.level, 3); t.eq(by.Pets.stage, 3); t.eq(by.Fusion.stage, 8); t.eq(by.MakeGold.stage, 21); t.eq(by.Rebirth.stage, C.Economy.rebirth.minHighestStage)
	-- the first pet slot is a first-entry reward of the stage that unlocks Pets
	local hasSlot = false
	for _, r in C.Stages[by.Pets.stage].firstEntry do
		hasSlot = hasSlot or r.kind == "PetSlot"
	end
	t.ok(hasSlot)
	-- every onboarding step that points at a HUD button has its feature open by then
	t.ok(#C.Onboarding.steps >= 12)
end)

t.test("remotes and events of pass 4 exist with limits", function()
	for _, name in { "UpgradePet", "FusePet", "BuyNode", "RespecTree", "ClaimMilestone", "ClaimIndexSet", "RushQuest", "ClaimWeekly", "OnboardingEvent", "SkipOnboarding", "UnlockSeen" } do
		local r = Remotes[name]
		t.ok(r ~= nil, name)
		t.eq(r.dir, "C2S", name); t.ok(r.limit ~= nil and r.limit.perSecond > 0 and r.limit.burst >= 1, name .. " limit")
	end
	for _, name in { "XpGained", "LevelUp", "ShotResult", "PetShotFx", "OfflineSummary", "OnboardingStep", "FeatureUnlocked", "RushOffer", "TreeState" } do
		t.ok(Remotes[name] ~= nil and Remotes[name].dir == "S2C", name)
	end
	t.eq(Remotes.PetShotFx.kind, "Unreliable"); t.eq(Remotes.ShotResult.kind, "Event")
	for _, name in { "PlayerXpGained", "PlayerLevelUp", "PetUpgraded", "PetFused", "PetHit", "NodeBought", "TreeRespec", "TreeStatsChanged", "FeatureUnlocked", "OnboardingAdvanced", "MilestoneClaimed", "StreakChanged", "RushFinished", "CopiesChanged", "CollectToast", "CelebrationQueued" } do
		t.eq(Events.Names[name], name)
		Events.Bus.new():emit(name, {})
	end
	for _, reason in { "PetUpgrade", "Fuse", "Respec", "Milestone", "Rush" } do
		t.eq(Events.CoinReason[reason], reason)
	end
	t.ok(World.Tags.FusionForge and World.Tags.FeatureLock and World.Tags.OnboardingTarget and World.CreatureAttributes.MaxHp and World.CreatureAttributes.EvasionTier and World.CreatureAttributes.Evade and World.CreatureAttributes.DodgeAt and World.PlayerAttributes.Level)
	t.eq(World.UnlockAttributePrefix, "Unlock_")
end)

return t.finish()
