--!strict
-- Pass 7 HUD layout (docs/ui_brand.md section 11): no standing HUD rect overlaps another, a touch keep-out or the
-- centre box, everything stays on screen, and touch targets are big enough.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local Theme7 = require("../src/Client/UI/Theme7")
local MoveTiles = require("./lib/movetiles")

local SIZES = {
	{ "phone landscape 844x390", 844, 390, true },
	{ "phone landscape under the top bar 844x332", 844, 332, true },
	{ "phone portrait 390x844", 390, 844, true },
	{ "phone portrait under the top bar 390x786", 390, 786, true },
	{ "tablet landscape 1180x820", 1180, 820, true },
	{ "tablet portrait 820x1180", 820, 1180, true },
	{ "pc 1280x720", 1280, 720, false },
	{ "pc 1920x1080", 1920, 1080, false },
	{ "pc Studio 1199x655", 1199, 655, false }, -- QA ui7: the tester's viewport
	{ "pc Studio under the top bar 1199x597", 1199, 597, false },
}

local function standing(hud: any, players: boolean): { [string]: any }
	if hud.compact then
		-- compact phones: the gate detail and the utility fan show on a tap, one at a time (ui_phone_hud covers them)
		return { coins = hud.coins, objective = hud.goal, stage = hud.stage, rail = hud.rail, more = hud.more, xp = hud.xp }
	end
	local r: { [string]: any } = {
		coins = hud.coins, objective = hud.goal, stage = hud.stage, gateChip = hud.gateChip, rail = hud.rail,
		utility = hud.utility, xp = hud.xp,
	}
	if hud.quest.h > 0 then
		r.quest = hud.quest
	end
	if players then
		r.players = hud.players
	end
	return r
end

t.test("keep-out sizes mirror Theme7", function()
	t.eq(L.KEEP_STICK.w, Theme7.keepOut.touchStick.w)
	t.eq(L.KEEP_STICK.h, Theme7.keepOut.touchStick.h)
	t.eq(L.KEEP_JUMP.w, Theme7.keepOut.touchJump.w)
	t.eq(L.KEEP_JUMP.h, Theme7.keepOut.touchJump.h)
end)

for _, v in SIZES do
	local name, w, h, touch = v[1], v[2], v[3], v[4]
	t.test("hud7 " .. name .. ": nothing overlaps, nothing in a keep-out or the centre box", function()
		local info = L.compute(w, h, touch, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = touch })
		local rects = standing(hud, touch)
		local names = {}
		for n in rects do
			table.insert(names, n)
		end
		table.sort(names)
		for i, a in names do
			local ra = rects[a]
			t.ok(ra.w > 0 and ra.h > 0, name .. ": " .. a .. " has a size")
			t.ok(L.inside(ra, info.viewW, info.viewH, info.margin), name .. ": " .. a .. " off screen")
			-- the XP bar may cross the centre box on a phone (the brief's phone rule, 14 Dec)
			-- the XP bar may cross the centre box on a phone (the brief's phone rule, 14 Dec) and in portrait (the game is
			-- landscape-only: ScreenOrientation stays LandscapeSensor)
			t.ok((a == "xp" and (info.form == "phone" or not info.landscape)) or not L.overlaps(ra, hud.centre), name .. ": " .. a .. " in the centre box")
			for _, k in hud.keepOuts do
				t.ok(not L.overlaps(ra, k), name .. ": " .. a .. " in a touch keep-out")
			end
			for j = i + 1, #names do
				local b = names[j]
				-- the Players tile is the last tile OF the utility row, except on phone landscape where it sits beside the stage plate
				local inRow = (a == "players" and b == "utility") or (a == "utility" and b == "players")
				if not inRow or (info.form == "phone" and info.landscape) then
					t.ok(not L.overlaps(ra, rects[b]), name .. ": " .. a .. " overlaps " .. b)
				end
			end
		end
		-- the toast row and the tip are transient but must still clear the standing plates beside them
		for _, n in { "coins", "rail", "stage", "utility" } do
			t.ok(rects[n] == nil or not L.overlaps(hud.toasts, rects[n]), name .. ": toast over " .. n)
		end
		t.eq(hud.toastRows, Theme7.flow.toastRows)
		-- QA ui7 B5: every rect, transient ones too, sits inside the safe area, and so does every block's padded bounds
		for _, n in { "toasts", "tip", "xp", "gateChip", "stage", "rail", "utility", "coins", "goal" } do
			local r = hud[n]
			t.ok(L.inside(r, info.viewW, info.viewH, info.margin), name .. ": " .. n .. " outside the safe area")
			local b = L.blockBounds(r, 28, info.viewW, info.viewH)
			t.ok(b.x >= -1e-9 and b.y >= -1e-9 and b.x + b.w <= info.viewW + 1e-9 and b.y + b.h <= info.viewH + 1e-9, name .. ": " .. n .. " block bounds off screen")
		end
		-- touch targets
		-- compact phones: 44 pt tiles (owner's brief, 14 Dec); 48 elsewhere
		local minTile = if hud.compact then 44 else Theme7.touch.min
		t.ok(hud.sideSize * info.scale >= minTile - 1e-9, name .. ": rail tile under the minimum")
		t.ok(hud.utilSize * info.scale >= minTile - 1e-9, name .. ": utility tile under the minimum")
		if info.form ~= "phone" then
			t.ok(hud.sideSize * info.scale >= Theme7.touch.hud - 1e-9, name .. ": rail tile under 64 px on tablet and PC")
		end
		-- the rail holds all six main buttons
		t.ok(hud.sideCols * hud.sideRows >= 6, name .. ": rail holds six")
	end)
end

t.test("hud7: a big phone (short side over 450) keeps the mock's arrangement", function()
	local info = L.compute(1000, 500, true, nil)
	t.eq(info.form, "phone")
	t.ok(not info.compact, "not compact")
	local hud = L.hud(info, 6, { utility = 4, players = true })
	t.eq(hud.sideCols, 3)
	t.eq(hud.sideRows, 2)
	t.ok(hud.rail.x < hud.coins.x and hud.coins.x + hud.coins.w < hud.stage.x, "rail, coins, stage left to right")
	t.ok(hud.goal.y > hud.coins.y, "objective under the coin plate")
	t.ok(hud.utility.y > hud.gateChip.y, "utility under the gate chip")
	t.ok(hud.toasts.y >= hud.goal.y + hud.goal.h, "toast under the objective")
	t.ok(hud.xp.y + hud.xp.h <= info.viewH - info.margin.bottom + 1e-9, "xp at the bottom")
	t.eq(hud.utilDir, "row")
end)

t.test("hud7: tablet utility row hangs under the gate chip, clear of the jump and fire zone (QA ui7b N2)", function()
	for _, v in { { 1180, 820 }, { 1366, 1024 }, { 1024, 768 } } do
		local info = L.compute(v[1], v[2], true, nil)
		t.eq(info.form, "tablet")
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		local z = L.phoneZones(info)
		t.ok(hud.utility.y > hud.gateChip.y, "under the gate chip")
		for n, r in { utility = hud.utility, players = hud.players, rail = hud.rail, xp = hud.xp, tip = hud.tip, objective = hud.goal } :: any do
			t.ok(not L.overlaps(r, z.jump), v[1] .. "x" .. v[2] .. ": " .. n .. " on the jump zone")
			t.ok(not L.overlaps(r, z.stick), v[1] .. "x" .. v[2] .. ": " .. n .. " on the thumbstick zone")
		end
	end
end)

t.test("hud7: PC rail is 2 x 3 under the quest tracker; utility bottom-right; no Players tile", function()
	local info = L.compute(1280, 720, false, nil)
	local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
	t.eq(hud.sideCols, 2)
	t.eq(hud.sideRows, 3)
	t.ok(hud.rail.y >= hud.quest.y + hud.quest.h, "rail under the tracker")
	t.eq(hud.players.w, 0)
	t.ok(hud.utility.x + hud.utility.w >= info.viewW - L.hudMargins(info).right - 1e-9, "utility right-aligned")
	t.ok(hud.utility.y > info.viewH * 0.8, "utility at the bottom")
end)

t.test("hud7: grid cells fill row first", function()
	t.eq(select(1, L.gridCell(1, 3)), 0)
	local c, r = L.gridCell(4, 3)
	t.eq(c, 0)
	t.eq(r, 1)
	c, r = L.gridCell(6, 2)
	t.eq(c, 1)
	t.eq(r, 2)
end)

t.test("locked bubble progress: have / need per kind, never full while locked", function()
	local LM = require("../src/Client/UI/LockModel")
	local have = { level = 2, tames = 7, rebirths = 0, stage = 5 }
	local h, n = LM.progress({ kind = "Level", value = 3 }, have)
	t.eq(h, 2)
	t.eq(n, 3)
	h, n = LM.progress({ kind = "Tames", value = "5" }, have)
	t.eq(h, 4) -- capped under the need while the lock is on
	t.eq(n, 5)
	h, n = LM.progress({ kind = "Stage", value = "Meadow_08" }, have, function(id: string): number?
		return if id == "Meadow_08" then 8 else nil
	end)
	t.eq(h, 5)
	t.eq(n, 8)
	t.eq(LM.progress({ kind = "Text", label = "x" }, have), nil)
	t.eq(LM.progress(nil, have), nil)
end)

t.test("with a panel open, the coin plate never sits under the panel (Cameron, 14 Dec), at every test size", function()
	local Kit7 = require("../src/Client/UI/Kit7")
	Kit7.use(Theme7) -- pure module: it takes the tokens from its caller
	local TOP = 58 -- Roblox's top bar row, screen px
	for _, v in SIZES do
		local name, w, h, touch = v[1], v[2], v[3], v[4]
		-- the HUD gui starts under the top bar; the panel gui is the whole screen with the inset as its margin
		local hinfo = L.compute(w, h - TOP, touch, nil)
		local hud = L.hud(hinfo, 6, { quest = true, utility = 4, players = touch })
		local s = hinfo.scale
		local plate = { x = hud.coins.x * s, y = TOP + hud.coins.y * s, w = hud.coins.w * s, h = hud.coins.h * s }
		local pinfo = L.compute(w, h, touch, { top = TOP, left = 0, bottom = 0, right = 0 })
		local ps = pinfo.scale
		if pinfo.form == "phone" then
			-- phones keep the full panel (clearTop zero); the plate rides inside the header slab, left of the X
			local shell = Kit7.shell(pinfo.form, pinfo.viewW, pinfo.viewH, pinfo.scale, pinfo.margin)
			-- (the "under the top bar" sizes are HUD-frame heights already: removing the bar again is not a real screen)
			if not string.find(name, "under the top bar", 1, true) then
				t.ok(shell.h / pinfo.viewH >= 0.8 - 1e-9, name .. ": the phone panel kept 80 % of the height")
			end
			local spot = L.plateInHeader(shell, ps, s, TOP, hud.coins)
			local header = { x = shell.x * ps, y = shell.y * ps, w = shell.w * ps, h = shell.header * ps }
			local close = { x = (shell.x + shell.w - shell.closeInset - shell.close) * ps, y = header.y, w = shell.close * ps, h = header.h }
			local r = spot.screen
			t.ok(r.x >= header.x and r.y >= header.y - 1e-6 and r.x + r.w <= header.x + header.w and r.y + r.h <= header.y + header.h + 1e-6, name .. ": the plate leaves the header slab")
			t.ok(not L.overlaps(r, close), name .. ": the plate covers the close button")
			t.ok(r.w > 40 and spot.scale > 0.3, name .. ": the plate is still readable in the header")
			-- the plate's HUD-space spot maps back to the same screen rect
			t.near(TOP + spot.y * s, r.y, 1e-6)
			t.near(spot.x * s, r.x, 1e-6)
			continue
		end
		local clear = L.coinPlateBottomPx(hud, s, TOP, 6)
		local shell = Kit7.shell(pinfo.form, pinfo.viewW, pinfo.viewH, pinfo.scale, pinfo.margin, clear / pinfo.scale)
		local panel = { x = shell.x * ps, y = shell.y * ps, w = shell.w * ps, h = shell.h * ps }
		t.ok(not L.overlaps(plate, panel), name .. ": the coin plate is under the panel")
		t.ok(panel.y + panel.h <= h + 1e-6, name .. ": the panel runs off the bottom")
		t.ok(shell.h > 0, name .. ": the panel kept a height")
	end
end)

t.test("hud7: tablet movement tiles stack in the right-hand action column, above the jump keep-out and button, clear of the HUD", function()
	for _, v in { { 1180, 820 }, { 1366, 1024 }, { 1024, 768 }, { 820, 1180 }, { 1180, 762 } } do
		local name = v[1] .. "x" .. v[2]
		local info = L.compute(v[1], v[2], true, nil)
		t.eq(info.form, "tablet")
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		local p = MoveTiles.check(t, name, info, hud)
		local z = L.phoneZones(info)
		for tn, r in { sprint = p.sprint, autoRun = p.autoRun } :: any do
			-- the tablet keep-out keeps the HUD out of the right 30 %; the action tiles belong in that column
			t.ok(r.x >= z.jump.x - 1e-9, name .. ": " .. tn .. " left of the action column")
		end
		t.eq(p.arrangement, "column", name .. ": stacked above the jump keep-out")
	end
	for _, v in { { 1180, 820 }, { 1366, 1024 }, { 1024, 768 }, { 820, 1180 } } do
		MoveTiles.checkScreen(t, v[1] .. "x" .. v[2], v[1], v[2])
	end
end)

t.test("hud7: no movement tiles on PC (keys and Settings only)", function()
	local Movement = require("../src/Shared/Config/Movement")
	t.ok(Movement.shiftLockKeys ~= nil and not string.find(Movement.shiftLockKeys, "LeftShift", 1, true), "shift lock is off LeftShift")
	-- TouchButtons shows only with Roblox's touch jump button; PC never has one, and its keep-outs are empty
	t.eq(#L.keepOuts(L.compute(1280, 720, false, nil), false), 0)
end)

return t.finish()
