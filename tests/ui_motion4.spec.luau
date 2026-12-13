--!strict
-- Pass 4 UI motion: springs by stiffness and damping, squash, ticks, effect levels, the collect rule (first time
-- only), toast merging and grouping, locks and the notification stack.
local t = require("./lib/t")
local M = require("../src/Client/UI/MotionCurves")
local CollectRule = require("../src/Client/UI/CollectRule")
local ToastQueue = require("../src/Client/UI/ToastQueue")
local LockModel = require("../src/Client/UI/LockModel")
local NotifyStack = require("../src/Client/UI/NotifyStack")
local Env = require("./lib/econ_env")

------------------------------------------------------------------------ springs
local function run(f: number, z: number, from: number, target: number, kick: number?): (number, number, number)
	local x, v = from, kick or 0
	local peak, steps = from, 0
	for i = 1, 600 do
		x, v = M.springAdvance(x, v, target, f, z, 1 / 60)
		peak = math.max(peak, x)
		steps = i
		if M.springSettled(x, v, target) then
			break
		end
	end
	return x, peak, steps
end

t.test("stiffness and damping convert to frequency and ratio and back", function()
	local f, z = M.kdToFz(400, 20)
	t.near(f, 20 / (2 * math.pi), 1e-9)
	t.near(z, 0.5, 1e-9)
	local k, c = M.fzToKd(f, z)
	t.near(k, 400, 1e-6)
	t.near(c, 20, 1e-6)
	local f2 = M.kdToFz(400, 20, 4) -- four times the mass: half the frequency
	t.near(f2, f / 2, 1e-9)
end)

t.test("springStepKD matches springStep for the same spring", function()
	local f, z = M.kdToFz(300, 14)
	local a, av = M.springStep(0, 0, 1, f, z, 1 / 60)
	local b, bv = M.springStepKD(0, 0, 1, 300, 14, 1 / 60)
	t.near(a, b, 1e-12)
	t.near(av, bv, 1e-12)
end)

t.test("springConfig takes a preset, { f, z } or { stiffness, damping }; reduced motion never overshoots", function()
	local f, z = M.springConfig("bouncy")
	t.eq(f, M.springs.bouncy.f)
	t.eq(z, M.springs.bouncy.z)
	local f2, z2 = M.springConfig({ stiffness = 400, damping = 20 })
	t.near(z2, 0.5, 1e-9)
	t.ok(f2 > 3)
	local _, z3 = M.springConfig({ f = 5, z = 0.3 })
	t.eq(z3, 0.3)
	local _, z4 = M.springConfig("nope") -- unknown preset falls back to press
	t.eq(z4, M.springs.press.z)
	for _, name in { "press", "soft", "wobble", "panel", "bouncy", "gentle" } do
		local _, zr = M.springConfig(name, true)
		t.ok(zr >= 1, name .. " is critically damped in reduced motion")
	end
end)

t.test("every preset settles on its target; bouncy overshoots, reduced does not", function()
	for name, p in M.springs :: any do
		local x, _, steps = run(p.f, p.z, 0, 1)
		t.near(x, 1, 2e-3, name)
		t.ok(steps < 600, name .. " settles within 10 s")
	end
	local _, peak = run(M.springs.bouncy.f, M.springs.bouncy.z, 0.6, 1)
	t.ok(peak > 1.04 and peak < 1.2, "bouncy pop-in overshoot " .. peak)
	local _, panelPeak = run(M.springs.panel.f, M.springs.panel.z, 0.85, 1)
	t.ok(panelPeak > 1.005 and panelPeak < 1.06, "panel overshoot " .. panelPeak)
	local fr, zr = M.springConfig("bouncy", true)
	local _, flat = run(fr, zr, 0.6, 1)
	t.ok(flat <= 1.0005, "reduced motion overshoot " .. flat)
end)

t.test("the release kick makes a pressed button overshoot a little, never a lot", function()
	local P = M.press
	local _, peak = run(M.springs.press.f, M.springs.press.z, P.downScale, 1, P.releaseKick)
	t.ok(peak > 1.015 and peak < 1.08, "release peak " .. peak)
	local _, plain = run(M.springs.press.f, M.springs.press.z, P.downScale, 1, 0)
	t.ok(peak > plain, "the kick adds overshoot")
end)

t.test("sub-stepped springs bounce the same at 30, 60 and 120 fps", function()
	local function peakAt(dt: number): number
		local x, v, peak = M.press.downScale, M.press.releaseKick, 0
		for _ = 1, math.floor(3 / dt) do
			x, v = M.springAdvance(x, v, 1, M.springs.press.f, M.springs.press.z, dt)
			peak = math.max(peak, x)
		end
		return peak
	end
	local a, b, c = peakAt(1 / 30), peakAt(1 / 60), peakAt(1 / 120)
	t.near(a, b, 0.008) -- the peak is sampled per frame, so 30 fps reads it a touch low
	t.near(b, c, 0.008)
	-- a long frame is clamped, never an explosion
	local x, v = M.springAdvance(0, 0, 1, 6, 0.55, 5)
	t.ok(x == x and math.abs(x) < 3 and math.abs(v) < 200)
end)

------------------------------------------------------------------------ squash, ticks, effects
t.test("squash keeps the area and is clamped", function()
	for _, a in { -0.3, -0.05, 0, 0.06, 0.3 } do
		local sx, sy = M.squash(a)
		t.near(sx * sy, 1, 1e-9)
	end
	local sx = M.squash(5)
	t.near(sx, 1.3, 1e-9)
	local dx, dy = M.squash(M.press.downSquash)
	t.ok(dx > 1 and dy < 1, "pressed is wider and flatter")
	local ux, uy = M.squash(M.press.releaseStretch)
	t.ok(ux < 1 and uy > 1, "released is taller and thinner")
end)

t.test("a counter punches harder for a bigger gain, and not at all for a spend", function()
	t.eq(M.tickPunch(100, 50), 0)
	t.eq(M.tickPunch(100, 100), 0)
	local small, big, huge = M.tickPunch(1000, 1010), M.tickPunch(1000, 2000), M.tickPunch(10, 1e9)
	t.ok(small >= 0.10 and small < big and big <= huge)
	t.near(huge, 0.26, 1e-9)
end)

t.test("effect levels: low drops blur, shine and half the particles; reduced drops movement", function()
	local full, low, reduced = M.effects(false, false), M.effects(true, false), M.effects(false, true)
	t.ok(full.blur and full.overshoot and full.squash and full.shine and full.loops and full.particles == 1)
	t.ok(not low.blur and not low.shine and low.particles == 0.5)
	t.ok(low.overshoot and low.squash, "low effects keeps the bounce: it is cheap")
	t.ok(low.dim < full.dim, "no blur, so the scrim is darker")
	t.ok(not reduced.overshoot and not reduced.squash and not reduced.hover and not reduced.travel and not reduced.loops)
	t.eq(reduced.particles, 0)
	t.ok(reduced.blur, "blur is not motion")
end)

t.test("a tab swap leaves towards one side and arrives from the other", function()
	local out, into = M.swapOffsets(-1)
	t.eq(out, -M.SWAP_DISTANCE)
	t.eq(into, M.SWAP_DISTANCE)
	local o2, i2 = M.swapOffsets(1)
	t.eq(o2, M.SWAP_DISTANCE)
	t.eq(i2, -M.SWAP_DISTANCE)
	local o3, i3 = M.swapOffsets(1, true)
	t.eq(o3, 0)
	t.eq(i3, 0)
end)

t.test("a world point off screen or behind the camera launches from the screen edge", function()
	local x, y = M.clampToView(400, 300, 10, 800, 600, 24)
	t.eq(x, 400); t.eq(y, 300)
	x, y = M.clampToView(-500, 9000, 10, 800, 600, 24)
	t.eq(x, 24); t.eq(y, 576)
	x, y = M.clampToView(100, 100, -5, 800, 600, 24) -- behind: mirrored
	t.eq(x, 700); t.eq(y, 500)
	x, y = M.clampToView(0 / 0, 1, 1, 800, 600, 24)
	t.eq(x, 400); t.eq(y, 576)
end)

------------------------------------------------------------------------ collect rule
local function res(id: string, o: any?): any
	local r: any = { uid = id .. tostring(math.random()), creatureId = id, rarity = "Common", finish = "None", isNewToIndex = false, source = "Tag" }
	for k, v in o or {} do
		r[k] = v
	end
	return r
end

t.test("first species reveals once; every later catch is a toast", function()
	local s = CollectRule.new()
	local v = CollectRule.decide(s, res("PuffBun", { isNewToIndex = true }), 1, false)
	t.eq(v.action, "reveal"); t.eq(v.kind, "species"); t.eq(v.scale, "short")
	for _ = 1, 5 do
		t.eq(CollectRule.decide(s, res("PuffBun"), 1, false).action, "toast")
	end
	-- a replayed "new" result for the same species cannot reveal twice in a session
	t.eq(CollectRule.decide(s, res("PuffBun", { isNewToIndex = true }), 1, false).action, "toast")
end)

t.test("a new variant reveals separately from its species, once", function()
	local s = CollectRule.new()
	t.eq(CollectRule.decide(s, res("PuffBun", { isNewToIndex = true }), 1, false).kind, "species")
	local v = CollectRule.decide(s, res("PuffBun", { finish = "Prism", isNewFinish = true }), 1, false)
	t.eq(v.action, "reveal"); t.eq(v.kind, "variant")
	t.eq(CollectRule.decide(s, res("PuffBun", { finish = "Prism", isNewFinish = false }), 1, false).action, "toast")
	t.eq(CollectRule.decide(s, res("PuffBun", { finish = "Prism", isNewFinish = true }), 1, false).action, "toast", "replay")
	-- a different variant is new again; `variant` is read ahead of `finish` when the design pass adds it
	local g = CollectRule.decide(s, res("PuffBun", { variant = "Gold", isNewVariant = true }), 1, false)
	t.eq(g.kind, "variant")
	t.eq(CollectRule.variantOf(res("PuffBun", { variant = "Gold", finish = "Prism" })), "Gold")
	t.eq(CollectRule.variantOf(res("PuffBun")), nil)
end)

t.test("a species caught first as a variant is one reveal, not two", function()
	local s = CollectRule.new()
	local v = CollectRule.decide(s, res("Zap", { isNewToIndex = true, finish = "Prism", isNewFinish = true }), 4, false)
	t.eq(v.kind, "species")
	t.eq(CollectRule.decide(s, res("Zap", { finish = "Prism", isNewFinish = false }), 4, false).action, "toast")
end)

t.test("the server's word wins over the session: false is a repeat, true is new", function()
	local s = CollectRule.new()
	CollectRule.seed(s, {})
	t.eq(CollectRule.decide(s, res("PuffBun", { finish = "Prism", isNewFinish = false }), 1, false).action, "toast")
	local s2 = CollectRule.new()
	t.eq(CollectRule.decide(s2, res("PuffBun", { finish = "Aurora", isNewFinish = true }), 1, false).action, "reveal")
end)

t.test("without a variant flag the seeded index decides, and an unseeded session never guesses", function()
	local s = CollectRule.new()
	t.eq(CollectRule.decide(s, res("PuffBun", { finish = "Prism" }), 1, false).action, "toast", "unseeded")
	local s2 = CollectRule.new()
	CollectRule.seed(s2, { PuffBun = { count = 4, firstAt = 1, finishes = { None = true, Prism = true } } })
	t.eq(CollectRule.decide(s2, res("PuffBun", { finish = "Prism" }), 1, false).action, "toast", "already owned")
	t.eq(CollectRule.decide(s2, res("PuffBun", { finish = "Aurora" }), 1, false).kind, "variant")
	t.eq(CollectRule.decide(s2, res("PuffBun", { finish = "Aurora" }), 1, false).action, "toast")
end)

t.test("reveal scale follows rarity: short, build, full", function()
	local want = { "short", "short", "build", "build", "build", "full", "full" }
	for rank, scale in want do
		t.eq(CollectRule.scale(rank), scale, "rank " .. rank)
	end
end)

t.test("an open panel defers a first-time reveal; overflow comes back out for a toast", function()
	local s = CollectRule.new()
	t.eq(CollectRule.decide(s, res("A", { isNewToIndex = true }), 1, true).action, "defer")
	t.eq(CollectRule.decide(s, res("A"), 1, true).action, "toast")
	local list: { any } = {}
	for i = 1, CollectRule.config.deferCap do
		t.eq(CollectRule.defer(list, i), nil)
	end
	t.eq(CollectRule.defer(list, 99), 1)
	t.eq(#list, CollectRule.config.deferCap)
end)

t.test("collect toast: one key per species and variant", function()
	local a = CollectRule.toast(res("PuffBun"), "Puff Bun", nil) :: any
	t.eq(a.key, "Collected:PuffBun"); t.eq(a.copyKey, "Collected"); t.eq(a.params.creature, "Puff Bun")
	local b = CollectRule.toast(res("PuffBun", { finish = "Prism" }), "Puff Bun", "Prism") :: any
	t.eq(b.key, "Collected:PuffBun|Prism"); t.eq(b.copyKey, "CollectedVariant"); t.eq(b.params.variant, "Prism")
	t.eq(CollectRule.toast({}, "x", nil), nil)
end)

t.test("the server marks a first finish, and only the first (Engine.grantTame)", function()
	local s, ctx = Env.newSession(), Env.ctxAt(Env.NOW)
	local function tame(finish: string?): any
		return Env.tame(s, ctx, "PuffBun", finish, { source = "Tag" })
	end
	local first = tame(nil)
	t.eq(first.isNewToIndex, true); t.eq(first.isNewFinish, false, "None is not a variant")
	local prism = tame("Prism")
	t.eq(prism.isNewToIndex, false); t.eq(prism.isNewFinish, true)
	t.eq(tame("Prism").isNewFinish, false)
	t.eq(tame("Aurora").isNewFinish, true)
	t.eq(tame(nil).isNewFinish, false)
	-- and the rule turns exactly those into reveals
	local rule = CollectRule.new()
	local actions = {}
	local s2, ctx2 = Env.newSession(), Env.ctxAt(Env.NOW)
	for _, f in { "None", "None", "Prism", "Prism", "None", "Aurora" } do
		local r = Env.tame(s2, ctx2, "PuffBun", if f == "None" then nil else f, { source = "Tag" })
		table.insert(actions, CollectRule.decide(rule, r, 1, false).action)
	end
	t.eq(table.concat(actions, ","), "reveal,toast,reveal,toast,toast,reveal")
end)

------------------------------------------------------------------------ toast merging
local COLLECT: ToastQueue.Style = { tint = 0x5BD46B, compact = true, group = "collect", groupMax = 2 }

t.test("collect toasts merge duplicates into a count and restart the timer", function()
	local q = ToastQueue.new(3)
	local a, isNew = ToastQueue.push(q, "Collected:PuffBun", "Puff Bun collected", "good", 0, 2.2, COLLECT)
	t.ok(isNew); t.eq(a.count, 1); t.eq(a.h, ToastQueue.COMPACT_H)
	local b, again = ToastQueue.push(q, "Collected:PuffBun", "Puff Bun collected", "good", 1, 2.2, COLLECT)
	ToastQueue.push(q, "Collected:PuffBun", "Puff Bun collected", "good", 2, 2.2, COLLECT)
	t.ok(not again); t.eq(b.id, a.id); t.eq(a.count, 3); t.eq(#q.items, 1)
	t.near(a.expires, 4.2, 1e-9)
	t.eq(#ToastQueue.update(q, 4.1), 0)
	t.eq(#ToastQueue.update(q, 4.3), 1)
end)

t.test("a third species replaces the oldest collect row and leaves other toasts alone", function()
	local q = ToastQueue.new(3)
	ToastQueue.push(q, "NotEnoughCoins", "Not enough coins", "bad", 0)
	ToastQueue.push(q, "Collected:A", "A collected", "good", 0, 2.2, COLLECT)
	ToastQueue.push(q, "Collected:B", "B collected", "good", 0, 2.2, COLLECT)
	ToastQueue.push(q, "Collected:C", "C collected", "good", 0, 2.2, COLLECT)
	local keys = {}
	for _, it in q.items do
		table.insert(keys, it.key)
	end
	t.eq(table.concat(keys, ","), "NotEnoughCoins,Collected:B,Collected:C")
end)

t.test("rows of different heights stack without gaps or overlap", function()
	local q = ToastQueue.new(3)
	ToastQueue.push(q, "x", "full row", "info", 0)
	ToastQueue.push(q, "Collected:A", "A collected", "good", 0, 2.2, COLLECT)
	ToastQueue.push(q, "Collected:B", "B collected", "good", 0, 2.2, COLLECT)
	t.eq(ToastQueue.yOf(q, 1), 0)
	t.eq(ToastQueue.yOf(q, 2), ToastQueue.ROW_H + ToastQueue.ROW_GAP)
	t.eq(ToastQueue.yOf(q, 3), ToastQueue.ROW_H + ToastQueue.COMPACT_H + 2 * ToastQueue.ROW_GAP)
	-- all full rows: the same as the old fixed slots
	local q2 = ToastQueue.new(3)
	ToastQueue.push(q2, "a", "a", "info", 0); ToastQueue.push(q2, "b", "b", "info", 0)
	t.eq(ToastQueue.yOf(q2, 2), ToastQueue.slotY(2))
end)

t.test("toasts held behind a panel keep their count and style", function()
	local held: { ToastQueue.Held } = {}
	for _ = 1, 3 do
		ToastQueue.hold(held, { key = "Collected:A", text = "A collected", tone = "good", count = 1, style = COLLECT }, 6)
	end
	ToastQueue.hold(held, { key = "Collected:A", text = "A collected", tone = "good", count = 2, style = COLLECT }, 6)
	t.eq(#held, 1); t.eq(held[1].count, 5); t.eq((held[1].style :: any).group, "collect")
end)

------------------------------------------------------------------------ locks
local LOCK_COPY = { locked = "Locked", reach = "Reach {what} to unlock", kinds = { Level = "Level {n}", Rebirth = "Rebirth {n}", Tames = "{n} tames" } }

t.test("the server attribute parses to a lock and a requirement", function()
	local l, r = LockModel.parse(true)
	t.eq(l, false); t.eq(r, nil)
	l, r = LockModel.parse(false)
	t.eq(l, true); t.eq(r, nil)
	l, r = LockModel.parse(5)
	t.eq(l, true); t.eq((r :: any).kind, "Level"); t.eq((r :: any).value, 5)
	l, r = LockModel.parse("Rebirth:1")
	t.eq((r :: any).kind, "Rebirth"); t.eq((r :: any).value, 1)
	l, r = LockModel.parse("Stage:Meadow_05")
	t.eq((r :: any).kind, "Stage"); t.eq((r :: any).value, "Meadow_05")
	l, r = LockModel.parse("the Candy island")
	t.eq(l, true); t.eq((r :: any).kind, "Text"); t.eq((r :: any).label, "the Candy island")
	l = LockModel.parse(nil)
	t.eq(l, nil)
	l = LockModel.parse("")
	t.eq(l, nil)
	t.eq(LockModel.attributeName("PetFusion"), "Unlock_PetFusion")
end)

t.test("lock text: Reach X to unlock", function()
	t.eq(LockModel.text({ kind = "Level", value = 5 }, LOCK_COPY), "Reach Level 5 to unlock")
	t.eq(LockModel.text({ kind = "Tames", value = 20 }, LOCK_COPY), "Reach 20 tames to unlock")
	t.eq(LockModel.text({ kind = "Text", label = "the Candy island" }, LOCK_COPY), "Reach the Candy island to unlock")
	t.eq(LockModel.text(nil, LOCK_COPY), "Locked")
	t.eq(LockModel.text({ kind = "Stage", value = "Meadow_05" }, LOCK_COPY, function(kind: string, v: any): string?
		return if kind == "Stage" then "Puff Bridge" else nil
	end), "Reach Puff Bridge to unlock")
	t.eq(LockModel.text({ kind = "Text", label = "100% done" }, LOCK_COPY), "Reach 100% done to unlock", "percent signs survive")
end)

t.test("an unlock celebrates only after the lock has been on screen", function()
	local m = LockModel.new()
	t.eq(LockModel.set(m, "Fuse", true, { kind = "Level", value = 5 }, 0), "lock")
	t.ok(LockModel.isLocked(m, "Fuse"))
	t.eq(LockModel.set(m, "Fuse", true, { kind = "Level", value = 5 }, 1), "none")
	t.eq(LockModel.set(m, "Fuse", false, nil, 10), "celebrate")
	t.ok(not LockModel.isLocked(m, "Fuse"))
	t.eq(LockModel.set(m, "Fuse", false, nil, 11), "none")
	-- first sighting already open: nothing to celebrate
	t.eq(LockModel.set(m, "Tree", false, nil, 0), "open")
	-- locked then opened within moments of joining (attributes arriving late): open quietly
	t.eq(LockModel.set(m, "Shop", true, nil, 0), "lock")
	t.eq(LockModel.set(m, "Shop", false, nil, 1), "open")
	-- a rebirth locks it again, and the next unlock celebrates again
	t.eq(LockModel.set(m, "Fuse", true, { kind = "Rebirth", value = 2 }, 20), "lock")
	t.eq((LockModel.requirement(m, "Fuse") :: any).kind, "Rebirth")
	t.eq(LockModel.set(m, "Fuse", false, nil, 40), "celebrate")
	t.eq(LockModel.isLocked(m, "Unknown"), false)
	t.eq(LockModel.isLocked(m, "Unknown", true), true)
end)

t.test("a locked tap always shakes; the toast is rate-limited; unlocks together take turns", function()
	local m = LockModel.new()
	local a = LockModel.tap(m, "Fuse", 0)
	t.ok(a.shake and a.toast)
	local b = LockModel.tap(m, "Fuse", 1)
	t.ok(b.shake and not b.toast)
	t.ok(LockModel.tap(m, "Tree", 1).toast, "per feature")
	t.ok(LockModel.tap(m, "Fuse", 0 + LockModel.config.tapToastSeconds).toast)
	t.eq(LockModel.celebrateDelay(m, 100), 0)
	t.near(LockModel.celebrateDelay(m, 100), LockModel.config.celebrateGap, 1e-9)
	t.near(LockModel.celebrateDelay(m, 100), 2 * LockModel.config.celebrateGap, 1e-9)
	t.eq(LockModel.celebrateDelay(m, 200), 0)
end)

------------------------------------------------------------------------ notification stack
t.test("centre popups show one at a time, highest priority first, with a gap", function()
	local s = NotifyStack.new()
	local P = NotifyStack.priority
	t.eq(NotifyStack.pushPopup(s, "levelUp", P.normal, 1), "queued")
	t.eq(NotifyStack.pushPopup(s, "offline", P.high, 2), "queued")
	t.eq(NotifyStack.pushPopup(s, "tip", P.low, 3), "queued")
	t.eq(NotifyStack.nextPopup(s, 0, true), nil, "busy: a cinematic or a panel is up")
	local p = NotifyStack.nextPopup(s, 0, false) :: any
	t.eq(p.id, "offline")
	t.eq(NotifyStack.nextPopup(s, 1, false), nil, "one at a time")
	t.eq(NotifyStack.pending(s), 3)
	NotifyStack.closePopup(s, 5)
	t.eq(NotifyStack.nextPopup(s, 5.1, false), nil, "inside the gap")
	t.eq((NotifyStack.nextPopup(s, 5.01 + NotifyStack.config.popupGap, false) :: any).id, "levelUp")
	NotifyStack.closePopup(s, 10)
	t.eq((NotifyStack.nextPopup(s, 20, false) :: any).id, "tip")
	NotifyStack.closePopup(s, 21)
	t.eq(NotifyStack.nextPopup(s, 30, false), nil)
	t.eq(NotifyStack.pending(s), 0)
end)

t.test("the same popup id updates in place; equal priority is first come first served", function()
	local s = NotifyStack.new()
	NotifyStack.pushPopup(s, "a", 5, "a1")
	NotifyStack.pushPopup(s, "b", 5, "b1")
	t.eq(NotifyStack.pushPopup(s, "a", 5, "a2"), "updated")
	t.eq(#s.queue, 2)
	local p = NotifyStack.nextPopup(s, 0, false) :: any
	t.eq(p.id, "a"); t.eq(p.spec, "a2")
	t.eq(NotifyStack.pushPopup(s, "a", 5, "a3"), "showing")
	t.eq((s.current :: any).spec, "a3")
	t.ok(NotifyStack.cancelPopup(s, "b"))
	t.ok(not NotifyStack.cancelPopup(s, "b"))
end)

t.test("the popup queue is capped: the lowest priority, then the oldest, goes", function()
	local s = NotifyStack.new()
	NotifyStack.pushPopup(s, "keep", 10, 0)
	NotifyStack.pushPopup(s, "low", 1, 0)
	for i = 1, NotifyStack.config.popupCap - 1 do
		NotifyStack.pushPopup(s, "n" .. i, 5, 0)
	end
	t.eq(#s.queue, NotifyStack.config.popupCap)
	for _, p in s.queue do
		t.ok(p.id ~= "low", "the low one was dropped")
	end
	NotifyStack.pushPopup(s, "extra", 5, 0)
	local ids = {}
	for _, p in s.queue do
		ids[p.id] = true
	end
	t.ok(ids.keep and ids.extra and not ids.n1, "then the oldest of the lowest")
end)

t.test("side notices merge by key, cap, expire and are rate-limited", function()
	local s = NotifyStack.new()
	local a, how = NotifyStack.pushSide(s, "LevelUp:Puff", "Puff reached level 2", "good", 0)
	t.eq(how, "new"); t.eq((a :: any).count, 1)
	local b, how2 = NotifyStack.pushSide(s, "LevelUp:Puff", "Puff reached level 3", "good", 1)
	t.eq(how2, "merged"); t.eq((b :: any).count, 2); t.eq((b :: any).text, "Puff reached level 3")
	t.eq(#NotifyStack.updateSide(s, 1 + NotifyStack.config.sideSeconds - 0.1), 0)
	t.eq(#NotifyStack.updateSide(s, 1 + NotifyStack.config.sideSeconds), 1)
	-- gone from the screen: the same key again straight away is throttled, later it shows
	NotifyStack.pushSide(s, "ping", "x", "info", 10, 0.5)
	NotifyStack.updateSide(s, 10.6)
	local c, how3 = NotifyStack.pushSide(s, "ping", "x", "info", 10.7)
	t.eq(c, nil); t.eq(how3, "throttled")
	local _, how4 = NotifyStack.pushSide(s, "ping", "x", "info", 10 + NotifyStack.config.sideInterval)
	t.eq(how4, "new")
	for i = 1, NotifyStack.config.sideMax + 2 do
		NotifyStack.pushSide(s, "k" .. i, "t", "info", 20)
	end
	t.eq(#s.side, NotifyStack.config.sideMax)
	t.eq(NotifyStack.sideY(1), 0)
	t.eq(NotifyStack.sideY(2), NotifyStack.config.sideRowH + NotifyStack.config.sideGap)
end)

t.test("HUD entrance: a block scaled about its centre stays centred, and the stagger is short", function()
	local dx, dy = M.centrePivot(200, 80, 0.7)
	t.near(dx, 30, 1e-9); t.near(dy, 12, 1e-9)
	-- the scaled box (140 x 56 at +30, +12) has the same centre as the resting box
	t.near(dx + 200 * 0.7 / 2, 100, 1e-9); t.near(dy + 80 * 0.7 / 2, 40, 1e-9)
	local zx, zy = M.centrePivot(200, 80, 1)
	t.eq(zx, 0); t.eq(zy, 0)
	local E = M.hudEntrance
	t.ok(E.from > 0.5 and E.from < 1)
	t.ok(5 * E.step + E.dur <= 0.8, "six blocks are all in within 0.8 s")
end)

t.test("combat words live in the UI copy tables", function()
	local Copy = require("../src/Client/UI/Copy")
	t.eq(Copy.combat.dodged, "Dodged"); t.eq(Copy.combat.crit, "Crit")
end)

t.test("a counted row keeps counting when its wording changes (collect copies)", function()
	local q = ToastQueue.new(3)
	local a = ToastQueue.push(q, "Collected:PuffBun", "Puff Bun collected. Copies 3/5", "good", 0, 2.2, COLLECT)
	local b, isNew = ToastQueue.push(q, "Collected:PuffBun", "Puff Bun collected. Copies 4/5", "good", 1, 2.2, COLLECT)
	t.ok(not isNew); t.eq(b.id, a.id); t.eq(#q.items, 1)
	t.eq(a.count, 2); t.eq(a.text, "Puff Bun collected. Copies 4/5")
	local held: { ToastQueue.Held } = {}
	ToastQueue.hold(held, { key = "Collected:A", text = "A collected. Copies 1/5", tone = "good", count = 1 }, 6)
	ToastQueue.hold(held, { key = "Collected:A", text = "A collected. Copies 2/5", tone = "good", count = 1 }, 6)
	t.eq(#held, 1); t.eq(held[1].count, 2); t.eq(held[1].text, "A collected. Copies 2/5")
	-- different keys never merge, whatever the text
	ToastQueue.push(q, "Collected:Zap", "Puff Bun collected. Copies 4/5", "good", 1, 2.2, COLLECT)
	t.eq(#q.items, 2)
end)

------------------------------------------------------------------------ QA pass 4 fixes
t.test("popup titles read on the card for every accent (B3)", function()
	local TierStyle = require("../src/Client/UI/TierStyle")
	local Theme = require("../src/Client/UI/Theme")
	local surface = Theme.grad.surface
	for name, tone in ToastQueue.TONES :: any do
		local c = TierStyle.readableOn(tone[1], { surface.top, surface.bottom }, NotifyStack.TITLE_CONTRAST)
		t.ok(TierStyle.contrast(c, surface.top) >= 4.5, name .. " on the top of the card")
		t.ok(TierStyle.contrast(c, surface.bottom) >= 4.5, name .. " on the bottom of the card")
	end
	-- a colour that already reads is left alone; a hopeless one ends at white
	t.eq(TierStyle.readableOn(0xFFFFFF, { 0x000000 }, 4.5), 0xFFFFFF)
	t.eq(TierStyle.readableOn(0x86EE92, { 0x101010 }, 4.5), 0x86EE92)
	t.eq(TierStyle.readableOn(0x000000, { 0x202020 }, 15), 0xFFFFFF)
end)

t.test("the close X counts one tap from either signal, once (B4)", function()
	local TapModel = require("../src/Client/UI/TapModel")
	-- Activated never arrives: the press and release still close
	local s = TapModel.new()
	TapModel.down(s, 0)
	t.ok(TapModel.up(s, 0.08))
	-- both arrive, in either order: one close
	TapModel.down(s, 1)
	t.ok(TapModel.up(s, 1.05)); t.ok(not TapModel.activated(s, 1.06))
	TapModel.down(s, 2)
	t.ok(TapModel.activated(s, 2.05)); t.ok(not TapModel.up(s, 2.06))
	-- Activated alone (gamepad select) closes
	t.ok(TapModel.activated(s, 3))
	-- a release with no press, a press dragged off, and a long hold are not taps
	t.ok(not TapModel.up(s, 4))
	TapModel.down(s, 5); TapModel.cancel(s)
	t.ok(not TapModel.up(s, 5.1))
	TapModel.down(s, 6)
	t.ok(not TapModel.up(s, 6 + TapModel.MAX_HOLD + 0.1))
	-- two quick separate taps past the dedupe window both count
	TapModel.down(s, 8); t.ok(TapModel.up(s, 8.05))
	TapModel.down(s, 8.5); t.ok(TapModel.up(s, 8.55))
end)

t.test("a popup body gets as many lines as its text needs (B7)", function()
	local body = "Your pen earned 4.3K coins in 3 hours. The Night Shift and your streak make it longer."
	local h, lines = NotifyStack.textHeight(#body, 324, 16)
	t.ok(lines >= 3, "three lines for the welcome-back body, got " .. lines)
	t.ok(h >= 3 * 20)
	local _, one = NotifyStack.textHeight(12, 324, 16)
	t.eq(one, 1)
	local _, capped = NotifyStack.textHeight(5000, 324, 16)
	t.eq(capped, 6)
	local _, narrow = NotifyStack.textHeight(#body, 200, 16)
	t.ok(narrow > lines, "a narrower card needs more lines")
end)

t.test("counts pick their word: 1 tame, 2 tames (B12)", function()
	local Copy = require("../src/Client/UI/Copy")
	local PetsCopy = require("../src/Client/UI/PetsUi/PetsCopy")
	local RC = require("../src/Client/Retention/RetentionCopy")
	t.eq(Copy.plural("{n} {n|tame|tames}", { n = 1 }), "{n} tame")
	t.eq(Copy.render("{n} {n|tame|tames}", { n = 1 }), "1 tame")
	t.eq(Copy.render("{n} {n|tame|tames}", { n = 2 }), "2 tames")
	t.eq(Copy.render("{n} {n|tame|tames}", { n = 0 }), "0 tames")
	t.eq(Copy.render("{n|tame|tames}", nil), "tames")
	t.eq(Copy.render(RC.nextUnlock.Tames, { feature = "Fire Rate", n = 1 }), "Fire Rate unlocks after 1 tame")
	t.eq(Copy.render(RC.nextUnlock.Tames, { feature = "Fire Rate", n = 6 }), "Fire Rate unlocks after 6 tames")
	t.eq(Copy.render(Copy.toasts.PetSlotGained.text, { slots = 1 }), "1 new pet slot")
	t.eq(Copy.render(Copy.toasts.PetSlotGained.text, { slots = 2 }), "2 new pet slots")
	t.eq(Copy.render(Copy.stage.needTames, { n = 1 }), "1 tame")
	t.eq(LockModel.text({ kind = "Tames", value = 1 }, Copy.locks), "Reach 1 tame to unlock")
	t.eq(LockModel.text({ kind = "Tames", value = 20 }, Copy.locks), "Reach 20 tames to unlock")
	t.eq(LockModel.text({ kind = "Level", value = 3 }, Copy.locks), "Reach level 3 to unlock")
	t.eq(PetsCopy.render(PetsCopy.fuse.needStars, { n = 1 }), "Needs 1 star")
	t.eq(PetsCopy.render(PetsCopy.fuse.revealStar, { star = 3 }), "3 stars")
	-- no template shows a raw token after rendering with a count
	for _, text in Copy.all() do
		if string.find(text, "|", 1, true) then
			local out = Copy.render(text, { n = 1, slots = 1, minutes = 1 })
			t.ok(not string.find(out, "|", 1, true), "token left in: " .. out)
		end
	end
	-- Copy.quests is rendered by QuestModel, which has its own singular table: no plural tokens there
	for _, text in Copy.quests.defs :: any do
		t.ok(not string.find(text, "|", 1, true), "plural token in a quest line: " .. text)
	end
end)

t.test("a squash Size is never one the button shim may forward to the holder (B2)", function()
	-- every frame of every squash tween: rest <-> pressed, pressed <-> stretched, stretched <-> rest, and the extremes
	local states = { { 1, 1 } }
	for _, a in { M.press.downSquash, M.press.releaseStretch, 0.04, 0.05, 0.08, 0.3, -0.3 } do
		local sx, sy = M.squash(a)
		table.insert(states, { sx, sy })
	end
	for _, from in states do
		for _, to in states do
			if math.abs(from[1] - to[1]) < 0.45 then -- one tween never spans both extremes
				for i = 0, 20 do
					local k = i / 20
					local x, y = from[1] + (to[1] - from[1]) * k, from[2] + (to[2] - from[2]) * k
					t.ok(M.isSquashSize(x, 0, y, 0), string.format("squash frame %.3f x %.3f", x, y))
				end
			end
		end
	end
	-- the exact Size QA saw on the skill node's holder
	t.ok(M.isSquashSize(1.06, 0, 0.943, 0))
	-- real layout sizes still reach the holder
	t.ok(not M.isSquashSize(0, 120, 0, 56), "fromOffset")
	t.ok(not M.isSquashSize(1, -16, 1, -8), "scale with insets")
	t.ok(not M.isSquashSize(1, 0, 0, 56), "full width, fixed height")
	t.ok(not M.isSquashSize(0.5, 0, 1, 0), "half width")
	t.ok(not M.isSquashSize(0.9, 0, 0.9, 0), "uniform 90 percent")
	t.ok(not M.isSquashSize(2, 0, 0.5, 0), "outside the squash range")
end)

t.test("a feature is locked until the server says otherwise, bound or not", function()
	local function r(attr: any, manual: any, resolved: any, default: boolean?): (boolean, any, boolean)
		return LockModel.resolve(attr, manual, resolved, default)
	end
	-- nothing pushed yet: locked, and not an explicit statement
	local locked, req, explicit = r(nil, nil, nil, nil)
	t.eq(locked, true); t.eq(req, nil); t.eq(explicit, false)
	-- the attribute decides, whatever else is set
	locked, req, explicit = r(true, { locked = true }, { locked = true }, true)
	t.eq(locked, false); t.eq(explicit, true)
	locked, req, explicit = r("Stage:Meadow_08", { locked = false }, nil, false)
	t.eq(locked, true); t.eq(req.kind, "Stage"); t.eq(req.value, "Meadow_08"); t.eq(explicit, true)
	-- then client code, then the resolver
	locked = r(nil, { locked = false }, { locked = true }, nil)
	t.eq(locked, false)
	locked, req = r(nil, nil, { locked = true, req = { kind = "Level", value = 3 } }, false)
	t.eq(locked, true); t.eq(req.value, 3)
	-- a client-only feature can opt out of the default
	locked, req, explicit = r(nil, nil, nil, false)
	t.eq(locked, false); t.eq(explicit, false)
	t.eq((r("", nil, nil, nil)), true, "an empty attribute says nothing")
end)

t.test("a default lock opens quietly; only a stated lock celebrates", function()
	local m = LockModel.new()
	-- join: nothing pushed, locked by default; ten seconds later the server says it is open
	t.eq(LockModel.set(m, "Shop", true, nil, 0, false), "lock")
	t.eq(LockModel.set(m, "Shop", false, nil, 10, true), "open")
	-- join: default lock, then the server states the lock, then it opens for real
	t.eq(LockModel.set(m, "Fusion", true, nil, 0, false), "lock")
	t.eq(LockModel.set(m, "Fusion", true, { kind = "Stage", value = "Meadow_08" }, 8, true), "none")
	t.eq((LockModel.requirement(m, "Fusion") :: any).kind, "Stage")
	t.eq(LockModel.set(m, "Fusion", false, nil, 9, true), "open", "stated only a second ago")
	t.eq(LockModel.set(m, "Pets", true, nil, 0, false), "lock")
	t.eq(LockModel.set(m, "Pets", true, { kind = "Level", value = 3 }, 8, true), "none")
	t.eq(LockModel.set(m, "Pets", false, nil, 60, true), "celebrate")
end)

return t.finish()
