--!strict
-- Pass 9, long-term goals and social: the achievement list and its rules, titles, the hub boards' pure rules, the
-- Achievements panel's card layout, and the additive PlayerData fields (an old save gains them with no version bump).
local t = require("./lib/t")
local A = require("../src/Shared/Config/Achievements")
local Badges = require("../src/Shared/Config/Badges")
local Rarities = require("../src/Shared/Config/Rarities")
local Schema = require("../src/Shared/Config/Schema")
local L = require("../src/Shared/Logic/Achievements")
local Retention4 = require("../src/Shared/Logic/Retention4")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes")
local Analytics = require("../src/Shared/Contracts/Analytics")
local World = require("../src/Shared/Contracts/World")
local Board = require("../src/Server/Social/HubBoardLogic")
local Model = require("../src/Client/Social/AchievementsModel")
local Copy = require("../src/Client/Social/SocialCopy")
local Icons7 = require("../src/Shared/Ui/Icons7")

local byId: { [string]: any } = {}
for _, def in A.list do
	byId[def.id] = def
end
local titleById: { [string]: any } = {}
for _, title in A.titles do
	titleById[title.id] = title
end

local function validate(a: any): { string }
	local errors: { string } = {}
	Schema.validateAchievements(a, Badges :: any, Rarities :: any, function(fmt: string, ...: any)
		table.insert(errors, string.format(fmt, ...))
	end)
	return errors
end

local function copyOf(a: any): any
	local out = table.clone(a)
	out.list = {}
	for i, def in a.list do
		out.list[i] = table.clone(def)
	end
	return out
end

t.test("the shipped achievements are valid: 40 to 60, three tiers, eight categories", function()
	local errors = validate(A)
	t.eq(#errors, 0, table.concat(errors, "; "))
	t.ok(#A.list >= 40 and #A.list <= 60, "count " .. #A.list)
	local tiers, cats = {}, {}
	for _, def in A.list do
		tiers[def.tier] = (tiers[def.tier] or 0) + 1
		cats[def.category] = (cats[def.category] or 0) + 1
	end
	for _, tier in { "Bronze", "Silver", "Gold" } do
		t.ok((tiers[tier] or 0) >= 8, tier .. " has " .. tostring(tiers[tier]))
	end
	for _, cat in { "Catching", "Collection", "Pets", "Fusion", "Islands", "Rebirth", "Combo", "Playtime" } do
		t.ok((cats[cat] or 0) >= 3, cat .. " has " .. tostring(cats[cat]))
	end
end)

t.test("the schema catches a broken list", function()
	local a = copyOf(A)
	a.list[2].id = a.list[1].id
	t.ok(#validate(a) > 0, "duplicate id")
	a = copyOf(A)
	a.list[1].tier = "Platinum"
	t.ok(#validate(a) > 0, "unknown tier")
	a = copyOf(A)
	a.list[1].title = "NoSuchTitle"
	t.ok(#validate(a) > 0, "unknown title")
	a = copyOf(A)
	a.list[1].badge = "NoSuchBadge"
	t.ok(#validate(a) > 0, "unknown badge")
	a = copyOf(A)
	a.list[2].target = a.list[1].target -- same metric (tames), not rising
	t.ok(#validate(a) > 0, "targets must rise within a metric")
end)

t.test("every achievement, category and tab has its words, short enough for a phone card, with no emoji", function()
	for _, def in A.list do
		local words = Copy.achievements[def.id]
		t.ok(words ~= nil, def.id .. " has copy")
		if words then
			t.ok(#words.name > 0 and #words.name <= 24, def.id .. " name: " .. words.name)
			t.ok(#words.line > 0 and #words.line <= 40, def.id .. " line: " .. words.line)
			t.ok(not string.find(words.name .. words.line, "[\128-\255]"), def.id .. " is plain text")
		end
		t.ok(Copy.categories[def.category] ~= nil, def.category)
	end
	local n = 0
	for id in Copy.achievements do
		n += 1
		t.ok(byId[id] ~= nil, id .. " is still in the config")
	end
	t.eq(n, #A.list)
	-- every category is on exactly one tab; icons are UI7 keys
	local seen: { [string]: number } = {}
	for _, tab in Copy.tabs do
		t.ok((Icons7 :: any).ids[tab.icon] ~= nil, "icon " .. tab.icon)
		for _, cat in tab.categories do
			seen[cat] = (seen[cat] or 0) + 1
		end
	end
	for _, cat in A.categories do
		t.eq(seen[cat], 1, cat .. " is on one tab")
		t.ok((Icons7 :: any).ids[Copy.categories[cat].icon] ~= nil, "icon " .. Copy.categories[cat].icon)
	end
	for _, title in A.titles do
		t.ok(#title.name > 0 and #title.name <= 16, title.id .. ": " .. title.name)
		t.ok(not string.find(title.name, "[\128-\255]"))
		t.ok(string.lower(title.name):find("bot") == nil, "no bot wording")
	end
end)

t.test("metrics are read from a save, and survive a junk one", function()
	local d = PlayerData.default(1000) :: any
	d.stats.tames = 120
	d.stats.mythics = 2
	d.stats.playSeconds = 3700
	d.stats.bestCombo = 12
	d.rebirths = 3
	d.highestStage = 22
	d.level = 9
	d.index = { PuffBun = { count = 4, firstAt = 1, finishes = { None = true, Prism = true } }, Taffycat = { count = 0, firstAt = 1, finishes = {} } }
	d.pen = { { creatureId = "PuffBun", rarity = "Common", finish = "None", petLevel = 11, star = 2 }, { creatureId = "PuffBun", rarity = "Rare", finish = "None", petLevel = 3, star = 0 } }
	local m = L.metrics(d, 55)
	t.eq(m.tames, 120); t.eq(m.mythics, 2); t.eq(m.playMinutes, 61); t.eq(m.bestCombo, 12)
	t.eq(m.species, 1, "a species with a count of 0 is not found")
	t.eq(m.finishes, 1, "None is not a special finish")
	t.eq(m.bestPetLevel, 11); t.eq(m.bestStar, 2); t.eq(m.starPets, 1)
	t.eq(m.rebirths, 3); t.eq(m.highestStage, 22); t.eq(m.level, 9); t.eq(m.income, 55)
	local junk = L.metrics({ stats = "x", pen = 4, index = false }, nil)
	t.eq(junk.tames, 0); t.eq(junk.species, 0); t.eq(junk.income, 0)
	-- every metric the config asks about is one the logic produces
	for _, def in A.list do
		t.ok(m[def.metric] ~= nil, def.id .. " reads " .. def.metric)
	end
	for _, board in A.boards do
		t.ok(m[board.metric] ~= nil, board.id)
		t.eq(L.boardScore(board.metric, m), math.floor(m[board.metric]))
	end
end)

t.test("status, order, the next close one, and totals", function()
	local m = L.metrics({ stats = { tames = 90 }, rebirths = 1 }, 0)
	local claimed = { Tames10 = true }
	local all = L.all(A.list, m, claimed)
	t.eq(#all, #A.list)
	local by: { [string]: any } = {}
	for _, s in all do
		by[s.id] = s
	end
	t.eq(by.Tames10.state, "claimed")
	t.eq(by.Tames100.state, "progress"); t.near(by.Tames100.ratio, 0.9, 1e-9)
	t.eq(by.Rebirths1.state, "ready")
	t.eq(by.Tames500.value, 90, "value is the metric, capped at the target")
	t.eq(L.status(byId.Tames10, m, nil).value, 10)
	local sorted = L.sorted(all, nil)
	t.eq(sorted[1].state, "ready", "rewards waiting come first")
	t.eq(sorted[#sorted].state, "claimed", "claimed ones sink")
	local rank = { ready = 1, progress = 2, claimed = 3 }
	for i = 2, #sorted do
		t.ok(rank[sorted[i - 1].state] <= rank[sorted[i].state])
		if sorted[i].state == "progress" and sorted[i - 1].state == "progress" then
			t.ok(sorted[i - 1].ratio >= sorted[i].ratio, "nearest to done first")
		end
	end
	local near = L.nextClose(all)
	t.eq(near and near.id, "Tames100", "90 of 100 is the closest")
	local totals = L.totals(all)
	t.eq(totals.total, #A.list); t.eq(totals.claimed, 1); t.ok(totals.ready >= 1)
	t.eq(totals.byCategory.Catching.claimed, 1)
	-- one category only
	for _, s in L.sorted(all, "Rebirth") do
		t.eq(s.category, "Rebirth")
	end
	-- all done: nothing to point at
	local done = {}
	for _, def in A.list do
		done[def.id] = true
	end
	t.eq(L.nextClose(L.all(A.list, m, done)), nil)
end)

t.test("claims: only a finished, unclaimed achievement pays, and pay scales with the next gate", function()
	local m = L.metrics({ stats = { tames = 100 } }, 0)
	t.eq(L.canClaim(byId, "Tames100", m, {}), nil)
	t.eq(L.canClaim(byId, "Tames100", m, { Tames100 = true }), "MaxLevel")
	t.eq(L.canClaim(byId, "Tames500", m, {}), "Locked")
	t.eq(L.canClaim(byId, "Nope", m, {}), "Invalid")
	t.eq(L.canClaim(byId, 7, m, {}), "Invalid")
	local low = L.reward(A.rewards, "Bronze", 0)
	t.eq(low.coins, A.rewards.Bronze.minCoins, "the floor on a new save")
	local gate = 1e6
	local b, s, g = L.reward(A.rewards, "Bronze", gate), L.reward(A.rewards, "Silver", gate), L.reward(A.rewards, "Gold", gate)
	t.eq(b.coins, math.floor(gate * A.rewards.Bronze.gateFraction + 0.5))
	t.ok(b.coins < s.coins and s.coins < g.coins, "a higher tier pays more")
	t.ok(b.xp < s.xp and s.xp < g.xp)
	t.ok(g.coins <= gate * 0.25, "no single claim is worth more than a quarter of a gate")
	t.eq(L.reward(A.rewards, "Nope", gate).coins, b.coins, "an unknown tier pays Bronze")
end)

t.test("titles: owned by claiming, and only an owned one can be worn", function()
	local granting
	for _, def in A.list do
		if def.title then
			granting = def
			break
		end
	end
	t.ok(granting ~= nil, "some achievements grant titles")
	t.eq(next(L.ownedTitles(A.list, {})), nil)
	t.eq(L.ownedTitles(A.list, { [granting.id] = true })[granting.title], true)
	t.eq(L.canEquip(A.list, titleById, {}, ""), nil, "taking the title off always works")
	t.eq(L.canEquip(A.list, titleById, {}, granting.title), "Locked")
	t.eq(L.canEquip(A.list, titleById, { [granting.id] = true }, granting.title), nil)
	t.eq(L.canEquip(A.list, titleById, {}, "Nope"), "Invalid")
	t.eq(L.canEquip(A.list, titleById, {}, 12), "Invalid")
	-- every title is granted by one achievement, so none is unreachable
	local granted: { [string]: number } = {}
	for _, def in A.list do
		if def.title then
			granted[def.title] = (granted[def.title] or 0) + 1
		end
	end
	for _, title in A.titles do
		t.eq(granted[title.id], 1, title.id)
	end
end)

t.test("a finished achievement is announced once", function()
	local m = L.metrics({ stats = { tames = 100 } }, 0)
	local fresh = L.newlyDone(A.list, m, {}, {})
	t.ok(table.find(fresh, "Tames10") ~= nil and table.find(fresh, "Tames100") ~= nil)
	t.eq(table.find(fresh, "Tames500"), nil)
	local told = { Tames10 = true }
	local again = L.newlyDone(A.list, m, told, { Tames100 = true })
	t.eq(table.find(again, "Tames10"), nil, "told already")
	t.eq(table.find(again, "Tames100"), nil, "claimed already")
end)

t.test("the player card shows the best pets and never coins", function()
	local d = PlayerData.default(1000) :: any
	d.coins = 123456
	d.rebirths = 2
	d.level = 14
	d.title = "Reborn"
	d.stats.tames = 321
	d.achievements.claimed = { Tames10 = true, Tames100 = true }
	d.index = { A = { count = 1, finishes = {} }, B = { count = 2, finishes = {} } }
	d.pen = {
		{ creatureId = "c1", rarity = "Common", finish = "None", petLevel = 30, star = 0 },
		{ creatureId = "c2", rarity = "Mythic", finish = "None", petLevel = 2, star = 0 },
		{ creatureId = "c3", rarity = "Rare", finish = "None", petLevel = 5, star = 3 },
		{ creatureId = "c4", rarity = "Rare", finish = "None", petLevel = 9, star = 1 },
	}
	local card = L.card(d, 8, 3, Analytics.RarityRank) :: any
	t.eq(#card.pets, 3)
	t.eq(card.pets[1].creatureId, "c2", "rarity first")
	t.eq(card.pets[2].creatureId, "c3", "then stars")
	t.eq(card.pets[3].creatureId, "c4")
	t.eq(card.indexPercent, 25); t.eq(card.rebirths, 2); t.eq(card.level, 14); t.eq(card.tames, 321); t.eq(card.claimed, 2)
	t.eq(card.title, "Reborn")
	t.eq(card.coins, nil); t.eq(card.gems, nil); t.eq(card.passes, nil)
	t.eq(L.card({}, 0, 3, {}).indexPercent, 0)
end)

t.test("the weekly board shares the weekly quests' clock and starts from zero each Monday", function()
	local monday = 1765152000 -- Monday 8 December 2025, 00:00 UTC
	for _, now in { 0, 86400 * 4, monday - 1, monday, monday + 86400 * 6.99, 1781000000 } do
		t.eq(L.weekOf(now), Retention4.weekOf(now), "week of " .. now)
	end
	t.eq(L.weekOf(monday), L.weekOf(monday - 1) + 1, "the week turns over at Monday 00:00 UTC")
	t.eq(L.weekOf(monday + 7 * 86400 - 1), L.weekOf(monday))
	local week = L.weekOf(monday)
	local state, changed = L.weekBaseline({ week = 0, tamesAt = 0 }, week, 500)
	t.eq(changed, true); t.eq(state.tamesAt, 500)
	t.eq(L.weekTames(state, 500), 0, "a veteran starts the week level with a new player")
	t.eq(L.weekTames(state, 530), 30)
	local same, changed2 = L.weekBaseline(state, week, 530)
	t.eq(changed2, false); t.eq(same, state)
	local nextWeek, changed3 = L.weekBaseline(state, week + 1, 530)
	t.eq(changed3, true); t.eq(L.weekTames(nextWeek, 530), 0)
	local _, afterRebirth = L.weekBaseline({ week = week, tamesAt = 900 }, week, 10)
	t.eq(afterRebirth, true, "a baseline above the count is rebuilt")
	t.eq(L.weekTames(nil, 40), 0); t.eq(L.weekTames({ week = 0, tamesAt = 0 }, 40), 0, "no week seen yet")
end)

t.test("an old save gains the pass 9 fields with no version bump", function()
	t.eq(PlayerData.VERSION, 4, "additive fields need no bump (pass 9 rule)")
	local old = PlayerData.default(1000) :: any
	old.achievements = nil
	old.title = nil
	old.weekBoard = nil
	old.stats.bestCombo = nil
	old.stats.tames = 77
	old.rebirths = 2
	local d = PlayerData.migrate(old, 2000) :: any
	t.eq(d.version, 4)
	t.eq(type(d.achievements), "table"); t.eq(next(d.achievements.claimed), nil); t.eq(next(d.achievements.told), nil)
	t.eq(d.title, ""); t.eq(d.weekBoard.week, 0); t.eq(d.weekBoard.tamesAt, 0); t.eq(d.stats.bestCombo, 0)
	t.eq(d.stats.tames, 77, "nothing else moves"); t.eq(d.rebirths, 2)
	-- junk is repaired, not kept
	local bad = PlayerData.default(1000) :: any
	bad.achievements = { claimed = "x", told = 3 }
	bad.title = 5
	bad.weekBoard = "no"
	bad.stats.bestCombo = -4
	local fixed = PlayerData.migrate(bad, 2000) :: any
	t.eq(type(fixed.achievements.claimed), "table"); t.eq(type(fixed.achievements.told), "table")
	t.eq(fixed.title, ""); t.eq(fixed.weekBoard.week, 0); t.eq(fixed.stats.bestCombo, 0)
	-- a real one is kept
	local good = PlayerData.default(1000) :: any
	good.achievements.claimed.Tames10 = true
	good.title = "Reborn"
	good.weekBoard = { week = 2900, tamesAt = 40 }
	local kept = PlayerData.migrate(good, 2000) :: any
	t.eq(kept.achievements.claimed.Tames10, true); t.eq(kept.title, "Reborn"); t.eq(kept.weekBoard.tamesAt, 40)
end)

t.test("the client sees what the panel needs and nothing it does not", function()
	local d = PlayerData.default(1000) :: any
	d.achievements.claimed.Tames10 = true
	d.achievements.told.Tames100 = true
	d.title = "Reborn"
	d.stats.playSeconds = 600
	d.stats.bestCombo = 7
	local c = PlayerData.toClientState(d, 12, 20, {}) :: any
	t.eq(c.achievements.claimed.Tames10, true)
	t.eq(c.achievements.told, nil, "told is the server's bookkeeping")
	t.eq(c.weekBoard, nil)
	t.eq(c.title, "Reborn"); t.eq(c.stats.playSeconds, 600); t.eq(c.stats.bestCombo, 7)
	t.eq(type(c.alphasTamed), "table")
	-- the panel's numbers from the client copy match the server's from the save
	local server, client = L.metrics(d, 12), L.metrics(c, nil)
	for _, def in A.list do
		t.eq(client[def.metric], server[def.metric], def.metric)
	end
end)

t.test("contracts: remotes, analytics events and the nameplate attribute exist", function()
	local R: any = Remotes
	local defs = R.Defs or R.defs or R.List or R
	for _, name in { "ClaimAchievement", "EquipTitle", "GetProfile" } do
		local def = defs[name]
		t.ok(def ~= nil, name)
		if def then
			t.eq(def.kind, "Function"); t.eq(def.dir, "C2S"); t.ok(def.limit ~= nil, name .. " is rate limited")
		end
	end
	t.eq(defs.AchievementDone.kind, "Event"); t.eq(defs.AchievementDone.dir, "S2C")
	for _, name in { "AchievementDone", "AchievementClaimed", "TitleEquipped" } do
		t.eq((Analytics.Custom :: any)[name].clientReported, false, name)
	end
	for _, name in { "ProfileViewed", "AchievementsOpened" } do
		t.eq((Analytics.Custom :: any)[name].clientReported, true, name)
		t.ok(#(Analytics.Custom :: any)[name].fields <= 3)
	end
	t.eq((World :: any).PlayerAttributes.Title, "Title")
end)

t.test("hub boards: three boards, each with a page a new player can place on", function()
	t.ok(#A.boards >= 2 and #A.boards <= 3)
	local weekly = 0
	for _, board in A.boards do
		t.ok(Board.TEXT.titles[board.id] ~= nil, board.id)
		t.ok(table.find(board.pages, "Server") ~= nil, board.id .. " has a this-server page")
		t.ok(table.find(board.pages, "AllTime") ~= nil, board.id)
		for _, page in board.pages do
			t.ok(Board.TEXT.pages[page] ~= nil, page)
		end
		if table.find(board.pages, "Week") then
			weekly += 1
			t.ok(type(board.weekMetric) == "string", board.id .. " names its weekly metric")
		end
	end
	t.ok(weekly >= 1, "one board resets weekly")
	t.eq(A.boardRefreshSeconds, 60)
	t.eq(A.boardTop, 3)
end)

t.test("hub boards: rows, merging, pages, stores and write limits", function()
	local rows = Board.rows({ { key = "5", value = 10 }, { key = "x", value = 99 }, { key = "7", value = 40 }, { key = "9", value = 0 }, { key = "3", value = 40 }, { key = "-2", value = 5 }, { key = "4", value = 0 / 0 } }, 8)
	t.eq(#rows, 3)
	t.eq(rows[1].userId, 3, "ties go to the lower id, so the order is stable"); t.eq(rows[2].userId, 7); t.eq(rows[3].userId, 5)
	t.eq(#Board.rows({ { key = "1", value = 3 }, { key = "2", value = 2 }, { key = "3", value = 1 } }, 2), 2)
	local server = Board.serverRows({ { userId = 11, score = 1 }, { userId = 12, score = 9 }, { userId = 13, score = 0 } }, 8)
	t.eq(#server, 2, "a new player with one tame is on the this-server board"); t.eq(server[1].userId, 12)
	local merged = Board.merge({ { userId = 1, score = 500 }, { userId = 2, score = 300 } }, { { userId = 2, score = 350 }, { userId = 3, score = 20 } }, 8)
	t.eq(#merged, 3); t.eq(merged[2].userId, 2); t.eq(merged[2].score, 350, "the live score shows before the store catches up")
	t.eq(#Board.merge(nil, { { userId = 3, score = 20 } }, 8), 1, "never blank while the store is down")
	t.eq(#Board.merge(nil, nil, 8), 0)
	t.eq(Board.keepHighest(50, 20), 50); t.eq(Board.keepHighest(nil, 20), 20); t.eq(Board.keepHighest("junk", 3), 3)
	local pages = { "Week", "Server", "AllTime" }
	t.eq(Board.pageAt(pages, 0, 10), "Week"); t.eq(Board.pageAt(pages, 10, 10), "Server"); t.eq(Board.pageAt(pages, 29.9, 10), "AllTime"); t.eq(Board.pageAt(pages, 30, 10), "Week")
	t.eq(Board.pageAt({ "Server" }, 999, 10), "Server")
	t.eq(Board.storeName("HubTotalTames_v1", "AllTime", 2900), "HubTotalTames_v1")
	t.eq(Board.storeName("HubTotalTames_v1", "Week", 2900), "HubTotalTames_v1_w2900")
	t.ok(Board.storeName("S", "Week", 2900) ~= Board.storeName("S", "Week", 2901), "Monday starts an empty store")
	t.ok(#Board.storeName(A.boards[2].store, "Week", 99999) <= 50, "DataStore names are 50 characters at most")
	t.eq(Board.shouldWrite(nil, 5, nil, 100, 60), true)
	t.eq(Board.shouldWrite(5, 5, 0, 100, 60), false, "no write when nothing rose")
	t.eq(Board.shouldWrite(5, 6, 70, 100, 60), false, "inside the gap")
	t.eq(Board.shouldWrite(5, 6, 70, 100, 60, true), true, "leaving the game flushes")
	t.eq(Board.shouldWrite(5, 6, 40, 100, 60), true)
	t.eq(Board.shouldWrite(nil, 0, nil, 100, 60, true), false, "zero is never written")
	t.eq(Board.short(950), "950"); t.eq(Board.short(1234), "1,234"); t.eq(Board.short(12400), "12.4K"); t.eq(Board.short(3200000), "3.2M"); t.eq(Board.short(2e9), "2B")
	t.eq(Board.short(-5), "0"); t.eq(Board.short(0 / 0), "0")
	t.eq(Board.scoreText("income", 12400), "12.4K/s"); t.eq(Board.scoreText("tames", 12), "12")
	t.eq(Board.nextDelay(60, 0), 60); t.eq(Board.nextDelay(60, 2), 240); t.eq(Board.nextDelay(60, 20), 900)
	for _, text in { Board.TEXT.empty, Board.TEXT.resting, Board.TEXT.offline, Board.TEXT.weekNote } do
		t.ok(not string.find(text, "[\128-\255]"))
	end
end)

------------------------------------------------------------------------ panel layout
local WIDTHS = { { "phone", 560 }, { "phone", 420 }, { "tablet", 760 }, { "desktop", 820 }, { "desktop", 640 } }

local function gapX(a: Model.Rect, b: Model.Rect): number
	return b.x - (a.x + a.w)
end

local function overlapY(a: Model.Rect, b: Model.Rect): boolean
	return a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("an achievement card: one tile, text, a compact bar and one action, 8 px apart and inside the card", function()
	for _, case in WIDTHS do
		local form, w = case[1] :: string, case[2] :: number
		local name = form .. " " .. w
		local r = Model.card(w, form)
		local inner = r.h - 5
		for key, rect in { tile = r.tile, title = r.title, line = r.line, bar = r.bar, count = r.count, action = r.action, chip = r.chip } :: { [string]: Model.Rect } do
			t.ok(rect.x >= 8 and rect.x + rect.w <= w - 8, name .. ": " .. key .. " inside the sides")
			t.ok(rect.y >= 4 and rect.y + rect.h <= inner - 2, name .. ": " .. key .. " inside the height (" .. rect.y .. "+" .. rect.h .. " of " .. inner .. ")")
			t.ok(rect.w > 0 and rect.h > 0, name .. ": " .. key)
		end
		t.ok(gapX(r.tile, r.title) >= 8 and gapX(r.tile, r.bar) >= 8, name .. ": tile to text")
		t.ok(gapX(r.title, r.action) >= 8 and gapX(r.line, r.action) >= 8 and gapX(r.count, r.action) >= 8, name .. ": text to the action")
		t.ok(gapX(r.bar, r.count) >= 8, name .. ": bar to its count")
		t.ok(r.line.y >= r.title.y + r.title.h and r.bar.y >= r.line.y + r.line.h + 4, name .. ": rows stack")
		t.ok(r.action.h >= 44 and r.action.w >= 88, name .. ": Claim is a touch target")
		t.ok(r.bar.h <= 14 and r.bar.w <= 280, name .. ": a compact bar")
		t.ok(r.tile.w >= 48, name)
		t.ok(not overlapY(r.chip, r.line), name .. ": the title chip stays on the name row")
		t.ok(r.chip.x - r.title.x >= 88, name .. ": room for the name beside the title chip")
		t.ok(r.h <= 100, name .. ": a row card, not a slab")
	end
end)

t.test("the summary card: totals beside the next close achievement", function()
	for _, case in WIDTHS do
		local form, w = case[1] :: string, case[2] :: number
		local s = Model.summary(w, form)
		local inner = s.h - 5
		t.ok(gapX(s.totals, s.next) >= 8 and gapX(s.bar, s.next) >= 8, form)
		t.ok(s.next.x + s.next.w <= w - 8 and s.next.y + s.next.h <= inner - 2, form .. ": the next-up well is inside")
		t.ok(s.bar.y >= s.totals.y + s.totals.h and s.bar.y + s.bar.h <= inner - 4, form .. ": the bar sits under the totals")
		t.ok(s.totals.h >= 18 and s.next.h >= 36, form)
	end
end)

t.test("tabs filter rows and count the rewards waiting", function()
	local m = L.metrics({ stats = { tames = 100, playSeconds = 3600 }, rebirths = 1 }, 0)
	local all = L.all(A.list, m, { Tames10 = true })
	t.eq(#Model.rows(L, all, {}), #A.list, "All shows every achievement")
	local shown = 0
	for i, tab in Copy.tabs do
		local rows = Model.rows(L, all, tab.categories)
		if i > 1 then
			shown += #rows
			t.ok(#rows > 0, tab.id .. " is not empty")
			for _, s in rows do
				t.ok(table.find(tab.categories, s.category) ~= nil, tab.id)
			end
		end
	end
	t.eq(shown, #A.list, "the tabs between them show every achievement once")
	t.eq(Model.ready(all, {}), L.totals(all).ready)
	t.eq(Model.ready(all, { "Rebirth" }), 1)
	t.eq(Model.ready(all, { "Combo" }), 0)
	local short = function(n: number): string
		return Board.short(n)
	end
	t.eq(Model.countText(37, 500, short), "37 / 500")
	t.eq(Model.countText(2500, 50000, short), "2500 / 50K")
end)

t.test("the client modules name only things that exist: icons, copy keys, remotes", function()
	local fs = require("@lune/fs")
	for _, file in { "AchievementsPanel", "ProfilePanel", "Social.client" } do
		local src = fs.readFile("src/Client/Social/" .. file .. ".luau")
		t.ok(not string.find(src, "[\128-\255]"), file .. " has no emoji or flat glyphs")
		for remote in string.gmatch(src, 'invoke%("(%w+)"') do
			t.ok((Remotes :: any)[remote] ~= nil, remote)
		end
		t.ok(not string.find(src, "TextScaled = true"), file)
	end
	local client = fs.readFile("src/Client/Social/Social.client.luau")
	t.ok(string.find(client, 'Panels.register%("achievements"') ~= nil and string.find(client, 'Panels.register%("profile"') ~= nil)
	t.ok(string.find(client, "PromptUi.style") ~= nil, "the player card prompt uses the game's prompt style")
end)
------------------------------------------------------------------------ board faces (boards2)
local FACES = { { 12, 9 }, { 11, 6.5 }, { 16, 9 }, { 10, 9 }, { 14, 10.5 } } -- studs wide, high

local function inside(a: any, b: any, pad: number): boolean
	return a.x >= b.x + pad and a.y >= b.y + pad and a.x + a.w <= b.x + b.w - pad and a.y + a.h <= b.y + b.h - pad
end

local function apart(a: any, b: any): boolean
	return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
end

t.test("board faces: a fixed pixel canvas, big enough to read from 20 to 30 studs", function()
	t.eq(A.boardRows, 10, "three podium rows and rows 4 to 10")
	for _, face in FACES do
		local pps = Board.pixelsPerStud(face[2])
		local w, h = math.floor(face[1] * pps), math.floor(face[2] * pps)
		local name = face[1] .. " x " .. face[2]
		t.ok(h >= 800 and h <= 1000, name .. ": canvas " .. h .. " px high")
		local L = Board.layout(w, h, A.boardRows)
		local canvas = { x = 0, y = 0, w = w, h = h }
		t.eq(#L.podium, 3); t.eq(#L.small, 7)
		-- sizes in studs: the podium name is at least 0.55 studs of text on a 9 stud board, the value more
		local big = L.podium[1]
		t.ok(big.nameSize / h >= 0.06 and big.scoreSize / h >= 0.08, name .. ": podium text")
		t.ok(L.small[1].textSize / h >= 0.04, name .. ": small rows " .. L.small[1].textSize)
		t.ok(big.nameSize >= 1.4 * L.small[1].textSize, name .. ": the podium is clearly larger")
		t.ok(L.titleSize / h >= 0.085 and L.emptyTitleSize / h >= 0.1, name .. ": header and empty headline")
		for _, size in { L.titleSize, L.emptyTitleSize, big.scoreSize, big.nameSize } do
			t.ok(size <= 100, name .. ": Roblox caps TextSize at 100")
		end
		-- the old board's podium text was about 4.4% of the height; this is about twice that with a value
		-- at 8.6%, and three rows take 45% of the face
		t.ok(inside(L.icon, L.header, 4) and inside(L.title, L.header, 4) and inside(L.note, L.header, 4), name .. ": header")
		t.ok(apart(L.icon, L.title) and apart(L.title, L.note), name .. ": header parts apart")
		local prev: any = L.header
		for i, r in L.podium do
			t.ok(inside(r.rect, canvas, L.border), name .. ": podium " .. i)
			t.ok(r.rect.y >= prev.y + prev.h + 8, name .. ": podium " .. i .. " clear of the row above")
			for key, part in { medal = r.medal, avatar = r.avatar, name = r.name, nameAlone = r.nameAlone, tag = r.tag, score = r.score } :: { [string]: any } do
				t.ok(inside(part, r.rect, 4), name .. ": podium " .. key)
			end
			t.ok(apart(r.medal, r.avatar) and apart(r.avatar, r.name) and apart(r.name, r.score) and apart(r.tag, r.score) and apart(r.name, r.tag), name .. ": podium parts apart")
			t.ok(r.avatar.x - (r.medal.x + r.medal.w) >= 8 and r.name.x - (r.avatar.x + r.avatar.w) >= 8 and r.score.x - (r.name.x + r.name.w) >= 8, name .. ": 8 px between podium parts")
			t.ok(r.name.h >= r.nameSize and r.tag.h >= r.tagSize and r.score.h >= r.scoreSize, name .. ": text boxes fit their text")
			t.ok(r.name.w >= 4 * r.nameSize, name .. ": room for a name")
			prev = r.rect
		end
		for i, r in L.small do
			t.ok(inside(r.rect, L.smallArea, 0) and inside(r.rect, canvas, L.border), name .. ": row " .. (i + 3))
			t.ok(r.rect.y >= prev.y + prev.h + 6 or r.rect.x > L.small[1].rect.x, name .. ": rows clear the podium")
			t.ok(apart(r.rank, r.name) and apart(r.name, r.score), name)
			t.ok(r.rect.h >= r.textSize and r.name.w >= 4 * r.textSize, name .. ": small row fits its text")
			for j = 1, i - 1 do
				t.ok(apart(r.rect, L.small[j].rect), name .. ": rows " .. (i + 3) .. " and " .. (j + 3))
			end
		end
		t.ok(L.small[5].rect.x > L.small[1].rect.x and L.small[5].rect.y == L.small[1].rect.y, name .. ": two columns")
		t.ok(L.footer.y >= L.smallArea.y + L.smallArea.h + 8 and inside(L.footer, canvas, L.border), name .. ": footer")
		t.ok(L.pill.h <= L.footer.h and L.pill.h >= L.pillSize, name .. ": pill")
		-- the empty state fills the body
		t.ok(inside(L.body, canvas, L.border) and L.body.y >= L.header.h + 8, name)
		t.ok(inside(L.emptyIcon, L.body, 0) and inside(L.emptyTitle, L.body, 0) and inside(L.emptyLine, L.body, 0), name .. ": empty state inside")
		t.ok(apart(L.emptyIcon, L.emptyTitle) and apart(L.emptyTitle, L.emptyLine), name)
		t.ok(L.emptyIcon.h / h >= 0.25, name .. ": a big icon, not a grey line")
		-- the page marks fit the footer
		for active = 1, 3 do
			local marks = Board.dots(3, active, L.footer.w, L.dot, L.dotGap, L.pill.w)
			t.ok(marks[1].x >= 0 and marks[3].x + marks[3].w <= L.footer.w, name .. ": marks inside")
			t.eq(marks[active].w, L.pill.w); t.eq(marks[active].on, true)
			t.ok(marks[2].x - (marks[1].x + marks[1].w) >= 8, name .. ": marks apart")
		end
	end
	t.eq(Board.pixelsPerStud(0), 150); t.eq(Board.pixelsPerStud(100), 30)
end)

t.test("board faces: words, colours and icons for every board, and Studio stays on This server", function()
	for _, board in A.boards do
		local look = Board.LOOK[board.id]
		t.ok(look ~= nil and (Icons7 :: any).ids[look.icon] ~= nil, board.id .. " has a colour and an icon")
		t.ok(#Board.TEXT.emptyLine[board.id] > 0 and #Board.TEXT.emptyLine[board.id] <= 40, board.id)
		t.ok(#Board.TEXT.hint[board.id] > 0 and #Board.TEXT.hint[board.id] <= 40, board.id)
		t.ok(not string.find(Board.TEXT.emptyLine[board.id] .. Board.TEXT.hint[board.id], "[\128-\255]"))
		local shown = Board.pagesShown(board.pages, true)
		t.eq(#shown, 1); t.eq(shown[1], "Server", "no DataStore: the live server page only")
		t.eq(Board.pagesShown(board.pages, false), board.pages)
	end
	t.eq(Board.TEXT.emptyTitle, "Be the first!")
	t.eq(Board.TEXT.emptyLine.TotalTames, "Tame creatures to claim the top spot")
	t.eq(Board.TEXT.pages.Week, "Weekly")
	t.eq(#Board.pagesShown({ "AllTime" }, true), 1, "a board with no server page keeps what it has")
	for _, r in Rarities :: any do
		t.ok(Board.ON_DARK[r.id] ~= nil, r.id .. " has an on-dark title colour")
	end
	local src = require("@lune/fs").readFile("src/Server/Social/HubBoards.luau")
	t.ok(string.find(src, "SurfaceGuiSizingMode.PixelsPerStud", 1, true) ~= nil)
	t.ok(string.find(src, "UITextSizeConstraint", 1, true) ~= nil, "text has a fixed size, it only shrinks to fit")
end)

return t.finish()
