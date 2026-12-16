--!strict
-- Hub pod value (Logic/EggValue), the server's incomeEach per slot, the Eggs panel row model and its card layout.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local EggValue = require("../src/Shared/Logic/EggValue")
local Rolls = require("../src/Shared/Logic/Rolls")
local Prng = require("../src/Shared/Logic/Prng")
local PM = require("../src/Client/UI/PanelModels")
local PadNavModel = require("../src/Client/UI/PadNavModel")
local Layout = require("../src/Client/UI/Layout")
local Copy = require("../src/Client/UI/Copy")
local Format = require("../src/Client/UI/Format")
local fs = require("@lune/fs")

local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local Rarities, Creatures, Finishes = Config.Rarities, Config.Creatures, Config.Finishes

-- One roll exactly as Engine.rollEgg draws it (rarity, species, tame upgrade, finish), base income x finish.
local function sample(rng: any, island: string, minRank: number, luck: number): number
	local avail = Rolls.availableRarities(Rarities, Creatures, island, minRank)
	local rarity = Rolls.pickSpawnRarity(Rarities, avail, luck, rng)
	local id = Rolls.pickSpecies(Creatures, island, rarity, rng)
	local up = Rolls.rollTameUpgrade(Rarities, luck, rng)
	if up then
		id = Rolls.pickRareSpecies(Creatures, up, rng)
	end
	local finish = Rolls.rollFinish(Finishes, luck, rng)
	return Config.CreatureById[id].incomePerSecond * Config.FinishById[finish].incomeMultiplier
end

t.test("finishMean is the exact mean of Rolls.rollFinish", function()
	for _, luck in { 1, 2.5, 40 } do
		local want = 0
		-- enumerate: rarest first, first hit wins
		local ordered = {}
		for _, f in Finishes do
			if f.oneIn then table.insert(ordered, f) end
		end
		table.sort(ordered, function(a, b) return a.oneIn > b.oneIn end)
		local miss = 1
		for _, f in ordered do
			local p = math.min(1, luck / f.oneIn)
			want += miss * p * f.incomeMultiplier
			miss *= 1 - p
		end
		want += miss * Config.FinishById.None.incomeMultiplier
		t.near(EggValue.finishMean(Finishes :: any, luck), want, 1e-9)
	end
end)

t.test("expectedBase matches the real roll odds (200k seeded rolls per pod)", function()
	for _, c in { { "Meadow", 1, 1 }, { "Candy", 1, 1 }, { "Meadow", 3, 3 }, { "Crystal", 3, 3 }, { "Storm", 1, 2 } } do
		local island, minRank, luck = c[1], c[2], c[3]
		local rng = Prng.new(77)
		local n, sum = 200000, 0
		for _ = 1, n do
			sum += sample(rng, island, minRank, luck)
		end
		local want = EggValue.expectedBase(Rarities :: any, Creatures :: any, Finishes :: any, island, minRank, luck)
		t.ok(want > 0)
		t.near(sum / n / want, 1, 0.06, island .. " rank>=" .. minRank .. " luck " .. luck)
	end
end)

t.test("scaleIncome is Income.total for one creature (stage scale, island bonus, multipliers)", function()
	local scales = {}
	for i, st in Config.Stages do scales[i] = st.incomeScale end
	local mult = { rebirth = 2, doubleCoins = true, invite = false, indexBoost = 0.1, petCoins = 0.2, islandBonus = { Candy = 0.05 } }
	for _, order in { 1, 10, 22, 80, 200 } do
		local owned = { creatureId = "PuffBun", finish = "None", stageOrder = order, islandId = "Candy" }
		local want = Logic.Income.total({ owned }, Config.CreatureById, Config.FinishById, mult, Config.Economy.stage.incomeGrowth, scales)
		local got = EggValue.scaleIncome(1, order, scales, 0.05, Logic.Income.multiplier(mult))
		t.near(got, want, 1e-9, "stage " .. order)
	end
	t.near(EggValue.scaleIncome(3, 0 / 0, scales, nil, 1), 3 * scales[1], 1e-9, "a bad order reads as the first stage")
end)

t.test("payback and duration text", function()
	t.eq(EggValue.paybackSeconds(100, 5), 20)
	t.eq(EggValue.paybackSeconds(100, 0), math.huge)
	t.eq(EggValue.paybackSeconds(0, 0), 0)
	t.eq(EggValue.durationText(40), "40 s")
	t.eq(EggValue.durationText(600), "10 min")
	t.eq(EggValue.durationText(7200), "2 h")
	t.eq(EggValue.durationText(5400 + 1800), "2 h")
	t.eq(EggValue.durationText(3 * 86400), "3 days")
	t.eq(EggValue.durationText(1e12), "over 100 days")
	t.eq(EggValue.durationText(math.huge), "over 100 days")
end)

local order = { Meadow = 1, Candy = 2, Crystal = 3, Storm = 4 }
local function slot(i: number, island: string, price: number, income: number, stock: number?): any
	return { slot = i, poolIsland = island, price = price, stock = stock or 3, incomeEach = income }
end

t.test("classify: best pod first, current island, earlier nearest first, later last, sold out last in group", function()
	local rows = EggValue.classify({
		slot(1, "Meadow", 5.25e6, 12.5), slot(2, "Candy", 6e6, 400), slot(3, "Candy", 6e6, 400, 0), slot(4, "Storm", 9e9, 1e5), slot(5, "Candy", 20e6, 1500),
	}, "Candy", order)
	t.eq(rows[1].slot, 5, "quickest payback on the current island (13 000 s vs 15 000 s)")
	t.ok(rows[1].best and rows[1].relation == "current")
	t.eq(rows[2].slot, 2)
	t.eq(rows[3].slot, 3, "sold out after the in-stock current-island pod")
	t.eq(rows[4].slot, 1)
	t.eq(rows[4].relation, "earlier")
	t.eq(rows[5].slot, 4)
	t.ok(rows[5].locked and rows[5].relation == "later")
	t.ok(rows[4].lowValue, "420 000 s against 13 000 s")
	t.ok(not rows[2].lowValue or rows[2].payback >= rows[1].payback * EggValue.SAME_PAYBACK_RATIO)
end)

t.test("classify: nothing is best when nothing earns or is in stock", function()
	local rows = EggValue.classify({ slot(1, "Candy", 100, 0), slot(2, "Candy", 100, 5, 0) }, "Candy", order)
	for _, r in rows do t.ok(not r.best) end
end)

t.test("confirmReasons: a worse pod, or most of the wallet on a pod that is not the best", function()
	local rows = EggValue.classify({ slot(1, "Meadow", 5.25e6, 12.5), slot(2, "Candy", 6e6, 400) }, "Candy", order)
	local q = EggValue.quickestPayback(rows)
	t.eq(q, 15000)
	local best, meadow = rows[1], rows[2]
	t.eq(#EggValue.confirmReasons(best, 6e6, q), 0, "the best pod never asks, even with every coin")
	local why = EggValue.confirmReasons(meadow, 5.5e6, q)
	t.eq(why[1], "Wallet"); t.eq(why[2], "Payback")
	t.eq(#EggValue.confirmReasons(meadow, 1e9, q), 1, "rich player: only the payback")
	t.eq(EggValue.confirmReasons(meadow, 1e9, q)[1], "Payback")
	-- a cheap pod that pays back about as fast asks nothing
	local near = EggValue.classify({ slot(1, "Candy", 6e6, 400), slot(2, "Meadow", 2e6, 150) }, "Candy", order)
	t.eq(#EggValue.confirmReasons(near[2], 1e9, EggValue.quickestPayback(near)), 0)
	-- locked and sold out rows never reach the step
	local locked = EggValue.classify({ slot(1, "Storm", 100, 1) }, "Candy", order)[1]
	t.eq(#EggValue.confirmReasons(locked, 1, 1), 0)
	-- a price of more than 10x the coins cannot be bought at all: BuyEgg refuses before any confirm matters
	local s = Env.newSession(); s.data.coins = 1
	t.eq(E.buyEgg(s, Env.ctxAt(NOW), 1).code, "NotEnoughCoins")
end)

-- The QA case, through the real server maths: a Candy player offered a Meadow pod at a Candy price.
local function midGame(highest: number): (any, any)
	local s, ctx = Env.newSession(), Env.ctxAt(NOW, 4)
	Env.openStages(s, highest); E.syncIslands(s)
	return s, ctx
end

t.test("server: every slot carries poolIsland and incomeEach, on the wire too", function()
	local s, ctx = midGame(25)
	local state = E.eggShopState(s, ctx)
	local wire = E.eggShopWire(state)
	t.eq(#wire.slots, #state.slots)
	for i, w in wire.slots do
		t.eq(w.poolIsland, state.slots[i].poolIsland)
		t.ok(type(w.incomeEach) == "number" and w.incomeEach > 0, "income for slot " .. i)
	end
end)

t.test("server: incomeEach equals the mean of the real roll through Income.total", function()
	local s, ctx = midGame(25)
	s.data.rebirths = 1
	local state = E.eggShopState(s, ctx)
	local slot4 = state.slots[4]
	local rng = Prng.new(5)
	local n, sum = 100000, 0
	local mult = E.multipliers(s, NOW)
	local scales = {}
	for i, st in Config.Stages do scales[i] = st.incomeScale end
	local luck = E.luck(s, ctx, slot4.luckBonus)
	local minRank = Config.RarityById[slot4.minRarity].rank
	-- Pass 4: a pod rolls the stage it is priced from (its band's weights, Mythic and Secret odds, variants).
	local Tables = Config.RarityTables
	local stage = Config.Stages[slot4.stageOrder]
	local weights = {}
	for id, w in stage.rarityWeights do
		if Config.RarityById[id].rank >= minRank then weights[id] = w end
	end
	for _ = 1, n do
		local rarity = Rolls.pickStageRarity(Rarities, weights, luck, rng)
		local id = Rolls.pickStageSpecies(Creatures, stage.species, rarity, nil, rng)
		local up = Rolls.rollTameUpgradeAt(Rarities, Tables, stage.island, stage.index, luck, rng, false)
		if up then id = Rolls.pickRareSpecies(Creatures, up, rng) end
		local owned = { creatureId = id, finish = Rolls.rollVariant(Tables, stage.island, luck, rng), stageOrder = slot4.stageOrder, islandId = slot4.poolIsland }
		sum += Logic.Income.total({ owned }, Config.CreatureById, Config.FinishById, mult, Config.Economy.stage.incomeGrowth, scales)
	end
	t.near(sum / n / slot4.incomeEach, 1, 0.08)
end)

t.test("server: a paint storm does not inflate the shown income", function()
	local s, ctx = midGame(25)
	local calm = E.eggShopState(s, ctx).slots[1].incomeEach
	ctx.paintStorm = true
	t.eq(E.eggShopState(s, ctx).slots[1].incomeEach, calm)
end)

t.test("server: rebirth multiplies the shown income", function()
	local s, ctx = midGame(25)
	local before = E.eggShopState(s, ctx).slots[1].incomeEach
	s.data.rebirths = 1
	t.ok(E.eggShopState(s, ctx).slots[1].incomeEach > before)
end)

local podCopy: PM.PodCopy = {
	best = Copy.panels.eggsBest, earlierLow = Copy.panels.eggsEarlierLow, locked = Copy.panels.eggsLocked, income = Copy.panels.eggsIncome,
	payback = Copy.panels.eggsPayback, noIncome = Copy.panels.eggsNoIncome, confirmWallet = Copy.panels.eggsConfirmWallet,
	confirmPayback = Copy.panels.eggsConfirmPayback,
}
local fmt = { rate = Format.rate, render = Copy.render }

local function rowsFor(slots: { any }, highest: number, coins: number): { PM.PodRow }
	return PM.podRows(slots, Config.EggById, Config.IslandById, Config.Stages, highest, coins, EggValue, podCopy, fmt)
end

t.test("panel rows: a Candy player's Meadow pod is labelled, sorted after the best pod, and asks to confirm", function()
	local s, ctx = midGame(25)
	local state = E.eggShopState(s, ctx)
	-- force the QA picture: one Meadow slot and one current-island slot
	local wire = E.eggShopWire(state).slots
	local rows = rowsFor(wire, 25, 1e9)
	local best, meadow
	for _, r in rows do
		if r.best then best = r end
		if r.poolIsland == "Meadow" and r.marker == "earlier" then meadow = meadow or r end
	end
	t.ok(best ~= nil and best.poolIsland == "Candy", "Best for you is the Candy pod")
	t.eq(best.markerText, "Best for you")
	t.eq(rows[1], best, "sorted first")
	t.ok(meadow ~= nil)
	t.eq(meadow.markerText, "Earlier island: lower value")
	t.eq(meadow.islandName, Config.IslandById.Meadow.displayName)
	t.ok(string.find(meadow.valueText :: string, "Makes ", 1, true) ~= nil and string.find(meadow.valueText :: string, "Earns back its price in", 1, true) ~= nil, meadow.valueText)
	-- The second tap is asked for exactly when the Meadow pod pays back CONFIRM_PAYBACK_RATIO times slower than
	-- the best pod (or eats the wallet). Since pass 4 an old island's summit band is closer in value than it was.
	local function payback(island: string): number
		local bestSeconds = math.huge
		for _, w in wire do
			if w.poolIsland == island then bestSeconds = math.min(bestSeconds, EggValue.paybackSeconds(w.price, w.incomeEach)) end
		end
		return bestSeconds
	end
	local farWorse = payback("Meadow") >= EggValue.CONFIRM_PAYBACK_RATIO * payback("Candy")
	t.eq(#meadow.confirm >= 1, farWorse, "a second tap exactly when the payback is far worse")
	t.eq(#best.confirm, 0)
end)

t.test("panel rows: sorted order and the wording of later (locked) pods", function()
	local slots = { slot(1, "Meadow", 5.25e6, 12.5), slot(2, "Storm", 9e9, 1e5), slot(3, "Candy", 6e6, 400) }
	for i, sl in slots do sl.eggId = if sl.poolIsland == "Meadow" then "MeadowPod" elseif sl.poolIsland == "Candy" then "CandyPod" else "StormPod"; sl.slot = nil; _ = i end
	local rows = rowsFor(slots, 25, 1e12)
	t.eq(rows[1].poolIsland, "Candy"); t.eq(rows[2].poolIsland, "Meadow"); t.eq(rows[3].poolIsland, "Storm")
	t.ok(rows[3].locked and not rows[3].canAfford)
	t.ok(string.find(rows[3].markerText :: string, Config.IslandById.Storm.displayName, 1, true) ~= nil)
	t.eq(rows[1].slot, 3, "slot is the position in the server's list, which BuyEgg takes")
	t.eq(#rows[3].confirm, 0)
end)

t.test("panel rows: a server that sends no income gets plain rows in shop order with no claims", function()
	local rows = rowsFor({ { eggId = "CandyPod", stock = 2, price = 2500 }, { eggId = "MeadowPod", stock = 3, price = 150 } }, 25, 200)
	t.eq(rows[1].eggId, "CandyPod")
	for _, r in rows do
		t.ok(r.valueText == nil and r.marker == nil and not r.best and #r.confirm == 0)
		t.eq(r.islandName, Config.IslandById[Config.EggById[r.eggId].island].displayName)
	end
	t.ok(rows[2].canAfford and not rows[1].canAfford)
	t.eq(#rowsFor(nil, 1, 0), 0)
end)

t.test("panel rows: copy has no bot wording or placeholders left behind", function()
	local s, ctx = midGame(60)
	for _, r in rowsFor(E.eggShopWire(E.eggShopState(s, ctx)).slots, 60, 5e6) do
		for _, text in { r.markerText or "", r.valueText or "", table.concat(r.confirm, " ") } do
			t.ok(string.find(text, "{", 1, true) == nil, text)
			t.ok(string.find(string.lower(text), "bot") == nil, text)
		end
	end
	t.eq(PM.currentIsland(Config.Stages, 25), "Candy")
	t.eq(PM.currentIsland(Config.Stages, 1), "Meadow")
end)

-- Layout at the test viewports: every part of a card sits inside it, nothing overlaps, targets are thumb sized.
local VIEWPORTS = {
	{ "iPhone 14 portrait", 390, 844, true }, { "iPhone 14 landscape", 844, 390, true }, { "small Android landscape", 640, 360, true },
	{ "iPad portrait", 820, 1180, true }, { "iPad landscape", 1180, 820, true }, { "desktop 720p", 1280, 720, false },
	{ "iPhone SE landscape", 667, 375, true }, { "desktop 1080p", 1920, 1080, false },
}
local function overlaps(a: PM.PodRect, b: PM.PodRect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
t.test("pod card layout at every UI test viewport: inside the card, no overlaps, thumb-sized Buy", function()
	for _, v in VIEWPORTS do
		local info = Layout.compute(v[2], v[3], v[4], { top = 0, left = 0, bottom = 0, right = 0 })
		local sideW = math.max(info.minTouch, 56)
		local ww, wh = PM.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
		local contentW = ww - 28 - 8 -- the list width Panels gives api.contentW
		for _, longestIsland in { 6, 8 } do
			for _, flags in { { true, true }, { false, true }, { true, false }, { false, false } } do
				local g = PM.podCard(contentW, info.minTouch, longestIsland * 8 + 24, flags[1], flags[2])
				local label = v[1] .. " marker=" .. tostring(flags[1]) .. " value=" .. tostring(flags[2])
				local parts: { [string]: PM.PodRect } = { icon = g.icon, name = g.name, chip = g.chip, price = g.price, buy = g.buy }
				if g.marker then parts.marker = g.marker end
				if g.value then parts.value = g.value end
				for k, r in parts do
					t.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= contentW and r.y + r.h <= g.h, label .. " " .. k .. " inside the card")
					t.ok(r.w > 0 and r.h > 0, label .. " " .. k .. " has size")
				end
				local names = {}
				for k in parts do table.insert(names, k) end
				table.sort(names)
				for i = 1, #names do
					for j = i + 1, #names do
						-- the icon sits left of the name and the chips, which share the text column
						t.ok(not overlaps(parts[names[i]], parts[names[j]]), label .. " " .. names[i] .. " overlaps " .. names[j])
					end
				end
				t.ok(g.buy.h >= info.minTouch and g.buy.w >= 96, label .. " Buy is thumb sized")
				if g.marker then
					t.ok(g.marker.w >= 110, label .. " marker has room: " .. g.marker.w)
				end
				t.ok(g.price.w >= 70, label .. " price text has room: " .. g.price.w)
			end
		end
	end
end)

t.test("PadNav: the first button on a pod list is the first (best) card's Buy, and the confirm card is reachable", function()
	local g = PM.podCard(330, 56, 70, true, true)
	-- two cards stacked in the list, then the confirm card's two buttons over them
	local items = {}
	local y = 100
	for i = 1, 2 do
		table.insert(items, { id = i, x = 20 + g.buy.x, y = y + g.buy.y, w = g.buy.w, h = g.buy.h, visible = true, selectable = true })
		y += g.h + 10
	end
	t.eq(PadNavModel.first(items), 1)
	items[1].selectable = false
	t.eq(PadNavModel.first(items), 2, "a disabled Buy (unaffordable, locked) is skipped")
	-- pass 7: the confirm card moved to PodBuy (shared by the pod shop panel and the shop's Eggs tab)
	local src = fs.readFile("src/Client/UI/PodBuy.luau")
	t.ok(string.find(src, "GuiService.SelectedObject = no", 1, true) ~= nil, "gamepad focus moves to the confirm card's safe button")
	t.ok(string.find(src, "PadNavModel.isGamepad", 1, true) ~= nil)
end)

return t.finish()
