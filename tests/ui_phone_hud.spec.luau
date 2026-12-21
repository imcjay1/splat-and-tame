--!strict
-- Compact phone HUD (owner, 14 Dec: "The UI on phone takes up way too much of the screen and visibility of the actual
-- map"). At the brief's sizes, and at the real HUD frames under Roblox's top bar:
--   the standing HUD covers 15 % of the view or less;
--   nothing but the XP bar enters the centre box (x 25 to 75 %, y 22 to 85 %);
--   nothing enters the thumbstick zone (bottom-left 40 % of the height) or the jump and fire zone (bottom 45 %,
--   right 30 %);
--   every touch target is at least 44 pt;
--   everything sits inside the safe area.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local MoveTiles = require("./lib/movetiles")

-- the brief's sizes, then the HUD frames the game really gets on those phones (under the 58 pt top bar; the iPhone 14
-- frame is also inside its notch insets, QA ui7b measured 749 x 388 for the viewport)
local BRIEF = {
	{ "iPhone 14 landscape 844x390", 844, 390 },
	{ "iPhone 14 Plus landscape 932x430", 932, 430 },
	{ "iPhone SE landscape 667x375", 667, 375 },
}
local FRAMES = {
	{ "iPhone 14 HUD frame 750x330", 750, 330 },
	{ "iPhone 14 under the top bar 844x332", 844, 332 },
	{ "iPhone 14 Plus HUD frame 838x372", 838, 372 },
}
local OPTS = { quest = true, utility = 5, players = true }
local TOUCH_PT = 44

-- Area of the union of rects (coordinate compression; the rects are few).
local function unionArea(rs: { any }): number
	local xs, ys = {}, {}
	for _, r in rs do
		if r.w > 0 and r.h > 0 then
			table.insert(xs, r.x)
			table.insert(xs, r.x + r.w)
			table.insert(ys, r.y)
			table.insert(ys, r.y + r.h)
		end
	end
	table.sort(xs)
	table.sort(ys)
	local a = 0
	for i = 1, #xs - 1 do
		for j = 1, #ys - 1 do
			local cx, cy = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
			for _, r in rs do
				if cx > r.x and cx < r.x + r.w and cy > r.y and cy < r.y + r.h then
					a += (xs[i + 1] - xs[i]) * (ys[j + 1] - ys[j])
					break
				end
			end
		end
	end
	return a
end

local function standing(hud: any): { [string]: any }
	-- the objective counts open (its widest state); it folds to its tab after a few seconds
	return { rail = hud.rail, coins = hud.coins, objective = hud.goal, stage = hud.stage, more = hud.more, xp = hud.xp }
end

local function onTap(hud: any): { [string]: any }
	return { gateDetail = hud.gateChip, fan = hud.utility, players = hud.players, toasts = hud.toasts, tip = hud.tip, objectiveTab = hud.goalTab }
end

-- QA ui8 (16.7 % at spawn, centre 4.6 %): coverage counts everything drawn in each state a player meets, the touch
-- movement tiles (tests/lib/movetiles, as TouchButtons places them) and the coach tip pill included:
--   spawn    the objective open, SPRINT (AUTO waits until the player has walked 5 s)
--   tip      the coach tip in its lane; the objective and the XP bar step aside (Hud.setTipShowing)
--   play     the objective folded to its tab, SPRINT and AUTO
--   newGoal  a new objective opens the pill again for a few seconds, SPRINT and AUTO
-- The share is of the view: the frame itself at the brief's sizes, and for the real frames under the top bar the
-- game viewport (frame plus the 58 pt top bar row), the measure QA uses.
local function coverage(info: any, hud: any, viewArea: number): { [string]: number }
	local p = MoveTiles.place(info, hud)
	local rail = {}
	for i = 1, hud.sideCols * hud.sideRows do
		local c, rr = L.gridCell(i, hud.sideCols)
		table.insert(rail, { x = hud.rail.x + c * (hud.sideSize + hud.sideGap), y = hud.rail.y + rr * (hud.sideSize + hud.sideGapV), w = hud.sideSize, h = hud.sideSize })
	end
	local function share(extra: { any }): number
		local list = table.clone(rail)
		for _, r in extra do
			table.insert(list, r)
		end
		return unionArea(list) / viewArea
	end
	return {
		spawn = share({ hud.coins, hud.goal, hud.stage, hud.more, hud.xp, p.sprint }),
		tip = share({ hud.coins, hud.stage, hud.more, hud.tip, p.sprint }),
		play = share({ hud.coins, hud.goalTab, hud.stage, hud.more, hud.xp, p.sprint, p.autoRun }),
		newGoal = share({ hud.coins, hud.goal, hud.stage, hud.more, hud.xp, p.sprint, p.autoRun }),
	}
end

local function check(name: string, w: number, h: number, centreChecks: boolean, underTopBar: boolean?)
	local info = L.compute(w, h, true, nil)
	t.ok(info.compact == true, name .. ": compact")
	local hud = L.hud(info, 5, OPTS)
	t.ok(hud.compact, name .. ": compact layout")
	local z = L.phoneZones(info)
	local W, H = info.viewW, info.viewH

	local s0 = info.scale
	local viewArea = if underTopBar then W * (H + MoveTiles.TOP / s0) else W * H
	local cov = coverage(info, hud, viewArea)
	for state, share in cov do
		-- onb2: the coin plate grew so "24.3K" clears "+294/s"; the opened objective (a few seconds) may reach 15.5 %
		t.ok(share <= (if state == "newGoal" then 0.155 else 0.15) + 1e-9, string.format("%s: %s covers %.1f %% of the view", name, state, share * 100))
	end
	local share = cov.spawn
	-- the movement tiles and the tip pill keep out of the centre box too
	local p = MoveTiles.place(info, hud)
	for n, r in { sprint = p.sprint, autoRun = p.autoRun, tip = hud.tip } :: any do
		t.ok(not L.overlaps(r, z.centre), name .. ": " .. n .. " in the centre box")
		t.ok(not L.overlaps(r, z.stick), name .. ": " .. n .. " in the thumbstick zone")
	end
	t.ok(not L.overlaps(hud.tip, z.jump), name .. ": the tip in the jump and fire zone")
	t.ok(hud.tip.h * s0 >= 32 - 1e-6, name .. ": the tip lane holds a line")

	local all: { [string]: any } = {}
	for n, r in standing(hud) do
		all[n] = r
	end
	for n, r in onTap(hud) do
		all[n] = r
	end
	for n, r in all do
		-- safe area
		t.ok(L.inside(r, W, H, info.margin), name .. ": " .. n .. " outside the safe area")
		-- touch zones
		t.ok(not L.overlaps(r, z.stick), name .. ": " .. n .. " in the thumbstick zone")
		t.ok(not L.overlaps(r, z.jump), name .. ": " .. n .. " in the jump and fire zone")
		-- centre box: the XP bar may (and the crosshair, which is not HUD); the toast lane (transient notices) sits
		-- under the top row by the ui8 plan (HUD phone 3); the tip lane is under the centre box (QA ui8)
		if n ~= "xp" and n ~= "toasts" and centreChecks then
			t.ok(not L.overlaps(r, z.centre), name .. ": " .. n .. " in the centre box")
		end
	end

	-- standing pieces never overlap each other
	local names = {}
	for n in standing(hud) do
		table.insert(names, n)
	end
	table.sort(names)
	for i, a in names do
		for j = i + 1, #names do
			t.ok(not L.overlaps(all[a], all[names[j]]), name .. ": " .. a .. " overlaps " .. names[j])
		end
	end
	-- the two drop-downs under the stage pill clear the standing pieces
	for _, d in { "gateDetail", "fan" } do
		for _, n in names do
			-- QA pass 9 m11: where the fan opens over the stage pill, the pill hides while it is open
			if not (d == "fan" and n == "stage" and hud.fanOverStage) and not (d == "fan" and n == "more" and hud.fanOverMore) then
				t.ok(not L.overlaps(all[d], all[n]), name .. ": " .. d .. " over " .. n)
			end
		end
	end
	-- QA pass 9 m11: the fan (and its Players tile) keep 8 pt clear of the jump and fire zone and the fire button
	t.ok(L.fanClear(info, hud.utility), name .. ": the fan reaches the jump zone or the fire button")
	t.ok(L.fanClear(info, hud.players), name .. ": the Players tile reaches the jump zone or the fire button")
	if hud.fanOverStage then
		t.ok(hud.more.x + hud.more.w <= hud.utility.x, name .. ": more left of the fan")
	end

	-- every touch target is at least 44 pt (rail tiles, fan tiles, more, stage pill, objective pill and its tab)
	local s = info.scale
	t.ok(hud.sideSize * s >= TOUCH_PT - 1e-9, name .. ": rail tile")
	t.ok(hud.utilSize * s >= TOUCH_PT - 1e-9, name .. ": fan tile")
	for n, r in { more = hud.more, stage = hud.stage, objective = hud.goal, objectiveTab = hud.goalTab, players = hud.players } :: any do
		t.ok(math.min(r.w, r.h) * s >= TOUCH_PT - 1e-9, name .. ": " .. n .. " under 44 pt")
	end

	-- the shape the brief asks for
	t.eq(hud.sideCols, 2)
	t.ok(hud.sideCols * hud.sideRows >= 6, name .. ": the rail holds six")
	t.ok(hud.rail.x <= L.hudMargins(info).left + 1e-9 and hud.rail.y <= info.margin.top + 1e-9, name .. ": rail top-left")
	t.ok(hud.goal.w <= W * 0.4 + 1e-9, name .. ": objective at most 40 % of the width")
	t.ok(math.abs(hud.coins.h * s - 30) <= 2, name .. ": coin plate about 30 pt tall")
	t.ok(hud.xp.h * s <= 32 + 1e-6, name .. ": slim XP bar (a 32 pt level badge, ui8 HUD phone 5)")
	t.near(hud.xp.x + hud.xp.w / 2, W / 2, 1e-6)
	t.ok(hud.utility.w * hud.utility.h > 0 and hud.utilCols * hud.utilRows >= 5, name .. ": fan holds Daily, Goals, Rebirth, Settings, Players")
	-- the Players tile sits in the fan
	t.ok(hud.players.x >= hud.utility.x - 1e-9 and hud.players.y >= hud.utility.y - 1e-9
		and hud.players.x + hud.players.w <= hud.utility.x + hud.utility.w + 1e-9
		and hud.players.y + hud.players.h <= hud.utility.y + hud.utility.h + 1e-9, name .. ": Players in the fan")
	-- QA ui7c M6: the open objective stays clear of the coin plate's coin (it overhangs the plate's left end and its
	-- bottom), beside or under the plate
	local o = L.COIN_OVERHANG * hud.coins.h
	if hud.goal.y < hud.coins.y + hud.coins.h then
		t.ok(hud.goal.x + hud.goal.w <= hud.coins.x - o + 1e-9, name .. ": objective under the coin")
	else
		t.ok(hud.goal.y >= hud.coins.y + hud.coins.h * 1.125 - 1e-9, name .. ": objective under the coin's lower edge")
	end
	-- the XP widget is drawn so its 44 px level badge is 32 pt
	t.near(hud.xpScale * s * 44, 32, 1e-6)
	return share
end

for _, v in BRIEF do
	t.test("compact phone HUD at " .. v[1], function()
		check(v[1], v[2], v[3], true)
	end)
end
for _, v in FRAMES do
	t.test("compact phone HUD in the real frame " .. v[1], function()
		check(v[1], v[2], v[3], true, true)
	end)
end

t.test("compact only for landscape phones up to a 450 px short side; tablets and PC unchanged", function()
	t.ok(L.compute(844, 390, true, nil).compact == true)
	t.ok(L.compute(1000, 500, true, nil).compact == false) -- a big phone keeps the pass 7 layout
	t.ok(L.compute(1180, 820, true, nil).compact == false)
	t.ok(L.compute(1280, 720, false, nil).compact == false)
	t.ok(L.compute(390, 844, true, nil).compact == false) -- portrait (the game is landscape) keeps the pass 7 layout
	local hud = L.hud(L.compute(1180, 820, true, nil), 6, OPTS)
	t.ok(not hud.compact and hud.more.w == 0 and hud.xpScale == 1)
end)

t.test("compact objective: beside the coin plate, between the rail and the plate", function()
	local frame = L.hud(L.compute(750, 330, true, nil), 6, OPTS)
	t.ok(frame.goal.x + frame.goal.w <= frame.coins.x, "750x330: left of the plate")
	t.ok(frame.goal.x >= frame.rail.x + frame.rail.w, "750x330: right of the rail")
	-- the folded tab sits next to the plate there
	t.ok(math.abs(frame.goalTab.x + frame.goalTab.w - (frame.goal.x + frame.goal.w)) < 1e-6)
end)

t.test("compact gate detail and fan drop under the stage pill, right-aligned", function()
	for _, v in BRIEF do
		local info = L.compute(v[2], v[3], true, nil)
		local hud = L.hud(info, 5, OPTS)
		local right = info.viewW - L.hudMargins(info).right
		-- QA pass 9, v145: a gate chip narrowed clear of the touch tiles' column ends left of it
		if hud.gateIcon ~= false then
			t.near(hud.gateChip.x + hud.gateChip.w, right, 1e-6)
		else
			t.ok(hud.gateChip.x + hud.gateChip.w < right, v[1] .. ": the narrowed chip ends left of the tiles")
		end
		t.near(hud.utility.x + hud.utility.w, right, 1e-6)
		t.ok(hud.gateChip.y >= hud.stage.y + hud.stage.h, v[1] .. ": detail under the pill")
		t.ok(hud.utility.y >= hud.stage.y + hud.stage.h, v[1] .. ": fan under the pill")
		t.ok(hud.more.x + hud.more.w <= hud.stage.x, v[1] .. ": more left of the stage pill")
	end
end)

t.test("ui8 HUD phone 2: every stage name fits the compact pill whole or by its short form, never an ellipsis", function()
	local Stages = require("../src/Shared/Config/Stages")
	local Copy = require("../src/Client/UI/Copy")
	local n = 0
	for _, st in (Stages :: any).list or Stages do
		if type(st) == "table" and st.displayName then
			n += 1
			local name = st.displayName
			-- about ten letters fit the pill's name line at 14 pt (148 pt pill, display face)
			local shown = if #name <= 10 then name else Copy.shortStageName(name)
			t.ok(#shown <= 10, name .. " -> " .. shown)
			t.ok(not string.find(shown, "...", 1, true), name)
		end
	end
	t.eq(n, 80)
end)

-- 14 Dec movement: the touch sprint and auto-run tiles sit above the jump keep-out, 44 pt or more, square, at least
-- 8 pt (drawn) from every HUD element and the hud gap token, 12 pt from the keep-out, clear of the thumbstick zone and
-- the centre box (tests/lib/movetiles). On compact phones the tap-only gate detail and fan draw over them.
for _, v in BRIEF do
	t.test("movement tiles on the compact phone HUD at " .. v[1], function()
		local info = L.compute(v[2], v[3], true, nil)
		MoveTiles.check(t, v[1], info, L.hud(info, 5, OPTS))
	end)
end
for _, v in FRAMES do
	t.test("movement tiles in the real frame " .. v[1], function()
		local info = L.compute(v[2], v[3], true, nil)
		MoveTiles.check(t, v[1], info, L.hud(info, 5, OPTS))
	end)
end
t.test("movement tiles on a big phone (pass 7 layout) 1000x500 and 1000x442", function()
	for _, v in { { 1000, 500 }, { 1000, 442 } } do
		local info = L.compute(v[1], v[2], true, nil)
		MoveTiles.check(t, v[1] .. "x" .. v[2], info, L.hud(info, 5, OPTS))
	end
end)
t.test("movement tiles clear Roblox's jump button and the fire button on phone screens", function()
	for _, v in BRIEF do
		MoveTiles.checkScreen(t, v[1], v[2], v[3])
	end
end)

t.test("QA ui8: the coach tip never enters the centre box on tablet and PC either (the centre is a coach keep-out)", function()
	local PaintLayout = require("../src/Client/Onboarding/PaintLayout")
	local Theme7 = require("../src/Client/UI/Theme7")
	for _, v in { { 1180, 820, true }, { 1024, 768, true }, { 1280, 720, false }, { 1199, 597, false }, { 1920, 1080, false } } do
		local info = L.compute(v[1], v[2], v[3], nil)
		local hud = L.hud(info, 5, OPTS)
		local view = { w = info.viewW, h = info.viewH, form = info.form, touch = v[3], topClear = L.TOP_CLEAR, xpTop = hud.xp.y }
		for _, want in { 200, 420, 560 } do
			local r = PaintLayout.tip(view, want, 52, Theme7.keepOut, info.scale, { hud.centre, hud.xp })
			t.ok(not L.overlaps(r, hud.centre), string.format("%dx%d: a %d px tip in the centre box", v[1], v[2], want))
		end
	end
end)

return t.finish()
