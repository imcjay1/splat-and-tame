--!strict
-- Pass 9 prompts: one walk-up prompt card and the gate approach card (PromptModel; PromptUi draws them).
-- Layout and spacing at every size, prompt selection, the time-to-afford maths, the gate hint and next action, and that
-- every ProximityPrompt in the client goes through PromptUi.
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local Spacing = require("./lib/spacing")
local PM = require("../src/Client/UI/PromptModel")
local Analytics = require("../src/Shared/Contracts/Analytics")
local ClientEvents = require("../src/Client/UI/ClientEvents")

local OPTS = { quest = true, utility = 4, players = true }
local SIZES = table.clone(Spacing.SIZES)
table.insert(SIZES, { name = "PC 1199x655", w = 1199, h = 655, touch = false })
table.insert(SIZES, { name = "iPhone 14 HUD frame 750x330", w = 750, h = 330, touch = true })

type Rect = { x: number, y: number, w: number, h: number }
local function overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function ctxFor(s: any): (PM.DockCtx, any, any)
	local info = L.compute(s.w, s.h, s.touch, nil)
	local hud = L.hud(info, 6, OPTS)
	local z = L.phoneZones(info)
	return {
		viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = hud.xp.y,
		stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
	}, info, z
end

local function absolute(card: Rect, r: Rect): Rect
	return { x = card.x + r.x, y = card.y + r.y, w = r.w, h = r.h }
end

local function checkPlacement(name: string, card: Rect, ctx: PM.DockCtx, info: any, z: any)
	t.ok(card.x >= 8 - 1e-6 and card.x + card.w <= ctx.viewW - 8 + 1e-6, name .. ": inside the view sideways")
	-- drawn edge (outline 3 above, block edge and outline below) to the XP bar: the 12 pt group gap
	t.ok(card.y + card.h + PM.EDGE + 3 + 12 <= ctx.xpTop + 3 + 1e-6, name .. ": clear of the XP bar")
	t.ok(card.y >= 0, name .. ": on screen")
	if info.compact then
		t.ok(not overlaps(card, z.stick), name .. ": clear of the thumbstick zone")
		t.ok(not overlaps(card, z.jump), name .. ": clear of the jump and fire zone")
		t.ok(card.y >= ctx.viewH * PM.PHONE_TOP_SHARE - 1e-6, string.format("%s: in the bottom band (top at %.0f%% of the height)", name, card.y / ctx.viewH * 100))
	else
		t.ok(math.abs(card.x + card.w / 2 - ctx.viewW / 2) <= 1, name .. ": centred")
	end
end

t.test("prompt card: docks bottom-centre above the XP bar, nothing touches, a thumb-sized target", function()
	for _, s in SIZES do
		local ctx, info, z = ctxFor(s)
		for _, combo in { { false, false }, { true, false }, { true, true }, { false, true } } do
			local R = PM.card(ctx, combo[1], combo[2])
			local name = s.name .. (if combo[1] then " cost" else "") .. (if combo[2] then " hold" else "")
			checkPlacement(name, R.card, ctx, info, z)
			Spacing.check(t, name, R.items, 8)
			Spacing.inside(t, name, R.items, { x = 0, y = 0, w = R.card.w, h = R.card.h }, 8, { "left", "right", "top", "bottom" })
			t.ok(R.card.h * info.scale >= 44 - 1e-6, name .. ": the card is a 44 pt target")
			t.ok(R.verb.w >= 100, name .. ": room for the verb (" .. R.verb.w .. ")")
		end
	end
end)

t.test("gate card: header, cost, rewards and action at every size; phone stays low between the thumbs", function()
	for _, s in SIZES do
		local ctx, info, z = ctxFor(s)
		local R = PM.gateCard(ctx)
		checkPlacement(s.name .. " gate", R.card, ctx, info, z)
		Spacing.check(t, s.name .. " gate", R.items, 8)
		Spacing.inside(t, s.name .. " gate", R.items, { x = 0, y = 0, w = R.card.w, h = R.card.h }, 8, { "left", "right", "top", "bottom" })
		t.ok(R.button.h * info.scale >= 44 - 1e-6, s.name .. ": the action is 44 pt tall")
		t.ok(R.tiles >= 1, s.name .. ": at least one reward tile (" .. R.tiles .. ")")
		t.ok(R.strip.x + R.strip.w <= R.card.w, s.name .. ": the strip fits")
		t.eq(R.compact, info.compact == true or info.form == "phone", s.name)
		if not R.compact then
			t.ok(R.cost ~= nil and R.bar ~= nil and R.time ~= nil, s.name .. ": the cost, its bar and the time")
			t.ok((R.bar :: Rect).w <= 320, s.name .. ": bar at most 320 (A6)")
			t.ok(R.tiles >= 4, s.name .. ": a full reward strip")
		end
		-- every rect on screen
		for _, it in R.items do
			local a = absolute(R.card, it.rect)
			t.ok(a.x >= 0 and a.x + a.w <= ctx.viewW + 1e-6 and a.y >= 0, s.name .. ": " .. it.name .. " on screen")
		end
	end
end)

------------------------------------------------------------------------ selection
local function cand(id: string, dist: number, kind: string?, ready: boolean?, max: number?, enabled: boolean?): PM.Candidate
	return { id = id, dist = dist, max = max or 12, kind = kind, ready = ready, enabled = enabled }
end

t.test("one prompt: the nearest in reach, kinds and ready actions weigh in, no flicker", function()
	t.eq(PM.select({}, nil), nil)
	t.eq(PM.select({ cand("a", 5), cand("b", 3) }, nil), "b", "nearest")
	t.eq(PM.select({ cand("a", 13), cand("b", 20) }, nil), nil, "out of reach")
	t.eq(PM.select({ cand("a", 3, nil, nil, nil, false), cand("b", 6) }, nil), "b", "a disabled prompt is never chosen")
	t.eq(PM.select({ cand("stand", 4, "Stand"), cand("gate", 7, "Gate") }, nil), "gate", "the gate beats a stand a little nearer")
	t.eq(PM.select({ cand("s1", 4, "Stand"), cand("s2", 5, "Stand", true) }, nil), "s2", "an affordable stand pulls ahead")
	-- hysteresis: the shown one stays unless beaten by more than 2 studs
	t.eq(PM.select({ cand("a", 5), cand("b", 4) }, "a"), "a", "keeps the shown prompt")
	t.eq(PM.select({ cand("a", 5), cand("b", 2) }, "a"), "b", "switches when clearly nearer")
	t.eq(PM.select({ cand("a", 30), cand("b", 4) }, "a"), "b", "the shown one left reach")
	t.eq(PM.select({ cand("b", 4), cand("a", 4) }, nil), "a", "ties are stable")
end)

t.test("key glyph per device", function()
	t.eq(PM.glyph("keyboard", "E", "ButtonX", "Tap"), "E")
	t.eq(PM.glyph("keyboard", "LeftShift", "ButtonX", "Tap"), "E", "a long key name falls back")
	t.eq(PM.glyph("gamepad", "E", "ButtonX", "Tap"), "X")
	t.eq(PM.glyph("touch", "E", "ButtonX", "Tap"), "Tap")
end)

------------------------------------------------------------------------ time to afford
local TIME = { now = "Ready now", seconds = "about {n} s", minutes = "about {n} min", hours = "about {n} h", never = "Tame creatures to earn coins" }

t.test("time to afford: seconds, minutes, hours, and never with no income", function()
	t.eq(PM.timeToAfford(500, 200, 10), 0)
	t.eq(PM.timeToAfford(0, 200, 0), nil)
	t.eq(PM.timeToAfford(0, 200, -1), nil)
	t.eq(PM.timeToAfford(100, 200, 10), 10)
	t.eq(PM.affordText(0, TIME), "Ready now")
	t.eq(PM.affordText(nil, TIME), TIME.never)
	t.eq(PM.affordText(2, TIME), "about 5 s", "never under 5 s")
	t.eq(PM.affordText(7.4, TIME), "about 10 s", "rounded up to 5 s")
	t.eq(PM.affordText(60, TIME), "about 1 min")
	t.eq(PM.affordText(61, TIME), "about 2 min", "rounded up: never a promise it breaks")
	t.eq(PM.affordText(3 * 3600 - 1, TIME), "about 3 h")
	-- the brief's example: 12.4K of 20K at 42/s
	t.eq(PM.affordText(PM.timeToAfford(12400, 20000, 42), TIME), "about 4 min")
end)

------------------------------------------------------------------------ the gate's state, hint and next action
local HINT = {
	tames = "Tame {n} more creatures", tamesOne = "Tame 1 more creature", index = "Find {n} more {island} species",
	upgrade = "Upgrade {upgrade} to Lv {level}", rebirths = "Rebirth {n} more times", rebirthsOne = "Rebirth once more",
}
local NAMES = {
	island = function(id: string): string?
		return if id == "Meadow" then "Puffmeadow" else nil
	end,
	upgrade = function(id: string): string?
		return if id == "FireRate" then "Fire Rate" else nil
	end,
}

t.test("gate state and the one hint that unblocks it", function()
	t.eq(PM.gateState({ ready = true, othersOk = true }), "ready")
	t.eq(PM.gateState({ ready = false, othersOk = true }), "coins")
	t.eq(PM.gateState({ ready = false, othersOk = false }), "blocked")
	t.eq(PM.hint({ { kind = "Coins", ok = false, have = 1, need = 9 } }, HINT, NAMES), nil, "coins alone: the ETA says it")
	t.eq(PM.hint({ { kind = "Tames", ok = false, have = 2, need = 5 } }, HINT, NAMES), "Tame 3 more creatures")
	t.eq(PM.hint({ { kind = "Tames", ok = false, have = 4, need = 5 } }, HINT, NAMES), "Tame 1 more creature")
	t.eq(PM.hint({ { kind = "IndexSpecies", ok = false, have = 1, need = 3, islandId = "Meadow" } }, HINT, NAMES), "Find 2 more Puffmeadow species")
	t.eq(PM.hint({ { kind = "Coins", ok = false, have = 0, need = 9 }, { kind = "Upgrade", ok = false, have = 2, need = 4, upgradeId = "FireRate" } }, HINT, NAMES), "Upgrade Fire Rate to Lv 4")
	t.eq(PM.hint({ { kind = "Rebirths", ok = false, have = 0, need = 1 } }, HINT, NAMES), "Rebirth once more")
	t.eq(PM.hint({ { kind = "Tames", ok = true, have = 5, need = 5 } }, HINT, NAMES), nil)
	local C = { needMore = "Need {need} more: {eta} of income", orAlt = "{base}, or {alt}", needAlt = "Need {need} more: {alt}", time = TIME }
	-- no income yet: the stamp route is the action, or the never line
	t.eq(PM.coinsAction("7.6K", nil, "catch 2 more species here for a stamp", C), "Need 7.6K more: catch 2 more species here for a stamp")
	t.eq(PM.coinsAction("7.6K", nil, nil, C), TIME.never)
	t.eq(PM.lowerFirst("Catch 2 more species here for a stamp"), "catch 2 more species here for a stamp")
	t.eq(PM.lowerFirst(nil), nil)
	t.eq(PM.coinsAction("7.6K", "about 3 min", nil, C), "Need 7.6K more: about 3 min of income")
	t.eq(PM.coinsAction("7.6K", "about 3 min", "catch 2 species here for a stamp", C), "Need 7.6K more: about 3 min of income, or catch 2 species here for a stamp")
	-- the full card once per gate per session
	local seen = {}
	t.eq(PM.gateVariant(seen, "Meadow_03"), "full")
	seen.Meadow_03 = true
	t.eq(PM.gateVariant(seen, "Meadow_03"), "compact")
	t.eq(PM.gateVariant(seen, "Meadow_04"), "full")
end)

t.test("long waits lead with the faster route and show the time small", function()
	local CP = { needMore = "Need {need} more: {eta} of income", orAlt = "{base}, or {alt}", needAlt = "Need {need} more: {alt}", orTime = "or {eta} of income", time = TIME }
	-- under 30 min: the time leads, the stamp is the alternative
	local lead, small = PM.gateNext("7.6K", 180, { stamp = "Catch 2 more species here for a stamp" }, CP)
	t.eq(lead, "Need 7.6K more: about 3 min of income, or catch 2 more species here for a stamp"); t.eq(small, nil)
	-- a Storm gate: about 6.5 h. The routes lead in order; the time is the small line
	local sixHalf = 6.5 * 3600
	local all = { stamp = "Catch 2 more species here for a stamp", task = "Claim your quest reward for coins", upgrade = "Upgrade Pen Space to earn more", rebirth = "Rebirth for x2 income" }
	lead, small = PM.gateNext("1.2B", sixHalf, all, CP)
	t.eq(lead, all.stamp); t.eq(small, "or about 7 h of income")
	lead = PM.gateNext("1.2B", sixHalf, { task = all.task, upgrade = all.upgrade, rebirth = all.rebirth }, CP)
	t.eq(lead, all.task)
	lead = PM.gateNext("1.2B", sixHalf, { upgrade = all.upgrade, rebirth = all.rebirth }, CP)
	t.eq(lead, all.upgrade)
	lead, small = PM.gateNext("1.2B", sixHalf, { rebirth = all.rebirth }, CP)
	t.eq(lead, all.rebirth); t.eq(small, "or about 7 h of income")
	-- no faster route: the time still says it plainly
	lead, small = PM.gateNext("1.2B", sixHalf, {}, CP)
	t.eq(lead, "Need 1.2B more: about 7 h of income"); t.eq(small, nil)
	-- no income at all: a route leads with no time line
	lead, small = PM.gateNext("50", nil, { task = all.task }, CP)
	t.eq(lead, all.task); t.eq(small, nil)
	t.eq(PM.LONG_ETA, 1800)
end)

t.test("rebirth is offered only when it gets there sooner", function()
	-- 0 coins, 1M cost, 100/s: 10 000 s now; at x2 after rebirth 5 000 s
	t.eq(PM.rebirthShortens(0, 1e6, 100, 1, 2), true)
	-- 900K of 1M saved: 1 000 s left beats 5 000 s from zero
	t.eq(PM.rebirthShortens(9e5, 1e6, 100, 1, 2), false)
	t.eq(PM.rebirthShortens(0, 1e6, 0, 1, 2), false, "no income")
	t.eq(PM.rebirthShortens(0, 1e6, 100, 2, 2), false, "no gain")
	t.eq(PM.multText(2), "2"); t.eq(PM.multText(1.5), "1.5"); t.eq(PM.multText(4 / 3), "1.3")
end)

t.test("the reward strip keeps room for the features and the pet slot", function()
	local creatures = {}
	for i = 1, 8 do
		table.insert(creatures, { id = "c" .. i, rarity = "Common" })
	end
	local tiles = PM.rewardTiles(creatures, { "Quests" }, true, 6)
	t.eq(#tiles, 6)
	t.eq(tiles[5].kind, "feature"); t.eq(tiles[6].kind, "petSlot")
	t.eq(tiles[1].id, "c1", "best creature first")
	local few = PM.rewardTiles({ { id = "a", rarity = "Rare" } }, { "A", "B", "C", "D" }, true, 3)
	t.eq(#few, 3); t.eq(few[1].kind, "creature", "always at least one creature when there is one")
	t.eq(#PM.rewardTiles({}, {}, false, 6), 0)
end)

------------------------------------------------------------------------ wiring
t.test("every ProximityPrompt in the client goes through PromptUi", function()
	local function walk(dir: string, out: { string })
		for _, n in fs.readDir(dir) do
			local path = dir .. "/" .. n
			if fs.isDir(path) then
				walk(path, out)
			elseif string.sub(n, -5) == ".luau" then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	walk("src/Client", files)
	local creators = 0
	for _, path in files do
		local src = fs.readFile(path)
		local creates = string.find(src, 'Instance.new("ProximityPrompt")', 1, true) or string.find(src, "Ui.prompt(", 1, true)
		if creates and path ~= "src/Client/UI/UiKit.luau" then
			creators += 1
			t.ok(string.find(src, "PromptUi.style(", 1, true) ~= nil, path .. " styles its prompts through PromptUi")
		end
	end
	t.ok(creators >= 5, "found the prompt makers (" .. creators .. ")")
	t.ok(string.find(fs.readFile("src/Client/World/ChestPrompts.luau"), "PromptUi.style(", 1, true) ~= nil, "server chest prompts too")
	local pu = fs.readFile("src/Client/UI/PromptUi.luau")
	t.ok(string.find(pu, "ProximityPromptExclusivity.AlwaysShow", 1, true) ~= nil and string.find(pu, "local function giveKeys", 1, true) ~= nil,
		"every prompt reports itself and only the chosen one holds the keys")
	t.ok(string.find(pu, "Present.isBusy()", 1, true) ~= nil, "waits behind centre moments")
	local gates = fs.readFile("src/Client/World/Gates.luau")
	t.ok(string.find(gates, 'SetAttribute("PromptKind", "Gate")', 1, true) ~= nil, "the gate prompt is the approach card")
	t.ok(string.find(gates, "PromptAnchor", 1, true) ~= nil, "the low attachment stays the world anchor")
	t.ok(string.find(fs.readFile("src/Client/Onboarding/Director.luau"), "promptShowing()", 1, true) ~= nil, "the coach tip steps aside for the card")
end)

t.test("gate card analytics are well-formed client events", function()
	for _, name in { "GateCardShown", "GateCardTapped" } do
		local spec = Analytics.Custom[name]
		t.ok(spec ~= nil and spec.clientReported == true, name)
		local v, f = Analytics.parseClientValue(name, ClientEvents.gateCard(62.4, "Meadow_03", "coins"))
		t.eq(v, 62); t.eq((f :: any)[1], "Meadow_03"); t.eq((f :: any)[2], "coins")
	end
	t.eq(ClientEvents.gateCard(250, "x", "ready"), "100|x|ready", "clamped")
end)

return t.finish()
