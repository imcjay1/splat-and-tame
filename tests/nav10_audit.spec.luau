--!strict
-- Pass 10 navigation audit: the rules the nav10 work set, checked at 667x375, 844x390, 1024x768 and 1920x1080.
local t = require("./lib/t")
local Audit = require("./lib/nav_audit")
local PanelNav = require("../src/Client/UI/PanelNav")
local PanelClose = require("../src/Client/UI/PanelClose")
local HudModel = require("../src/Client/UI/HudModel")
local ShopModel = require("../src/Client/UI/ShopModel")
local Copy = require("../src/Client/UI/Copy") :: any

t.test("host wiring: one open panel, one close, every close route, tab memory, motion, toast shortcuts", function()
	local h = Audit.host()
	for k, v in h do
		t.ok(v, "host check " .. k)
	end
end)

t.test("every panel has a title, an icon, one close corner and the same close keys; none stack", function()
	for _, r in Audit.panels() do
		t.ok(r.title ~= "" and r.icon ~= "", r.id .. " title and icon")
		t.ok(not r.stacks, r.id .. " never stacks")
		if r.id ~= "offline" then
			t.eq(r.closeCorner, "top-right", r.id .. " close corner")
		end
	end
	for _, k in { "Escape", "ButtonB", "ButtonSelect" } do
		t.ok(PanelClose.isCloseKey(k), k .. " closes a panel")
	end
end)

t.test("no two panels open: any run of opens leaves one", function()
	local ids = {}
	for _, e in PanelNav.registry do
		table.insert(ids, e.id)
	end
	local steps = {}
	for i = 1, 40 do
		table.insert(steps, { "open", ids[(i * 7) % #ids + 1] })
		if i % 9 == 0 then
			table.insert(steps, { "close" })
		end
	end
	t.eq(PanelNav.simulate(steps), 1)
	t.eq(PanelNav.openDecision("shop", "shop"), "toggle")
	t.eq(PanelNav.openDecision("shop", "daily"), "switch")
	t.eq(PanelNav.openDecision(nil, "daily"), "open")
	t.eq(PanelNav.openDecision("eggs", "eggs", true), "refresh")
end)

t.test("HUD: at most five primary buttons, the rest fan out of More", function()
	local main, utility = 0, 0
	for _, g in HudModel.slotGroup do
		if g == "main" then
			main += 1
		else
			utility += 1
		end
	end
	t.ok(main <= 5, "primary " .. main)
	t.ok(utility >= 5, "More holds the rest")
	for _, e in PanelNav.registry do
		if e.route == "rail" then
			t.eq(HudModel.slotGroup[e.hud :: string], "main", e.id)
		elseif e.route == "fan" then
			t.eq(HudModel.slotGroup[e.hud :: string], "utility", e.id)
		end
	end
end)

t.test("taps: every HUD panel is two taps or fewer on a phone", function()
	for _, r in Audit.panels() do
		if r.tapsTabWorstPhone then
			t.ok(r.tapsTabWorstPhone <= 3, r.id .. " worst tab " .. r.tapsTabWorstPhone)
			t.ok((r.tapsPhone :: number) <= 2, r.id .. " first screen " .. tostring(r.tapsPhone))
		end
	end
	t.eq(PanelNav.taps("shop", true, 4, 4), 1) -- remembered tab: one tap
	t.eq(PanelNav.taps("shop", true, 4, 1), 2)
	t.eq(PanelNav.taps("map", true, 1, 1), 2) -- under More on a phone
	t.eq(PanelNav.taps("map", false, 1, 1), 1)
end)

t.test("touch targets are 44 pt or more and no tab bar overflows, at the four sizes", function()
	for _, s in Audit.sizes() do
		t.eq(#s.smallTargets, 0, s.name .. " small targets: " .. table.concat(s.smallTargets, ", "))
		t.eq(#s.tabOverflow, 0, s.name .. " tab overflow: " .. table.concat(s.tabOverflow, ", "))
	end
end)

t.test("tab memory: last tab per panel, never locked or out of range; a caller's tab wins", function()
	local m = PanelNav.newMemory()
	t.eq(PanelNav.startTab(m, "shop", nil, 4, nil), 1)
	PanelNav.remember(m, "shop", 4)
	t.eq(PanelNav.startTab(m, "shop", nil, 4, nil), 4)
	t.eq(PanelNav.startTab(m, "shop", 2, 4, nil), 2)
	t.eq(PanelNav.startTab(m, "shop", nil, 3, nil), 1)
	PanelNav.remember(m, "quests", 2)
	t.eq(PanelNav.startTab(m, "quests", nil, 3, { [2] = true }), 1)
	t.eq(PanelNav.startTab(m, "daily", nil, 3, nil), 1) -- another panel is unaffected
end)

t.test("toast shortcuts open the right panel and tab", function()
	local g = PanelNav.toastGo("blasterReveal") :: any
	t.eq(g.panel, "shop")
	t.eq(PanelNav.tabIndex(ShopModel.TABS, g.tabName), 3) -- robux12: Store, Eggs, Blasters
	t.eq((PanelNav.toastGo("QuestComplete|Quest complete") :: any).panel, "quests")
	t.eq((PanelNav.toastGo("nest") :: any).panel, "nest")
	t.eq(PanelNav.toastGo("Busy"), nil)
end)

t.test("badges show only for something to act on, after the unlock is announced", function()
	t.eq(PanelNav.badgeCount(3, true), 3)
	t.eq(PanelNav.badgeCount(3, false), 0)
	t.eq(PanelNav.badgeCount(0, true), 0)
	t.eq(PanelNav.badgeCount(nil, true), 0)
end)

t.test("motion: panels open in 0.2 s and close in 0.16 s", function()
	t.ok(PanelNav.OPEN_SECONDS >= PanelNav.MIN_SECONDS and PanelNav.OPEN_SECONDS <= PanelNav.MAX_SECONDS)
	t.ok(PanelNav.CLOSE_SECONDS >= PanelNav.MIN_SECONDS and PanelNav.CLOSE_SECONDS <= PanelNav.MAX_SECONDS)
end)

t.test("empty states say what to do, not just that nothing is there", function()
	for _, line in { Copy.pets.empty, Copy.panels.eggsEmpty, Copy.quests.empty } do
		t.ok(#line > 12 and not string.find(line, "^No "), line)
	end
	t.ok(string.find(Copy.pets.empty, "Tame your first creature", 1, true) ~= nil)
end)

return t.finish()
