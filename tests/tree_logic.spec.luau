--!strict
-- Stat tree server rules (Server/StatTree/TreeLogic): buying, points, respec price and cooldown, the combat
-- provider mapping and the "Coming soon" hold-back list.
local t = require("./lib/t")
local L = require("../src/Server/StatTree/TreeLogic")
local D = require("../src/Shared/Logic/Design4")
local Tree = require("../src/Shared/Config/StatTree") :: any
local Progression = require("../src/Shared/Config/Progression") :: any

local CFG = { D = D, tree = Tree, progression = Progression }

local function profile(over: { [string]: any }?): any
	local p: any = { level = 10, rebirths = 0, bonusPoints = 0, highestStage = 5, ranks = {}, respecs = 0, lastRespecAt = 0 }
	for k, v in over or {} do
		p[k] = v
	end
	return p
end

local function clone(tbl: any): any
	local out = {}
	for k, v in tbl do
		out[k] = if type(v) == "table" then clone(v) else v
	end
	return out
end

t.test("points: level, rebirths and bonus points, less what is spent", function()
	local total, spent, left = L.points(CFG, profile({ ranks = { HeavyPaint = 3, ThickPaint = 1 } }))
	t.eq(total, 9); t.eq(spent, 5); t.eq(left, 4)
	total, spent, left = L.points(CFG, profile({ level = 1, rebirths = 2, bonusPoints = 3 }))
	t.eq(total, 7); t.eq(left, 7)
	local _, _, never = L.points(CFG, profile({ level = 2, ranks = { HeavyPaint = 5 } }))
	t.eq(never, 0, "never negative")
end)

t.test("buy: one rank, the cost comes off, the profile is not mutated", function()
	local p = profile()
	local r = L.buy(CFG, p, "HeavyPaint", true)
	t.ok(r.ok); t.eq(r.code, "Ok"); t.eq(r.rank, 1); t.eq(r.pointsLeft, 8)
	t.eq((r.ranks :: any).HeavyPaint, 1)
	t.eq(p.ranks.HeavyPaint, nil)
	local p2 = profile({ ranks = r.ranks })
	local r2 = L.buy(CFG, p2, "HeavyPaint", true)
	t.eq(r2.rank, 2); t.eq(r2.pointsLeft, 7)
end)

t.test("buy: every refusal has its code and reason", function()
	t.eq(L.buy(CFG, profile(), "Nope", true).code, "Invalid")
	t.eq(L.buy(CFG, profile(), 42, true).code, "Invalid")
	t.eq(L.buy(CFG, profile(), nil, true).code, "Invalid")
	local locked = L.buy(CFG, profile(), "HeavyPaint", false)
	t.eq(locked.code, "Locked"); t.eq(locked.reason, "Feature")
	local req = L.buy(CFG, profile(), "QuickTrigger", true)
	t.eq(req.code, "Locked"); t.eq(req.reason, "Requires")
	local lvl = L.buy(CFG, profile({ level = 7, ranks = { HeavyPaint = 1, QuickTrigger = 1 } }), "SplatCrit", true)
	t.eq(lvl.code, "Locked"); t.eq(lvl.reason, "Level")
	local stage = L.buy(CFG, profile({ highestStage = 2 }), "PackBond", true)
	t.eq(stage.code, "Locked"); t.eq(stage.reason, "Stage")
	t.eq(L.buy(CFG, profile({ ranks = { HeavyPaint = 5 } }), "HeavyPaint", true).code, "MaxLevel")
	t.eq(L.buy(CFG, profile({ level = 1 }), "HeavyPaint", true).code, "NotEnoughPoints")
	-- a 2-point node with 1 point left
	local short = L.buy(CFG, profile({ level = 13, ranks = { HeavyPaint = 5, LongBarrel = 5, QuickTrigger = 1 } }), "ThickPaint", true)
	t.eq(short.code, "NotEnoughPoints")
end)

t.test("buy: a capstone needs both parents and the island", function()
	local ranks = { HeavyPaint = 1, QuickTrigger = 1, LongBarrel = 1, SplatCrit = 1, ThickPaint = 1, BigSplat = 1, Splash = 1, RapidFire = 1 }
	local early = L.buy(CFG, profile({ level = 60, highestStage = 29, ranks = ranks }), "Overcharge", true)
	t.eq(early.code, "Locked"); t.eq(early.reason, "Stage")
	local ok = L.buy(CFG, profile({ level = 60, highestStage = 30, ranks = ranks }), "Overcharge", true)
	t.ok(ok.ok); t.eq(ok.rank, 1)
	local noParent = clone(ranks); noParent.Splash = nil
	local r = L.buy(CFG, profile({ level = 60, highestStage = 30, ranks = noParent }), "Overcharge", true)
	t.eq(r.code, "Locked"); t.eq(r.reason, "Requires")
end)

t.test("a held-back stat cannot be bought and is listed; the live list is empty", function()
	local held = clone(Tree); held.pendingCombatStats = { "TamePower", "AlphaDamage", "Splash", "FleeSlow", "PaintHold", "DodgeDown" }
	local cfg = { D = D, tree = held, progression = Progression }
	t.eq(#L.pendingNodes(held), 7, "Firm Grip, Lasso, Sticky Paint, Alpha Hunter, Tracker, Patience, Splash")
	local r = L.buy(cfg, profile(), "FirmGrip", true)
	t.eq(r.code, "Locked"); t.eq(r.reason, "Soon")
	t.ok(L.buy(cfg, profile(), "HeavyPaint", true).ok)
	t.eq(#L.pendingNodes(Tree), 0, "combat reads every tree stat since feel4b")
	t.ok(L.buy(CFG, profile(), "FirmGrip", true).ok)
end)

t.test("cleanRanks drops unknown ids, fractions and anything over the cap", function()
	local c = L.cleanRanks(Tree, { HeavyPaint = 99, Nope = 3, QuickTrigger = 2.9, LongBarrel = -1, SplatCrit = 0 / 0, Overcharge = "1" })
	t.eq(c.HeavyPaint, 5); t.eq(c.QuickTrigger, 2); t.eq(c.Nope, nil); t.eq(c.LongBarrel, nil); t.eq(c.SplatCrit, nil); t.eq(c.Overcharge, nil)
	t.eq(next(L.cleanRanks(Tree, nil)), nil)
end)

t.test("respec: first free, then 10% of the next gate, never under 500", function()
	t.eq(L.respecCost(Tree, 0, 1e6), 0)
	t.eq(L.respecCost(Tree, 1, 1e6), 100000)
	t.eq(L.respecCost(Tree, 5, 640), 500)
	t.eq(L.respecCost(Tree, 1, 0 / 0), 500)
end)

t.test("respec: refunds everything, counts, and respects the cooldown and the price", function()
	local spentProfile = profile({ ranks = { HeavyPaint = 5, QuickTrigger = 2 } })
	t.eq(L.respec(CFG, profile(), 1000, 0, 1e6).code, "Invalid", "nothing to refund")
	local free = L.respec(CFG, spentProfile, 1000, 0, 1e6)
	t.ok(free.ok); t.eq(free.cost, 0); t.eq(free.refunded, 7); t.eq(free.respecs, 1); t.eq(free.pointsLeft, 9)
	local again = profile({ ranks = { HeavyPaint = 1 }, respecs = 1, lastRespecAt = 1000 })
	local busy = L.respec(CFG, again, 1000 + 599, 1e9, 1e6)
	t.eq(busy.code, "Busy"); t.eq(busy.readyAt, 1600)
	local poor = L.respec(CFG, again, 1600, 99999, 1e6)
	t.eq(poor.code, "NotEnoughCoins"); t.eq(poor.cost, 100000)
	local paid = L.respec(CFG, again, 1600, 100000, 1e6)
	t.ok(paid.ok); t.eq(paid.cost, 100000); t.eq(paid.respecs, 2)
end)

t.test("combat provider: percent for damage, fire rate and range; flat for crit; per-target keys", function()
	local ranks = { HeavyPaint = 5, ThickPaint = 5, Overcharge = 1, QuickTrigger = 5, RapidFire = 5, LongBarrel = 5, SplatCrit = 5, BigSplat = 5,
		FirmGrip = 5, Tracker = 5, AlphaHunter = 5, Splash = 5, Lasso = 5, StickyPaint = 5, Patience = 5 }
	local m = L.combatMods(D.treeStats(Tree, ranks))
	t.near(m.damage.percent :: number, 1.10, 1e-9); t.eq(m.damage.flat, nil)
	t.near(m.fireRate.percent :: number, 0.20, 1e-9)
	t.near(m.range.percent :: number, 0.20, 1e-9)
	t.near(m.critChance.flat :: number, 0.15, 1e-9); t.eq(m.critChance.percent, nil)
	t.near(m.critMultiplier.flat :: number, 0.75, 1e-9)
	t.near(m.tamePower.percent :: number, 0.65, 1e-9)
	t.near(m.alphaDamage.percent :: number, 0.5, 1e-9)
	t.near(m.splash.flat :: number, 0.4, 1e-9)
	t.near(m.fleeSlow.flat :: number, 0.2, 1e-9)
	t.near(m.paintHold.flat :: number, 0.5, 1e-9)
	t.near(m.dodgeDown.flat :: number, 0.2, 1e-9)
	local zero = L.combatMods({ PaintDamage = 0 / 0, FireRate = -1 })
	t.eq(zero.damage.percent, 0); t.eq(zero.fireRate.percent, 0); t.eq(zero.critChance.flat, 0)
end)

t.test("per-target totals stay inside combat's caps at full ranks", function()
	local Combat = require("../src/Shared/Config/Combat") :: any
	local all = {}
	for _, n in Tree.nodes do
		all[n.id] = n.maxRank
	end
	local m = L.combatMods(D.treeStats(Tree, all)) :: any
	for key, cap in Combat.blaster.targetCaps do
		local v = (m[key].flat or 0) + (m[key].percent or 0)
		t.ok(v > 0 and v <= cap, key .. " " .. tostring(v) .. " within " .. tostring(cap))
	end
end)

t.test("signature changes with the ranks and ignores junk", function()
	t.eq(L.signature(Tree, {}), ""); t.eq(L.signature(Tree, nil), "")
	local a = L.signature(Tree, { HeavyPaint = 2, QuickTrigger = 1 })
	t.ok(a ~= L.signature(Tree, { HeavyPaint = 3, QuickTrigger = 1 }))
	t.eq(a, L.signature(Tree, { QuickTrigger = 1, HeavyPaint = 2, Nope = 4 }))
end)

return t.finish()
