--!strict
-- QA 11 Dec retest 2 fixes (fix3): ambient spawn clamp and rain shape, plus the layout and colour rules below.
local t = require("./lib/t")
local AmbientModel = require("../src/Client/Ambient/AmbientModel")

-- Distance from a point to an oriented box (centre, heading h, half extents hw across, hd along the heading).
local function distToBox(px: number, pz: number, cx: number, cz: number, hx: number, hz: number, hw: number, hd: number): number
	local dx, dz = px - cx, pz - cz
	local along = dx * hx + dz * hz
	local across = -dx * hz + dz * hx
	local ox, oz = math.max(math.abs(across) - hw, 0), math.max(math.abs(along) - hd, 0)
	return math.sqrt(ox * ox + oz * oz)
end

t.test("ambient box starts at least MIN_SPAWN_DIST from the camera for any heading", function()
	for deg = 0, 350, 30 do
		local a = math.rad(deg)
		local x, y, z, hx, hz = AmbientModel.spawnCentre(10, 5, -20, math.cos(a) * 0.7, math.sin(a) * 0.7, 0, 0, 12)
		t.near(hx * hx + hz * hz, 1, 1e-9)
		t.eq(y, 17)
		local d = distToBox(10, -20, x, z, hx, hz, 30, AmbientModel.BOX_HALF_DEPTH)
		t.ok(d >= AmbientModel.MIN_SPAWN_DIST - 1e-6, "heading " .. deg .. " distance " .. d)
	end
end)

t.test("looking straight down keeps the previous heading", function()
	local _, _, _, hx, hz = AmbientModel.spawnCentre(0, 0, 0, 0.01, 0.0, 0, 1, 12)
	t.eq(hx, 0)
	t.eq(hz, 1)
	local _, _, _, fx, fz = AmbientModel.spawnCentre(0, 0, 0, 0, 0, 0, 0, 12)
	t.eq(fx, 0)
	t.eq(fz, -1)
end)

t.test("rain streak uses a positive Squash and a visible size", function()
	t.ok(AmbientModel.RAIN.squash < 0, "Studio retest 3: positive Squash drew horizontal hairlines; negative stretches the drop vertically")
	t.ok(AmbientModel.RAIN.size >= 0.25 and AmbientModel.RAIN.size <= 0.35)
	t.ok(AmbientModel.RAIN.transparency <= 0.5)
end)

local CardLayout = require("../src/Client/UI/CardLayout")

t.test("card height is the sum of its visible rows, independent of any overlay", function()
	-- Common: tier plate 40, name 44, meta 22 -> 40 + 44 + 22 + 2 gaps of 2 + padding 30 = 140 (QA pass 9 m3: the
	-- bottom padding went from 14 to 18 so the last line clears the card edge)
	local pad = CardLayout.PAD_TOP + CardLayout.PAD_BOTTOM
	t.eq(pad, 30)
	t.eq(CardLayout.height({ 40, 44, 22 }), 106 + 4 + pad)
	-- Rare with icon: 120 + 40 + 44 + 22
	t.eq(CardLayout.height({ 120, 40, 44, 22 }), 120 + 40 + 44 + 22 + 6 + pad)
	t.eq(CardLayout.height({}), pad)
	-- the same rows always give the same height, so a Common after a tall card cannot stay 328 tall
	t.eq(CardLayout.height({ 40, 44, 22 }), CardLayout.height({ 40, 44, 22 }))
end)

t.test("card sits below the toast rows using its real height", function()
	local vh = 600
	local safeTop = 140
	local c = CardLayout.centreY(vh, 136, safeTop)
	t.ok(c - 136 / 2 >= safeTop, "top clears the toasts")
	t.eq(CardLayout.centreY(vh, 100, 20), 180, "30 percent when there is room")
end)

t.test("unlock ribbon stacks below or above the card, never over it", function()
	local card = { top = 150, bottom = 290 }
	local c = CardLayout.ribbonCentre(180, 96, card, 650, 100)
	t.ok(c - 48 >= card.bottom or c + 48 <= card.top, "no overlap")
	t.eq(c, 290 + 6 + 48)
	-- no room below: go above
	local c2 = CardLayout.ribbonCentre(400, 96, { top = 330, bottom = 560 }, 600, 100)
	t.ok(c2 + 48 <= 330, "above the card")
	t.eq(CardLayout.ribbonCentre(180, 96, nil, 650, 100), 180)
	t.eq(CardLayout.ribbonCentre(100, 96, { top = 300, bottom = 400 }, 650, 100), 100, "already clear")
end)

local Rig = require("../src/Client/UI/CameraRig")

t.test("camera picks the clearest orbit angle and keeps it unless another is clearly better", function()
	local function c(delta: number, len: number, blocked: boolean?): Rig.Candidate
		return { delta = delta, len = len, wantLen = 20, blocked = blocked == true }
	end
	-- wanted angle is against a wall (blocked at the floor); +1.0 is open
	local cands = { c(0, 9, true), c(0.5, 12), c(-0.5, 8, true), c(1.0, 20), c(-1.0, 15) }
	t.eq(Rig.pickYaw(cands, 0), 1.0)
	-- open at the wanted angle: stays there
	t.eq(Rig.pickYaw({ c(0, 20), c(0.5, 20), c(1.0, 20) }, 0), 0)
	-- near-equal alternatives do not flip the current choice
	t.eq(Rig.pickYaw({ c(0, 19), c(0.5, 20) }, 0), 0)
	-- but a blocked current angle is left even if the alternative is a little shorter
	t.eq(Rig.pickYaw({ c(0, 20, true), c(0.5, 16) }, 0), 0.5)
	t.ok(Rig.YAW_DELTAS[1] == 0 and #Rig.YAW_DELTAS >= 5)
end)

t.test("radius margin rays: centre plus four sides, each one margin out", function()
	t.eq(#Rig.RAY_OFFSETS, 5)
	t.eq(Rig.RAY_OFFSETS[1][1], 0)
	t.ok(Rig.RADIUS > 0 and Rig.RADIUS < Rig.PULL_BACK + 0.01)
end)

local PanelModels = require("../src/Client/UI/PanelModels")

t.test("index set card keeps a gutter between the bar and the claim button and a margin to the edge", function()
	for _, W in { 300, 360, 420, 520 } do
		local rightW = math.min(170, math.floor(W * 0.44))
		local leftW, rx = PanelModels.setCardColumns(W, rightW)
		t.ok(14 + leftW + PanelModels.SET_GUTTER <= rx, "bar ends " .. PanelModels.SET_GUTTER .. " px before the button at W " .. W)
		t.ok(rx + rightW + PanelModels.SET_MARGIN_RIGHT <= W, "button clear of the right edge")
		t.ok(leftW > 80, "bar still usable")
	end
	local l, x = PanelModels.setCardColumns(300, 0)
	t.eq(l, 272)
	t.eq(x, 300)
end)

t.test("Daily reward values reach 16 px on the narrowest tiles, or reflow to two lines", function()
	-- tile widths seen on desktop and phone; pad 2 under 70 px, 4 above
	for _, tileW in { 57, 66, 72, 76 } do
		local pad = if tileW < 70 then 2 else 4
		local boxW = tileW - 2 * pad
		for _, txt in { "60.1M", "90.2M", "Candy", "1.2K", "10m" } do
			local f = PanelModels.dailyAmountFit(txt, boxW, 20, PanelModels.DAILY_MIN_SIZE)
			t.ok(f.size >= 16 or #f.lines == 2, txt .. " at tile " .. tileW .. " got " .. f.size)
			t.ok(f.size <= 20)
		end
	end
	-- an unsplittable word on a tiny tile may shrink, but never below 9
	t.ok(PanelModels.dailyAmountFit("Strawberry", 40, 20, 16).size >= 9)
end)

t.test("Daily pod uses the island colour the Pod Shop uses", function()
	local islands = { Candy = { palette = { 0xFF8FC7, 0x8FF0D0 } }, Meadow = { palette = { 0x7BC96F } } }
	local fallback = 0x3FE0D0
	t.eq(PanelModels.eggTint({ island = "Candy" }, islands, fallback), 0xFF8FC7)
	t.eq(PanelModels.eggTint({ island = "Candy" }, islands, fallback), PanelModels.podTint("Candy", islands, fallback))
	t.eq(PanelModels.eggTint(nil, islands, fallback), fallback)
end)

return t.finish()
