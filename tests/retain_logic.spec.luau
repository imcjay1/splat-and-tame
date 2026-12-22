--!strict
local t = require("./lib/t")
local R = require("../src/Shared/Logic/Retention4")
local Retention = require("../src/Shared/Config/Retention")
local Unlocks = require("../src/Shared/Config/Unlocks")
local Progression = require("../src/Shared/Config/Progression")

t.test("milestones: parse only real ids", function()
	local track, need, reward = R.parseMilestone(Retention, "tames:100")
	t.eq(track, "tames")
	t.eq(need, 100)
	t.eq((reward :: any).xp, Retention.milestones.tameReward.xp)
	t.eq(R.parseMilestone(Retention, "tames:101"), nil)
	t.eq(R.parseMilestone(Retention, "coins:10"), nil)
	t.eq(R.parseMilestone(Retention, 5), nil)
	t.eq(R.parseMilestone(Retention, "stars:1"), "stars")
end)

t.test("milestones: ready, claimed and fronts", function()
	local list = R.milestones(Retention, { tames = 60, species = 5, shinies = 0, stars = 0 }, { ["tames:10"] = true })
	local byId = {}
	for _, m in list do
		byId[m.id] = m
	end
	t.eq(byId["tames:10"].ready, false)
	t.eq(byId["tames:10"].claimed, true)
	t.eq(byId["tames:50"].ready, true)
	t.eq(byId["tames:100"].ready, false)
	t.eq(byId["species:5"].ready, true)
	t.eq(R.readyMilestones(list), 2)
	local fronts = R.milestoneFronts(list)
	t.eq(#fronts, 4)
	t.eq(fronts[1].id, "tames:50")
	t.eq(fronts[3].id, "shinies:1")
end)

t.test("milestones: counts from a profile", function()
	local c = R.milestoneCounts({
		stats = { tames = 12 },
		index = { A = { count = 2 }, B = { count = 0 }, C = { count = 1 } },
		pen = { { finish = "WetPaint", star = 2 }, { finish = "None", star = 1 }, { finish = "Prism", star = 0 } },
	}, { WetPaint = true, Prism = true })
	t.eq(c.tames, 12)
	t.eq(c.species, 2)
	t.eq(c.shinies, 2)
	t.eq(c.stars, 3)
end)

local creatures = {
	{ id = "A", rarity = "Common", island = "Meadow" }, { id = "B", rarity = "Rare", island = "Meadow" },
	{ id = "C", rarity = "Epic", island = "Meadow" }, { id = "D", rarity = "Legendary", island = "Meadow" },
	{ id = "M", rarity = "Mythic", island = "Meadow" }, { id = "X", rarity = "Common", island = "Candy" },
}

t.test("index sets: steps by share found, Shiny and Gold sets, claims", function()
	local index = { A = { count = 1, finishes = { WetPaint = true } }, B = { count = 3, finishes = { WetPaint = true, Prism = true } } }
	local steps = R.indexSetSteps(Retention, creatures, "Meadow", index, { ["Meadow:25"] = true }, "WetPaint", "Prism")
	local by = {}
	for _, s in steps do
		by[s.step] = s
	end
	t.eq(by["25"].claimed, true)
	t.eq(by["25"].ready, false)
	t.eq(by["50"].ready, true) -- 2 of 4 (Mythic does not count)
	t.eq(by["75"].ready, false)
	t.eq(by["75"].need, 3)
	t.eq(by.Shiny.ready, false)
	t.eq(by.Shiny.have, 2)
	t.eq(by["100"], nil)
	t.eq(#R.indexSetSteps(Retention, creatures, "Storm", index, {}, "WetPaint", "Prism"), 0)
end)

t.test("index sets: standing bonus", function()
	local b = R.indexSetBonus(Retention, { ["Meadow:25"] = true, ["Meadow:50"] = true, ["Candy:Shiny"] = true, ["Meadow:Gold"] = true, Meadow = true })
	t.near(b.coins, 0.06, 1e-9)
	t.near(b.luck, 0.10, 1e-9)
	t.near(b.paintDamage, 0.25, 1e-9)
end)

t.test("weekly: Monday weeks, reset, progress and chest", function()
	-- Monday 14 Dec 2026 00:00 UTC = 1797206400; Sunday 13 Dec 23:59 is the week before
	local monday = 1797206400
	t.eq(R.weekOf(monday), R.weekOf(monday - 60) + 1)
	t.eq(R.weekOf(monday + 6 * 86400 + 86399), R.weekOf(monday))
	t.eq(R.nextWeekAt(monday + 100), monday + 7 * 86400)
	local s, reset = R.weeklyNormalise({ week = R.weekOf(monday) - 1, progress = { WeekTames = 5 }, claimed = {} }, monday)
	t.eq(reset, true)
	t.eq(s.progress.WeekTames, nil)
	local reached = R.weeklyAdd(Retention, s, "Tame", 299)
	t.eq(#reached, 0)
	reached = R.weeklyAdd(Retention, s, "Tame", 5)
	t.eq(reached[1], "WeekTames")
	t.eq(s.progress.WeekTames, 300)
	t.eq(#R.weeklyAdd(Retention, s, "Tame", 5), 0)
	local rows = R.weeklyRows(Retention, s)
	t.eq(#rows, 5)
	t.eq(rows[1].ready, true)
	t.eq(R.weeklyChestReady(Retention, s), false)
	for _, o in Retention.weekly.objectives do
		s.claimed[o.id] = true
	end
	t.eq(R.weeklyChestReady(Retention, s), true)
	s.claimed.Chest = true
	t.eq(R.weeklyChestReady(Retention, s), false)
end)

t.test("rush: pick rotates, targets, step machine", function()
	t.eq(R.rushPick(Retention, 0).id, Retention.rush.pool[1].id)
	t.eq(R.rushPick(Retention, #Retention.rush.pool).id, Retention.rush.pool[1].id)
	t.eq(R.rushTarget(R.rushDef(Retention, "RushTame"), 1e6), 12)
	t.eq(R.rushTarget(R.rushDef(Retention, "RushCoins"), 1000), 250)
	local st = { def = "", target = 0, progress = 0, endsAt = 0, nextAt = 100, accepted = false }
	t.eq(R.rushStep(st, 99, true), nil)
	t.eq(R.rushStep(st, 100, false), nil)
	t.eq(R.rushStep(st, 100, true), "offer")
	st.def, st.endsAt, st.target = "RushTame", 145, 12
	t.eq(R.rushStep(st, 140, true), nil)
	t.eq(R.rushStep(st, 146, true), "expireOffer")
	st.accepted, st.endsAt = true, 400
	t.eq(R.rushStep(st, 401, true), "fail")
	st.progress = 12
	t.eq(R.rushStep(st, 401, true), nil) -- done waits for the claim
end)

t.test("rush: only pen income and flock tame coins count toward a coin rush", function()
	t.eq(R.RUSH_COUNTED_REASONS.PenIncome, true)
	t.eq(R.RUSH_COUNTED_REASONS.Flock, true)
	for _, r in { "Chest", "StageReward", "Release", "Quest", "Milestone", "Rush", "Offline", "DailyGift", "Purchase" } do
		t.eq(R.RUSH_COUNTED_REASONS[r], nil, r)
	end
end)

t.test("gating: announced only after the unlock moment or under the baseline", function()
	local d = { highestStage = 1, level = 1, stats = { tames = 5 }, unlockSeen = {}, unlockBaseline = { stage = 0, level = 0, tames = 0 } }
	t.eq(R.announced(Unlocks, "DailyGift", d), false) -- locked
	d.highestStage = 4
	t.eq(R.announced(Unlocks, "DailyGift", d), false) -- open, card not seen yet
	d.unlockSeen.DailyGift = true
	t.eq(R.announced(Unlocks, "DailyGift", d), true)
	local old = { highestStage = 6, level = 4, stats = { tames = 40 }, unlockSeen = {}, unlockBaseline = { stage = 6, level = 4, tames = 40 } }
	t.eq(R.announced(Unlocks, "Quests", old), true) -- open before pass 4
	t.eq(R.announced(Unlocks, "NotAFeature", old), true)
	t.eq(R.announced(Unlocks, "Quests", nil), false)
end)

t.test("gating: next unlock and newly open", function()
	local n = R.nextUnlock(Unlocks, 1, 1, 0) :: any
	t.eq(n.featureId, "StandFireRate")
	t.eq(n.kind, "Tames")
	n = R.nextUnlock(Unlocks, 2, 2, 5) :: any
	t.eq(n.featureId, "Index", "first10: the Index comes with the second gate")
	t.eq(n.kind, "Stage")
	n = R.nextUnlock(Unlocks, 7, 5, 50) :: any
	t.eq(n.featureId, "Fusion")
	t.eq(n.value, 8)
	t.eq(R.nextUnlock(Unlocks, 80, 100, 1e6), nil)
	local opened = R.newlyOpen(Unlocks, { stage = 1, level = 1, tames = 0 }, { stage = 2, level = 1, tames = 1 }, {}, nil)
	t.eq(table.concat(opened, ","), "StandFireRate,StandPaint,OfflineEarnings,Quests")
	opened = R.newlyOpen(Unlocks, { stage = 1, level = 1, tames = 0 }, { stage = 2, level = 1, tames = 1 }, { Quests = true }, { stage = 1, level = 1, tames = 5 })
	t.eq(table.concat(opened, ","), "StandPaint,OfflineEarnings")
end)

t.test("goal chip: first claim order", function()
	t.eq(R.firstClaim({ offline = true, milestones = 2 }), "Offline")
	local k, n = R.firstClaim({ milestones = 2, sets = 1 })
	t.eq(k, "Milestone")
	t.eq(n, 2)
	t.eq(R.firstClaim({ sets = 1 }), "IndexSet")
	t.eq(R.firstClaim({}), nil)
end)

t.test("level moments: big and pod every 5th, luck every 10th", function()
	local m = R.levelMoment(Progression, 4)
	t.eq(m.big, false)
	m = R.levelMoment(Progression, 5)
	t.eq(m.big, true)
	t.eq(m.pod, true)
	t.eq(m.luckMinutes, 0)
	t.eq(R.levelMoment(Progression, 10).luckMinutes, 15)
end)

t.test("offline card and streak", function()
	local c = R.offlineCard(3600, 7200, false)
	t.near(c.used, 0.5, 1e-9)
	t.eq(c.capHours, 2)
	t.eq(R.offlineCard(9000, 7200, true).used, 1)
	local coins, hours = R.streakBonus(Retention, 8)
	t.near(coins, 0.10, 1e-9)
	t.eq(hours, 2)
	t.eq(R.streakBonus(Retention, 2), 0)
	t.eq(R.nextStreak(Retention, 0, 0, 0, 100), 1)
	t.eq(R.nextStreak(Retention, 4, 99, 0, 100), 5)
	t.eq(R.nextStreak(Retention, 4, 100, 0, 100), 4)
	local s, g, used = R.nextStreak(Retention, 4, 98, 0, 100)
	t.eq(s, 5)
	t.eq(g, 100)
	t.eq(used, true)
	s, g, used = R.nextStreak(Retention, 4, 98, 96, 100) -- grace used 4 days ago: lost
	t.eq(s, 1)
	t.eq(used, false)
	t.eq(R.nextStreak(Retention, 9, 95, 0, 100), 1)
end)

return t.finish()
