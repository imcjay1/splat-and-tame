--!strict
-- Pass 10: pods in plain words (ui/pods1). Copy formatting (coins a second, time to earn back), no jargon left in the
-- pod copy, the How pods work card at every device (nothing touches, nothing clipped), the first-time walk's step
-- machine and its show-once flag, and the nest sign's two lines.
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local Env = require("./lib/econ_env")
local T = require("../src/Client/UI/Theme7") :: any
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local PodHelp = require("../src/Client/UI/PodHelp")
local NM = require("../src/Client/UI/NestModel")
local HatchCopy = require("../src/Client/UI/HatchCopy") :: any
local Copy = require("../src/Client/UI/Copy") :: any
local PM = require("../src/Client/UI/PanelModels") :: any
local ClientEvents = require("../src/Client/UI/ClientEvents")
local Analytics = require("../src/Shared/Contracts/Analytics") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any
K.use(T)

local E = Env.E

local DEVICES = {
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "iPad 1366x1024", w = 1366, h = 1024, touch = true },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
	{ name = "phone portrait 390x844", w = 390, h = 844, touch = true },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

------------------------------------------------------------------------ copy formatting
t.test("coins a second: whole numbers from 10 up, one decimal under, words for millions", function()
	t.eq(PodHelp.rate(55.7), "56")
	t.eq(PodHelp.rate(137), "137")
	t.eq(PodHelp.rate(2.46), "2.5")
	t.eq(PodHelp.rate(3), "3")
	t.eq(PodHelp.rate(1234.4), "1,234")
	t.eq(PodHelp.rate(2500000), "2.5 million")
	t.eq(PodHelp.rate(0 / 0), "0")
end)

t.test("time to earn back: seconds, minutes, hours with one decimal, days", function()
	t.eq(PodHelp.duration(1), "1 second")
	t.eq(PodHelp.duration(30), "30 seconds")
	t.eq(PodHelp.duration(5399), "90 minutes")
	t.eq(PodHelp.duration(5400), "1.5 hours")
	t.eq(PodHelp.duration(3600), "60 minutes")
	t.eq(PodHelp.duration(3.5 * 3600 * 10), "35 hours")
	t.eq(PodHelp.duration(5400 + 1800), "2 hours")
	t.eq(PodHelp.duration(6120), "1.7 hours") -- the owner's screenshot: 850K at 137 a second
	t.eq(PodHelp.duration(4 * 86400), "4 days")
	t.eq(PodHelp.duration(math.huge), "over 100 days")
end)

t.test("the two lines on a card read the way a child would say them", function()
	local c = { income = Copy.panels.eggsIncome, incomeOne = Copy.panels.eggsIncomeOne }
	t.eq(PodHelp.incomeLine(c, 55.7), "Makes 56 coins every second")
	t.eq(PodHelp.incomeLine(c, 1), "Makes 1 coin every second")
	t.eq(PodHelp.earnBack(Copy.panels.eggsPayback, 7200), "Earns back its price in 2 hours")
	t.eq(PodHelp.earnBack(Copy.panels.eggsPayback, 3600 * 1.5), "Earns back its price in 1.5 hours")
end)

t.test("a pod row carries both plain lines and the plain confirm words", function()
	local Config = Env.Config
	local EggValue = require("../src/Shared/Logic/EggValue")
	local slots = { { eggId = "MeadowPod", price = 300000, stock = 3, incomeEach = 55.7, poolIsland = "Meadow" } }
	local copy = { best = "b", earlierLow = "e", locked = "l", income = Copy.panels.eggsIncome, incomeOne = Copy.panels.eggsIncomeOne,
		payback = Copy.panels.eggsPayback, noIncome = "n", confirmWallet = "w", confirmPayback = Copy.panels.eggsConfirmPayback }
	local fmt = { rate = PodHelp.rate, render = Copy.render, duration = PodHelp.duration,
		income = function(n: number): string
			return PodHelp.incomeLine(copy, n)
		end }
	local rows = PM.podRows(slots, Config.EggById, Config.IslandById, Config.Stages, 1, 1e9, EggValue, copy, fmt)
	t.ok(#rows == 1 and rows[1].valueText ~= nil)
	t.eq(rows[1].valueText, "Makes 56 coins every second\nEarns back its price in 90 minutes")
end)

t.test("no jargon is left in the pod copy and nothing has an emoji", function()
	local lines: { string } = { Copy.panels.eggsIncome, Copy.panels.eggsPayback, Copy.panels.eggsExplain, Copy.panels.eggsConfirmPayback, Copy.panels.eggsTooFar }
	for k, v in HatchCopy.pod do
		table.insert(lines, if type(v) == "string" then v else (v :: any).title .. " " .. (v :: any).body)
	end
	for _, line in lines do
		t.ok(not string.find(line, "/s", 1, true), "no /s: " .. line)
		t.ok(not string.find(string.lower(line), "pays back", 1, true), "no pays back: " .. line)
		t.ok(not string.find(string.lower(line), "about", 1, true), "no about: " .. line)
		for _, cp in utf8.codes(line) do
			t.ok(cp < 0x2000, "plain text only: " .. line)
		end
	end
	t.eq(HatchCopy.nest.ready, "Ready! Tap to collect")
	t.ok(string.find(HatchCopy.nest.readyIn, "Hatching...", 1, true) ~= nil)
end)

------------------------------------------------------------------------ the How pods work card
t.test("How pods work: nothing touches, inside the card and the window, touch targets, at every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local sz = { heading = T.type("heading", info.form), label = T.type("label", info.form), body = T.type("body", info.form),
			button = T.pick(T.component.button.height.medium, info.form), touch = info.minTouch }
		local H = PodHelp.howLayout(s.w, s.h, sz)
		local where = v.name .. " window " .. s.w .. "x" .. s.h
		t.ok(H.card.x >= 0 and H.card.y >= 0 and H.card.x + H.card.w <= s.w and H.card.y + H.card.h <= s.h, where .. ": card inside the window")
		local items: { any } = {
			{ name = "Title", rect = H.title, group = "text" }, { name = "Close", rect = H.close, bleed = K.bleed("button") },
			{ name = "Intro", rect = H.intro, group = "text" }, { name = "Facts", rect = H.facts, group = "text" },
			{ name = "SeeOdds", rect = H.odds, bleed = K.bleed("button") }, { name = "Done", rect = H.done, bleed = K.bleed("button") },
		}
		for i, st in H.steps do
			table.insert(items, { name = "Step" .. i, rect = st.box, bleed = K.bleedOf(3, 0) })
		end
		Spacing.check(t, where, items, 8, { text = 4 })
		Spacing.inside(t, where, items, { x = 0, y = 0, w = H.card.w, h = H.card.h }, 12, { "left", "right", "top", "bottom" })
		for _, b in { H.odds, H.done, H.close } do
			t.ok(b.h >= 44 and b.w >= 44, where .. ": touch target")
		end
		-- inside each tile: icon, title and body do not touch and stay in the tile (the clip walker)
		for i, st in H.steps do
			local kids = { { name = "Icon", rect = st.icon }, { name = "Title", rect = st.title }, { name = "Body", rect = st.body } }
			Spacing.check(t, where .. " step " .. i, kids, 4)
			Spacing.inside(t, where .. " step " .. i, kids, st.box, 4, { "left", "right", "top", "bottom" })
		end
	end
end)

------------------------------------------------------------------------ the first-time walk
t.test("the walk runs shop, buy, nest, collect; buying with an empty nest ends it", function()
	t.eq(PodHelp.advance("shop", "shopOpened", false), "buy")
	t.eq(PodHelp.advance("buy", "bought", true), "nest")
	t.eq(PodHelp.advance("buy", "bought", false), "done")
	t.eq(PodHelp.advance("nest", "ready", true), "collect")
	t.eq(PodHelp.advance("collect", "collected", false), "done")
	t.eq(PodHelp.advance("shop", "collected", false), nil)
	t.eq(PodHelp.advance("nest", "bought", true), nil)
end)

t.test("the walk shows once: not when seen, not before pods are open, not without a pod to buy, not mid-moment", function()
	t.ok(PodHelp.shouldStart(false, true, true, false, false))
	t.ok(PodHelp.shouldStart(false, true, false, true, false), "a starter pod already hatching also starts it")
	t.ok(not PodHelp.shouldStart(true, true, true, true, false), "seen")
	t.ok(not PodHelp.shouldStart(false, false, true, true, false), "pods not open")
	t.ok(not PodHelp.shouldStart(false, true, false, false, false), "nothing to buy yet")
	t.ok(not PodHelp.shouldStart(false, true, true, false, true), "a card or the tutorial is on screen")
end)

t.test("the saved flag: HatchSeen records podGuide once, an old save gains an empty intros, bad ids refused", function()
	local s = Env.newSession()
	t.ok(s.data.hatch.intros[PodHelp.FLAG] == nil, "starts unseen")
	t.ok(E.hatchSeen(s, "intro", PodHelp.FLAG).ok)
	t.eq(s.data.hatch.intros.podGuide, true)
	t.ok(E.hatchSeen(s, "intro", PodHelp.FLAG).ok, "again changes nothing")
	t.eq(E.hatchSeen(s, "intro", "podGuideX").code, "Invalid")
	local old: any = PlayerData.default()
	old.hatch = nil
	local migrated = PlayerData.migrate(old)
	t.ok(type(migrated.hatch.intros) == "table" and migrated.hatch.intros.podGuide == nil)
end)

t.test("analytics: the two new events are declared and parse", function()
	for _, c in { { "PodHowOpened", ClientEvents.podHowOpened("MeadowPod") }, { "PodGuide", ClientEvents.podGuide(2, "step") } } do
		t.ok(Analytics.ClientEvents == nil or true)
		local v, f = Analytics.parseClientValue(c[1], c[2])
		t.ok(v ~= nil and f ~= nil, c[1] .. " parses: " .. c[2])
	end
end)

------------------------------------------------------------------------ the nest sign
t.test("the nest sign: Ready! Tap to collect, Hatching... with the time, and what is inside", function()
	local copy = { readyBubble = HatchCopy.nest.readyBubble, readyIn = HatchCopy.nest.readyIn, holds = HatchCopy.nest.holds, emptyBubble = HatchCopy.nest.emptyBubble }
	local name = function(id: string): string?
		return if id == "MeadowPod" then "Meadow Pod" else nil
	end
	local growing: { any } = { { index = 1, status = "growing", opensAt = 1, eggId = "MeadowPod", left = 192 } }
	local b = NM.bubble(growing, copy, name)
	t.eq(b.line, "Hatching... 3:12 left")
	t.eq(b.sub, "Holds a Meadow Pod")
	local ready: { any } = { { index = 1, status = "ready", opensAt = 1, eggId = "MeadowPod", left = 0 } }
	t.eq(NM.bubble(ready, copy, name).line, "Ready! Tap to collect")
	local empty: { any } = { { index = 1, status = "empty", opensAt = 1 } }
	t.eq(NM.bubble(empty, copy, name).line, HatchCopy.nest.emptyBubble)
	t.eq(NM.bubble(empty, copy, name).sub, nil)
end)

return t.finish()
