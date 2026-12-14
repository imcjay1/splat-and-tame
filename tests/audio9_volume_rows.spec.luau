--!strict
-- Pass 9 audio: the Settings volume rows. The model follows the saved levels, and the tile layout keeps every control
-- 8 px apart on drawn edges and inside the tile, with 44 pt buttons, at every panel width the game uses.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Spacing = require("./lib/spacing")
local K = require("../src/Client/UI/Kit7")
local T = require("../src/Client/UI/Theme7")
local VR = require("../src/Client/Audio/VolumeRows")
local cfg = require("../src/Shared/Config/Sounds") :: any
local Layout = require("../src/Client/UI/Layout")
K.use(T)

-- The Settings list width at a screen size, as Panels/init works it out (shell, bands, list padding 4 + 8).
local function contentWidth(w: number, h: number, touch: boolean): number
	local info = Layout.compute(w, h, touch, nil)
	local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, { top = T.keepOut.topBar + 4, bottom = 8 })
	return K.bands(shell, false, false).contentW - 12
end

t.test("rows: one per group, in order, levels snapped, ends known", function()
	local rows = VR.rows({ volMusic = 0.5, volSfx = 0, volUi = 0.3, volAmbient = 1 }, cfg)
	t.eq(#rows, 4)
	t.eq(rows[1].group, "Music"); t.eq(rows[1].key, "volMusic"); t.eq(rows[1].filled, 2)
	t.eq(rows[2].filled, 0); t.ok(not rows[2].canDown and rows[2].canUp)
	t.eq(rows[3].level, 0.25, "0.3 snaps to a quarter")
	t.ok(rows[4].canDown and not rows[4].canUp)
	local fresh = VR.rows(nil, cfg)
	for _, r in fresh do
		t.eq(r.level, 1, r.group .. " defaults to full")
		t.eq(r.filled, VR.SEGMENTS)
	end
end)

t.test("rows name real copy and real icons", function()
	local copy = fs.readFile("src/Client/UI/Copy.luau")
	local manifest = fs.readFile("assets/ui7/icons/manifest.json")
	for _, d in VR.ORDER do
		t.ok(string.find(copy, d.copy .. " = ", 1, true) ~= nil, d.copy .. " in Copy")
		t.ok(string.find(manifest, '"' .. d.icon .. '"', 1, true) ~= nil, d.icon .. " is a ui7 icon")
		t.ok(cfg.volumeSetting[d.group] ~= nil, d.group)
	end
end)

t.test("layout: nothing touches, everything inside, 44 pt targets, room for the name", function()
	for _, touch in { 44, 48 } do
		local sizes = table.clone(Spacing.SIZES)
		table.insert(sizes, { name = "iPhone 14 portrait", w = 390, h = 844, touch = true })
		table.insert(sizes, { name = "PC 1199x655", w = 1199, h = 655, touch = false })
		for _, size in sizes do
			local contentW = contentWidth(size.w, size.h, size.touch)
			local rects = K.settingsGrid(contentW - 8, 4, "phone")
			local r = rects[1]
			local faceH = r.h - T.edge.card
			local l = VR.layout(r.w, faceH, touch)
			local where = string.format("volume row %s w=%d touch=%d", size.name, r.w, touch)
			local items = VR.items(l)
			Spacing.check(t, where, items :: any, 8)
			local drawnOnly = {}
			for _, it in items do
				if it.name ~= "label" then
					table.insert(drawnOnly, it)
				end
			end
			Spacing.inside(t, where, drawnOnly :: any, { x = 0, y = 0, w = r.w, h = faceH }, 8, { "left", "right", "top", "bottom" })
			t.ok(l.minus.w >= 44 and l.minus.h >= 44 and l.plus.w >= 44 and l.plus.h >= 44, where .. " touch targets")
			t.ok(l.label.w >= 90, where .. " label width " .. l.label.w)
			-- the meter's blocks sit inside the meter
			for _, s in l.segments do
				t.ok(s.x >= 0 and s.x + s.w <= l.meter.w and s.y >= 0 and s.y + s.h <= l.meter.h, where .. " block inside meter")
			end
		end
	end
end)

return t.finish()
