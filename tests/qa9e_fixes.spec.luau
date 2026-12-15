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

t.test("1: the viewmodel stays lower right, at most 18 % wide, 12 px clear of the centre box, at any pitch", function()
	local serde = require("@lune/serde")
	local Blasters = require("../src/Shared/Config/Blasters") :: any
	-- the real held sizes: every W_ blaster's mesh bounds (the kit entries) at the hold scale, as diagonals
	local extents: { number } = {}
	for _, name in fs.readDir("assets/kit/entries") do
		if string.sub(name, 1, 2) == "W_" then
			local e = serde.decode("json", fs.readFile("assets/kit/entries/" .. name)) :: any
			local sz = e.meshSizeStuds
			local k = Blasters.holdScale
			table.insert(extents, math.sqrt((sz[1] * k) ^ 2 + (sz[2] * k) ^ 2 + (sz[3] * k) ^ 2))
		end
	end
	t.ok(#extents >= 6, "read the six blaster meshes")
	local views = { { 1199, 655 }, { 1920, 1080 }, { 844, 390 }, { 1482, 655 }, { 2560, 1080 }, { 667, 375 } }
	for _, v in views do
		for _, fov in { 70, 80 } do
			for _, pitch in { -45, 0, 45 } do
				local _ = pitch -- fixed to the camera: pitch never enters
				for _, extent in extents do
					local p = VM.place(v[1], v[2], fov, extent)
					local where = string.format("%dx%d fov %d extent %.2f", v[1], v[2], fov, extent)
					t.ok(p.rect.w <= 0.18 * v[1] + 1e-6, where .. ": at most 18 % of the width")
					local c = VM.centreBox(v[1], v[2])
					local grown = { x = c.x - VM.MARGIN, y = c.y - VM.MARGIN, w = c.w + 2 * VM.MARGIN, h = c.h + 2 * VM.MARGIN }
					t.ok(apart(p.rect, grown), where .. ": 12 px clear of the centre box")
					t.ok(inside(p.rect, { x = 0, y = 0, w = v[1], h = v[2] }), where .. ": on screen")
					t.ok(p.rect.x > v[1] / 2 and p.rect.y > v[2] / 2, where .. ": lower right")
					-- the rect is the bound of the whole sphere: its corners are farther out than the flat estimate
					local tv = math.tan(math.rad(fov) / 2)
					local th = tv * v[1] / v[2]
					local r2 = VM.sphereRect(v[1], v[2], tv, th, p.x, p.y, p.depth, extent / 2)
					t.near(r2.x, p.rect.x, 1e-6, where)
				end
			end
		end
	end
	local fp = fs.readFile("src/Client/Blaster/FirstPersonBlaster.luau")
	t.ok(string.find(fp, "ViewmodelMath.place(", 1, true) ~= nil and string.find(fp, "Workspace.CurrentCamera", 1, true) ~= nil,
		"a local copy under the camera, placed by ViewmodelMath")
	t.ok(string.find(fp, "size.Magnitude", 1, true) ~= nil, "from the real bounds' diagonal")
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

-- the fan holds Map, Daily, Goals, Rebirth, Settings, Achievements and Players today (HudModel): 7, checked from 5
t.test("v150 4: the more fan, every tile clear of fire, jump, stick and the centre box, with up to 7 tiles", function()
	local frames = { { 667, 317 }, { 750, 330 }, { 844, 332 }, { 838, 372 }, { 667, 375 }, { 844, 390 }, { 932, 430 } }
	for _, v in frames do
		for _, util in { 4, 5, 6 } do
			local info = L.compute(v[1], v[2], true, nil)
			local hud = L.hud(info, 5, { quest = true, utility = util, players = true })
			local z = L.phoneZones(info)
			local where = string.format("%dx%d, %d tiles", v[1], v[2], util + 1)
			local tiles = L.fanTiles(hud)
			t.eq(#tiles, if hud.playersDropped then util else util + 1, where)
			for i, tr in tiles do
				t.ok(L.fanClear(info, tr), where .. ": tile " .. i .. " reaches the fire button or the jump zone")
				t.ok(apart(tr, z.stick), where .. ": tile " .. i .. " in the thumbstick zone")
				t.ok(apart(tr, z.centre), where .. ": tile " .. i .. " in the centre box")
				if not hud.fanOverMore then
					t.ok(apart(tr, hud.more), where .. ": tile " .. i .. " under the more button")
				end
				t.ok(apart(tr, hud.coins), where .. ": tile " .. i .. " over the coin plate")
			end
			-- the Players tile is the fan's last cell (when the fan has room for it)
			if not hud.playersDropped then
				local last = tiles[#tiles]
				t.near(hud.players.x, last.x, 1e-6, where)
				t.near(hud.players.y, last.y, 1e-6, where)
			end
		end
	end
end)

t.test("v150 2: every unlock toast says unlocked once", function()
	local LockModel = require("../src/Client/UI/LockModel")
	local OM = require("../src/Client/Onboarding/OnboardingModel")
	local OC = require("../src/Client/Onboarding/OnboardingCopy") :: any
	local Unlocks = require("../src/Shared/Config/Unlocks") :: any
	local function count(text: string): number
		local _, n = string.gsub(string.lower(text), "unlocked", "")
		return n
	end
	local n = 0
	for _, f in Unlocks do
		local c = OM.beatCopy(OC, f.id)
		for _, name in { if c then c.title else f.id, f.id } do
			n += 1
			local line = LockModel.unlockedLine(Copy.locks.unlocked, name)
			t.eq(count(line), 1, f.id .. ": " .. line)
		end
	end
	t.ok(n >= 10, "read the unlock keys")
	t.eq(LockModel.unlockedLine(Copy.locks.unlocked, "Pods unlocked"), "Pods unlocked")
	t.eq(LockModel.unlockedLine(Copy.locks.unlocked, "Map"), "Map unlocked")
end)

t.test("v150 5: Present forgets the drawn item when it ends", function()
	local src = fs.readFile("src/Client/UI/Present.luau")
	local fin = string.match(src, "local function finish.-\nend") or ""
	t.ok(string.find(fin, "drawnId = nil", 1, true) ~= nil, "finish clears drawn")
	t.ok(string.find(src, "drawn = if state.current and state.current.id == drawnId then drawnId else nil", 1, true) ~= nil)
end)

return t.finish()
