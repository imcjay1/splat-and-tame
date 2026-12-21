--!strict
-- Pass 9 QA fixes (qa/pass9_report.md): the Gifts panel's come-back line with the real Config (M1), the full gate
-- card counted as seen only after a read or an interaction (M2), the nest prompt hidden until a pod is nested (m1),
-- the pen sign off the line to the Puff Bridge (m2), the gate beats spaced (m4), every gate opening on a hold (m5),
-- the Daily ribbon apart from "Day 1" and the Spin button above the fold (m6), and the gate card's dots kept honest
-- (m7).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local S = require("../src/Shared/Logic/Sessions9")
local SessionsCfg = require("../src/Shared/Config/Sessions")
local FxCfg = require("../src/Shared/Config/Fx")
local PM = require("../src/Client/UI/PromptModel")
local NestModel = require("../src/Client/UI/NestModel")
local Sign = require("../src/Client/World/HubSignLogic")
local FxGateModel = require("../src/Client/Fx/FxGateModel")
local GateMoment = require("../src/Client/UI/GateMoment")
local PanelModels = require("../src/Client/UI/PanelModels")
local Theme = require("../src/Client/UI/Theme")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
Kit7.use(T7)

local function read(p: string): string
	return fs.readFile(p)
end

---------------------------------------------------------------- M1
t.test("M1: the come-back line works with the real Sessions config (the Gifts panel's path)", function()
	local now = 1_800_000_000
	local spin = { lastFreeDay = S.dayOf(now), extra = 0, total = 1 }
	-- GiftsPanel.comeBackLine: S.comeBack(Cfg, spinState(), now), and Sessions' next-event fallback S.nextGlobal(Cfg, now)
	local ok, cb = pcall(S.comeBack, SessionsCfg, spin, now)
	t.ok(ok, "comeBack with Config.Sessions: " .. tostring(cb))
	t.ok(ok and cb.nextEvent ~= nil and cb.nextEvent.startsAt > now, "a next global event is found")
	local ok2, g = pcall(S.nextGlobal, SessionsCfg, now)
	t.ok(ok2 and g ~= nil, "nextGlobal with Config.Sessions")
	-- the bug: handing in Config.Sessions.events indexes nil ("attempt to index nil with 'global'")
	local bad = pcall(S.nextGlobal, (SessionsCfg :: any).events, now)
	t.ok(not bad, "the events table alone is not a sessions config")
end)

t.test("M1: the client passes the whole Sessions config to every Sessions9 function that takes one", function()
	local src = read("src/Shared/Logic/Sessions9.luau")
	local takesCfg: { [string]: boolean } = {}
	for name in string.gmatch(src, "function Sessions9%.(%w+)%(cfg[,:)]") do
		takesCfg[name] = true
	end
	t.ok(takesCfg.nextGlobal and takesCfg.comeBack and takesCfg.giftSummary, "found the cfg-taking functions")
	for _, f in { "src/Client/Retention/GiftsPanel.luau", "src/Client/Retention/Sessions.luau" } do
		local s = read(f)
		t.ok(string.find(s, "local Cfg = Deps.Config.Sessions", 1, true) ~= nil, f .. " names Config.Sessions Cfg")
		local n = 0
		for name, arg in string.gmatch(s, "S%.(%w+)%(([%w%.]+)[,)]") do
			if takesCfg[name] then
				n += 1
				t.eq(arg, "Cfg", string.format("%s: S.%s takes the sessions config, got %s", f, name, arg))
			end
		end
		t.ok(n > 0, f .. " calls one")
	end
end)

---------------------------------------------------------------- M2
-- PromptUi's rule, as a model: a full card is shown for `shown` seconds (or interacted with), then the view ends.
local function walk(seen: { [string]: boolean }, stageId: string, shown: number, interacted: boolean): string
	local variant = PM.gateVariant(seen, stageId)
	if variant == "full" and PM.gateFullCounts(shown, interacted) then
		seen[stageId] = true
	end
	return variant
end

t.test("M2: walking past a gate does not spend its full approach card", function()
	t.ok(PM.GATE_FULL_MIN_READ >= 2.5, "the read time is at least 2.5 s")
	t.ok(not PM.gateFullCounts(0.4, false), "0.4 s on screen is not a read")
	t.ok(not PM.gateFullCounts(2.4, false))
	t.ok(PM.gateFullCounts(2.5, false), "2.5 s is")
	t.ok(PM.gateFullCounts(0.1, true), "an interaction counts at once")
	local seen = {}
	t.eq(walk(seen, "Meadow_02", 0.4, false), "full", "first pass: the full card")
	t.eq(walk(seen, "Meadow_02", 1.0, false), "full", "walked past: still the full card")
	t.eq(walk(seen, "Meadow_02", 3.0, false), "full", "read it this time")
	t.eq(walk(seen, "Meadow_02", 0.2, false), "compact", "then the compact card")
	t.eq(walk(seen, "Meadow_03", 0.3, true), "full")
	t.eq(walk(seen, "Meadow_03", 5, false), "compact", "a hold on the card counts as seen")
end)

t.test("M2: PromptUi marks the card seen only through the read rule", function()
	local s = read("src/Client/UI/PromptUi.luau")
	local direct = 0
	for _ in string.gmatch(s, "fullSeen%[[^%]]+%]%s*=%s*true") do
		direct += 1
	end
	t.eq(direct, 1, "one place sets fullSeen: commitFullSeen")
	local fn = string.match(s, "local function commitFullSeen.-\nend")
	t.ok(fn ~= nil and string.find(fn, "PromptModel.gateFullCounts", 1, true) ~= nil, "it asks gateFullCounts")
	t.ok(string.find(s, "commitFullSeen(v, true)", 1, true) ~= nil, "a hold or trigger counts")
	t.ok(string.find(s, "commitFullSeen(v, false)", 1, true) ~= nil, "a view that ends or stays long enough counts")
end)

---------------------------------------------------------------- m5
t.test("m5: every gate opens with a hold, and its card says so", function()
	t.eq(PM.gateHold("ready"), PM.GATE_HOLD)
	t.ok(PM.GATE_HOLD >= 0.5, "a real hold")
	t.eq(PM.gateHold("coins"), 0, "not ready: an instant 'not yet'")
	t.eq(PM.gateHold("blocked"), 0)
	local g = read("src/Client/World/Gates.luau")
	local hold = tonumber(string.match(g, "local GATE_HOLD = ([%d%.]+)"))
	t.eq(hold, PM.GATE_HOLD, "Gates' hold matches PromptModel's")
	t.ok(string.find(g, "prompt.HoldDuration = GATE_HOLD", 1, true) ~= nil, "a new gate prompt starts on the hold")
	t.ok(string.find(g, "prompt.HoldDuration < GATE_HOLD - 0.05", 1, true) ~= nil, "a tap that gets through only arms the hold")
	local ui = read("src/Client/UI/PromptUi.luau")
	t.ok(string.find(ui, "CP.holdToOpen else CP.gateAction", 1, true) ~= nil, "the compact card reads Hold to open when ready")
	t.ok(string.find(ui, "~= v.holds", 1, true) ~= nil, "the compact card is redrawn when the hold changes")
	t.ok(not string.find(ui, "then 0.6 else 0", 1, true), "no hard-coded hold left")
end)

---------------------------------------------------------------- m1
t.test("m1/M3: no Open nest prompt unless a nested pod is ready", function()
	local cfg = { slotStages = { 1, 3, 6 }, tiers = { { id = "Short", minutes = 10 } } }
	local now = 10_000
	t.ok(not NestModel.promptOn(NestModel.slots(nil, cfg :: any, 1, now)), "a new player: nothing to open")
	t.ok(not NestModel.promptOn(NestModel.slots({ slots = {} }, cfg :: any, 8, now)), "empty slots only")
	local growing = { slots = { ["1"] = { eggId = "Meadow", poolIsland = "Meadow", stageOrder = 1, luckBonus = 0, tierId = "Short", startedAt = now - 60 } } }
	t.ok(not NestModel.promptOn(NestModel.slots(growing, cfg :: any, 1, now)), "a growing pod: nothing to open yet (M3)")
	t.ok(NestModel.promptOn(NestModel.slots(growing, cfg :: any, 1, now + 3600)), "a ready pod")
	local spot = read("src/Client/UI/NestSpot.luau")
	t.ok(string.find(spot, "prompt.Enabled = false", 1, true) ~= nil, "the prompt starts off")
	t.ok(string.find(spot, "NestModel.promptOn(list)", 1, true) ~= nil, "and follows promptOn")
end)

---------------------------------------------------------------- m2
t.test("m2: the pen sign stands on the side fence, off the pad-to-bridge line, away from the nest", function()
	local hub = serde.decode("json", read("assets/world/layouts/Hub/hub.json")) :: any
	local n = 0
	for id, p in hub.functional.plots do
		n += 1
		local spawn = { p.spawn.p[1], p.spawn.p[3] }
		local pen = { p.pen.p[1], p.pen.p[3] }
		local half = math.min(p.pen.size[1], p.pen.size[3]) / 2
		local nest: { number }? = nil
		for _, m in p.markers or {} do
			if m.name == "NestSpot" then
				nest = { m.p[1], m.p[3] }
			end
		end
		local off = Sign.signSpot(spawn, pen, half, nest)
		local fx, fz = pen[1] - spawn[1], pen[2] - spawn[2]
		local len = math.sqrt(fx * fx + fz * fz)
		-- perpendicular to the view from the pad, by the pen's half width: off the line through the far gate
		t.near(math.abs(off[1] * fx + off[2] * fz) / len, 0, 1e-6, id .. " sideways")
		t.near(math.sqrt(off[1] ^ 2 + off[2] ^ 2), half, 1e-6, id .. " on the side fence")
		if nest then
			local nx, nz = nest[1] - spawn[1], nest[2] - spawn[2]
			t.ok(off[1] * nx + off[2] * nz < 0, id .. " on the side away from the nest")
		end
		-- the fallback (no nest found yet) picks the same side on this layout
		local fb = Sign.signSpot(spawn, pen, half, nil)
		t.near(fb[1], off[1], 1e-6, id)
		t.near(fb[2], off[2], 1e-6, id)
	end
	t.eq(n, 8)
	t.eq(Sign.signSpot(nil, { 0, 0 }, 11, nil)[1], 0, "no pad: the centre")
	local ps = read("src/Client/World/PlotSigns.luau")
	t.ok(string.find(ps, "local SIGN_HEIGHT = 8", 1, true) ~= nil, "lower than the old 10")
	t.ok(string.find(ps, "Vector2.new(6, 2)", 1, true) ~= nil, "smaller than the old 10 x 3.2 (clean11: 6 x 2)")
end)

---------------------------------------------------------------- m4
t.test("m4: the gate's shatter, path and confetti beats stay apart", function()
	local G = (FxCfg :: any).gateOpen
	local B = G.beats
	t.ok(B ~= nil and B.pathAfter >= 0.5 and B.confettiAfter >= 0.5, "at least 0.5 s between beats")
	t.ok(not FxGateModel.pathReady("gate:Meadow_02", "Meadow_02", 0.1, G.presentWait, B.pathAfter), "card up at once: still waits")
	t.ok(FxGateModel.pathReady("gate:Meadow_02", "Meadow_02", B.pathAfter, G.presentWait, B.pathAfter), "then the path")
	t.ok(not FxGateModel.pathReady(nil, "Meadow_02", B.pathAfter, G.presentWait, B.pathAfter), "no card yet: waits for it")
	t.ok(FxGateModel.pathReady(nil, "Meadow_02", G.presentWait, G.presentWait, B.pathAfter), "or times out")
	local src = read("src/Client/Fx/FxGate.luau")
	t.ok(string.find(src, "task.wait(B.confettiAfter)", 1, true) ~= nil, "the confetti waits its beat")
	t.ok(not string.find(src, "task.wait(0.15)", 1, true), "not 0.15 s")
end)

---------------------------------------------------------------- m6
local SIZES = {
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1199x655", w = 1199, h = 655, touch = false },
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
}

t.test("m6: the TODAY ribbon and the Day label are laid out apart (walker)", function()
	for _, sz in SIZES do
		local info = L.compute(sz.w, sz.h, sz.touch, nil)
		local spec = T7.component.tag
		local size = T7.type(spec.labelToken, info.form, info.scale)
		local text = "Today"
		local tagW = math.ceil(#text * size * Theme.glyphWidth.bodyBold) + 20 -- as Ui.tag sizes it
		local top, rect, bleed = PanelModels.dailyTodayLabel(tagW, spec.height, spec.outline, Kit7.block(1).edge, spec.rotate, Kit7.space("sibling"))
		local tileW = 90
		local items = {
			{ name = "Today ribbon", rect = rect, bleed = bleed },
			{ name = "Day 1 label", rect = { x = 6, y = top, w = tileW - 12, h = 20 } },
		}
		Spacing.check(t, "Daily today tile @ " .. sz.name, items :: any, Kit7.space("sibling"))
	end
	local d = read("src/Client/UI/Panels/Daily.luau")
	t.ok(string.find(d, "PanelModels.dailyTodayLabel(", 1, true) ~= nil, "Daily uses the model")
	t.ok(string.find(d, "UDim2.fromOffset(pad, labelTop)", 1, true) ~= nil, "the label sits at its top")
end)

t.test("m6: the Spin button shows without scrolling at 1280x720, 1199x655 and 844x390", function()
	local rowB = Kit7.bleed("row").top
	for _, sz in SIZES do
		local info = L.compute(sz.w, sz.h, sz.touch, nil)
		local shell = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, nil)
		local b = Kit7.bands(shell, true, false, 0)
		local contentW = b.contentW - 4 - 8 -- the list's side padding (Panels/init LIST_PAD)
		local btnW = math.min(260, contentW)
		local lay = PanelModels.spinLayout(contentW, b.contentH, info.minTouch, btnW, 4, rowB, Kit7.space("card"), 40)
		local where = sz.name .. " (" .. lay.mode .. ")"
		local bottom = lay.button.y + lay.button.h + rowB
		t.ok(bottom <= b.contentH - 40, string.format("%s: Spin button ends at %d, fold %d (fade %d)", where, bottom, b.contentH, b.contentH - 40))
		t.ok(lay.status.y >= 0 and lay.status.y + lay.status.h <= b.contentH - 40, where .. ": the status line shows too")
		t.ok(lay.d >= PanelModels.SPIN.minD, where .. ": the wheel keeps its size")
		local wheelTop = 4 + rowB
		local wheelX = if lay.mode == "side" then lay.status.x - PanelModels.SPIN.sideGap - lay.d else math.floor((contentW - lay.d) / 2)
		t.ok(wheelTop + lay.d <= b.contentH, where .. ": the wheel fits the band")
		t.ok(wheelX >= 0 and lay.button.x + lay.button.w <= contentW, where .. ": inside the list")
		local items = {
			{ name = "wheel", rect = { x = wheelX, y = wheelTop, w = lay.d, h = lay.d }, bleed = { top = 4, side = 4, bottom = 4 } },
			{ name = "status", rect = lay.status },
			{ name = "Spin button", rect = lay.button, bleed = Kit7.bleed("button") },
		}
		Spacing.check(t, "Spin tab @ " .. where, items :: any, Kit7.space("sibling"))
	end
end)

---------------------------------------------------------------- m7
t.test("m7: the gate card's stage beat cannot hold its dots for long", function()
	t.near(GateMoment.stageHold(100, 100, 101.2), 1.2, 1e-9, "inside the window: wait it out")
	t.eq(GateMoment.stageHold(100, 100, 130), GateMoment.COLLECT_MAX, "a window pushed far out is capped")
	t.eq(GateMoment.stageHold(100, 104, 130), 0, "past the cap: move on")
	local sb = read("src/Client/UI/StageBanner.luau")
	t.ok(string.find(sb, "GateMoment.stageHold(openedAt, os.clock(), collectUntil)", 1, true) ~= nil, "the card uses the cap")
	-- the dots move with the drawn beat: paintPips is called from draw(), after renderBeat
	local draw = string.match(sb, "local function draw%(%).-\n\t\tend\n")
	t.ok(draw ~= nil and string.find(draw, "renderBeat", 1, true) ~= nil and string.find(draw, "paintPips()", 1, true) ~= nil, "dots follow the drawn beat")
end)

---------------------------------------------------------------- part 2 (phone)
t.test("m11: the fan keeps clear of the fire button and the jump zone on phone frames; Layout mirrors MovementLayout", function()
	local ML = require("../src/Client/Movement/MovementLayout")
	for _, v in { { 750, 330 }, { 844, 332 }, { 838, 372 }, { 844, 390 }, { 932, 430 }, { 667, 375 } } do
		local info = L.compute(v[1], v[2], true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 5, players = true })
		local name = v[1] .. "x" .. v[2]
		t.ok(L.fanClear(info, hud.utility), name .. ": six-tile fan clear of the fire button and jump zone")
		-- the fire button matches MovementLayout's model of Reticle (and its 22 pt higher place)
		local s = info.scale
		local fire = ML.reticleFire(ML.robloxJump(info.viewW * s, info.viewH * s + 58))
		local f = L.fireButton(info)
		t.near(f.x * s, fire.x, 1e-6, name)
		t.near(f.y * s + 58, fire.y - 22, 1e-6, name)
		t.near(f.h * s, fire.h + 22, 1e-6, name)
		if hud.fanOverStage then
			t.ok(hud.more.x + hud.more.w <= hud.utility.x, name .. ": more stays left of the fan")
		end
	end
	local tb = read("src/Client/Movement/TouchButtons.luau")
	t.ok(string.find(tb, "dropDownBusy(0.35)", 1, true) ~= nil, "a tap meant for the fan never toggles sprint")
	t.ok(string.find(tb, "not dropDownBusy(0)", 1, true) ~= nil, "the tiles stand down while a drop-down is open")
	local hud = read("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, "function Hud.dropDownOpen", 1, true) ~= nil) -- the phone fan itself became the More sheet (pass 10, v157)
end)

t.test("m10: no dots on the phone: Continue strip, Pets buttons, the gifts toast", function()
	local ss = read("src/Client/UI/StageStrip.luau")
	t.ok(string.find(ss, "els.mapHint.Visible = homeMode and not compact", 1, true) ~= nil, "no zero-size Map label")
	t.ok(string.find(ss, "els.contSub.Visible = not compact", 1, true) ~= nil, "no zero-size sub-line")
	local RC = require("../src/Client/Retention/RetentionCopy") :: any
	t.ok(#RC.sessions.intro <= 30, "the gifts intro toast is one short line")
	local dc = read("src/Client/UI/PetsUi/DetailCard.luau")
	t.ok(string.find(dc, "no icon: the words and the cost get the whole face", 1, true) ~= nil, "the Level up button has its whole face")
	local PC = require("../src/Client/UI/PetsUi/PetsCopy") :: any
	t.ok(#PC.render(PC.fuse.needCopiesShort, { have = 2, need = 5 }) <= 5, "the compact copies count is short")
	local pets = read("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(pets, "FilterIcon", 1, true) ~= nil, "the filter button draws its icon on the face (no blank tile)")
end)

t.test("m12: the phone tab rail fits its band (Stage Map, four islands)", function()
	for _, v in { { 844, 390 }, { 667, 375 }, { 932, 430 } } do -- whole screens, under the 58 pt top bar
		local info = L.compute(v[1], v[2], true, { top = 58, left = 0, bottom = 0, right = 0 })
		for _, large in { false, true } do
			local sh = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, large)
			if sh.rail > 0 then
				local b = Kit7.bands(sh, true, true, 0)
				local gap = Kit7.pad(Kit7.space("sibling"), Kit7.bleed("tab"), Kit7.bleed("tab"), "x")
				local side = Kit7.railSide(b.tabsW, b.tabsH, 4, gap, math.ceil(44 / info.scale))
				t.ok(4 * side + 3 * gap <= b.tabsH + 1e-6, string.format("%dx%d: four tabs fit the rail (%d of %d)", v[1], v[2], 4 * side + 3 * gap, b.tabsH))
				t.ok(side * info.scale >= 44 - 1e-6, string.format("%dx%d: rail tabs stay touch size", v[1], v[2]))
			end
		end
	end
	t.ok(string.find(read("src/Client/UI/UiKit.luau"), "Kit7.railSide(", 1, true) ~= nil)
end)

return t.finish()
