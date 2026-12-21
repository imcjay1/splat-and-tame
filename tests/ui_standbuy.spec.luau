--!strict
-- Walk-up buying (16 Dec, Cameron live: boards stuck on "Level 1, 60 coins", slow UI after each buy, E for every
-- single upgrade). Bulk buys (Buy 10, Max) through BuyUpgrade(id, count), the board level from replicated data with
-- the stand streaming in after the buy, the batched toast, and the buy panel's place at every size.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Config = Env.Config
local Costs = require("../src/Shared/Logic/Costs") :: any
local BoardText = require("../src/Shared/Logic/BoardText")
local BPM = require("../src/Client/UI/BuyPanelModel")
local PM = require("../src/Client/UI/PromptModel")
local L = require("../src/Client/UI/Layout")
local Spacing = require("./lib/spacing")
local Copy = require("../src/Client/UI/Copy") :: any
local Remotes = require("../src/Shared/Contracts/Remotes") :: any

local E = Env.E

local function session(coins: number)
	local s, c = Env.newSession(), Env.ctxAt(Env.NOW)
	Env.tame(s, c, "PuffBun")
	Env.openStages(s, 40)
	s.data.coins = coins
	return s, c
end

local function sum(u: any, from: number, n: number): number
	local total = 0
	for l = from + 1, from + n do
		total += Costs.upgradeCost(u, l)
	end
	return total
end

t.test("BuyUpgrade takes an optional count", function()
	local spec = Remotes.BuyUpgrade
	t.eq(spec.args[2].name, "count")
	t.eq(spec.args[2].type, "integer?")
end)

t.test("buy 10: ten levels, charged exactly the sum of their Costs", function()
	local u = Config.UpgradeById.PaintStrength
	local s, c = session(1e12)
	local r = E.buyUpgrade(s, c, "PaintStrength", 10)
	t.ok(r.ok, tostring(r.code))
	t.eq(s.data.upgrades.PaintStrength, 11)
	t.eq(1e12 - s.data.coins, sum(u, 1, 10))
	t.eq(r.data.count, 10)
	t.eq(r.data.spent, sum(u, 1, 10))
end)

t.test("buy max: as many as the coins pay for, never overspends", function()
	local u = Config.UpgradeById.FireRate
	local budget = sum(u, 1, 7) + Costs.upgradeCost(u, 9) - 1 -- 7 levels and not quite the 8th
	local s, c = session(budget)
	local r = E.buyUpgrade(s, c, "FireRate", 0)
	t.ok(r.ok, tostring(r.code))
	t.eq(s.data.upgrades.FireRate, 8)
	t.eq(budget - s.data.coins, sum(u, 1, 7))
	t.ok(s.data.coins >= 0)
	t.ok(s.data.coins < Costs.upgradeCost(u, 9), "could not afford one more")
end)

t.test("an unaffordable count is refused and charges nothing", function()
	local u = Config.UpgradeById.BlasterRange
	local coins = sum(u, 1, 10) - 1
	local s, c = session(coins)
	local r = E.buyUpgrade(s, c, "BlasterRange", 10)
	t.eq(r.ok, false)
	t.eq(r.code, "NotEnoughCoins")
	t.eq(s.data.coins, coins)
	t.eq(s.data.upgrades.BlasterRange or 1, 1)
	-- no count still buys exactly one
	local r1 = E.buyUpgrade(s, c, "BlasterRange")
	t.ok(r1.ok)
	t.eq(s.data.upgrades.BlasterRange, 2)
end)

t.test("bulkBuy stops at max level and the client predicts what the server does", function()
	local u = Config.UpgradeById.PenSpace
	local n, total = Costs.bulkBuy(u, u.maxLevel - 3, 1e300, 10, true)
	t.eq(n, 3)
	t.eq(total, sum(u, u.maxLevel - 3, 3))
	t.eq((Costs.bulkBuy(u, u.maxLevel, 1e300, 0, true)), 0)
	local pn = BPM.predict(Costs, u, 1, 500, 0)
	t.eq(pn, (Costs.bulkBuy(u, 1, 500, 0, true)))
end)

t.test("board level: my plot from my replicated level, other plots from the owner's attribute", function()
	-- the stand streams in AFTER the buy: the level is read at paint time, nothing was painted before
	local myLevelAfterBuy = 48
	t.eq(BoardText.standLevel(3, 3, myLevelAfterBuy, true, 1), 48, "mine reads ClientState, not a stale attribute")
	t.eq(BoardText.standLevel(5, 3, myLevelAfterBuy, true, 12), 12, "another plot reads its owner's Upg_ attribute")
	t.eq(BoardText.standLevel(5, 3, myLevelAfterBuy, false, nil), 1, "a free plot reads 1")
	t.eq(BoardText.standLevel(nil, 3, 9, false, nil), 9, "a stage-outpost stand (no plot) reads my level (boardq2)")
	t.eq(BoardText.standLevel(3, 3, nil, true, nil), 1)
	local u = Config.UpgradeById.PaintStrength
	local view = BoardText.standSign(u.displayName, 48, u.maxLevel, Costs.upgradeCost(u, 49), nil, {
		islandName = function() return nil end, stageName = function() return nil end, upgradeName = function() return nil end,
	} :: any)
	t.eq(view.level, "Level 48")
	t.eq(view.price, BoardText.abbrev(Costs.upgradeCost(u, 49)))
end)

t.test("a run of buys becomes one toast with the final level", function()
	local b = BPM.newBatch()
	for i = 1, 10 do
		t.eq(BPM.add(b, "PaintStrength", "Paint Power", 1, 38 + i, i * 0.1), nil)
		t.eq(BPM.due(b, i * 0.1 + 0.2), nil, "no toast mid-run")
	end
	local done = BPM.due(b, 1.0 + BPM.QUIET)
	t.ok(done ~= nil)
	t.eq(BPM.toastText(Copy.buyPanel.toast, done :: any), "Paint Power +10, now Lv 48")
	t.eq(BPM.due(b, 99), nil, "only once")
	-- switching upgrade hands back the old batch at once
	BPM.add(b, "FireRate", "Fire Rate", 3, 4, 0)
	local late = BPM.add(b, "PenSpace", "Pen Space", 10, 21, 0.1)
	t.eq(BPM.toastText(Copy.buyPanel.toast, late :: any), "Fire Rate +3, now Lv 4")
end)

t.test("hold to buy accelerates and stays under the BuyUpgrade rate limit", function()
	t.ok(BPM.holdInterval(2) < BPM.holdInterval(1))
	t.ok(BPM.holdInterval(5) < BPM.holdInterval(2))
	t.eq(BPM.holdInterval(100), BPM.HOLD_MIN)
	t.ok(1 / BPM.HOLD_MIN <= Remotes.BuyUpgrade.limit.perSecond)
end)

------------------------------------------------------------------------ the panel's place (HUD overlap)
local OPTS = { quest = true, utility = 4, players = true }
local SIZES = table.clone(Spacing.SIZES)
table.insert(SIZES, { name = "iPhone 14 844x390", w = 844, h = 390, touch = true })
table.insert(SIZES, { name = "iPad 1366x1024", w = 1366, h = 1024, touch = true })
table.insert(SIZES, { name = "PC 1920x1080", w = 1920, h = 1080, touch = false })

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("buy panel: bottom-centre above the XP bar, clear of the HUD and thumbs, 44 pt buttons", function()
	for _, s in SIZES do
		local info = L.compute(s.w, s.h, s.touch, nil)
		local hud = L.hud(info, 6, OPTS)
		local z = L.phoneZones(info)
		local ctx = {
			viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = BPM.dockTop(PM.xpClearTop(hud.xp, hud.xpScale), info.viewH, info.compact),
			stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
		}
		local R = BPM.layout(ctx, PM.dock)
		local card = R.card
		t.ok(card.x >= 8 and card.x + card.w <= ctx.viewW - 8, s.name .. ": inside sideways")
		t.ok(card.y >= 0, s.name .. ": on screen")
		t.ok(card.y + card.h + PM.EDGE + 3 <= info.viewH and card.y + card.h + PM.EDGE + 3 + 12 <= ctx.xpTop + 3 + 1e-6, s.name .. ": clear of the XP bar, or on the bottom edge where the bar steps aside")
		-- paint (the blaster meter, out on stages) and tip (gives way to a walk-up card) share the dock band with the
		-- prompt card by design, and board is the players list column (opened on demand, over everything); everything
		-- else must stay clear
		for k, r in hud do
			if type(r) == "table" and type(r.x) == "number" and type(r.w) == "number" and k ~= "xp" and k ~= "centre" and k ~= "paint" and k ~= "tip" and k ~= "board" and not string.find(tostring(k), "Zone", 1, true) then
				t.ok(not overlaps(card, r), s.name .. ": clear of HUD " .. tostring(k))
			end
		end
		if info.compact then
			t.ok(not overlaps(card, z.stick), s.name .. ": clear of the thumbstick")
			t.ok(not overlaps(card, z.jump), s.name .. ": clear of jump and fire")
			-- the centre box rule the prompt card follows: a phone panel stays in the bottom half of the view
			t.ok(card.y >= ctx.viewH * PM.PHONE_TOP_SHARE, s.name .. ": in the bottom half")
		end
		Spacing.check(t, s.name .. " buy panel", R.items, 8)
		Spacing.inside(t, s.name .. " buy panel", R.items, { x = 0, y = 0, w = card.w, h = card.h }, 8, { "left", "right", "top", "bottom" })
		for _, b in { R.buy1, R.buy10, R.max } do
			t.ok(b.h * info.scale >= 44 - 1e-6 and b.w * info.scale >= 44 - 1e-6, s.name .. ": 44 pt button")
		end
		t.ok(R.title.w >= 100, s.name .. ": room for the name (" .. R.title.w .. ")")
	end
end)

t.test("onb2: every buy button says how many and the exact price, and is red only when the coins are short", function()
	local up = { maxLevel = 12 }
	local costs: any = {
		upgradeCost = function(_: any, lv: number): number return lv * 10 end,
		upgradeValue = function(): number return 0 end,
	}
	costs.bulkBuy = function(u: any, level: number, coins: number, want: number): (number, number)
		local n, total = 0, 0
		while n < (if want <= 0 then u.maxLevel - level else math.min(want, u.maxLevel - level)) do
			local c = costs.upgradeCost(u, level + n + 1)
			if total + c > coins then break end
			total += c
			n += 1
		end
		return n, total
	end
	local o = BPM.offers(costs, up, 1, 60, "Max") -- costs 20, 30, 40...
	t.eq(o.one.cost, 20); t.ok(o.one.ok)
	t.eq(o.ten.cost, 650); t.ok(not o.ten.ok, "x10 is red")
	t.eq(o.max.label, "Max x2"); t.eq(o.max.cost, 50); t.ok(o.max.ok)
	local broke = BPM.offers(costs, up, 1, 5, "Max")
	t.ok(not broke.one.ok and not broke.max.ok); t.eq(broke.max.cost, 20, "Max shows the next price when it buys nothing")
	t.eq(BPM.offers(costs, up, 9, 0, "Max").ten.label, "x3", "fewer than ten levels left")
end)

t.test("onb2: a coin correction under a second of income is not a spend; a price is", function()
	local HM = require("../src/Client/UI/HudModel") :: any
	t.eq(HM.classifyCoinChange(100, 98, 0.1, 7.5), "none")
	t.eq(HM.classifyCoinChange(100, 60, 0.1, 7.5), "spend")
end)

t.test("onb2: a phone window fills the screen from the top bar row, and toasts sit in that row off the crosshair", function()
	local Kit7 = require("../src/Client/UI/Kit7") :: any
	for _, v in { { 750, 381 }, { 844, 390 }, { 667, 375 } } do
		local info = L.compute(v[1], v[2], true, nil)
		local old = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local new = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, false, true)
		t.ok(new.h >= old.h and new.w >= old.w and new.y <= 4, v[1] .. ": bigger")
		t.ok(new.y + new.h + Kit7.shellUnder(info.form) <= info.viewH and new.x >= 0 and new.x + new.w <= info.viewW, v[1] .. ": on screen")
	end
	local info = L.compute(750, 323, true, nil)
	local hud = L.hud(info, 6, OPTS)
	local r = L.toastBarLane(info, hud.toasts, 208, 58)
	t.ok(r.x * info.scale >= 208 and r.x + r.w <= info.viewW and r.y < 0, "right of Roblox's buttons, above the HUD")
	t.eq(L.toastBarLane(info, hud.toasts, nil, nil), hud.toasts, "no top bar known: the old lane")
end)

return t.finish()
