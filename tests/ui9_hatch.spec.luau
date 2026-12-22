--!strict
-- Pass 9 egg hatch: the hatch plans (timing per rarity, the extra beat, nest one step bigger, skip speed), 3-up and
-- "Open all" groups, Auto open, the on-screen stage and the drop table card (drawn-edge gaps at every device), the
-- drop table rows, the server's pod odds and BuyEggs, the NEW store, Equip best on the strip and the analytics.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local Env = require("./lib/econ_env")
local T = require("../src/Client/UI/Theme7") :: any
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local HM = require("../src/Client/UI/HatchModel")
local HatchCopy = require("../src/Client/UI/HatchCopy") :: any
local Sounds = require("./lib/sounds") :: any -- pass 9 audio: UI.Sounds is built from Config.Sounds
local ClientEvents = require("../src/Client/UI/ClientEvents")
local NewPets = require("../src/Client/UI/PetsUi/NewPets")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local PodOdds = require("../src/Shared/Logic/PodOdds")
local Analytics = require("../src/Shared/Contracts/Analytics") :: any
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any
K.use(T)

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }
local function rankOf(r: string): number
	return RANK[r] or 1
end
local uidN = 0
local function res(rarity: string, extra: { [string]: any }?): any
	uidN += 1
	local r: { [string]: any } = { uid = string.format("u%03d", uidN), creatureId = "PuffBun", rarity = rarity, finish = "None", isNewToIndex = false, penFull = false }
	for k, v in extra or {} do
		r[k] = v
	end
	return r
end

------------------------------------------------------------------------ plans
t.test("hatch length follows the rarity budget: Common 1 to 1.5 s, Legendary about 4 s, rarer is never shorter", function()
	local prev = 0
	for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" } do
		local p = HM.plan(res(rarity), rankOf)
		t.ok(p.total >= prev, rarity .. " is not shorter than the tier below")
		prev = p.total
		t.ok(p.drop < p.wobbleEnd and p.wobbleEnd <= p.pauseStart and p.pauseStart <= p.pauseEnd and p.pauseEnd < p.burst and p.burst < p.total, rarity .. ": beats in order")
		t.ok(#p.cracks >= 1, rarity .. ": cracks in stages")
		for _, c in p.cues do
			t.ok(c.t >= 0 and c.t <= p.total, rarity .. ": cue inside the hatch")
		end
	end
	local common = HM.plan(res("Common"), rankOf)
	t.ok(common.total >= 1 and common.total <= 1.5, "Common " .. common.total)
	t.ok(HM.plan(res("Uncommon"), rankOf).total <= 1.5)
	local leg = HM.plan(res("Legendary"), rankOf)
	t.ok(leg.total >= 3.3 and leg.total <= 4.5, "Legendary " .. leg.total)
	t.ok(leg.extra and leg.rays and leg.pauseEnd - leg.pauseStart >= 0.5, "Legendary: rays and a slow-motion pause")
	t.ok(not common.extra and common.pauseEnd == common.pauseStart, "Common: no extra beat")
	t.ok(leg.confetti > common.confetti and leg.shake > common.shake and leg.flash > common.flash, "tinted by rarity: more of everything")
end)

t.test("Shiny or Gold gets the extra beat; a new species gets NEW!; reduced motion has no shake or rays", function()
	local shiny = HM.plan(res("Common", { finish = "WetPaint" }), rankOf)
	t.ok(shiny.extra and shiny.variant and shiny.pauseEnd > shiny.pauseStart, "a Shiny Common pauses")
	local new = HM.plan(res("Rare", { isNewToIndex = true }), rankOf)
	t.ok(new.newSpecies)
	local found = false
	for _, c in new.cues do
		found = found or c.key == HM.SOUNDS.new.key
	end
	t.ok(found, "the NEW sound cue")
	local reduced = HM.plan(res("Mythic"), rankOf, { reduced = true })
	t.eq(reduced.shake, 0)
	t.ok(not reduced.rays and reduced.flash <= 0.35)
end)

t.test("a nested open is one step bigger; skip speed is shorter and keeps the pause for Legendary only", function()
	for _, rarity in { "Common", "Rare", "Epic", "Legendary" } do
		local a = HM.plan(res(rarity), rankOf)
		local n = HM.plan(res(rarity), rankOf, { nest = true })
		t.ok(n.step == math.min(7, a.step + 1) and n.total > a.total, rarity .. ": nest bigger")
		t.eq(n.rarity, rarity, "the nest keeps the real rarity's colours")
		local f = HM.plan(res(rarity), rankOf, { fast = true })
		t.ok(f.total < a.total * 0.6, rarity .. ": fast")
	end
	t.eq(HM.plan(res("Common", { finish = "WetPaint" }), rankOf, { fast = true }).pauseEnd - HM.plan(res("Common", { finish = "WetPaint" }), rankOf, { fast = true }).pauseStart, 0)
	local lf = HM.plan(res("Legendary"), rankOf, { fast = true })
	t.ok(lf.pauseEnd > lf.pauseStart)
	t.ok(not HM.fastAvailable(9) and HM.fastAvailable(10), "skip speed after the first 10 hatches")
end)

t.test("every cue has a fallback the game already has, and the wobble rises", function()
	local p = HM.plan(res("Secret", { isNewToIndex = true, finish = "Prism" }), rankOf)
	for _, c in p.cues do
		t.ok(type(Sounds.ids[c.fallback]) == "string" and Sounds.ids[c.fallback] ~= "", c.key .. " falls back to " .. c.fallback)
	end
	local early, late = 0, 0
	local span = p.pauseStart - p.drop
	for i = 0, 20 do
		local tt = p.drop + span * 0.25 * i / 20
		early = math.max(early, math.abs(HM.wobbleAt(p, tt)))
		local tl = p.drop + span * (0.75 + 0.25 * i / 21)
		late = math.max(late, math.abs(HM.wobbleAt(p, tl)))
	end
	t.ok(late > early, "the wobble is stronger near the end")
	t.eq(HM.wobbleAt(p, p.pauseStart + 0.01), 0, "still during the pause")
	t.eq(HM.cracksAt(p, 0), 0)
	t.eq(HM.cracksAt(p, p.pauseStart), #p.cracks)
end)

------------------------------------------------------------------------ groups
t.test("3-up: the best bursts last; Open all shows Epic and better and counts the rest", function()
	local a, b, c = res("Legendary"), res("Common"), res("Rare")
	local slots, total = HM.group({ a, b, c }, rankOf)
	t.eq(slots[3].result.rarity, "Legendary")
	t.eq(slots[1].result.rarity, "Common")
	for _, s in slots do
		t.ok(s.offset + s.plan.total <= total + 1e-9)
	end
	local list = { res("Common"), res("Common"), res("Uncommon"), res("Epic"), res("Rare", { finish = "WetPaint" }), res("Uncommon", { isNewToIndex = true }), res("Mythic") }
	local sp = HM.split(list, rankOf)
	t.eq(#sp.shown, 4, "Epic, Mythic, the Shiny and the new species")
	t.eq(sp.total, 7)
	t.eq(sp.counted[1].rarity, "Common")
	t.eq(sp.counted[1].n, 2)
	t.eq(sp.counted[2].rarity, "Uncommon")
	t.eq(#HM.batches(sp.shown, 3), 2)
	t.eq(#HM.batches({}, 3), 0)
	t.eq(HM.best(list, rankOf).rarity, "Mythic")
end)

t.test("Auto open: stops on Legendary+, a new species or a full pen; picks a slot in stock it can pay for", function()
	local a = HM.autoNew()
	t.ok(HM.autoAfter(a, { res("Rare") }, rankOf))
	t.ok(HM.autoAfter(a, { res("Epic", { finish = "WetPaint" }) }, rankOf), "a Shiny Epic does not stop it")
	t.ok(not HM.autoAfter(a, { res("Legendary") }, rankOf))
	t.eq(a.reason, "Rare")
	t.eq(a.hatches, 3)
	local b = HM.autoNew()
	t.ok(not HM.autoAfter(b, { res("Common", { isNewToIndex = true }) }, rankOf))
	t.eq(b.reason, "NewSpecies")
	local c = HM.autoNew()
	t.ok(not HM.autoAfter(c, { res("Common", { penFull = true }) }, rankOf))
	t.eq(c.reason, "PenFull")
	local slots = { { eggId = "MeadowPod", stock = 0, price = 100 }, { eggId = "CandyPod", stock = 3, price = 50 }, { eggId = "MeadowPod", stock = 2, price = 100 } }
	t.eq(HM.nextSlot(slots, "MeadowPod", 150), 3)
	local none, why = HM.nextSlot(slots, "MeadowPod", 50)
	t.eq(none, nil)
	t.eq(why, "Coins")
	local _, why2 = HM.nextSlot(slots, "StormPod", 1e9)
	t.eq(why2, "Stock")
	t.eq(HM.affordable(slots, "MeadowPod", 250, 10), 2)
	t.eq(HM.affordable(slots, "MeadowPod", 1e9, 1), 1)
end)

------------------------------------------------------------------------ on screen
local DEVICES = {
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "iPad 1180x820", w = 1180, h = 820, touch = true },
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1199x655", w = 1199, h = 655, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }
local function sizesFor(info: any): any
	return { heading = T.type("heading", info.form), label = T.type("label", info.form), chip = T.pick(T.component.chip.height, info.form),
		button = T.pick(T.component.button.height.medium, info.form), touch = info.minTouch }
end

t.test("the hatch stage: nothing touches, everything on screen, touch targets, at every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local sz = sizesFor(info)
		for n = 1, 3 do
			for _, combo in { { false, false, false }, { true, true, false }, { false, false, true } } do
				local S = HM.stage(info.viewW, info.viewH, n, sz, combo[1], combo[2], combo[3])
				local where = string.format("%s n=%d auto=%s summary=%s", v.name, n, tostring(combo[1]), tostring(combo[3]))
				local items: { any } = {}
				for i, c in S.columns do
					table.insert(items, { name = "Pod" .. i, rect = c.pod })
					table.insert(items, { name = "Card" .. i, rect = c.card, bleed = K.bleedOf(5, T.edge.card), group = "card" })
					t.ok(c.pod.w >= 64, where .. ": pod size")
					-- the card's lines sit inside it
					for _, line in { c.name, c.rarity, c.power, c.pen } do
						t.ok(line.y >= c.card.y and line.y + line.h <= c.card.y + c.card.h and line.x >= c.card.x and line.x + line.w <= c.card.x + c.card.w, where .. ": line inside")
					end
				end
				table.insert(items, { name = "Hint", rect = S.hint })
				if S.stop then
					table.insert(items, { name = "Stop", rect = S.stop, bleed = K.bleed("button") })
					t.ok(S.stop.h >= 44 and S.stop.w >= 44, where .. ": Stop is a touch target")
				end
				if S.fast then
					table.insert(items, { name = "Fast", rect = S.fast, bleed = K.bleed("button") })
				end
				if S.summary then
					table.insert(items, { name = "Summary", rect = S.summary })
				end
				Spacing.check(t, where, items, 8, { card = 12 })
				for _, it in items do
					local d = K.drawn(it.rect, it.bleed)
					t.ok(d.x >= 0 and d.y >= 0 and d.x + d.w <= info.viewW and d.y + d.h <= info.viewH, where .. ": " .. it.name .. " on screen")
				end
			end
		end
	end
end)

t.test("the drop table card: nothing touches, inside the window, touch targets, at every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local O = HM.oddsLayout(s.w, s.h, sizesFor(info))
		local where = v.name .. " window " .. s.w .. "x" .. s.h
		t.ok(O.card.x >= 0 and O.card.y >= 0 and O.card.x + O.card.w <= s.w and O.card.y + O.card.h <= s.h, where .. ": card inside the window")
		local items: { any } = {
			{ name = "Title", rect = O.title }, { name = "Nest", rect = O.nest, bleed = K.bleed("button") }, { name = "AutoLabel", rect = O.autoLabel }, { name = "Auto", rect = O.auto, bleed = K.bleedOf(3, 0) },
			{ name = "Close", rect = O.close, bleed = K.bleed("button") }, { name = "List", rect = O.list, bleed = K.bleed("well") },
			{ name = "Best", rect = O.best, bleed = K.bleedOf(3, 0) },
			{ name = "One", rect = O.one, bleed = K.bleed("button") }, { name = "Three", rect = O.three, bleed = K.bleed("button") },
			{ name = "All", rect = O.all, bleed = K.bleed("button") }, { name = "Hint", rect = O.hint, group = "text" },
		}
		if O.hint2 then
			table.insert(items, { name = "Hint2", rect = O.hint2, group = "text" })
		end
		Spacing.check(t, where, items, 8, { text = 4 }) -- two lines of one note: the text-to-text token
		Spacing.inside(t, where, items, { x = 0, y = 0, w = O.card.w, h = O.card.h }, 12, { "left", "right", "top", "bottom" })
		local bestKids: { any } = { { name = "BestLabel", rect = O.bestLabel }, { name = "BestIcon", rect = O.bestIcon }, { name = "BestName", rect = O.bestName },
			{ name = "BestChip", rect = O.bestChip, bleed = K.bleed("chip") } }
		Spacing.check(t, where .. " best", bestKids, 4)
		for _, b in { O.one, O.three, O.all, O.close, O.nest } do
			t.ok(b.h >= 44 and b.w >= 44, where .. ": touch target")
		end
	end
end)

t.test("drop table rows: lowest rarity first, undiscovered first, the best is the top rarity's chase", function()
	local odds = { { r = "Rare", p = 0.1, s = { "B", "A" } }, { r = "Common", p = 0.85, s = { "C" } }, { r = "Legendary", p = 0.0004, s = { "L1", "L2" } }, { r = "Epic", p = 0, s = { "E" } } }
	local found = { A = true, L1 = true }
	local d = HM.dropRows(odds, rankOf, function(id: string): boolean
		return found[id] == true
	end, function(id: string): string
		return "N" .. id
	end, 4)
	t.eq(#d.rows, 3, "a zero chance is left out")
	t.eq(d.rows[1].rarity, "Common")
	t.eq(d.rows[2].species[1].id, "B", "the silhouette first")
	t.eq(d.best.id, "L2")
	t.eq(d.best.found, false)
	t.eq(d.bestRank, 5)
	t.eq(d.rows[3].text, "1 in 2,500")
	t.eq(HM.oddsText(0.6), "60%")
	t.eq(HM.oddsText(0.045), "4.5%")
	t.eq(HM.oddsText(0.05), "5%")
	t.eq(HM.oddsText(0.0025), "0.25%")
	t.eq(HM.oddsText(1), "100%")
	local many = HM.dropRows({ { r = "Common", p = 1, s = { "a", "b", "c", "d", "e", "f" } } }, rankOf, function()
		return false
	end, function(id: string): string
		return id
	end, 4)
	t.eq(#many.rows[1].species, 4)
	t.eq(many.rows[1].more, 2)
end)

------------------------------------------------------------------------ server
t.test("PodOdds: the chances add up, luck shifts them, Mythic and Secret come from the band", function()
	local rows = PodOdds.rows(Config.Rarities, Config.Creatures, { Common = 60, Legendary = 10 }, { "PuffBun", "Tundrabell" }, 1, 0.001, 0.0001)
	local sum = 0
	for _, r in rows do
		sum += r.chance
	end
	t.ok(math.abs(sum - 1) < 1e-9, "sums to 1: " .. sum)
	t.eq(rows[#rows].rarity, "Secret")
	local lucky = PodOdds.rows(Config.Rarities, Config.Creatures, { Common = 60, Legendary = 10 }, { "PuffBun", "Tundrabell" }, 3, 0, 0)
	local plain = PodOdds.rows(Config.Rarities, Config.Creatures, { Common = 60, Legendary = 10 }, { "PuffBun", "Tundrabell" }, 1, 0, 0)
	local function chanceOf(list: { any }, id: string): number
		for _, r in list do
			if r.rarity == id then
				return r.chance
			end
		end
		return 0
	end
	-- Legendary is luckAffected: luck moves chance from Common to it
	t.ok(chanceOf(lucky, "Common") < chanceOf(plain, "Common") and chanceOf(lucky, "Legendary") > chanceOf(plain, "Legendary"))
	local w = PodOdds.wire(rows)
	t.ok(type(w[1].r) == "string" and type(w[1].p) == "number" and type(w[1].s) == "table")
end)

t.test("the pod shop sends each pod's drop table; BuyEggs opens several, stops at stock, refuses nonsense", function()
	local s, ctx = Env.newSession(), Env.ctxAt(NOW)
	local w = E.eggShopWire(E.eggShopState(s, ctx))
	local odds = w.slots[1].odds
	t.ok(type(odds) == "table" and #odds > 0, "odds on the wire")
	local sum = 0
	for _, o in odds do
		sum += o.p
	end
	t.ok(math.abs(sum - 1) < 1e-3, "chances add up: " .. sum)
	-- the rare slot never shows a chance below its floor
	for _, o in w.slots[4].odds do
		t.ok(Config.RarityById[o.r].rank >= 3, "rare slot: " .. o.r)
	end
	s.data.coins = 1e9
	local stockOfPod = 0
	for _, sl in w.slots do
		if sl.eggId == w.slots[1].eggId then
			stockOfPod += sl.stock
		end
	end
	local r = E.buyEggs(s, ctx, 1, 3)
	t.ok(r.ok)
	t.eq(#r.data.tames, 3)
	for _, tame in r.data.tames do
		t.ok(type(tame.uid) == "string" and type(tame.rarity) == "string", "each a TameResult")
	end
	local cap = Eggs.Hatch.maxPerBuy
	local rest = E.buyEggs(s, ctx, 1, cap)
	t.ok(rest.ok)
	t.eq(#rest.data.tames, stockOfPod - 3, "every slot of that pod, then it stops")
	t.eq(rest.data.stopped, "OutOfStock")
	t.eq(E.buyEggs(s, ctx, 1, 1).code, "OutOfStock")
	t.eq(E.buyEggs(s, ctx, 1, cap + 1).code, "Invalid")
	t.eq(E.buyEggs(s, ctx, 1, 0).code, "Invalid")
	t.eq(E.buyEggs(s, ctx, 1, 1.5).code, "Invalid")
	t.eq(E.buyEggs(s, ctx, 9, 1).code, "Invalid")
	local poor, pctx = Env.newSession(), Env.ctxAt(NOW)
	poor.data.coins = 0
	t.eq(E.buyEggs(poor, pctx, 1, 3).code, "NotEnoughCoins")
end)

t.test("contracts: BuyEggs, the Hatch config, and the analytics names parse", function()
	local spec = Remotes.BuyEggs
	t.ok(spec and spec.kind == "Function" and spec.dir == "C2S")
	t.eq(spec.args[1].type, "integer")
	t.eq(spec.args[2].type, "integer")
	t.ok(Eggs.Hatch.multiCount == 3 and Eggs.Hatch.maxPerBuy >= Eggs.Hatch.multiCount)
	local cases = {
		{ "HatchShown", ClientEvents.hatchShown(1.24, "Legendary", "three", 3) },
		{ "HatchSkipped", ClientEvents.hatchSkipped(0.4, "Common", "one") },
		{ "AutoOpenStopped", ClientEvents.autoOpenStopped(12, "NewSpecies") },
		{ "PodOddsOpened", ClientEvents.podOddsOpened(5, "MeadowPod") },
		{ "EquipBestUsed", ClientEvents.equipBestUsed(true, "strip") },
	}
	for _, c in cases do
		local v, f = Analytics.parseClientValue(c[1], c[2])
		t.ok(v ~= nil and f ~= nil, c[1] .. " parses: " .. c[2])
	end
	-- the copy has every stop reason Hatch can give
	for _, why in { "Rare", "NewSpecies", "Coins", "Stock", "PenFull", "Player", "Error" } do
		t.ok(type(HatchCopy.autoStopped[why]) == "string", why)
	end
end)

------------------------------------------------------------------------ Pets tie-in
t.test("NEW until looked at; pets that leave the pen drop out", function()
	NewPets.reset()
	NewPets.mark({ "a", "b", "c" })
	t.eq(NewPets.count(), 3)
	t.ok(NewPets.isNew("a"))
	t.ok(NewPets.seen("a"))
	t.ok(not NewPets.isNew("a"))
	t.ok(not NewPets.seen("a"), "only once")
	NewPets.keepOnly({ b = true })
	t.eq(NewPets.count(), 1)
	NewPets.reset()
end)

t.test("Equip best: on the team strip with its name on tablet and PC, the grid's first tile on phones", function()
	for _, v in DEVICES do
		for _, slots in { 3, 5 } do
			local phone = v.touch and v.h < 500
			local S = PL.strip(if phone then 380 else 900, 64, slots, phone)
			local items: { any } = {}
			if phone then
				t.eq(S.best.w, 0, v.name .. ": no bare crown on the strip")
			else
				t.ok(S.best.w >= 44 and S.best.h >= 44, v.name .. ": Equip best touch target")
				table.insert(items, { name = "Best", rect = S.best, bleed = K.bleed("button") })
			end
			for i, sl in S.slots do
				table.insert(items, { name = "Slot" .. i, rect = sl, bleed = K.bleedOf(5, 0) })
			end
			if S.boost.w > 0 then
				table.insert(items, { name = "Boost", rect = S.boost })
			end
			Spacing.check(t, v.name .. " strip " .. slots, items, 8)
			if phone then
				t.ok(S.slotSize >= PL.MIN_SLOT_PHONE, v.name .. ": slots stay 44")
			end
		end
	end
	-- the source wires it to the server's EquipBestPets (no client-side decision)
	local src = fs.readFile("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(src, "PetsNet.equipBest", 1, true) ~= nil and string.find(src, "EquipBest", 1, true) ~= nil)
	t.ok(string.find(src, "NewPets.seen", 1, true) ~= nil, "a tap clears NEW")
end)

t.test("the hatch plays from the buy result: nothing is rolled on the client", function()
	local src = fs.readFile("src/Client/UI/Hatch.luau")
	t.ok(string.find(src, "math.random", 1, true) == nil and string.find(src, "Random.new", 1, true) == nil, "no client rolls")
	local pod = fs.readFile("src/Client/UI/PodBuy.luau")
	t.ok(string.find(pod, "\"BuyEggs\"", 1, true) ~= nil and string.find(pod, "api.playTame(res.data", 1, true) ~= nil)
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(ui, "Hatch.play(r, ctx)", 1, true) ~= nil)
end)

return t.finish()
