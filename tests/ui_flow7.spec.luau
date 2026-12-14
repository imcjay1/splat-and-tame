--!strict
-- Pass 7 UI flow: the one presentation queue (nothing in the centre ever overlaps), side notice placement on every
-- device, and the compact player list that replaces Roblox's PlayerList.
local t = require("./lib/t")
local Q = require("../src/Client/UI/PresentQueue")
local NotifyStack = require("../src/Client/UI/NotifyStack")
local LB = require("../src/Client/UI/LeaderboardModel")
local L = require("../src/Client/UI/Layout")

local P = Q.priority
local C = Q.config

t.test("opening a gate: stage card, unlock cards and the away card show one after another, never together", function()
	local s = Q.new()
	-- what the gate in Cameron's screenshot raised, in the order it arrived
	Q.push(s, "unlock:Quests", P.normal, nil, 0)
	Q.push(s, "onboarding:AwayEarnings", P.normal, nil, 0.1)
	Q.push(s, "stage:Meadow_02", P.high, nil, 0.2)
	local shown: { string } = {}
	local now = 0.3
	for _ = 1, 400 do
		local item = Q.next(s, now, false)
		if item then
			table.insert(shown, item.id)
			t.eq(Q.pending(s), 3 - #shown + 1, "exactly one is on screen")
		end
		if s.current and now - (s.current.shownAt :: number) >= 3 then
			t.ok(Q.finish(s, s.current.id, now))
		end
		now += 0.1
	end
	t.eq(table.concat(shown, ","), "stage:Meadow_02,unlock:Quests,onboarding:AwayEarnings")
	t.eq(Q.pending(s), 0)
end)

t.test("only one item is ever current, and the next waits for the gap", function()
	local s = Q.new()
	Q.push(s, "a", P.normal, nil, 0)
	Q.push(s, "b", P.normal, nil, 0)
	local a = Q.next(s, 0, false) :: any
	t.eq(a.id, "a")
	t.eq((Q.next(s, 5, false)), nil, "a is still up")
	t.ok(Q.busy(s))
	t.ok(not Q.finish(s, "b", 5), "a late report for the wrong item changes nothing")
	t.ok(Q.finish(s, "a", 5))
	t.ok(not Q.finish(s, "a", 5), "done twice counts once")
	t.eq((Q.next(s, 5 + C.gap / 2, false)), nil, "inside the gap")
	t.eq(((Q.next(s, 5.01 + C.gap, false)) :: any).id, "b")
end)

t.test("every item gets its read time unless the player dismisses it", function()
	t.eq(Q.readSeconds(nil), C.minRead)
	t.eq(Q.readSeconds(1), C.minRead)
	t.eq(Q.readSeconds(6), 6)
	t.ok(C.minRead >= 2.5)
	local s = Q.new()
	Q.push(s, "card", P.normal, nil, 0)
	Q.next(s, 10, false)
	t.ok(not Q.readDone(s, 10 + C.minRead - 0.1), "nothing automatic may close it yet")
	t.ok(Q.readDone(s, 10 + C.minRead))
	t.ok(Q.finish(s, "card", 10.4), "a tap closes it at any time")
	t.ok(Q.readDone(s, 10.4), "nothing on screen")
end)

t.test("the same id is one item: the newest content, its place kept", function()
	local s = Q.new()
	Q.push(s, "levelUp", P.normal, "level 2", 0)
	Q.push(s, "other", P.normal, "x", 0)
	t.eq(Q.push(s, "levelUp", P.normal, "level 3", 1), "updated")
	local it = Q.next(s, 1, false) :: any
	t.eq(it.id, "levelUp"); t.eq(it.payload, "level 3")
	t.eq(Q.push(s, "levelUp", P.normal, "level 4", 2), "showing")
	t.eq(Q.pending(s), 2)
	t.ok(Q.cancel(s, "other")); t.ok(not Q.cancel(s, "other"))
end)

t.test("a panel open blocks new items; a stale banner is dropped, a card waits", function()
	local s = Q.new()
	Q.push(s, "stage:enter", P.low, nil, 0, 4) -- an "entering" banner: worthless after 4 s
	Q.push(s, "unlock:Pets", P.normal, nil, 0)
	local item, dropped = Q.next(s, 2, true)
	t.eq(item, nil); t.eq(#dropped, 0)
	item, dropped = Q.next(s, 6, true)
	t.eq(item, nil); t.eq(#dropped, 1); t.eq(dropped[1].id, "stage:enter")
	item = Q.next(s, 60, false)
	t.eq((item :: any).id, "unlock:Pets", "the card waited a minute for the panel to close")
end)

t.test("a reveal never plays over a card: it waits, and nothing new starts in front of it", function()
	local s = Q.new()
	Q.push(s, "card", P.normal, nil, 0)
	Q.push(s, "next", P.urgent, nil, 0)
	t.eq(((Q.next(s, 0, false)) :: any).id, "next")
	local granted, evict = Q.hold(s, "cinematic", 1)
	t.ok(not granted and not evict, "the card on screen keeps its time")
	Q.finish(s, "next", 4)
	t.eq((Q.next(s, 10, false)), nil, "the reveal is waiting: no new card jumps in")
	granted = Q.hold(s, "cinematic", 10)
	t.ok(granted)
	t.ok(Q.busy(s))
	t.eq((Q.next(s, 20, false)), nil, "the reveal owns the centre")
	Q.release(s, "cinematic", 25)
	t.eq((Q.next(s, 25.1, false)), nil, "the gap applies after a reveal too")
	t.eq(((Q.next(s, 25.01 + C.gap, false)) :: any).id, "card")
end)

t.test("a card that will not go steps aside for a reveal after holdWait, never before", function()
	local s = Q.new()
	Q.push(s, "sticky", P.normal, nil, 0)
	Q.next(s, 0, false)
	local _, evict = Q.hold(s, "cinematic", 1)
	t.ok(not evict)
	_, evict = Q.hold(s, "cinematic", 1 + C.holdWait - 0.2)
	t.ok(not evict)
	_, evict = Q.hold(s, "cinematic", 1 + C.holdWait)
	t.ok(evict)
	Q.finish(s, "sticky", 1 + C.holdWait)
	t.ok((Q.hold(s, "cinematic", 1 + C.holdWait)))
	t.ok((Q.hold(s, "cinematic", 99)), "asking again while held is fine")
	-- a free centre is granted at once
	local s2 = Q.new()
	t.ok((Q.hold(s2, "cinematic", 0)))
	Q.release(s2, "cinematic", 1)
	t.ok(not Q.busy(s2))
end)

t.test("the queue is capped: the lowest priority, then the oldest, is dropped", function()
	local s = Q.new()
	Q.push(s, "keep", P.urgent, nil, 0)
	Q.push(s, "low", P.low, nil, 0)
	for i = 1, C.cap - 1 do
		Q.push(s, "n" .. i, P.normal, nil, 0)
	end
	t.eq(#s.queue, C.cap)
	for _, it in s.queue do
		t.ok(it.id ~= "low")
	end
end)

------------------------------------------------------------------------ side notices and toasts
local DEVICES = {
	{ name = "phone portrait", w = 390, h = 844, touch = true },
	{ name = "phone landscape", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "small Android landscape", w = 640, h = 360, touch = true },
	{ name = "tablet portrait", w = 820, h = 1180, touch = true },
	{ name = "tablet landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop", w = 1280, h = 720, touch = false },
	{ name = "Studio window", w = 1490, h = 815, touch = false },
}
local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("side notices never overlap the toasts or the top-right HUD column, on any device", function()
	for _, v in DEVICES do
		for _, ins in { { top = 0, left = 0, bottom = 0, right = 0 }, { top = 47, left = 47, bottom = 34, right = 47 } } do
			local info = L.compute(v.w, v.h, v.touch, ins)
			local hud = L.hud(info, 10, { quest = true })
			local avoid = { hud.strip, hud.pen, hud.flock, hud.toasts }
			local r = NotifyStack.sideRect(info.viewW, info.viewH, info.margin.right, info.form == "phone", avoid)
			for i, a in avoid do
				t.ok(not overlaps(r, a), v.name .. ": side notices over HUD block " .. i)
			end
			t.ok(r.x >= 0 and r.x + r.w <= info.viewW, v.name .. ": on screen")
		end
	end
end)

t.test("the HUD keeps a gap under the Roblox top bar on every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, nil)
		t.ok(info.margin.top >= L.TOP_CLEAR, v.name)
		local hud = L.hud(info, 10, { quest = true })
		for name, r in { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen } :: any do
			t.ok(r.y >= L.TOP_CLEAR, v.name .. ": " .. name .. " clears the top bar")
		end
	end
end)

------------------------------------------------------------------------ player list
t.test("player list rows: sorted, capped, the local player flagged", function()
	local rows = LB.rows({
		{ userId = 1, name = "cami", stage = 2, rebirths = 0 },
		{ userId = 2, name = "Zed", stage = 40, rebirths = 1 },
		{ userId = 3, name = "Abe", stage = 12, rebirths = 0 },
		{ userId = 4, name = "Bea", stage = 12, rebirths = 0 },
	}, 1)
	local names = {}
	for _, r in rows do
		table.insert(names, r.name)
	end
	t.eq(table.concat(names, ","), "Zed,Abe,Bea,cami")
	t.ok(rows[4].me and not rows[1].me)
	t.eq(rows[1].rank, 1)
	local many = {}
	for i = 1, 12 do
		table.insert(many, { userId = i, name = "p" .. i, stage = i, rebirths = 0 })
	end
	t.eq(#LB.rows(many, 1), LB.MAX_ROWS)
	t.eq(LB.shortName("cami"), "cami")
	t.ok(#LB.shortName("AVeryLongDisplayNameIndeed") < #"AVeryLongDisplayNameIndeed")
end)

t.test("the player list sits under the stage strip, on screen, clear of the HUD, on every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, nil)
		local hud = L.hud(info, 10, { quest = true })
		for _, n in { 1, 8 } do
			local r = LB.place(info.viewW, info.viewH, info.margin.right, info.margin.bottom, hud.strip, n)
			t.ok(r.x >= 0 and r.x + r.w <= info.viewW and r.y >= 0, v.name .. ": on screen")
			if not v.touch then -- it opens on Tab, so only where there is a keyboard
				t.ok(r.y + r.h <= info.viewH, v.name .. ": fits")
				for name, b in { strip = hud.strip, pen = hud.pen, flock = hud.flock, coins = hud.coins } :: any do
					t.ok(not overlaps(r, b), v.name .. ": player list over " .. name)
				end
				-- and the side notices move under it while it is open
				local side = NotifyStack.sideRect(info.viewW, info.viewH, info.margin.right, false, { hud.strip, hud.toasts, r })
				t.ok(not overlaps(side, r), v.name .. ": side notices under the list")
			end
		end
	end
end)

return t.finish()
