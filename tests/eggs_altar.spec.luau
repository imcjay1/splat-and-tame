--!strict
-- 16 Dec egg altar rework: no stock, multi-open (Open 3 / Max, capped), 2.5x prices, Rare-and-better boost, the
-- panel staying open, the panel layout at four screens, and the hatch tier by rarity.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Spacing = require("./lib/spacing")
local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt
local AltarModel = require("../src/Client/UI/AltarModel")
local HatchModel = require("../src/Client/UI/HatchModel")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
K.use(T)
local L = require("../src/Client/UI/Layout")
local fs = require("@lune/fs")

local function rankOf(r: string): number
	return Config.RarityById[r].rank
end

------------------------------------------------------------------------ server
t.test("altars never sell out: ten in a row, no stock kept", function()
	local s, ctx = newSession(), ctxAt(NOW, 5)
	Env.openStages(s, 5)
	local price = Config.StageEggById.WindmillPod.price
	s.data.coins = price * 10
	for i = 1, 10 do
		t.ok(E.buyStageEgg(s, ctx, "Meadow_05").ok, "egg " .. i)
	end
	t.eq(s.data.eggShop.bought["stage:Meadow_05"], nil)
	t.eq(Config.Eggs.StageShop.stockPerRestock, nil, "the stock field is gone")
	local remotes = require("../src/Shared/Contracts/Remotes")
	t.ok(string.find(remotes.BuyStageEgg.notes, "never sell out", 1, true) ~= nil)
end)

t.test("buyStageEggs: opens up to count, stops at the coins, refuses past the cap", function()
	local s, ctx = newSession(), ctxAt(NOW, 5)
	Env.openStages(s, 5)
	local price = Config.StageEggById.WindmillPod.price
	local cap = Config.Eggs.Hatch.maxPerBuy
	t.eq(cap, 10)
	t.eq(E.buyStageEggs(s, ctx, "Meadow_05", cap + 1).code, "Invalid", "past the cap")
	t.eq(E.buyStageEggs(s, ctx, "Meadow_05", 0).code, "Invalid")
	t.eq(E.buyStageEggs(s, ctx, "Meadow_05", 1.5).code, "Invalid")
	t.eq(E.buyStageEggs(s, ctx, "Meadow_05", 3).code, "NotEnoughCoins", "nothing bought: refused")
	s.data.coins = price * 3
	local r = E.buyStageEggs(s, ctx, "Meadow_05", 3)
	t.ok(r.ok); t.eq(#r.data.tames, 3); t.eq(r.data.stopped, nil)
	s.data.coins = price * 4 + 1
	local m = E.buyStageEggs(s, ctx, "Meadow_05", cap)
	t.ok(m.ok); t.ok(#m.data.tames >= 4, "Max: at least what the coins paid for (first catches may add coins)")
	t.eq(m.data.stopped, "NotEnoughCoins")
	t.ok(s.data.coins < price)
	t.eq(E.buyStageEggs(s, ctx, "Meadow_02", 1).code, "Invalid", "no altar")
end)

t.test("pity keeps counting altar eggs", function()
	local s, ctx = newSession(), ctxAt(NOW, 5)
	Env.openStages(s, 5)
	s.data.coins = Config.StageEggById.WindmillPod.price * 5
	local before = s.data.pity.sinceLegendary or 0
	local legend = 0
	for _ = 1, 5 do
		local r = E.buyStageEgg(s, ctx, "Meadow_05")
		if rankOf(r.data.rarity) >= 5 then
			legend += 1
		end
	end
	if legend == 0 then
		t.eq(s.data.pity.sinceLegendary, before + 5)
	end
end)

t.test("prices: about 2.5x (one gate per egg) and within the budget rules", function()
	local frac = Config.Eggs.StageShop.priceGateFraction
	t.ok(frac >= 0.4 * 2 and frac <= 0.4 * 3, "2 to 3x the old 0.4")
	for _, e in Config.Eggs.StageEggs do
		local g = Config.StageById[e.stageId].gate[1].amount
		t.ok(math.abs(e.price - frac * g) <= 0.05 * frac * g, e.id)
		t.eq(e.price, Logic.EggShop.sig2(e.price), e.id .. " two significant figures")
	end
	t.eq(Config.StageEggById.WindmillPod.price, 9200)
	-- every gate costs more than the altar egg before it never: an egg never costs more than its own gate
	for _, e in Config.Eggs.StageEggs do
		t.ok(e.price <= 1.05 * Config.StageById[e.stageId].gate[1].amount, e.id .. " at most its gate")
	end
	local Budget = Logic.EconBudget
	t.eq(#Budget.check(Config.EconBudget), 0, "the reward budget still checks out")
end)

------------------------------------------------------------------------ odds
t.test("odds: Rare and better +20% relative weight; others unchanged; chances sum to 1", function()
	local stage = Config.StageById.Meadow_10
	local boost = Config.Eggs.StageShop.rareWeightBoost
	t.near(boost, 1.2, 1e-9)
	local w = Logic.EggShop.boostWeights(Config.Rarities, stage.rarityWeights, boost, 3)
	for id, v in stage.rarityWeights do
		local want = if rankOf(id) >= 3 then v * 1.2 else v
		t.near(w[id], want, 1e-9, id)
	end
	t.ok(w ~= stage.rarityWeights, "a fresh table")
	local function rarityOf(id: string): string?
		local c = Config.CreatureById[id]
		return if c then c.rarity else nil
	end
	local plain = AltarModel.odds(Config.Rarities, stage.rarityWeights, stage.species, rarityOf, 1, 3, 1)
	local boosted = AltarModel.odds(Config.Rarities, stage.rarityWeights, stage.species, rarityOf, boost, 3, 1)
	local sum, rareP, rareB = 0, 0, 0
	for i, row in boosted do
		sum += row.p
		if row.rank >= 3 then
			rareB += row.p
			rareP += plain[i].p
		end
	end
	t.near(sum, 1, 1e-9)
	t.ok(rareB > rareP, "Rare and better are likelier at the altar")
	t.ok(rareB < rareP * 1.2 + 1e-9, "but only slightly (normalised)")
	for i = 2, #boosted do
		t.ok(boosted[i].rank > boosted[i - 1].rank, "lowest first")
	end
	-- the new-species marker: nothing found = every open is new; everything found = 0
	t.near(AltarModel.newChance(boosted, stage.species, rarityOf, function() return false end), 1, 1e-9)
	t.eq(AltarModel.newChance(boosted, stage.species, rarityOf, function() return true end), 0)
end)

------------------------------------------------------------------------ panel model
t.test("Open 1 / 3 / Max: affordability and the cap", function()
	local cap, price = 10, 100
	t.eq(AltarModel.count(250, price, 3, cap), 2)
	t.eq(AltarModel.count(5000, price, math.huge, cap), 10, "Max is capped")
	t.eq(AltarModel.count(50, price, 1, cap), 0)
	t.eq(Logic.EggShop.altarCount(5000, price, math.huge, cap), 10, "the server's rule agrees")
	t.eq(Logic.EggShop.altarCount(250, price, 3, cap), 2)
	local b = AltarModel.buttons(250, price, cap, 3)
	t.eq(b[1].id, "one"); t.ok(b[1].enabled); t.eq(b[1].cost, 100)
	t.eq(b[2].id, "three"); t.ok(not b[2].enabled, "Open 3 needs all three"); t.eq(b[2].cost, 300)
	t.eq(b[3].id, "max"); t.ok(b[3].enabled); t.eq(b[3].count, 2); t.eq(b[3].cost, 200)
	local rich = AltarModel.buttons(1e6, price, cap, 3)
	t.eq(rich[3].count, 10); t.eq(rich[3].cost, 1000)
	local poor = AltarModel.buttons(0, price, cap, 3)
	for _, x in poor do
		t.ok(not x.enabled and x.cost > 0, x.id .. ": greyed with its price still shown")
	end
	for _, x in AltarModel.buttons(1e6, price, cap, 3, true) do
		t.ok(not x.enabled, "locked stage")
	end
end)

t.test("the panel stays open after a hatch, and after a refusal", function()
	local keys = { NotEnoughCoins = "NotEnoughCoins" }
	local one = AltarModel.afterOpen({ ok = true, data = { tames = { { uid = "a", rarity = "Rare" } } } }, keys)
	t.ok(one.stayOpen); t.eq(one.mode, "one"); t.eq(#one.results, 1); t.eq(one.toast, nil)
	local many = AltarModel.afterOpen({ ok = true, data = { tames = { { uid = "a" }, { uid = "b" }, { uid = "c" } } } }, keys)
	t.ok(many.stayOpen); t.eq(many.mode, "grid")
	local no = AltarModel.afterOpen({ ok = false, code = "NotEnoughCoins" }, keys)
	t.ok(no.stayOpen); t.eq(no.toast, "NotEnoughCoins"); t.eq(#no.results, 0)
	t.ok(AltarModel.afterOpen(nil, keys).stayOpen)
	-- the panel itself: the only api.close() is the missing-egg guard, never after a buy
	local src = fs.readFile("src/Client/UI/Panels/StageEgg.luau")
	local _, n = string.gsub(src, "api%.close%(%)", "")
	t.eq(n, 1)
	t.ok(string.find(src, "\"BuyStageEggs\"", 1, true) ~= nil)
	t.ok(string.find(src, "OutOfStock", 1, true) == nil and string.find(src, "Sold out", 1, true) == nil)
end)

t.test("Auto: keeps going while affordable, stops on the player, coins, Legendary+ or a new species", function()
	local go, why = AltarModel.autoStep(true, 500, 100, nil, rankOf, 5)
	t.ok(go and why == nil)
	t.eq(select(2, AltarModel.autoStep(false, 500, 100, nil, rankOf, 5)), "Player")
	t.eq(select(2, AltarModel.autoStep(true, 50, 100, nil, rankOf, 5)), "Coins")
	t.eq(select(2, AltarModel.autoStep(true, 500, 100, { { rarity = "Legendary" } }, rankOf, 5)), "Rare")
	t.eq(select(2, AltarModel.autoStep(true, 500, 100, { { rarity = "Common", isNewToIndex = true } }, rankOf, 5)), "NewSpecies")
end)

t.test("layout: fits 667x375, 844x390, 1366x1024 and 1920x1080 with drawn gaps, nothing clipped", function()
	local sizes = {
		{ name = "phone 667x375", w = 667, h = 375, touch = true },
		{ name = "phone 844x390", w = 844, h = 390, touch = true },
		{ name = "tablet 1366x1024", w = 1366, h = 1024, touch = true },
		{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
		{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
		{ name = "portrait 390x844", w = 390, h = 844, touch = true },
	}
	local b = { card = K.bleed("card"), button = K.bleed("button"), chip = K.bleed("chip") }
	for _, size in sizes do
		local info = L.compute(size.w, size.h, size.touch, nil)
		local form = info.form
		local sz = {
			heading = T.type("heading", form), label = T.type("label", form), chip = T.pick(T.component.chip.height, form),
			button = T.pick(T.component.button.height.medium, form), touch = L.minTouch(info.scale),
		}
		local c = T.popupCoverage[form] or T.popupCoverage.phone
		local estW = math.max(math.floor(info.viewW * c.w), K.POPUP_MIN.w) - 2 * T.pick(T.component.panel.padding, form)
		local body = AltarModel.bodyHeight(sz, b, 5, estW)
		local shell = K.shell(form, info.viewW, info.viewH, info.scale, info.margin, nil, true, body)
		local bands = K.bands(shell, false, false, 0)
		local W, H = bands.contentW, bands.contentH
		local lay = AltarModel.layout(W, H, sz, b, 5)
		local items = {
			{ name = "egg", rect = lay.egg, bleed = b.card },
			{ name = "odds title", rect = lay.oddsTitle },
			{ name = "new marker", rect = lay.newMark, bleed = b.chip },
			{ name = "Open 1", rect = lay.one, bleed = b.button },
			{ name = "Open 3", rect = lay.three, bleed = b.button },
			{ name = "Open Max", rect = lay.max, bleed = b.button },
			{ name = "auto", rect = lay.auto },
			{ name = "auto label", rect = lay.autoLabel },
		}
		for i, r in lay.chips do
			table.insert(items, { name = "chip " .. i, rect = r, bleed = b.chip })
		end
		local where = size.name .. " (body " .. W .. "x" .. H .. ")"
		Spacing.check(t, where, items :: any, 8)
		Spacing.inside(t, where, items :: any, { x = 0, y = 0, w = W, h = H }, 0, { "left", "right", "top", "bottom" })
		t.ok(lay.one.h >= sz.touch, where .. ": Open buttons are touch targets")
		t.ok(lay.art.w >= 72, where .. ": the egg is large (" .. lay.art.w .. ")")
		-- no big empty space: the content fills at least 70% of the body height
		local bottom = 0
		for _, it in items do
			bottom = math.max(bottom, it.rect.y + it.rect.h)
		end
		t.ok(bottom >= 0.7 * H, where .. ": content reaches " .. bottom .. " of " .. H)
		-- the card stays on screen, clear of the top and bottom HUD margins
		t.ok(shell.y >= info.margin.top - 0.01 and shell.y + shell.h <= info.viewH - info.margin.bottom + 0.01, where .. ": on screen")
	end
end)

------------------------------------------------------------------------ hatch tiers
t.test("hatch: the animation tier follows the rarity", function()
	local function res(r: string, extra: any?): any
		local x = { uid = "u", creatureId = "PuffBun", rarity = r }
		for k, v in extra or {} do
			x[k] = v
		end
		return x
	end
	local want = { Common = "Common", Uncommon = "Uncommon", Rare = "Rare", Epic = "Epic", Legendary = "Legendary", Mythic = "Legendary", Secret = "Legendary" }
	for r, tier in want do
		local p = HatchModel.plan(res(r), rankOf)
		t.eq(p.tier, tier, r)
		t.eq(HatchModel.tierOf(rankOf(r)), tier)
	end
	t.eq(HatchModel.plan(res("Rare"), rankOf, { nest = true }).tier, "Rare", "a nested open is bigger, not a higher tier")
	local common, unc = HatchModel.plan(res("Common"), rankOf), HatchModel.plan(res("Uncommon"), rankOf)
	local rare, epic, leg = HatchModel.plan(res("Rare"), rankOf), HatchModel.plan(res("Epic"), rankOf), HatchModel.plan(res("Legendary"), rankOf)
	t.ok(common.confetti > 0 and #common.cracks == 1, "Common: a quick crack and confetti")
	t.ok(unc.shake > common.shake and unc.wobbleMax > common.wobbleMax, "Uncommon: a stronger shake")
	t.ok(rare.fx.glowCracks and rare.fx.beam and rare.pauseEnd > rare.pauseStart, "Rare: glowing cracks, a beam, a build-up")
	t.ok(epic.fx.darken > 0 and epic.fx.rise > 0 and epic.fx.spin and epic.fx.punch > 0, "Epic: darken, rise, spin, punch")
	t.ok(leg.fx.banner and leg.fx.gold and leg.fx.slowmo < 1, "Legendary: banner, gold rays, slow motion")
	t.ok(not rare.fx.banner and not epic.fx.banner)
	t.ok(HatchModel.plan(res("Common", { finish = "Golden" }), rankOf).sparkle, "Gold: sparkle pass")
	t.ok(not common.sparkle)
	local reduced = HatchModel.plan(res("Epic"), rankOf, { reduced = true })
	t.eq(reduced.shake, 0, "reduced motion keeps phones calm")
end)

t.test("grid reveal: up to ten tiles on a phone, best last, big moment only when it earns one", function()
	local list = {}
	for i = 1, 10 do
		table.insert(list, { uid = string.format("u%02d", i), creatureId = "PuffBun", rarity = if i == 4 then "Epic" else "Common" })
	end
	local g = HatchModel.grid(list, rankOf, 844, 390, 44)
	t.eq(#g.cells, 10)
	t.eq(g.order[g.bestIndex].rarity, "Epic", "the best pull is last")
	for i, c in g.cells do
		t.ok(c.x >= 0 and c.y >= 0 and c.x + c.w <= 844 and c.y + c.h <= 390 - 44, "tile " .. i .. " on screen")
		for j = i + 1, #g.cells do
			local d = g.cells[j]
			local apart = d.x >= c.x + c.w + 8 or c.x >= d.x + d.w + 8 or d.y >= c.y + c.h + 8 or c.y >= d.y + d.h + 8
			t.ok(apart, "tiles " .. i .. " and " .. j .. " do not touch")
		end
	end
	t.ok(HatchModel.bigMoment(list[4], rankOf))
	t.ok(not HatchModel.bigMoment(list[1], rankOf))
	t.ok(HatchModel.SKIP_AFTER == 0.6 and HatchModel.HOLD_SPEED > 1)
end)

return t.finish()
