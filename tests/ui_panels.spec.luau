--!strict
local t = require("./lib/t")
local PM = require("../src/Client/UI/PanelModels")
local Creatures = require("../src/Shared/Config/Creatures")
local Islands = require("../src/Shared/Config/Islands")
local Rarities = require("../src/Shared/Config/Rarities")
local Economy = require("../src/Shared/Config/Economy")
local Products = require("../src/Shared/Config/Products")
local Eggs = require("../src/Shared/Config/Eggs")
local Copy = require("../src/Client/UI/Copy")
local StandInfo = require("../src/Client/UI/StandInfo")
local Upgrades = require("../src/Shared/Config/Upgrades")

local rarityById: any = {}
for _, r in Rarities do rarityById[r.id] = r end
local eggById: any = {}
for _, e in Eggs.Eggs do eggById[e.id] = e end

t.test("index groups by island and counts found", function()
	local state: any = { index = { PuffBun = { count = 3, firstAt = 1, finishes = { None = true, Prism = true } } }, indexRewards = {} }
	local groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	t.eq(groups[1].id, "Meadow")
	t.eq(groups[#groups].id, "Special")
	t.eq(groups[1].found, 1)
	t.ok(groups[1].total >= 4)
	-- Meadow has more Commons since the world spec (4.3), so find PuffBun by id rather than position.
	local bun: any = nil
	for _, e in groups[1].entries do
		if e.id == "PuffBun" then bun = e end
	end
	t.ok(bun ~= nil, "PuffBun in the Meadow group")
	t.eq(bun.id, "PuffBun"); t.ok(bun.found); t.eq(bun.count, 3); t.eq(bun.finishes, 2)
	t.ok(not groups[1].claimable)
	local f, total = PM.indexTotals(groups)
	t.eq(f, 1)
	t.eq(total, #Creatures)
end)

t.test("index set reward becomes claimable once every Common to Legendary is found", function()
	local state: any = { index = {}, indexRewards = {} }
	for _, c in Creatures do
		if c.island == "Meadow" then state.index[c.id] = { count = 1, firstAt = 1, finishes = {} } end
	end
	local g = PM.index(state, Creatures :: any, Islands :: any, rarityById)[1]
	t.ok(g.complete and g.claimable)
	state.indexRewards.Meadow = true
	g = PM.index(state, Creatures :: any, Islands :: any, rarityById)[1]
	t.ok(g.claimed and not g.claimable)
	local special = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	t.ok(not special[#special].hasReward)
end)

t.test("rebirth view with the fallback maths", function()
	-- Economy rebase (world spec 4.5.4): cost = 2e8 x 6 ^ rebirths, so the second rebirth costs 1.2e9.
	local v = PM.rebirth({ rebirths = 1, coins = 6e8 }, Economy, PM.fallbackRebirth)
	t.eq(v.cost, 1.2e9)
	t.eq(v.multiplier, 1.5); t.eq(v.nextMultiplier, 2)
	t.ok(not v.canAfford); t.near(v.ratio, 0.5, 1e-9)
	t.ok(PM.rebirth({ rebirths = 0, coins = 2e8 }, Economy, PM.fallbackRebirth).canAfford)
end)

local DAY = 86400
t.test("daily: first ever claim is day 1 and claimable", function()
	local d = PM.daily({ daily = { streak = 0, lastClaimDay = 0 } }, Economy.dailyGift, 20000 * DAY + 5, 4)
	t.eq(d.day, 1); t.ok(d.claimable)
	t.eq(d.days[1].status, "today"); t.eq(d.days[2].status, "locked")
	t.eq(d.days[1].amount, 2400) -- 600 s of 4/s
	t.eq(d.days[2].minutes, 10)
	t.eq(d.days[4].eggId, "CandyPod")
end)

t.test("daily: streak continues the next UTC day, resets after a gap, locks after claiming", function()
	local today = 20000
	local cont = PM.daily({ daily = { streak = 3, lastClaimDay = today - 1 } }, Economy.dailyGift, today * DAY, 0)
	t.eq(cont.day, 4); t.eq(cont.days[3].status, "claimed"); t.eq(cont.days[4].status, "today")
	t.eq(cont.days[1].amount, 100, "minimum applies at zero income")
	local gap = PM.daily({ daily = { streak = 3, lastClaimDay = today - 2 } }, Economy.dailyGift, today * DAY, 0)
	t.eq(gap.day, 1)
	local done = PM.daily({ daily = { streak = 3, lastClaimDay = today } }, Economy.dailyGift, today * DAY + 100, 0)
	t.ok(done.claimedToday and not done.claimable)
	t.eq(done.days[3].status, "claimed"); t.eq(done.days[4].status, "locked")
	local wrap = PM.daily({ daily = { streak = 7, lastClaimDay = today - 1 } }, Economy.dailyGift, today * DAY, 0)
	t.eq(wrap.day, 1, "day 8 wraps to day 1")
	local wrapped = PM.daily({ daily = { streak = 8, lastClaimDay = today } }, Economy.dailyGift, today * DAY, 0)
	t.eq(wrapped.day, 1, "streak 8 claimed today shows day 1")
	t.ok(wrapped.claimedToday)
end)

t.test("offline popup only above the minimum away time", function()
	t.ok(PM.offline({ offline = { pendingCoins = 500, pendingSeconds = 3600 } }, 120).show)
	t.ok(not PM.offline({ offline = { pendingCoins = 500, pendingSeconds = 60 } }, 120).show)
	t.ok(not PM.offline({ offline = { pendingCoins = 0, pendingSeconds = 9999 } }, 120).show)
end)

t.test("shop never offers an unset robloxId", function()
	local unset: any = {}
	for _, p in Products :: any do table.insert(unset, table.clone(p)); unset[#unset].robloxId = 0 end
	local rows = PM.shop(unset, { DoubleCoins = true })
	t.eq(#rows, #Products)
	for _, r in rows do
		t.ok(not r.buyable, r.id .. " has robloxId 0 so it is not buyable")
	end
	t.ok(rows[1].owned)
	local live: any = { { id = "X", kind = "Product", displayName = "X", priceRobux = 5, robloxId = 123, grants = "" } }
	t.ok(PM.shop(live, {})[1].buyable)
end)

t.test("shop shows player copy, never the Products grants spec", function()
	local rows = PM.shop(Products :: any, {}, Copy.shopBlurbs)
	-- PetSlots (world spec 8.4) is a new contract product; Interface adds its shop copy with the Pets tab.
	local pendingCopy: { [string]: boolean } = { PetSlots = Copy.shopBlurbs.PetSlots == nil }
	for i, r in rows do
		local p: any = Products[i]
		t.ok(r.blurb ~= "" or pendingCopy[r.id], r.id .. " needs player copy")
		t.ok(r.blurb ~= p.grants, r.id .. " blurb is the grants spec")
		t.ok(not string.find(string.lower(r.blurb), "bot"), r.id .. " says bot")
		t.ok(not string.find(r.blurb, "%d%d?x%d"), r.id .. " reads like a spec")
	end
	t.eq(rows[2].blurb, "Tags the nearest creature while you stand still.")
	-- no copy for an id means no blurb at all, not the spec text
	t.eq(PM.shop(Products :: any, {})[1].blurb, "")
end)

t.test("pod shop rows", function()
	local slots = { { eggId = "MeadowPod", stock = 3, price = 150 }, { eggId = "CandyPod", stock = 0, price = 2500 }, { eggId = "Nope", stock = 1, price = 1 } }
	local m = PM.eggs(slots, eggById, 200, 1000, 940)
	t.eq(#m.rows, 2)
	t.ok(m.rows[1].canAfford); t.ok(m.rows[2].soldOut and not m.rows[2].canAfford)
	t.eq(m.restockIn, 60)
	t.eq(#PM.eggs(nil, eggById, 0, 0, 0).rows, 0)
end)

t.test("stand fallback formulas match the Upgrades.luau note for every upgrade", function()
	for _, u in Upgrades do
		t.eq(StandInfo.fallbackCosts.upgradeValue(u :: any, 1), u.base)
		t.eq(StandInfo.fallbackCosts.upgradeCost(u :: any, 2), u.costBase)
	end
end)

t.test("index boost readout counts claimed sets", function()
	local state: any = { index = {}, indexRewards = { Meadow = true, Candy = true } }
	local groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	local boost, n = PM.indexBoost(groups, Economy.indexSetBoost)
	t.eq(n, 2)
	t.near(boost, 2 * Economy.indexSetBoost, 1e-9)
end)

return t.finish()
