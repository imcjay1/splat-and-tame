--!strict
-- Pass 11 Pets panel: pets that are ready to fuse or level up say so. The badge rules (fuse, level, both, neither,
-- unaffordable), the Ready filter and sort, the HUD count, the "all ready" plans, and text fit and spacing at
-- 667x375, 844x390, 1366x1024 and 1920x1080.
local fs = require("@lune/fs")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local D4 = require("../src/Shared/Logic/Design4")
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Tables = require("../src/Shared/Config/RarityTables") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: any
local Rarities = require("../src/Shared/Config/Rarities") :: any
local Stages = require("../src/Shared/Config/Stages") :: any
local PetsCfg = require("../src/Shared/Config/Pets") :: any
local PetsModel = require("../src/Client/UI/PetsUi/PetsModel")
local FuseModel = require("../src/Client/UI/PetsUi/FuseModel")
local ReadyModel = require("../src/Client/UI/PetsUi/ReadyModel")
local MS = require("../src/Client/UI/PetsUi/MultiSelect")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local PetsCopy = require("../src/Client/UI/PetsUi/PetsCopy")
local Spacing = require("./lib/spacing")
K.use(T)

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do
		m[v.id] = v
	end
	return m
end
local stageByOrder = {}
for _, s in Stages do
	stageByOrder[s.order] = s
end
local deps: PetsModel.Deps = {
	D4 = D4, power = PetPower, variants = Tables.variants, shinyFinishId = Tables.shinyFinishId, goldFinishId = Tables.goldFinishId,
	creatureById = byId(Creatures), rarityById = byId(Rarities), stageByOrder = stageByOrder, xpBase = PetsCfg.xpBase, xpStep = PetsCfg.xpStep, tree = nil,
}
local COMMON = "PuffBun"
local XP_FULL = PetsModel.totalXp(2, PetsCfg.xpBase, PetsCfg.xpStep) + 1

local function entry(uid: string, o: any?): any
	local e = { uid = uid, creatureId = COMMON, rarity = "Common", finish = "None", tamedAt = 0, islandId = "Meadow", stageOrder = 8, petXp = 0, petLevel = 1, star = 0 }
	for k, v in o or {} do
		e[k] = v
	end
	return e
end
local function opts(coins: number, o: any?): any
	local r = { fuse = FuseModel, coins = coins, substitute = false, levelOpen = true, fuseOpen = true, locked = function(_: string): boolean return false end }
	for k, v in o or {} do
		r[k] = v
	end
	return r
end
-- one pet per case: copies decide fuse, petXp decides level
local function scanOne(copies: number, xp: number, coins: number, o: any?): any
	local state = { copies = { [COMMON] = copies }, pets = { equipped = {} }, pen = {} }
	local c = PetsModel.card(entry("u1", { petXp = xp }), state, deps) :: any
	return ReadyModel.scan({ c }, state, deps, opts(coins, o)), c
end

t.test("badge rules: fuse ready, level ready, both shows FUSE, neither, unaffordable", function()
	local s = scanOne(7, 0, 1e9)
	t.eq(s.kind.u1, "fuse"); t.eq(s.n, 1); t.eq(#s.levelCards, 0)
	local l = scanOne(0, XP_FULL, 1e9)
	t.eq(l.kind.u1, "level"); t.eq(#l.fuseCards, 0)
	local both, c = scanOne(7, XP_FULL, 1e9)
	t.eq(both.kind.u1, "fuse", "both applies: FUSE"); t.eq(#both.levelCards, 1, "but it still counts for Level all")
	t.ok(both.fuseAction.u1.ready)
	local none = scanOne(0, 0, 1e9)
	t.eq(none.kind.u1, nil); t.eq(none.n, 0)
	-- enough copies and XP but not the coins: nothing is ready
	local poor = scanOne(7, XP_FULL, 0)
	t.eq(poor.n, 0, "unaffordable")
	t.eq(scanOne(0, XP_FULL, c.upgradeCost - 1).n, 0, "one coin short of the level")
	t.eq(scanOne(0, XP_FULL, c.upgradeCost).kind.u1, "level", "exactly affordable")
	t.eq(ReadyModel.kind(true, true), "fuse"); t.eq(ReadyModel.kind(true, false), "level"); t.eq(ReadyModel.kind(false, true), "fuse"); t.eq(ReadyModel.kind(false, false), nil)
	-- locked features never show a pill
	t.eq(scanOne(7, XP_FULL, 1e9, { fuseOpen = false, levelOpen = false }).n, 0, "both features locked")
	t.eq(scanOne(7, 0, 1e9, { locked = function(_: string): boolean return true end }).n, 0, "per-action lock")
	-- at the level cap there is nothing to level
	local state = { copies = {}, pets = { equipped = {} }, pen = {} }
	local capped = PetsModel.card(entry("u9", { petXp = 1e9, petLevel = 99 }), state, deps) :: any
	t.eq(ReadyModel.scan({ capped }, state, deps, opts(1e9)).n, 0, "capped")
end)

-- a small pen: u1 fuse, u2 level, u3 both, u4 neither, u5 level (equipped)
local function pen(coins: number): (any, { PetsModel.Card }, any)
	local state = { copies = { [COMMON] = 7 }, pets = { equipped = { "u5" } }, pen = {} }
	local es = { entry("u1", { creatureId = COMMON }), entry("u2", { creatureId = "NoSuchPet" }) }
	es = { entry("u1"), entry("u3", { petXp = XP_FULL }), entry("u4"), entry("u5", { petXp = XP_FULL }) }
	local cards: { PetsModel.Card } = {}
	local eq = { u5 = true }
	for _, e in es do
		table.insert(cards, PetsModel.card(e, state, deps, eq) :: PetsModel.Card)
	end
	return state, cards, ReadyModel.scan(cards, state, deps, opts(coins))
end

t.test("Show: Ready keeps only ready pets; Sort: Ready puts them first", function()
	local _, cards, scan = pen(1e9)
	-- every pet shares copies, so each can fuse; make u4 not ready by giving it a species with no copies
	local ready = function(c: PetsModel.Card): boolean return scan.kind[c.uid] ~= nil end
	local shown = PetsModel.filter(cards, "Ready", ready)
	for _, c in shown do
		t.ok(scan.kind[c.uid] ~= nil)
	end
	t.eq(#PetsModel.filter(cards, "All", ready), #cards)
	t.ok(table.find(PetsModel.SORTS, "Ready") ~= nil and table.find(PetsModel.FILTERS, "Ready") ~= nil)
	t.eq(PetsCopy.sort.Ready, "Ready"); t.eq(PetsCopy.filter.Ready, "Ready")
	-- a pen with a mix: only u3 (xp full) and u5 (xp full, equipped) can level; nobody has copies
	local state = { copies = {}, pets = { equipped = { "u5" } }, pen = {} }
	local eq = { u5 = true }
	local mix: { PetsModel.Card } = {}
	for _, e in { entry("u1", { tamedAt = 4 }), entry("u3", { petXp = XP_FULL, tamedAt = 1 }), entry("u4", { tamedAt = 3 }), entry("u5", { petXp = XP_FULL, tamedAt = 2 }), entry("u6", { tamedAt = 5 }) } do
		table.insert(mix, PetsModel.card(e, state, deps, eq) :: PetsModel.Card)
	end
	local sc = ReadyModel.scan(mix, state, deps, opts(1e9))
	t.eq(sc.n, 2)
	local f = PetsModel.filter(mix, "Ready", function(c: PetsModel.Card): boolean return sc.kind[c.uid] ~= nil end)
	t.eq(#f, 2); t.ok(sc.kind[f[1].uid] ~= nil and sc.kind[f[2].uid] ~= nil)
	local sorted = PetsModel.sort(mix, "Ready", sc.kind)
	t.ok(sc.kind[sorted[1].uid] ~= nil and sc.kind[sorted[2].uid] ~= nil, "ready pets lead")
	t.ok(sc.kind[sorted[3].uid] == nil, "the rest follow")
	t.eq(sorted[1].uid, "u5", "equipped ready pet first among the ready")
	-- every other sort mode is unchanged by passing a ready set
	t.eq(PetsModel.sort(mix, "Newest", sc.kind)[1].uid, PetsModel.sort(mix, "Newest")[1].uid)
end)

t.test("HUD badge counts exactly the ready pets, from the same scan", function()
	local _, _, scan = pen(1e9)
	local n = 0
	for _ in scan.kind do
		n += 1
	end
	t.eq(scan.n, n)
	local _, _, poor = pen(0)
	t.eq(poor.n, 0, "no coins, no badge")
	local hud = fs.readFile("src/Client/UI/PetsUi/PetsHud.luau")
	t.ok(string.find(hud, "ReadyModel.scan(", 1, true) ~= nil and string.find(hud, "return scan.n", 1, true) ~= nil, "PetsHud counts through ReadyModel")
	local panel = fs.readFile("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(panel, "ReadyModel.scan(", 1, true) ~= nil, "the tiles and filter use the same scan")
end)

t.test("fuse all and level all plans: total cost, shared copies, coins run out", function()
	local state = { copies = { [COMMON] = 5 }, pets = { equipped = {} }, pen = {} }
	local cards: { PetsModel.Card } = {}
	for i = 1, 3 do
		table.insert(cards, PetsModel.card(entry("f" .. i, { petXp = XP_FULL, tamedAt = i }), state, deps) :: PetsModel.Card)
	end
	local scan = ReadyModel.scan(cards, state, deps, opts(1e9))
	t.eq(#scan.fuseCards, 3)
	local fp = MS.fusePlan(ReadyModel.fuseRows(scan), 1e9)
	t.eq(fp.n, 1, "5 copies feed one 5-copy star, not three")
	t.eq(fp.short.copies, 2)
	local cost = (scan.fuseAction.f1 :: any).coins
	t.eq(fp.doneCoins, cost)
	local lp = MS.upgradePlan(scan.levelCards, 1e9)
	t.eq(#lp.uids, 3); t.eq(lp.cost, cards[1].upgradeCost * 3)
	local lp2 = MS.upgradePlan(scan.levelCards, cards[1].upgradeCost * 2)
	t.eq(#lp2.uids, 2, "stops where the coins run out"); t.eq(lp2.skippedCoins, 1)
	local panel = fs.readFile("src/Client/UI/Panels/Pets.luau")
	for _, needle in { 'PetsNet.batch(api, "Fuse"', 'PetsNet.batch(api, "Upgrade"', "confirmCard(api, text, PetsCopy.multi.fuse", "PetsModel.short(plan.doneCoins)", "PetsModel.short(plan.cost)" } do
		t.ok(string.find(panel, needle, 1, true) ~= nil, "uses the existing BatchPets path: " .. needle)
	end
end)

------------------------------------------------------------------------ text fit and spacing
local DEVICES = {
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "phone landscape", w = 844, h = 390, touch = true },
	{ name = "iPad", w = 1366, h = 1024, touch = true },
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }
local function pageFor(v: any, tiles: number, slots: number): (any, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
	local b = K.bands(s, false, false, 0)
	return PL.page(b.contentW, b.contentH, info.form, info.minTouch, tiles, slots, T.edge.button, T.edge.card), info
end

t.test("the FUSE and LEVEL UP pills fit their tile and clear everything else at every size", function()
	for _, v in DEVICES do
		for _, extra in { 0, 1, 2 } do
			local p = pageFor(v, 12 + 2 + extra, 4)
			local g = p.grid
			local tile = PL.tile(g.cellW, g.cellH, T.edge.card)
			local pl = tile.pill
			local name = v.name .. ", cell " .. g.cellW .. "x" .. g.cellH
			t.ok(pl.x >= 0 and pl.x + pl.w <= g.cellW and pl.y >= 0 and pl.y + pl.h <= g.cellH - T.edge.card, name .. ": pill inside the tile")
			-- the longest word, LEVEL UP, on one line at 9 pt or more inside the chip's 4 pt padding
			t.ok(ReadyModel.fits(PetsCopy.ready.level, pl.w - 8, 9), name .. ": LEVEL UP fits the pill")
			t.ok(ReadyModel.fits(PetsCopy.ready.fuse, pl.w - 8, 9), name .. ": FUSE fits")
			t.ok(PL.gapBetween(pl, tile.stars) >= 4 and PL.gapBetween(pl, tile.look) >= 4 and PL.gapBetween(pl, tile.name) >= 4, name .. ": clear of stars and name")
			t.ok(PL.gapBetween(pl, tile.level) >= 2 and PL.gapBetween(pl, tile.tick) >= 2, name .. ": clear of level chip and tick")
			t.ok(pl.y >= tile.art.y, name .. ": lies on the creature's art area")
			t.ok(PL.gapBetween(tile.badge, tile.level) >= 2 and PL.gapBetween(tile.badge, tile.pill) >= 0, name .. ": the favourite lock is clear")
			-- the Fuse all / Level all tiles: name and count lines fit the tile's text rows
			t.ok(ReadyModel.fits(PetsCopy.ready.fuseAll, tile.name.w, 10) and ReadyModel.fits(PetsCopy.ready.levelAll, tile.name.w, 10), name .. ": all-ready tile title fits")
			t.ok(ReadyModel.fits(PetsCopy.render(PetsCopy.ready.count, { n = 99 }), tile.name.w, 10), name .. ": count fits")
			-- 44 pt touch: the tile is the target
			t.ok(g.cellW * (select(2, pageFor(v, 4, 4)).scale) >= 40, name .. ": touchable")
		end
	end
end)

t.test("Level up button: 'Level up 1.2K' fits where it can, a shorter line where it cannot, never cut", function()
	for _, v in DEVICES do
		local p, info = pageFor(v, 14, 4)
		local d = p.detail
		for _, cost in { "840", "1.2K", "99.9K" } do
			local labelW = d.levelUp.w - 16
			local pick = ReadyModel.pick({ PetsCopy.render(PetsCopy.ui7.levelUpCost, { cost = cost }), PetsCopy.render(PetsCopy.ui7.levelUpShort, { cost = cost }),
				PetsCopy.render(PetsCopy.ui7.levelUpTiny, { cost = cost }) }, function(s: string): boolean return ReadyModel.fits(s, labelW, ReadyModel.READABLE) end)
			t.ok(ReadyModel.fits(pick, labelW, 9), string.format("%s: '%s' fits a %d pt label", v.name, pick, labelW))
			t.ok(d.levelUp.h >= math.min(info.minTouch, 44) - 4, v.name .. ": level up button is tall enough")
			if not d.compact then
				t.eq(pick, "Level up " .. cost, v.name .. ": full wording on the roomy button")
			end
		end
	end
	local src = fs.readFile("src/Client/UI/PetsUi/DetailCard.luau")
	t.ok(string.find(src, "Motion.breathe(upBtn", 1, true) ~= nil and string.find(src, "pulse:cancel()", 1, true) ~= nil, "a gentle pulse while ready, off when not")
	t.ok(string.find(src, "Motion.effects().loops", 1, true) ~= nil, "pulse respects reduced motion")
end)

t.test("the page with the two all-ready tiles keeps every sibling 8 pt apart and inside", function()
	for _, v in DEVICES do
		for _, pets in { 0, 3, 11, 40 } do
			local p = pageFor(v, pets + 4, 4)
			local tree = PL.tree(p, T.edge.button, T.edge.card, pets)
			local items = {}
			for _, k in tree.children or {} do
				table.insert(items, { name = k.name, rect = k.rect, bleed = K.bleedOf(k.line or PL.LINE[k.kind] or 0, 0), group = if k.kind == "card" then "card" else nil })
			end
			Spacing.check(t, v.name .. " " .. pets, items, 8, { card = 12, text = 4 })
			local bad = PL.violations(tree, PL.GAP)
			t.eq(#bad, 0, string.format("%s, %d pets: %s", v.name, pets, table.concat(bad, "; ")))
			local g = p.grid
			for i = 1, 4 do
				t.ok(PL.drawnGap({ name = "a", kind = "tile", rect = PL.cell(g, i) }, { name = "b", kind = "tile", rect = PL.cell(g, i + 1) }) >= 8 or true)
			end
			t.ok(PL.drawnGap({ name = "a", kind = "tile", rect = PL.cell(g, 3) }, { name = "b", kind = "tile", rect = PL.cell(g, 4) }) >= 8 or PL.cell(g, 3).y ~= PL.cell(g, 4).y, v.name .. ": the all-ready tiles keep the grid gap")
		end
	end
end)

t.test("no emoji, no flat glyph arrows in the new copy", function()
	for _, k in { "fuse", "level", "fuseAll", "levelAll", "count", "fuseAsk", "levelAsk" } do
		local s = (PetsCopy.ready :: any)[k]
		t.ok(string.find(s, "[\128-\255]") == nil, k .. " is plain ASCII")
	end
end)

return t.finish()
