--!strict
-- QA round 3 (13 Dec): toast stack and reveal card against the coin header, stage strip inside the safe area, one close
-- path for every panel, new quests start at zero, and expired quests.
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local CardLayout = require("../src/Client/UI/CardLayout")
local PanelClose = require("../src/Client/UI/PanelClose")
local QuestModel = require("../src/Client/UI/QuestModel")
local Copy = require("../src/Client/UI/Copy")
local Env = require("./lib/econ_env")
local LQ = require("../src/Shared/Logic/Quests")
local QCfg = require("../src/Shared/Config/Quests")

local VIEWPORTS = {
	{ name = "iPhone 14 portrait", w = 390, h = 844, touch = true },
	{ name = "iPhone 14 landscape", w = 844, h = 390, touch = true },
	{ name = "small Android landscape", w = 640, h = 360, touch = true },
	{ name = "iPad portrait", w = 820, h = 1180, touch = true },
	{ name = "iPad landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false },
}

---------------------------------------------------------------- 1. toasts and reveal cards vs the coin header
t.test("toast stack never overlaps the coin pill or the income chip at the 8 viewports, 2 rows on phones", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch)
		local hud = L.hud(info, 6, { quest = true })
		t.ok(not L.overlaps(hud.toasts, hud.pill), v.name .. ": toasts over the coin pill")
		t.ok(not L.overlaps(hud.toasts, hud.income), v.name .. ": toasts over the income chip")
		t.ok(not L.overlaps(hud.toasts, hud.coins), v.name .. ": toasts over the coin block")
		if info.form == "phone" then
			t.ok(hud.toastRows <= 2, v.name .. ": phones show at most 2 rows")
		else
			t.ok(hud.toastRows <= 3, v.name)
		end
		-- pass 7: exactly one toast row (Theme7.flow.toastRows); repeats merge, the rest wait
		t.eq(hud.toastRows, 1)
		t.ok(hud.toasts.h > 0, v.name)
	end
end)

t.test("a Common reveal card with a full toast stack stays below the coin header, whatever the top inset", function()
	local cardH = CardLayout.height({ 120, 40, 44, 22 })
	for _, v in VIEWPORTS do
		for _, insetPx in { 0, 36, 58 } do
			-- the card lives in a full-screen gui: its y origin is the screen top, the HUD's is `insetPx` lower
			local info = L.compute(v.w, v.h - insetPx, v.touch) -- the HUD gui is shorter by the inset
			local hud = L.hud(info, 6, { quest = true })
			local screenScale = select(2, L.scaleFor(v.w, v.h, v.touch))
			local vh = v.h / screenScale
			for rows = 0, hud.toastRows do
				local safe = L.celebrationTopOn(hud, rows, info.scale, insetPx, screenScale)
				local centre = CardLayout.centreY(vh, cardH, safe)
				local cardTop = centre - cardH / 2
				local coinsBottom = (insetPx + (hud.coins.y + hud.coins.h) * info.scale) / screenScale
				t.ok(cardTop >= coinsBottom - 1e-6, string.format("%s inset %d rows %d: card top %.1f over the coin header (bottom %.1f)", v.name, insetPx, rows, cardTop, coinsBottom))
				if rows > 0 then
					local toastsBottom = (insetPx + (hud.toasts.y + rows * 52 + (rows - 1) * 6) * info.scale) / screenScale
					t.ok(cardTop >= toastsBottom - 1e-6, v.name .. ": card over the toast rows")
				end
			end
		end
	end
end)

t.test("guiY maps HUD design px into another gui's design px", function()
	t.eq(L.guiY(100, 1, 0, 1), 100)
	t.eq(L.guiY(100, 1, 36, 1), 136)
	t.near(L.guiY(100, 0.8, 36, 0.8), 100 + 45, 1e-9)
	t.near(L.guiY(50, 1, 0, 2), 25, 1e-9)
end)

---------------------------------------------------------------- 2. stage strip inside the safe area
t.test("stage strip card sits inside the safe area at the 8 viewports and at 1199 and 1482 wide", function()
	local views = {}
	for _, v in VIEWPORTS do
		table.insert(views, v)
	end
	for _, w in { 1199, 1482 } do
		for _, h in { 597, 655, 720 } do
			table.insert(views, { name = w .. "x" .. h .. " desktop", w = w, h = h, touch = false })
			table.insert(views, { name = w .. "x" .. h .. " touch", w = w, h = h, touch = true })
		end
	end
	for _, v in views do
		for _, ins in { { 0, 0, 0, 0 }, { 0, 47, 0, 47 }, { 20, 59, 34, 59 } } do
			local info = L.compute(v.w, v.h, v.touch, { top = ins[1], left = ins[2], bottom = ins[3], right = ins[4] })
			local hud = L.hud(info, 6, { quest = true })
			local r = hud.strip
			t.ok(r.x >= info.margin.left - 1e-6, v.name .. ": strip past the left edge")
			t.ok(r.x + r.w <= info.viewW - info.margin.right + 1e-6, string.format("%s: strip card ends at %.1f, safe edge %.1f", v.name, r.x + r.w, info.viewW - info.margin.right))
			t.ok(L.inside(r, info.viewW, info.viewH, info.margin), v.name .. ": strip outside the safe area")
		end
	end
end)

t.test("clampX slides a rect in, narrows it when it cannot fit, and leaves a good one alone", function()
	local m = { top = 8, left = 8, bottom = 8, right = 8 }
	local ok = L.clampX({ x = 100, y = 5, w = 200, h = 60 }, 1000, m)
	t.eq(ok.x, 100); t.eq(ok.w, 200); t.eq(ok.y, 5)
	local past = L.clampX({ x = 800, y = 5, w = 200, h = 60 }, 1000, m)
	t.eq(past.x + past.w, 992)
	local left = L.clampX({ x = -30, y = 5, w = 200, h = 60 }, 1000, m)
	t.eq(left.x, 8)
	local wide = L.clampX({ x = 0, y = 5, w = 1200, h = 60 }, 1000, m)
	t.eq(wide.w, 984); t.eq(wide.x, 8)
end)

t.test("overshoot: pull a card back by the pixels it runs past, in design px", function()
	t.eq(L.overshoot(100, 900, 8, 992, 1), 0)
	t.near(L.overshoot(800, 1005, 8, 992, 1), -13, 1e-9)
	t.near(L.overshoot(800, 1005, 8, 992, 0.5), -26, 1e-9)
	t.near(L.overshoot(-5, 200, 8, 992, 1), 13, 1e-9)
end)

---------------------------------------------------------------- 4. one close path
local function read(p: string): string
	return fs.readFile(p)
end

t.test("PanelClose: every route is a known source and only closes an open panel", function()
	for _, s in { "x", "backdrop", "escape", "menu", "pad_b" } do
		t.eq(PanelClose.decide(true, s), "close", s)
		t.eq(PanelClose.decide(false, s), "ignore", s .. " with nothing open")
		t.ok(PanelClose.isSource(s))
	end
	t.eq(PanelClose.decide(true, "tap_prompt"), "ignore")
	t.ok(PanelClose.isCloseKey("Escape")); t.ok(PanelClose.isCloseKey("ButtonB")); t.ok(not PanelClose.isCloseKey("E"))
	t.ok(not PanelClose.promptsEnabled(true), "walk-up prompts are off while a panel is open")
	t.ok(PanelClose.promptsEnabled(false))
end)

t.test("Panels: X, backdrop, Escape, the menu and B all go through requestClose; prompts follow the panel", function()
	local src = read("src/Client/UI/Panels/init.luau")
	t.ok(string.find(src, "function Panels.requestClose", 1, true) ~= nil)
	t.ok(string.find(src, 'Panels.requestClose("x")', 1, true) ~= nil, "X")
	t.ok(string.find(src, 'Panels.requestClose("backdrop")', 1, true) ~= nil, "backdrop")
	t.ok(string.find(src, "Enum.KeyCode.Escape, Enum.KeyCode.ButtonB", 1, true) ~= nil, "Escape and B bound together")
	t.ok(string.find(src, "GuiService.MenuOpened", 1, true) ~= nil, "menu fallback")
	t.ok(string.find(src, "ProximityPromptService.Enabled = PanelClose.promptsEnabled(true)", 1, true) ~= nil, "prompts off on open")
	t.ok(string.find(src, "ProximityPromptService.Enabled = PanelClose.promptsEnabled(false)", 1, true) ~= nil, "prompts on at close")
	-- the old direct hookup of the X to Panels.close is gone
	t.ok(string.find(src, "Ui.closeButton(face, Panels.close)", 1, true) == nil)
	local pad = read("src/Client/UI/PadNav.luau")
	t.ok(string.find(pad, "SplatPadBack", 1, true) == nil, "B has one binding, in Panels")
end)

t.test("every panel module is closed by the same X (no panel builds its own close button)", function()
	for _, f in fs.readDir("src/Client/UI/Panels") do
		if f ~= "init.luau" and f ~= "Kit.luau" then
			local src = read("src/Client/UI/Panels/" .. f)
			t.ok(string.find(src, "closeButton", 1, true) == nil, f .. " builds its own close button")
			t.ok(string.find(src, "Enum.KeyCode", 1, true) == nil, f .. " binds its own key")
		end
	end
end)

---------------------------------------------------------------- 5. new quests start at zero
local DAY = 86400
local T0 = (Env.NOW // DAY) * DAY + 3600

t.test("a new quest starts at zero: Epic tames before and in the same second as the draw do not carry over", function()
	local E = Env.E
	for seed = 1, 40 do
		local ctx = Env.ctxAt(T0, seed)
		local s = Env.newSession(T0)
		E.onLoad(s, ctx)
		Env.openStages(s, 8)
		local seen: { [string]: boolean } = {}
		for _, q in s.data.quests.active do
			seen[q.id] = true
		end
		for _ = 1, 60 do
			ctx.now += 3000 -- crosses UTC midnight several times
			Env.tame(s, ctx, if ctx.rng() < 0.4 then "Glimmerhorn" else "PuffBun")
			E.tick(s, ctx, 1)
			for _, q in s.data.quests.active do
				if not seen[q.id] then
					seen[q.id] = true
					t.eq(q.progress, 0, "seed " .. seed .. ": new " .. q.def .. " was drawn started")
				end
			end
			for _, q in s.data.quests.active do
				if q.progress >= q.target then
					E.claimQuest(s, ctx, q.id)
					for _, n in s.data.quests.active do
						if not seen[n.id] then
							seen[n.id] = true
							t.eq(n.progress, 0, "seed " .. seed .. ": the refill for a claimed slot started at " .. n.progress)
						end
					end
					break
				end
			end
		end
	end
end)

t.test("claiming an Epic quest then taming an Epic: the refilled slot is a fresh 0, only later tames count", function()
	local E = Env.E
	local ctx = Env.ctxAt(T0, 7)
	local s = Env.newSession(T0)
	E.onLoad(s, ctx)
	Env.openStages(s, 8)
	local def = LQ.defById(QCfg).TameEpic
	s.data.quests.active = {
		{ id = "e1", def = "TameEpic", kind = "Tame", tier = def.tier, target = 1, progress = 1, fraction = QCfg.tiers.hard.fraction, coins = 500 },
	}
	s.data.quests.drawn = {}
	t.ok(E.claimQuest(s, ctx, "e1").ok)
	for _, q in s.data.quests.active do
		t.eq(q.progress, 0, q.def .. " in the refilled slot")
		t.ok(q.def ~= "TameEpic", "TameEpic is not drawn twice in a day")
	end
	LQ.fresh({ id = "x", def = "TameEpic", kind = "Tame", tier = "hard", target = 1, progress = 1, fraction = 0.15 })
	local started = { id = "x", def = "TameEpic", kind = "Tame", tier = "hard", target = 1, progress = 1, fraction = 0.15 }
	t.eq(LQ.fresh(started).progress, 0)
end)

---------------------------------------------------------------- 6. expired quests
local GATE = 10000 -- a late gate

t.test("expiry: a locked reward under a quarter of a fresh draw's is expired; the payout never rises", function()
	local early = { id = "a", def = "TameHere", kind = "Tame", tier = "medium", target = 5, progress = 2, fraction = 0.11, coins = 25 }
	-- fresh medium at GATE is 600 (6 percent since pass 4): 25 < 150
	t.eq(LQ.freshReward(early, GATE, QCfg), 600)
	t.ok(LQ.isExpired(early, GATE, QCfg))
	t.eq(LQ.rewardCoins(early, GATE, QCfg.minCoins), 25, "the lock stays: payout unchanged")
	-- exactly a quarter is not expired (below 25 percent only)
	local edge = { id = "b", def = "TameHere", kind = "Tame", tier = "medium", target = 5, progress = 0, fraction = 0.11, coins = 150 }
	t.ok(not LQ.isExpired(edge, GATE, QCfg), "150 is exactly 25 percent")
	edge.coins = 149
	t.ok(LQ.isExpired(edge, GATE, QCfg))
	-- a recent quest and a quest at the same gate are fine; the minimum reward floor never expires a cheap early game
	t.ok(not LQ.isExpired({ id = "c", def = "TameHere", kind = "Tame", tier = "easy", target = 5, progress = 0, fraction = 0.08, coins = 800 }, GATE, QCfg))
	t.ok(not LQ.isExpired({ id = "d", def = "TameHere", kind = "Tame", tier = "easy", target = 5, progress = 0, fraction = 0.08, coins = 25 }, 200, QCfg), "fresh pays 25 too")
	-- a quest that was never locked prices at the current gate, so it cannot be expired
	t.ok(not LQ.isExpired({ id = "e", def = "TameHere", kind = "Tame", tier = "easy", target = 5, progress = 0, fraction = 0.08 }, GATE, QCfg))
end)

t.test("expiry: dropExpired removes unfinished expired quests only; a finished one keeps its small payout", function()
	local function q(id: string, progress: number, coins: number): any
		return { id = id, def = "TameHere", kind = "Tame", tier = "medium", target = 5, progress = progress, fraction = 0.11, coins = coins }
	end
	local st: any = { day = 1, claimedToday = 0, totalClaimed = 0, counter = 3, drawn = {}, active = { q("a", 1, 25), q("b", 5, 25), q("c", 1, 900) } }
	t.eq(LQ.dropExpired(st, GATE, QCfg), 1)
	t.eq(#st.active, 2)
	t.eq(st.active[1].id, "b", "finished and expired stays, claimable at its locked amount")
	t.eq(st.active[2].id, "c")
end)

t.test("expiry: the quest list shows Expired, the lead is a live quest, and Copy has the word", function()
	t.eq(Copy.quests.expired, "Expired")
	local function q(id: string, progress: number, coins: number): any
		return { id = id, def = "TameHere", kind = "Tame", tier = "medium", target = 5, progress = progress, fraction = 0.11, coins = coins, island = "Meadow" }
	end
	local s: any = { quests = { day = 20000, claimedToday = 0, totalClaimed = 0, counter = 2, drawn = {}, active = { q("a", 4, 25), q("b", 1, 900) } } }
	local v = QuestModel.view(s, LQ, QCfg, GATE, 20000 * 86400 + 5 * 3600)
	t.eq(v.rows[1].expired, true)
	t.eq(v.rows[2].expired, false)
	t.eq(v.rows[1].coins, 25, "the shown reward is the locked one")
	t.eq(v.lead and v.lead.id, "b", "a live quest leads over a nearer-done expired one")
end)

t.test("expiry in the engine: the next refresh swaps an expired quest for a fresh draw, nothing is paid, nothing rises", function()
	local E = Env.E
	local ctx = Env.ctxAt(T0, 11)
	local s = Env.newSession(T0)
	E.onLoad(s, ctx)
	Env.openStages(s, 12)
	local gate = Env.Logic.Progress.nextGateCoins(Env.Config.Stages, s.data.highestStage, Env.Config.Economy)
	s.data.quests.active = {
		{ id = "old1", def = "TameHere", kind = "Tame", tier = "easy", target = 9, progress = 3, fraction = 0.08, coins = 25, island = "Meadow" },
		{ id = "old2", def = "OpenChest", kind = "Chest", tier = "easy", target = 1, progress = 1, fraction = 0.08, coins = 25 },
		{ id = "ok3", def = "EquipPet", kind = "EquipPet", tier = "easy", target = 1, progress = 0, fraction = 0.08, coins = math.floor(0.08 * gate) },
	}
	s.data.quests.drawn = { TameHere = 1, OpenChest = 1, EquipPet = 1 }
	local coins = s.data.coins
	s.questExpireAt = 0
	ctx.now += 1
	E.tick(s, ctx, 1)
	local ids = {}
	for _, a in s.data.quests.active do
		ids[a.id] = a
	end
	t.ok(ids.old1 == nil, "the unfinished expired quest was replaced")
	t.ok(ids.old2 ~= nil and ids.old2.coins == 25, "the finished one stays at its locked 25")
	t.ok(ids.ok3 ~= nil, "a live quest is untouched")
	t.eq(#s.data.quests.active, 3, "the slot was refilled")
	for _, a in s.data.quests.active do
		if a.id ~= "old2" and a.id ~= "ok3" then
			t.eq(a.progress, 0)
			t.ok((a.coins :: number) >= math.floor(a.fraction * gate) - 1, "the new quest is priced at today's gate")
		end
	end
	t.ok(s.data.coins >= coins and s.data.coins - coins < 100000, "no quest payout from the swap")
	local r = E.claimQuest(s, ctx, "old2")
	t.ok(r.ok); t.eq(r.data.coins, 25, "claiming pays the locked 25, not more")
end)

return t.finish()
