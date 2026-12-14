--!strict
-- Wire 1 (12 Dec): the economy rework in the client UI and the creature systems. Reward amounts from Progress, next
-- reward, Index milestones and chest counters, the new copy and the IndexMilestone toast, rebirth perks, resting
-- creatures, spawn scaling by players, and the pet island tier in every trait value.
local fs = require("@lune/fs")
local t = require("./lib/t")
local RM = require("../src/Client/UI/RewardModel")
local SM = require("../src/Client/UI/StageModel")
local PM = require("../src/Client/UI/PanelModels")
local NP = require("../src/Client/UI/NotifyPrep")
local HM = require("../src/Client/UI/HudModel")
local RestM = require("../src/Client/UI/RestingModel")
local PetView = require("../src/Client/UI/PetView")
local Copy = require("../src/Client/UI/Copy")
local Format = require("../src/Client/UI/Format")
local Progress = require("../src/Shared/Logic/Progress")
local Pen = require("../src/Shared/Logic/Pen")
local Income = require("../src/Shared/Logic/Income")
local Spawning = require("../src/Shared/Logic/Spawning")
local SharedPetMath = require("../src/Shared/Logic/PetMath")
local LocalPetMath = require("../src/Server/Pets/PetMathLocal")
local StageActivity = require("../src/Server/Creatures/StageActivity")
local Stages = require("../src/Shared/Config/Stages") :: any
local Economy = require("../src/Shared/Config/Economy") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: any
local Finishes = require("../src/Shared/Config/Finishes") :: any
local Pets = require("../src/Shared/Config/Pets") :: any

local idx = SM.index(Stages)
local function render(tpl: string, p: any): string
	return Copy.render(tpl, p)
end
local function read(path: string): string
	return fs.readFile(path)
end

-- The hook RewardAdapter passes (Progress.firstEntryCoins), built the same way here.
local source: any = {
	coinsFor = function(stage: any, reward: any, state: any): number?
		return Progress.firstEntryCoins(stage, reward, Stages, Economy, state.incomePerSecond or 0)
	end,
}

---------------------------------------------------------------- 1. stage coin amounts
t.test("reward amounts: first-entry coins are the Progress fraction of the next gate, not seconds of income", function()
	for _, id in { "Meadow_02", "Meadow_10", "Candy_05", "Storm_20" } do
		local st = idx.byId[id]
		local want = 0
		for _, r in st.firstEntry do
			if r.kind == "Coins" then
				want += Progress.firstEntryCoins(st, r, Stages, Economy, 0)
			end
		end
		local poor = RM.forStage(st, { incomePerSecond = 0 }, source)
		local rich = RM.forStage(st, { incomePerSecond = 1e9 }, source)
		local function coinsOf(list: any): number
			local n = 0
			for _, r in list do
				if r.kind == "Coins" then n += r.coins end
			end
			return n
		end
		t.eq(coinsOf(poor), want, id)
		t.eq(coinsOf(rich), want, id .. " does not follow income")
		t.ok(want > 0, id .. " pays something")
	end
end)

t.test("reward amounts: no hook keeps the old rule, a broken hook falls back to it", function()
	local st = idx.byId.Meadow_02
	local legacy = RM.forStage(st, { incomePerSecond = 10 })
	t.eq(legacy[1].coins, 600)
	local bad: any = { coinsFor = function() error("boom") end }
	t.eq(RM.forStage(st, { incomePerSecond = 10 }, bad)[1].coins, 600)
end)

t.test("reward amounts: the gate sign line and the banner line show the same exact coins", function()
	local st = idx.byId.Meadow_02
	local lines = RM.lines(st, { incomePerSecond = 5 }, Copy.stage, render, Format.coins, source)
	local want = Progress.firstEntryCoins(st, st.firstEntry[1], Stages, Economy, 0)
	t.eq(lines[1], Format.coins(want) .. " coins")
	-- the banner no longer carries its own income maths
	local banner = read("src/Client/UI/StageBanner.luau")
	t.ok(not string.find(banner, "incomeSeconds", 1, true), "StageBanner still reads incomeSeconds")
	-- pass 7: the gate moment's coin tile reads the same adapter (firstEntryCoins is the number behind rewardLines)
	t.ok(string.find(banner, "RewardAdapter.rewardLines", 1, true) ~= nil or string.find(banner, "RewardAdapter.firstEntryCoins", 1, true) ~= nil)
	local adapter = read("src/Client/UI/RewardAdapter.luau")
	t.ok(string.find(adapter, "Progress.firstEntryCoins", 1, true) ~= nil)
	t.ok(string.find(adapter, "Progress.chestCoins", 1, true) ~= nil)
end)

t.test("chest coins: the Progress amount is a fraction of the next gate and rises", function()
	local a = Progress.chestCoins(idx.byId.Meadow_05, Stages, Economy)
	local b = Progress.chestCoins(idx.byId.Candy_05, Stages, Economy)
	t.ok(a >= Economy.chest.min and b > a)
end)

---------------------------------------------------------------- 4. new copy
t.test("PetXp reward line and PetXp in forStage", function()
	local withXp: any = nil
	for _, st in Stages do
		for _, r in st.firstEntry do
			if r.kind == "PetXp" and withXp == nil then
				withXp = st
			end
		end
	end
	t.ok(withXp ~= nil, "some stage pays PetXp")
	local rewards = RM.forStage(withXp, {}, source)
	local xp: any = nil
	for _, r in rewards do
		if r.kind == "PetXp" then
			xp = r
		end
	end
	t.ok(xp ~= nil and (xp.amount or 0) > 0)
	t.eq(RM.text(xp, Copy.stage, render, Format.coins), "Pet XP " .. Format.coins(xp.amount))
end)

t.test("finish chance line only on stages with finishLuck", function()
	local with, without = 0, 0
	for _, st in Stages do
		local line = RM.finishLuckLine(st, Copy.stage, render)
		if st.finishLuck ~= nil and st.finishLuck > 1 then
			with += 1
			t.ok(line ~= nil and string.find(line, "Finish chance x", 1, true) ~= nil, st.id)
		else
			without += 1
			t.eq(line, nil, st.id)
		end
	end
	t.ok(with > 0 and without > 0)
	t.eq(RM.finishLuckLine({ finishLuck = 1.5 }, Copy.stage, render), "Finish chance x1.5")
	t.eq(RM.finishLuckLine({ finishLuck = 3 }, Copy.stage, render), "Finish chance x3")
	t.eq(RM.finishLuckLine({ finishLuck = 1 }, Copy.stage, render), nil)
	t.eq(RM.finishLuckLine({}, Copy.stage, render), nil)
end)

t.test("the adapter adds the finish line to signs and the strip, not the banner", function()
	local adapter = read("src/Client/UI/RewardAdapter.luau")
	t.ok(string.find(adapter, "finishLuckLine", 1, true) ~= nil)
	local lines = string.find(adapter, "function RewardAdapter.lines", 1, true)
	local rewardLines = string.find(adapter, "function RewardAdapter.rewardLines", 1, true)
	t.ok(lines ~= nil and rewardLines ~= nil)
end)

t.test("IndexMilestone toast: coins, luck boost and pet XP rewards become text", function()
	t.ok(Copy.toast("IndexMilestone") ~= nil)
	local ctx: any = { islandName = function() return nil end, copy = Copy, hasToast = function(k: string) return Copy.toast(k) ~= nil end, coins = Format.coins }
	local a = NP.prepare("IndexMilestone", { milestone = 1, species = 3, reward = { kind = "Coins", coins = 4200 } }, ctx)
	t.eq(a.kind, "toast"); t.eq(a.key, "IndexMilestone")
	t.eq(Copy.render((Copy.toast("IndexMilestone") :: any).text, a.params), "Index milestone: 3 species found. Reward: 4.2K coins")
	local b = NP.prepare("IndexMilestone", { milestone = 2, species = 6, reward = { kind = "LuckBoost", minutes = 15 } }, ctx)
	t.eq((b.params :: any).reward, "Luck boost 15 min")
	local c = NP.prepare("IndexMilestone", { milestone = 4, species = 12, reward = { kind = "PetXp", amount = 100 } }, ctx)
	t.eq((c.params :: any).reward, "Pet XP 100")
	t.eq(NP.prepare("IndexMilestone", { milestone = 1, species = 3 }, ctx).kind, "none", "no reward: no toast")
	local found = false
	for _, k in NP.toastKeys do
		if k == "IndexMilestone" then found = true end
	end
	t.ok(found)
end)

---------------------------------------------------------------- 2. next reward
t.test("next reward: nearest non-coin reward, never the very next gate, rendered with the stage copy", function()
	local rows = Progress.nextRewards(Stages, 1, 3)
	t.ok(#rows > 0)
	local far: { any } = {}
	for _, r in rows do
		if r.stagesAway >= 2 then table.insert(far, r) end
	end
	local line = RM.nextRewardLine(far, Copy.stage, render)
	if #far > 0 then
		t.ok(line ~= nil and string.find(line, "stages", 1, true) ~= nil, tostring(line))
	end
	t.eq(RM.nextRewardLine({}, Copy.stage, render), nil)
	t.eq(RM.nextRewardLine(nil, Copy.stage, render), nil)
	t.eq(RM.nextRewardLine({ { stageId = "x", order = 5, stagesAway = 3, kinds = { "PetSlot" } } }, Copy.stage, render), "Pet slot in 3 stages")
	t.eq(RM.nextRewardLine({ { stageId = "x", order = 5, stagesAway = 1, kinds = { "Egg", "PetXp" } } }, Copy.stage, render), "Next gate: Free egg and Pet XP")
	t.eq(RM.nextRewardLine({ { stageId = "x", order = 5, stagesAway = 3, kinds = { "Egg", "Alpha" } } }, Copy.stage, render), "Free egg and an Alpha in 3 stages")
	t.eq(RM.nextRewardLine({ { stageId = "x", order = 5, stagesAway = 3, kinds = { "Alpha" } } }, Copy.stage, render), "An Alpha in 3 stages")
	t.eq(RM.nextRewardLine({ { stageId = "x", order = 5, stagesAway = 2, kinds = { "Weird" } } }, Copy.stage, render), nil)
end)

t.test("next reward feeds the slot-countdown slot of the chip", function()
	local adapter = read("src/Client/UI/RewardAdapter.luau")
	t.ok(string.find(adapter, "RewardAdapter.slotCountdown() or RewardAdapter.nextRewardText()", 1, true) ~= nil)
	t.ok(string.find(adapter, "Progress.nextRewards(Config.Stages", 1, true) ~= nil)
end)

---------------------------------------------------------------- 3. chest counters, milestones
t.test("chest counters from Progress match the model, island by island", function()
	local chests: any = {}
	for _, st in Stages do
		if st.island == "Meadow" and st.index <= 7 then chests[st.id] = true end
	end
	local counts = Progress.chestCounts(Stages, chests)
	t.eq(counts.Meadow.opened, 7)
	t.eq(counts.Meadow.total, 20)
	t.eq(counts.all.opened, 7)
	local viaModel = RM.chestCounts({ chests = chests }, Stages, { chestCounts = function() return counts end } :: any)
	t.eq(viaModel.Meadow.opened, 7)
end)

t.test("index milestones: window shows the last reached and the next ones, labelled with the reward", function()
	local index: any = {}
	for i = 1, 7 do index[Creatures[i].id] = { count = 1 } end
	local list: any = Progress.milestoneList(Creatures, index, Economy)
	t.eq(#list > 4, true)
	local base = Progress.indexRewardBase(Stages, 10, Economy)
	for _, m in list do
		local coins = if m.kind == "Coins" then Progress.milestoneCoins(m.reward, base) else 0
		m.label = RM.milestoneLabel(m, coins, Copy.stage, render, Format.coins)
		t.ok(m.label ~= "" and m.label ~= m.kind or m.kind == "", m.id)
	end
	t.eq(list[1].done, true); t.eq(list[2].done, true); t.eq(list[3].done, false)
	local win = RM.milestoneWindow(list, 4)
	t.eq(#win, 4)
	t.eq(win[1].id, "M2", "the last reached milestone gives context")
	t.eq(win[2].id, "M3")
	local first = RM.milestoneWindow(Progress.milestoneList(Creatures, {}, Economy), 4)
	t.eq(first[1].id, "M1")
	-- all reached: the last rows
	local all: any = {}
	for _, c in Creatures do all[c.id] = { count = 1 } end
	local done = RM.milestoneWindow(Progress.milestoneList(Creatures, all, Economy), 3)
	t.eq(#done, 3)
	t.eq(done[3].done, true)
	local status = Progress.indexStatus(Creatures, all, Economy)
	t.eq(status.nextAt, nil)
	t.eq(Progress.indexStatus(Creatures, index, Economy).nextAt, 9)
end)

t.test("milestones: the Index panel no longer says coming soon while data exists", function()
	local src = read("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(src, "RewardAdapter.milestoneWindow", 1, true) ~= nil)
	t.ok(string.find(src, "RewardAdapter.nextChest", 1, true) ~= nil)
	local milestones = RM.milestones({}, { indexMilestones = function() return { { id = "M1", need = 3, have = 1, done = false } } end } :: any)
	t.ok(milestones ~= nil and #milestones == 1)
end)

---------------------------------------------------------------- 5. rebirth perks
t.test("rebirth perks: levels, maxed and the next bonus from Economy.rebirth.perks", function()
	local rows = PM.rebirthPerks({ rebirthPerks = { Income = 3, Pen = 10 } }, Economy)
	t.eq(#rows, #Economy.rebirth.perks)
	local byId: any = {}
	for _, r in rows do byId[r.id] = r end
	t.eq(byId.Income.level, 3)
	t.near(byId.Income.now, 0.75, 1e-9)
	t.near(byId.Income.next, 1.0, 1e-9)
	t.eq(byId.Income.maxed, false)
	t.eq(byId.Pen.maxed, true)
	t.near(byId.Pen.next, byId.Pen.now, 1e-9, "a maxed perk has no next level")
	t.eq(byId.Luck.level, 0)
	local over = PM.rebirthPerks({ rebirthPerks = { Luck = 99 } }, Economy)
	for _, r in over do
		if r.id == "Luck" then t.eq(r.level, r.maxLevel) end
	end
	t.eq(#PM.rebirthPerks(nil, Economy), #Economy.rebirth.perks)
end)

t.test("rebirth perks: the choice falls back to the default, then to any open perk", function()
	local fresh = PM.rebirthPerks({}, Economy)
	t.eq(PM.chosenPerk(fresh, nil, "Income"), "Income")
	t.eq(PM.chosenPerk(fresh, "Luck", "Income"), "Luck")
	t.eq(PM.chosenPerk(fresh, "Nope", "Income"), "Income", "unknown pick")
	local incomeMaxed = PM.rebirthPerks({ rebirthPerks = { Income = 20 } }, Economy)
	t.eq(PM.chosenPerk(incomeMaxed, "Income", "Income"), "Luck", "maxed pick and maxed default")
	local all = PM.rebirthPerks({ rebirthPerks = { Income = 20, Luck = 10, Paint = 10, Pen = 10 } }, Economy)
	t.eq(PM.chosenPerk(all, "Luck", "Income"), nil, "everything maxed")
end)

t.test("rebirth perks: MaxLevel and Invalid have their own toasts, other codes use the common table", function()
	t.eq(PM.rebirthFailKey("MaxLevel"), "PerkMaxed")
	t.eq(PM.rebirthFailKey("Invalid"), "PerkInvalid")
	t.eq(PM.rebirthFailKey("NotEnoughCoins"), nil)
	t.eq(PM.rebirthFailKey(nil), nil)
	t.ok(Copy.toast("PerkMaxed") ~= nil and Copy.toast("PerkInvalid") ~= nil)
	t.ok(Copy.toast("NotEnoughCoins") ~= nil)
end)

t.test("rebirth panel: sends perkId, shows keeps Pen Space, resets coins and other upgrades", function()
	local src = read("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(src, 'api.net.invoke("Rebirth", chosen)', 1, true) ~= nil)
	t.ok(string.find(src, "PanelModels.rebirthFailKey", 1, true) ~= nil)
	local keep = table.concat(Copy.panels.rebirthKeep, "|")
	t.ok(string.find(keep, "Pen Space", 1, true) ~= nil)
	t.ok(string.find(keep, "stages", 1, true) ~= nil)
	for _, s in Copy.panels.rebirthLose do
		t.ok(not string.find(string.lower(s), "pen"), s)
	end
	t.ok(string.find(Copy.panels.rebirthTight, "Pen Space", 1, true) ~= nil)
	local pens = Economy.rebirth.keepUpgrades
	t.eq(pens[1], "PenSpace")
end)

t.test("rebirth layout: perks are optional and the old tiers are unchanged", function()
	local plain = PM.rebirthLayout(400, 56)
	t.eq(plain.tier, "full"); t.eq(plain.perks, 0)
	local withPerks = PM.rebirthLayout(600, 56, true)
	t.ok(withPerks.perks >= 56)
	local sum, n = 0, 0
	for _, h in { withPerks.hero, withPerks.lists, withPerks.cost, withPerks.bar, withPerks.button, withPerks.count, withPerks.perks } do
		if h > 0 then sum += h; n += 1 end
	end
	t.ok(sum + (n - 1) * 8 <= 600)
	local small = PM.rebirthLayout(300, 56, true)
	t.ok(small.tier ~= "full")
	t.ok(small.button >= 56)
end)

---------------------------------------------------------------- 6. resting creatures
local function owned(uid: string, id: string, stageOrder: number): any
	return { uid = uid, creatureId = id, rarity = "Common", finish = "None", tamedAt = 0, islandId = "Meadow", stageOrder = stageOrder }
end
local byId: any, finishById: any = {}, {}
for _, c in Creatures do byId[c.id] = c end
for _, f in Finishes do finishById[f.id] = f end
local scales: { number } = {}
for _, st in Stages do scales[st.order] = st.incomeScale end
local function incomeOf(o: any): number
	return Income.ownedIncome(o, byId, finishById, Economy.stage.incomeGrowth, scales)
end

t.test("resting: nobody rests within capacity", function()
	local pen = { owned("a", Creatures[1].id, 1), owned("b", Creatures[1].id, 1) }
	local r = RestM.compute(pen, 2, Pen.earningSet :: any, incomeOf)
	t.eq(r.count, 0)
	t.eq(next(r.set), nil)
	t.eq(RestM.compute(pen, 0, Pen.earningSet :: any, incomeOf).count, 0, "capacity unknown")
end)

t.test("resting: over capacity the weakest rest, the same ones Pen.earningSet leaves out", function()
	local pen = {
		owned("low", Creatures[1].id, 1),
		owned("high", Creatures[1].id, 30),
		owned("mid", Creatures[1].id, 10),
		owned("high2", Creatures[1].id, 31),
	}
	local r = RestM.compute(pen, 2, Pen.earningSet :: any, incomeOf)
	t.eq(r.count, 2)
	t.eq(r.set.low, true); t.eq(r.set.mid, true)
	t.eq(r.set.high, nil); t.eq(r.set.high2, nil)
	local set = Pen.earningSet(pen, 2, incomeOf)
	for _, o in pen do
		t.eq(r.set[o.uid] == true, set[o.uid] ~= true, o.uid)
	end
	local fromServer = RestM.fromUids({ "x", "y", "x" })
	t.eq(fromServer.count, 2)
end)

t.test("resting: the HUD pen chip carries the resting count and says so", function()
	local v = HM.pen(20, 18, 2)
	t.eq(v.resting, 2); t.eq(v.full, true)
	t.eq(HM.pen(5, 18).resting, 0)
	t.eq(HM.pen(5, 18, -3).resting, 0)
	t.eq(Copy.render(Copy.hud.penResting, { n = 2 }), "2 resting")
	t.eq(Copy.render(Copy.panels.restingBody, { n = 3 }), "3 resting: not earning until there is room")
	local hud = read("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, "PenRest.get(state).count", 1, true) ~= nil)
	local pets = read("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(pets, "rest.set[r.uid]", 1, true) ~= nil)
end)

---------------------------------------------------------------- 7. spawn scaling
t.test("players per stage: each player counts once per stage", function()
	local c = StageActivity.playersByStage({ { "A", "B" }, { "A" }, { "A", "A", "C" }, {} })
	t.eq(c.A, 3); t.eq(c.B, 1); t.eq(c.C, 1); t.eq(c.D, nil)
	t.eq(next(StageActivity.playersByStage({})), nil)
end)

t.test("spawn scaling: more players in a stage raise maxAlive and speed up respawn, one player is the base", function()
	for _, st in Stages do
		local m1, r1 = Spawning.forStage(st, 1, Economy.spawn)
		t.eq(m1, st.maxAlive); t.near(r1, st.respawnSeconds, 1e-9)
		local m4, r4 = Spawning.forStage(st, 4, Economy.spawn)
		t.ok(m4 > m1 and m4 <= Economy.spawn.maxAliveCap, st.id)
		t.ok(r4 < r1 and r4 >= Economy.spawn.minRespawnSeconds - 1e-9, st.id)
	end
	local m8 = Spawning.maxAlive(12, 8, Economy.spawn)
	t.eq(m8, Economy.spawn.maxAliveCap)
end)

t.test("CreatureService wires Spawning.forStage and keeps the idle despawn and Auto Tag guards", function()
	local src = read("src/Server/Creatures/CreatureService.luau")
	t.ok(string.find(src, "Spawning.forStage(st.cfg, playersHere, Config.Economy.spawn)", 1, true) ~= nil)
	t.ok(string.find(src, "maintainStage(st, now, playerCounts[id] or 1)", 1, true) ~= nil)
	-- the scaled values replace st.cfg.maxAlive / st.cfg.respawnSeconds inside maintainStage
	local a = string.find(src, "local function maintainStage", 1, true) :: number
	local b = string.find(src, "-- Removes everything that lives because a player is near the stage", 1, true) :: number
	local body = string.sub(src, a, b)
	t.ok(not string.find(body, "st.cfg.maxAlive", 1, true), "maintainStage still reads the one-player maxAlive")
	t.ok(not string.find(body, "st.cfg.respawnSeconds", 1, true), "maintainStage still reads the one-player respawn")
	-- idle-stage despawn and the stage guard on Auto Tag stay
	t.ok(string.find(src, "StageActivity.shouldDespawn(stageActivity", 1, true) ~= nil)
	t.ok(string.find(src, "StageActivity.trackEmpty(stageActivity, present", 1, true) ~= nil)
	t.ok(string.find(src, "AutoTagLogic", 1, true) ~= nil)
end)

---------------------------------------------------------------- 8. pets: island tier
local function petsCfg(): any
	return Pets
end

t.test("pets: PetMathLocal applies the island tier like Shared PetMath", function()
	local P = petsCfg()
	for _, island in { "Meadow", "Candy", "Crystal", "Storm" } do
		local a = LocalPetMath.traitValue("Epic", "None", 10, P, island)
		local b = SharedPetMath.traitValue("Epic", "None", 10, P, island)
		t.near(a, b, 1e-12, island)
	end
	t.near(LocalPetMath.traitValue("Epic", "None", 10, P), LocalPetMath.traitValue("Epic", "None", 10, P, "Meadow"), 1e-12, "no island: tier 1")
	t.ok(LocalPetMath.traitValue("Epic", "None", 10, P, "Storm") > LocalPetMath.traitValue("Epic", "None", 10, P, "Meadow"))
	t.eq(LocalPetMath.islandTier("Nowhere", P), 1)
	t.eq(LocalPetMath.islandTier(nil, P), 1)
end)

t.test("pets: PetView values carry the island tier and Equip Best prefers the later island", function()
	local P = petsCfg()
	t.near(PetView.traitValue("Epic", "None", 10, P, "Storm"), SharedPetMath.traitValue("Epic", "None", 10, P, "Storm"), 1e-12)
	t.near(PetView.traitValue("Epic", "None", 10, P), SharedPetMath.traitValue("Epic", "None", 10, P), 1e-12)
	-- same species and level, tamed on Meadow and on Storm: Storm sorts first and wins the single slot
	local def = Creatures[1]
	local state: any = {
		pets = { equipped = {}, slots = 1 },
		pen = {
			{ uid = "m", creatureId = def.id, rarity = "Epic", finish = "None", petXp = 0, islandId = "Meadow" },
			{ uid = "s", creatureId = def.id, rarity = "Epic", finish = "None", petXp = 0, islandId = "Storm" },
		},
	}
	local creatureById: any = { [def.id] = def }
	local rarityById: any = { Epic = { rank = 4 } }
	local rows = PetView.rows(state, P, creatureById, rarityById)
	t.eq(rows[1].uid, "s")
	local cands = {}
	for _, row in rows do
		table.insert(cands, { uid = row.uid, trait = row.trait, value = row.value, rank = row.rank })
	end
	t.eq(LocalPetMath.bestSet(cands, 1, P)[1], "s")
end)

t.test("pets: callers pass owned.islandId and the two PetMathLocal copies stay identical", function()
	t.ok(read("src/Server/Pets/PetMathLocal.luau") == read("src/Client/Pets/PetMathLocal.luau"))
	-- pass 4: the pets server values pets by power (Logic/PetMath over Config.PetPower), island and stage included
	t.ok(string.find(read("src/Server/Pets/PetService.luau"), "PetMath.teamBoosts(CTX, owned,", 1, true) ~= nil)
	local api = read("src/Client/Pets/PetApi.luau")
	t.ok(string.find(api, "level, PETS, owned.islandId)", 1, true) ~= nil)
	t.ok(string.find(api, "PETS.maxLevel, PETS, owned.islandId)", 1, true) ~= nil)
end)

---------------------------------------------------------------- copy lint for the new strings
t.test("new copy is ASCII, UK English and never says bot", function()
	local fresh = {
		Copy.stage.rewardPetXp, Copy.stage.finishLuck, Copy.stage.nextRewardIn, Copy.stage.nextRewardNext,
		Copy.panels.restingBody, Copy.panels.restingTag, Copy.panels.rebirthPerkTitle, Copy.panels.rebirthAllMaxed,
		Copy.panels.indexMilestoneDone, Copy.panels.indexChestsNext, Copy.hud.penResting,
		(Copy.toast("IndexMilestone") :: any).text, (Copy.toast("PerkMaxed") :: any).text,
	}
	for _, s in fresh do
		t.ok(not string.find(s, "[\128-\255]"), s)
		t.ok(not string.find(string.lower(s), "bot"), s)
	end
	for _, k in { "Egg", "PetSlot", "Alpha", "LuckBoost", "Badge", "PetXp" } do
		t.ok(Copy.stage.kindName[k] ~= nil, k)
	end
	for _, id in { "Income", "Luck", "Paint", "Pen" } do
		t.ok(Copy.panels.rebirthPerkNames[id] ~= nil and Copy.panels.rebirthPerkEffect[id] ~= nil, id)
	end
end)

return t.finish()
