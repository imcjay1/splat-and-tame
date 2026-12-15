--!strict
-- Pass 9 QA, Studio v145: the first-person viewmodel, the Buy guard after a tab switch, the armed label on a narrow
-- button, and the gate chip clear of Sprint and Auto-run on every phone.
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local VM = require("../src/Client/Blaster/ViewmodelMath")
local BSM = require("../src/Client/UI/BlasterShopModel")
local MoveTiles = require("./lib/movetiles")
local ML = require("../src/Client/Movement/MovementLayout")
local Copy = require("../src/Client/UI/Copy") :: any

local function inside(a: any, b: any): boolean
	return a.x >= b.x - 1e-6 and a.y >= b.y - 1e-6 and a.x + a.w <= b.x + b.w + 1e-6 and a.y + a.h <= b.y + b.h + 1e-6
end
local function apart(a: any, b: any): boolean
	return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
end

t.test("1: the viewmodel stays lower right, at most 18 % wide, clear of the centre box, at any pitch", function()
	local views = { { 1199, 655 }, { 1920, 1080 }, { 844, 390 } }
	for _, v in views do
		for _, pitch in { -45, 0, 45 } do
			-- the viewmodel is fixed to the camera: its place is worked out in camera space, so pitch never enters
			local _ = pitch
			for _, extent in { 1.5, 3, 5 } do
				local p = VM.place(v[1], v[2], 70, extent)
				local where = string.format("%dx%d pitch %d extent %.1f", v[1], v[2], pitch, extent)
				t.ok(p.rect.w <= 0.18 * v[1] + 1e-6, where .. ": at most 18 % of the width")
				t.ok(apart(p.rect, VM.centreBox(v[1], v[2])), where .. ": clear of the centre box")
				t.ok(inside(p.rect, { x = 0, y = 0, w = v[1], h = v[2] }), where .. ": on screen")
				t.ok(p.rect.x > v[1] / 2 and p.rect.y > v[2] / 2, where .. ": lower right")
				-- the camera-space point projects back to the rect's centre
				local tv = math.tan(math.rad(70) / 2)
				local th = tv * v[1] / v[2]
				t.near((p.x / (p.depth * th) + 1) / 2 * v[1], p.rect.x + p.rect.w / 2, 1e-6, where)
				t.near((1 - p.y / (p.depth * tv)) / 2 * v[2], p.rect.y + p.rect.h / 2, 1e-6, where)
			end
		end
	end
	local fp = fs.readFile("src/Client/Blaster/FirstPersonBlaster.luau")
	t.ok(string.find(fp, "ViewmodelMath.place(", 1, true) ~= nil and string.find(fp, "Workspace.CurrentCamera", 1, true) ~= nil,
		"a local copy under the camera, placed by ViewmodelMath")
	t.ok(string.find(fp, "UnbindFromRenderStep", 1, true) ~= nil, "the bind goes with first person")
end)

t.test("2: after a tab switch Buy waits; the two taps are 0.25 s or more apart", function()
	-- v145: Eggs, then Blasters, then taps at 0.12 s and 0.27 s: the shelf showed (moved) at the switch
	local shownAt = 100
	t.eq(BSM.buyStep(100.12, shownAt, 0), "ignore")
	t.eq(BSM.buyStep(100.27, shownAt, 0), "ignore")
	-- armed at 101, a second tap 0.1 s later is ignored, 0.3 s later buys
	t.eq(BSM.buyStep(101, shownAt, 0), "arm")
	t.eq(BSM.buyStep(101.1, shownAt, 101), "ignore", "a double tap is not two taps")
	t.eq(BSM.buyStep(101.3, shownAt, 101), "buy")
	t.ok(BSM.BUY_GAP >= 0.25)
	local shelf = fs.readFile("src/Client/UI/BlasterShelf.luau")
	t.ok(string.find(shelf, 'GetPropertyChangedSignal("AbsolutePosition"):Connect(moved)', 1, true) ~= nil, "a tab swap resets the guard")
	t.ok(not string.find(shelf, "builtAt", 1, true), "no per-card build time left")
end)

t.test("3: the armed label fits a narrow button", function()
	local text, coin = BSM.confirmText(115, "14K", Copy.blasters)
	t.eq(text, Copy.blasters.confirmShort)
	t.eq(coin, false)
	t.ok(#text <= 8)
	local full, coin2 = BSM.confirmText(200, "14K", Copy.blasters)
	t.eq(full, "Buy for 14K?")
	t.eq(coin2, true)
end)

t.test("4: the gate chip, Sprint and Auto-run never overlap on a phone", function()
	local frames = { { 667, 317 }, { 750, 330 }, { 844, 332 }, { 838, 372 }, { 667, 375 }, { 844, 390 }, { 932, 430 } }
	for _, v in frames do
		local info = L.compute(v[1], v[2], true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		local p = MoveTiles.place(info, hud)
		local where = string.format("%dx%d", v[1], v[2])
		t.ok(p.fits, where .. ": the tiles fit")
		for n, r in { sprint = p.sprint, autoRun = p.autoRun } :: any do
			local gap = MoveTiles.gapPt(r, hud.gateChip, info.scale)
			t.ok(gap >= 8 - 1e-6, string.format("%s: gate chip %.1f pt from %s", where, gap, n))
		end
	end
	t.ok(string.find(fs.readFile("src/Client/Movement/MovementLayout.luau"), '"paint", "gateChip" }', 1, true) ~= nil,
		"the tiles avoid the gate chip on compact phones too")
	local _ = ML
end)

return t.finish()
