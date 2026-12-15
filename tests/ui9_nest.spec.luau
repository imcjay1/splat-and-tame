--!strict
-- Pass 9 R9 Paint Nest and the saved hatch state: nesting a pod (price, stock, slots), collecting it only once its
-- time is up (Overnight: refused at 479 min, opened at 480 at least Rare), the saved hatch fields (opened, intros,
-- NEW pets) with their load path, the nest view model and its layouts at every device, and the contracts.
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local Env = require("./lib/econ_env")
local T = require("../src/Client/UI/Theme7") :: any
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local NM = require("../src/Client/UI/NestModel")
local NewPets = require("../src/Client/UI/PetsUi/NewPets")
local ClientEvents = require("../src/Client/UI/ClientEvents")
local HatchCopy = require("../src/Client/UI/HatchCopy") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local World = require("../src/Shared/Contracts/World") :: any
local Analytics = require("../src/Shared/Contracts/Analytics") :: any
local Retention = require("../src/Shared/Config/Retention") :: any
K.use(T)

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local NEST = Retention.nest

local function rich(): (any, any)
	local s = Env.newSession()
	s.data.coins = 1e12
	return s, Env.ctxAt(NOW)
end

------------------------------------------------------------------------ server
t.test("nesting buys the pod like the shop does and fills the first free slot", function()
	local s, ctx = rich()
	local before = E.eggShopState(s, ctx).slots[1]
	local coins = s.data.coins
	local r = E.nestPod(s, ctx, 1, "Quick")
	t.ok(r.ok, tostring(r.code))
	t.eq(r.data.slot, 1)
	t.eq(r.data.readyAt, NOW + 10 * 60)
	t.eq(s.data.coins, coins - before.price, "paid the pod's price")
	t.eq(E.eggShopState(s, ctx).slots[1].stock, before.stock - 1, "took one from stock")
	local pod = s.data.nest.slots["1"]
	t.ok(pod and pod.eggId == before.eggId and pod.tierId == "Quick" and pod.startedAt == NOW)
	t.ok(s.queue.dirty.nest == true, "patched to the client")
	-- one slot at the start; the second opens at Candy_01 (Stage.order 21)
	t.eq(E.nestPod(s, ctx, 1, "Nap").code, "NoSlot")
	Env.openStages(s, NEST.slotStages[2])
	local r2 = E.nestPod(s, ctx, 1, "Nap")
	t.ok(r2.ok)
	t.eq(r2.data.slot, 2)
	t.eq(E.nestPod(s, ctx, 1, "Forever").code, "Invalid")
	t.eq(E.nestPod(s, ctx, 99, "Quick").code, "Invalid")
	local poor, pctx = Env.newSession(), Env.ctxAt(NOW)
	poor.data.coins = 0
	t.eq(E.nestPod(poor, pctx, 1, "Quick").code, "NotEnoughCoins")
	t.eq(poor.data.nest.slots["1"], nil, "nothing nested when refused")
end)

t.test("Overnight: refused at 479 min, opened at 480, never below Rare; the slot empties and the hatch is saved", function()
	for seed = 1, 12 do
		local s, ctx = rich()
		t.ok(E.nestPod(s, ctx, 1, "Overnight").ok)
		local early = E.collectNest(s, Env.ctxAt(NOW + 479 * 60, seed), 1)
		t.eq(early.code, "NotReady")
		t.ok(s.data.nest.slots["1"] ~= nil, "still nested")
		local opened = s.data.hatch.opened
		local r = E.collectNest(s, Env.ctxAt(NOW + 480 * 60, seed), 1)
		t.ok(r.ok, tostring(r.code))
		t.ok(Config.RarityById[r.data.rarity].rank >= 3, "seed " .. seed .. ": " .. r.data.rarity)
		t.eq(r.data.nestTier, "Overnight")
		t.eq(s.data.nest.slots["1"], nil)
		t.eq(s.data.hatch.opened, opened + 1)
		if not r.data.penFull then
			t.eq(s.data.hatch.newUids[#s.data.hatch.newUids], r.data.uid, "wears NEW")
		end
		t.eq(E.collectNest(s, ctx, 1).code, "Invalid", "only once")
	end
end)

t.test("longer nests have better luck: the tiers' multipliers rise and the roll uses them", function()
	local last = 0
	for _, tier in NEST.tiers do
		t.ok(tier.luck > last, tier.id)
		last = tier.luck
	end
	-- over many Quick and Overnight collects the Overnight average rank is higher
	local function avg(tierId: string): number
		local sum, n = 0, 0
		for seed = 1, 40 do
			local s, ctx = rich()
			E.nestPod(s, ctx, 1, tierId)
			local r = E.collectNest(s, Env.ctxAt(NOW + 9 * 3600, seed), 1)
			if r.ok then
				sum += Config.RarityById[r.data.rarity].rank
				n += 1
			end
		end
		return sum / math.max(1, n)
	end
	t.ok(avg("Overnight") > avg("Quick"))
end)

t.test("the saved hatch state: shop opens count, NEW is kept (capped), HatchSeen clears pets and records intros", function()
	local s, ctx = rich()
	t.ok(E.buyEgg(s, ctx, 1).ok)
	t.eq(s.data.hatch.opened, 1)
	t.eq(#s.data.hatch.newUids, 1)
	local uid = s.data.hatch.newUids[1]
	t.ok(E.hatchSeen(s, "pet", uid).ok)
	t.eq(#s.data.hatch.newUids, 0)
	t.ok(E.hatchSeen(s, "intro", "podOdds").ok)
	t.eq(s.data.hatch.intros.podOdds, true)
	t.eq(E.hatchSeen(s, "intro", "anything").code, "Invalid")
	t.eq(E.hatchSeen(s, "nope", "x").code, "Invalid")
	for i = 1, PlayerData.HATCH_NEW_MAX + 5 do
		table.insert(s.data.hatch.newUids, "x" .. i)
	end
	E.buyEgg(s, ctx, 2)
	t.ok(#s.data.hatch.newUids <= PlayerData.HATCH_NEW_MAX, "capped")
end)

t.test("PlayerData: new saves have the fields, old saves gain them on load, corrupt ones are cleaned, the client sees them", function()
	local d = PlayerData.default(NOW)
	t.eq(d.hatch.opened, 0)
	t.ok(type(d.nest.slots) == "table")
	local old = PlayerData.default(NOW)
	old.hatch = nil
	old.nest = nil
	local m = PlayerData.migrate(old, NOW)
	t.eq(m.version, PlayerData.VERSION, "no version bump needed: additive")
	t.ok(m.hatch and m.hatch.opened == 0 and type(m.hatch.newUids) == "table")
	t.ok(m.nest and type(m.nest.slots) == "table")
	local bad = PlayerData.default(NOW)
	bad.hatch = { opened = "lots", intros = { podOdds = true, [5] = true, x = "yes" }, newUids = { "a", 7, "b" } }
	bad.nest = { slots = { ["1"] = { eggId = "MeadowPod", poolIsland = "Meadow", stageOrder = 2, luckBonus = 1, tierId = "Nap", startedAt = NOW },
		["7"] = { eggId = "MeadowPod" }, ["2"] = { eggId = 5 } } }
	local c = PlayerData.migrate(bad, NOW)
	t.eq(c.hatch.opened, 0)
	t.eq(c.hatch.intros.podOdds, true)
	t.eq(c.hatch.intros.x, nil)
	t.eq(#c.hatch.newUids, 2)
	t.ok(c.nest.slots["1"] ~= nil and c.nest.slots["7"] == nil and c.nest.slots["2"] == nil)
	local cs = PlayerData.toClientState(c, 0, 8, {}, nil)
	t.ok(cs.hatch and cs.nest and cs.nest.slots["1"].tierId == "Nap")
end)

------------------------------------------------------------------------ the nest on the client
t.test("nest slots: locked, empty, growing with time left, ready; times read well", function()
	local nest = { slots = { ["1"] = { eggId = "MeadowPod", tierId = "Nap", startedAt = 1000 } } }
	local list = NM.slots(nest, NEST, 1, 1000 + 30 * 60)
	t.eq(#list, #NEST.slotStages)
	t.eq(list[1].status, "growing")
	t.eq(list[1].left, 30 * 60)
	t.ok(math.abs((list[1].progress :: number) - 0.5) < 1e-9)
	t.eq(list[2].status, "locked")
	t.eq(NM.slots(nest, NEST, 21, 1000 + 3600)[1].status, "ready")
	t.eq(NM.slots(nest, NEST, 21, 1000)[2].status, "empty")
	local free, ready = NM.counts(NM.slots(nest, NEST, 21, 1000 + 3600))
	t.eq(free, 1)
	t.eq(ready, 1)
	t.eq(NM.timeText(581), "9:41")
	t.eq(NM.timeText(7 * 3600 + 5 * 60), "7 h 05 min")
	t.eq(NM.lengthText(10), "10 min")
	t.eq(NM.lengthText(60), "1 h")
	t.eq(NM.lengthText(480), "8 h")
	t.eq(NM.luckText(2), "x2 luck")
	t.eq(NM.luckText(1.25), "x1.25 luck")
	t.ok(HatchCopy.nest.tierName.Overnight ~= nil and HatchCopy.nest.tierName.Quick ~= nil and HatchCopy.nest.tierName.Nap ~= nil)
end)

local DEVICES = {
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "iPad 1180x820", w = 1180, h = 820, touch = true },
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1199x655", w = 1199, h = 655, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }
local function sizesFor(info: any): any
	return { heading = T.type("heading", info.form), value = T.type("value", info.form), label = T.type("label", info.form),
		button = T.pick(T.component.button.height.medium, info.form), touch = info.minTouch }
end

t.test("the tier chooser and the Nest panel: nothing touches, inside, touch targets, at every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local sz = sizesFor(info)
		local C = NM.chooser(s.w, s.h, #NEST.tiers, sz)
		local where = v.name .. " chooser"
		t.ok(C.card.x >= 0 and C.card.y >= 0 and C.card.x + C.card.w <= s.w and C.card.y + C.card.h <= s.h, where .. ": inside the window")
		local items: { any } = { { name = "Title", rect = C.title, group = "text" }, { name = "Close", rect = C.close, bleed = K.bleed("button") }, { name = "Intro", rect = C.intro, group = "text" } }
		for i, tc in C.tiers do
			table.insert(items, { name = "Tier" .. i, rect = tc.card, bleed = K.bleedOf(3, 0), group = "card" })
			local kids: { any } = { { name = "Name", rect = tc.name, group = "text" }, { name = "Time", rect = tc.time, group = "text" },
				{ name = "Luck", rect = tc.luck, group = "text" }, { name = "Floor", rect = tc.floor, group = "text" }, { name = "Button", rect = tc.button, bleed = K.bleed("button") } }
			Spacing.check(t, where .. " tier " .. i, kids, 8, { text = 4 })
			Spacing.inside(t, where .. " tier " .. i, kids, tc.card, 8, { "left", "right", "top", "bottom" })
			t.ok(tc.button.h >= 44, where .. ": Nest is a touch target")
		end
		Spacing.check(t, where, items, 8, { card = 12, text = 4 })
		Spacing.inside(t, where, items, { x = 0, y = 0, w = C.card.w, h = C.card.h }, 12, { "left", "right", "top", "bottom" })

		local b = K.bands(s, false, false, 0)
		local P = NM.panel(b.contentW, b.contentH, #NEST.slotStages, sz)
		local pw = v.name .. " panel"
		local cards: { any } = {}
		for i, c in P do
			table.insert(cards, { name = "Slot" .. i, rect = c.card, bleed = K.bleed("card"), group = "card" })
			local kids: { any } = { { name = "Art", rect = c.art }, { name = "Name", rect = c.name, group = "text" }, { name = "Status", rect = c.status, group = "text" },
				{ name = "Bar", rect = c.bar, bleed = K.bleedOf(3, 0) }, { name = "Button", rect = c.button, bleed = K.bleed("button") } }
			Spacing.check(t, pw .. " slot " .. i, kids, 8, { text = 4 })
			Spacing.inside(t, pw .. " slot " .. i, kids, c.card, 8, { "left", "right", "top", "bottom" })
			t.ok(c.button.h >= 44, pw .. ": button touch target")
			t.ok(c.card.x >= 0 and c.card.x + c.card.w <= b.contentW and c.card.y + c.card.h + T.edge.card <= b.contentH, pw .. ": inside the body")
		end
		Spacing.check(t, pw, cards, 12)
	end
end)

t.test("NEW follows the saved list; a tap hides it at once and an old list cannot bring it back", function()
	NewPets.reset()
	NewPets.sync({ "a", "b" })
	t.ok(NewPets.isNew("a") and NewPets.isNew("b"))
	t.ok(NewPets.seen("a"))
	NewPets.sync({ "a", "b" }) -- the patch has not landed yet
	t.ok(not NewPets.isNew("a"))
	NewPets.sync({ "b" }) -- now it has
	t.ok(not NewPets.isNew("a") and NewPets.isNew("b"))
	NewPets.reset()
end)

t.test("contracts: the nest remotes, the pedestal tag, the config and the analytics", function()
	t.ok(Remotes.NestPod and Remotes.NestPod.kind == "Function" and Remotes.NestPod.args[1].type == "integer" and Remotes.NestPod.args[2].type == "string")
	t.ok(Remotes.CollectNest and Remotes.CollectNest.args[1].type == "integer")
	t.ok(Remotes.HatchSeen and Remotes.HatchSeen.kind == "Event" and Remotes.HatchSeen.dir == "C2S")
	t.eq(World.Tags.PaintNest, "PaintNest")
	t.eq(NEST.tiers[1].minutes, 10)
	t.eq(NEST.tiers[2].minutes, 60)
	t.eq(NEST.tiers[3].minutes, 480)
	t.eq(NEST.tiers[3].minRarity, "Rare")
	for _, c in { { "NestStarted", ClientEvents.nestStarted(60, "Nap", "MeadowPod") }, { "NestCollected", ClientEvents.nestCollected(3, "Overnight", "Rare") } } do
		local v, f = Analytics.parseClientValue(c[1], c[2])
		t.ok(v ~= nil and f ~= nil, c[1])
	end
	-- no paid skip anywhere in the nest copy or remotes
	for k, v in HatchCopy.nest do
		if type(v) == "string" then
			t.ok(not string.find(string.lower(v), "robux") and not string.find(string.lower(v), "skip"), k)
		end
	end
	t.ok(not string.find(string.lower(Remotes.NestPod.notes .. Remotes.CollectNest.notes), "robux"))
end)

return t.finish()
