--!strict
-- Pass 9 session retention (Logic/Sessions9 with Config.Sessions): playtime gifts, the free daily spin, server
-- events and the come-back line. Design review (docs/retention9.md 3.2, 3.3): one Gift entry, gifts pay themselves
-- and stop at about 30 minutes, the spin is free only with its odds shown, events have a next-event countdown.
local t = require("./lib/t")
local S = require("../src/Shared/Logic/Sessions9")
local Cfg = require("../src/Shared/Config/Sessions")
local Products = require("../src/Shared/Config/Products")
local Schema = require("../src/Shared/Config/Schema")
local PlayerData = require("../src/Shared/Contracts/PlayerData")

t.test("the sessions config is valid, and nothing sells spins", function()
	local errs: { string } = {}
	Schema.validateSessions(Cfg, Products, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	for _, p in Products do
		t.ok(not string.find(string.lower(p.id), "spin", 1, true), p.id .. " sells spins")
	end
	-- a paid spin product is refused
	local bad = table.clone(Products)
	table.insert(bad, { id = "SpinExtra", kind = "Product", displayName = "x", priceRobux = 25, robloxId = 0, grants = "" })
	local n = 0
	Schema.validateSessions(Cfg, bad, function()
		n += 1
	end)
	t.ok(n > 0, "a spin product fails validation")
end)

t.test("gifts: rising minutes, stop by 30 minutes, every one gives something", function()
	local last = 0
	for _, g in Cfg.gifts do
		t.ok(g.minute > last)
		last = g.minute
		local b = S.bundle(g.reward, 1000)
		t.ok(b.coins ~= nil or b.luckMinutes ~= nil or b.points ~= nil or b.pod ~= nil or (g.reward.spins or 0) > 0, g.id)
	end
	t.ok(last <= 30, "the ladder stops at 30 minutes")
	t.ok(#Cfg.gifts >= 6)
end)

t.test("gifts: due when the session clock passes their minute, once each", function()
	local start = 1000
	t.eq(#S.due(Cfg, start, start + 30, {}), 0)
	local due = S.due(Cfg, start, start + 61, {})
	t.eq(#due, 1)
	t.eq(due[1].id, "G1")
	local claimed = { G1 = true }
	t.eq(#S.due(Cfg, start, start + 61, claimed), 0, "paid once")
	-- a long stall pays everything that came due, in order
	local all = S.due(Cfg, start, start + 3600, {})
	t.eq(#all, #Cfg.gifts)
	t.eq(all[1].id, "G1")
	local ready, nextUp = S.giftSummary(Cfg, start, start + 61, claimed)
	t.eq(ready, 0)
	t.eq(nextUp and nextUp.id, "G2")
	t.near(S.ringFraction(Cfg, start, start + 120, nextUp), 0.5, 1e-9) -- from minute 1 to minute 3
	local _, none = S.giftSummary(Cfg, start, start + 3600, {})
	t.eq(none, nil)
	t.eq(S.ringFraction(Cfg, start, start + 3600, none), 1)
end)

t.test("rewards: coins are a share of the next gate, other kinds pass through", function()
	local b = S.bundle({ gateFraction = 0.05 }, 2000)
	t.eq(b.coins, 100)
	t.eq(S.bundle({ gateFraction = 0.0001 }, 10).coins, 1, "never zero coins")
	local p = S.bundle({ luckMinutes = 10, points = 1, pod = "Shiny" }, 0)
	t.eq(p.luckMinutes, 10)
	t.eq(p.points, 1)
	t.eq(p.pod, "Shiny")
	t.eq(p.coins, nil)
end)

t.test("spin: one free spin per UTC day, then banked extras, capped", function()
	local st = { lastFreeDay = 0, extra = 0, total = 0 }
	local day = 20000 * 86400 + 5
	local ok, kind = S.useSpin(st, day)
	t.ok(ok)
	t.eq(kind, "Free")
	t.ok(not (S.useSpin(st, day + 60)), "no second free spin today")
	t.eq(S.nextFreeIn(st, day + 60), 86400 - 65)
	t.eq(S.addSpins(st, 5, Cfg.spin.maxExtra), Cfg.spin.maxExtra)
	local ok2, kind2 = S.useSpin(st, day + 60)
	t.ok(ok2)
	t.eq(kind2, "Extra")
	t.eq(st.extra, Cfg.spin.maxExtra - 1)
	t.eq(st.total, 2)
	local ok3, kind3 = S.useSpin(st, day + 86400)
	t.ok(ok3)
	t.eq(kind3, "Free", "tomorrow's free spin comes first")
end)

t.test("spin: every slice wins, weights pick the right slice, odds add to 100", function()
	local segs = Cfg.spin.segments
	t.ok(#segs >= 6)
	local sum = 0
	for i, p in S.oddsPercent(segs) do
		t.ok(p > 0, segs[i].id .. " has a chance")
		sum += p
	end
	t.near(sum, 100, 0.3)
	t.eq(S.pickSegment(segs, 0), 1)
	t.eq(S.pickSegment(segs, 0.9999999), #segs)
	-- 100 000 evenly spaced rolls land in proportion to the weights
	local counts: { [number]: number } = {}
	for k = 0, 99999 do
		local i = S.pickSegment(segs, k / 100000)
		counts[i] = (counts[i] or 0) + 1
	end
	local total = 0
	for _, s in segs do
		total += s.weight
	end
	for i, s in segs do
		t.near((counts[i] or 0) / 100000, s.weight / total, 0.001)
	end
end)

t.test("spin: the wheel lands the chosen slice under the pointer, always turning forward", function()
	local n = #Cfg.spin.segments
	for i = 1, n do
		for _, from in { 0, 37, -720, 1000 } do
			local r = S.landingRotation(from, i, n, 5)
			t.ok(r >= from + 5 * 360 - 1e-9, "forward")
			t.ok(r < from + 6 * 360 + 1e-9, "at most one extra turn")
			t.eq(S.segmentAt(r, n), i)
		end
	end
end)

t.test("events: the global schedule is the same on every server (UTC), with a countdown to the next", function()
	local hour = 500000 -- an even UTC hour
	local base = hour * 3600
	local w = S.globalAt(Cfg, base + 60)
	t.eq(w and w.id, "LuckyHour")
	t.eq(w and w.endsAt, base + 600)
	t.eq(S.globalAt(Cfg, base + 700), nil)
	local cr = S.globalAt(Cfg, base + 30 * 60 + 10)
	t.eq(cr and cr.id, "CoinRush")
	t.eq(S.globalAt(Cfg, base + 3600 + 60), nil, "Lucky Hour only on even hours")
	local nx = S.nextGlobal(Cfg, base + 700)
	t.eq(nx and nx.id, "CoinRush")
	t.eq(nx and nx.startsAt, base + 1800)
	local luck, coins = S.effects(Cfg, { "LuckyHour" })
	t.eq(luck, 2)
	t.eq(coins, 1)
	local l2, c2 = S.effects(Cfg, { "LuckyHour", "CoinRush" })
	t.eq(l2, 2)
	t.eq(c2, 2)
end)

t.test("events: a server's mini event never overlaps the global schedule", function()
	local base = 500000 * 3600
	t.eq(S.miniAt(Cfg, base + 60, 0.3), nil, "Lucky Hour is on")
	t.eq(S.miniAt(Cfg, base + 1800 - 120, 0.3), nil, "Coin Rush is due within its length")
	local m = S.miniAt(Cfg, base + 15 * 60, 0.3)
	t.eq(m and m.id, "RareRain")
	t.ok(m ~= nil and S.globalAt(Cfg, m.endsAt - 1) == nil)
	local gap = S.miniGap(Cfg, 0.5)
	t.ok(gap >= Cfg.events.mini.minGapMinutes * 60 and gap <= Cfg.events.mini.maxGapMinutes * 60)
	t.eq(S.sooner(nil, m), m)
end)

t.test("come back: the free spin's wait, the next event, and the gifts start again", function()
	local now = 500000 * 3600 + 700
	local cb = S.comeBack(Cfg, { lastFreeDay = S.dayOf(now), extra = 0, total = 1 }, now)
	t.ok(cb.spinIn > 0)
	t.eq(cb.nextEvent and cb.nextEvent.id, "CoinRush")
	t.ok(cb.giftsReset)
	t.eq(S.comeBack(Cfg, { lastFreeDay = 0, extra = 0, total = 0 }, now).spinIn, 0)
end)

t.test("PlayerData: an old save gains the spin field (additive, no version bump)", function()
	local old = PlayerData.default(0) :: any
	old.spin = nil
	local m = PlayerData.migrate(old, 10) :: any
	t.eq(m.spin.lastFreeDay, 0)
	t.eq(m.spin.extra, 0)
	t.eq(m.spin.total, 0)
	local bad = PlayerData.default(0) :: any
	bad.spin = { lastFreeDay = -5, extra = 1e9, total = "x" }
	local m2 = PlayerData.migrate(bad, 10) :: any
	t.eq(m2.spin.lastFreeDay, 0)
	t.eq(m2.spin.extra, 0)
	t.eq(m2.spin.total, 0)
	local cs = PlayerData.toClientState(m, 0, 0, {}) :: any
	t.eq(cs.spin.extra, 0)
end)

t.test("the event line: running events count down, the next event (or flock) shows only when it is soon", function()
	local soon = Cfg.events.soonSeconds
	local now = 1000000
	local v = S.chipView(now, "LuckyHour", now + 252, "CoinRush", now + 2000, nil, soon)
	t.eq(v.mode, "Active")
	t.eq(v.id, "LuckyHour")
	t.eq(v.seconds, 252)
	-- nothing running: the next event once it is within soonSeconds
	t.eq(S.chipView(now, "", 0, "CoinRush", now + soon + 30, nil, soon).mode, "None")
	local s2 = S.chipView(now, "", 0, "CoinRush", now + 130, nil, soon)
	t.eq(s2.mode, "Soon")
	t.eq(s2.id, "CoinRush")
	t.eq(s2.seconds, 130)
	-- the Golden Flock counts as an event when it is the sooner one ("Golden Flock in 2:10")
	local f = S.chipView(now, "", 0, "CoinRush", now + 170, now + 130, soon)
	t.eq(f.id, "GoldenFlock")
	t.eq(S.chipView(now, "", 0, "", 0, now + 130, soon).id, "GoldenFlock")
	-- an ended event is not "running"
	t.eq(S.chipView(now, "LuckyHour", now - 1, "", 0, nil, soon).mode, "None")
	-- compact phones pulse at three moments, each once
	t.eq(S.chipPulseKey(s2, soon), "soon:CoinRush")
	t.eq(S.chipPulseKey(S.chipView(now, "", 0, "CoinRush", now + 50, nil, soon), soon), "minute:CoinRush")
	t.eq(S.chipPulseKey(v, soon), "start:LuckyHour")
	t.eq(S.chipPulseKey({ mode = "None", seconds = 0 }, soon), nil)
end)

t.test("the client side has words, icons and a colour for everything", function()
	local RC = require("../src/Client/Retention/RetentionCopy") :: any
	local Icons7 = require("../src/Shared/Ui/Icons7") :: any
	local Theme7 = require("../src/Client/UI/Theme7") :: any
	local SC = RC.sessions
	for _, seg in Cfg.spin.segments do
		t.ok(type(SC.segments[seg.id]) == "string", "slice name " .. seg.id)
		t.ok(Icons7.ids[seg.icon] ~= nil, "slice icon " .. seg.icon)
		t.ok(Theme7.accent[seg.colour] ~= nil, "slice colour " .. seg.colour)
	end
	for _, g in Cfg.gifts do
		t.ok(Icons7.ids[g.icon] ~= nil, "gift icon " .. g.icon)
		if g.reward.pod then
			t.ok(type(SC.what.pod[g.reward.pod]) == "string", "pod words " .. g.reward.pod)
		end
	end
	for _, d in Cfg.events.defs do
		t.ok(type(SC.events.names[d.id]) == "string" and type(SC.events.does[d.id]) == "string", "event words " .. d.id)
		t.ok(Icons7.ids[d.icon] ~= nil, "event icon " .. d.icon)
		t.ok(Theme7.accent[d.colour] ~= nil, "event colour " .. d.colour)
	end
	t.ok(type(SC.events.names.GoldenFlock) == "string")
	for _, k in { "chest", "clock", "arrow_right", "flock" } do
		t.ok(Icons7.ids[k] ~= nil, "icon " .. k)
	end
	t.ok(Theme7.feature.gifts ~= nil, "the Gifts header colour")
	-- plain words: no "bot", no emoji-range bytes
	local function walk(v: any)
		if type(v) == "string" then
			t.ok(not string.find(string.lower(v), "bot", 1, true), v)
			t.ok(not string.find(v, "[\240-\244]"), v)
		elseif type(v) == "table" then
			for _, x in v do
				walk(x)
			end
		end
	end
	walk(SC)
end)

t.test("the Gift tile fits every HUD: five utility tiles plus Players, 44 pt, clear of the centre and the toasts", function()
	local L = require("../src/Client/UI/Layout") :: any
	local sizes = {
		{ 844, 390, true }, { 932, 430, true }, { 667, 375, true }, { 750, 330, true }, { 838, 372, true },
		{ 1180, 820, true }, { 1024, 768, true }, { 1366, 1024, true }, { 2048, 1536, true },
		{ 1920, 1080, false }, { 1366, 768, false },
	}
	for _, v in sizes do
		local name = v[1] .. "x" .. v[2]
		local info = L.compute(v[1], v[2], v[3], nil)
		local hud = L.hud(info, 6, { quest = true, utility = 5, players = v[3] })
		t.ok(hud.utilSize * info.scale >= 44 - 1e-9, name .. ": tile under 44 pt")
		local cells = hud.utilCols * hud.utilRows
		local need = 5 + (if v[3] and hud.players.w > 0 and L.overlaps(hud.players, hud.utility) then 1 else 0)
		t.ok(cells >= need, name .. ": the utility block holds every tile")
		if not hud.compact then
			-- the fan on compact phones is tap-only and opens under the stage pill (ui_phone_hud); elsewhere the
			-- block stands, so it keeps clear of the centre box and the toast lane
			t.ok(not L.overlaps(hud.utility, hud.centre), name .. ": utility in the centre box")
			t.ok(not L.overlaps(hud.utility, hud.toasts), name .. ": utility on the toasts")
			if hud.players.w > 0 then
				t.ok(not L.overlaps(hud.players, hud.centre), name .. ": Players in the centre box")
				t.ok(not L.overlaps(hud.players, hud.stage) and not L.overlaps(hud.players, hud.coins), name .. ": Players on a plate")
			end
		end
	end
	-- gridRight: a short last row sits at the right
	local c, r = L.gridCellRight(6, 6, 5)
	t.eq(c, 4)
	t.eq(r, 1)
	c, r = L.gridCellRight(2, 6, 5)
	t.eq(c, 1)
	t.eq(r, 0)
end)

return t.finish()
