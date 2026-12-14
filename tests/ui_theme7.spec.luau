--!strict
-- Theme7 (pass 7 brand tokens): contrast, coverage, touch sizes and the pins to Config.
local t = require("./lib/t")
local Theme7 = require("../src/Client/UI/Theme7")
local Theme = require("../src/Client/UI/Theme")
local Rarities = require("../src/Shared/Config/Rarities")
local Islands = require("../src/Shared/Config/Islands")
local StatTree = require("../src/Shared/Config/StatTree")
local PresentQueue = require("../src/Client/UI/PresentQueue")

local C = Theme7.colours
local LIGHT = { paper = C.paper, card = C.card, paperWell = C.paperWell }

local function atLeast(a: number, b: number, ratio: number, what: string)
	local got = Theme7.contrast(a, b)
	t.ok(got >= ratio, string.format("%s: %.2f, needs %.1f", what, got, ratio))
end

t.test("contrast maths matches WCAG reference values", function()
	t.near(Theme7.contrast(0x000000, 0xFFFFFF), 21, 0.01)
	t.near(Theme7.contrast(0xFFFFFF, 0xFFFFFF), 1, 0.001)
	t.near(Theme7.contrast(0x777777, 0xFFFFFF), 4.48, 0.02)
	t.eq(Theme7.contrast(C.ink, C.paper), Theme7.contrast(C.paper, C.ink))
end)

t.test("ink text passes AA on every light surface", function()
	for name, fill in LIGHT do
		atLeast(C.ink, fill, 7, "ink on " .. name)
		atLeast(C.inkSoft, fill, 4.5, "inkSoft on " .. name)
		atLeast(C.inkFaint, fill, 4.5, "inkFaint on " .. name)
	end
end)

t.test("every accent's onLight colour is readable text on every light surface", function()
	for key, ramp in Theme7.accent do
		for name, fill in LIGHT do
			atLeast(ramp.onLight, fill, 4.5, key .. ".onLight on " .. name)
		end
	end
end)

t.test("button labels: ink labels pass AA on the whole face, white labels carry an ink stroke that does", function()
	for key, ramp in Theme7.accent do
		t.ok(ramp.label == "ink" or ramp.label == "white", key .. ".label")
		if ramp.label == "ink" then
			for _, stop in { ramp.top, ramp.base, ramp.bottom } do
				atLeast(C.ink, stop, 4.5, "ink label on " .. key)
			end
		else
			-- white text is always stroked with ink: the glyph reads against its own outline
			atLeast(C.white, C.ink, 7, "white on ink stroke")
			t.ok(Theme7.strokeFor(20, ramp.label) >= 2, key .. " stroke")
		end
		t.eq(Theme7.strokeFor(20, "ink"), 0)
	end
end)

t.test("outlines and block edges separate every face from paper and from the world", function()
	for key, ramp in Theme7.accent do
		if key ~= "plate" then
			-- the plate IS ink: it sits on the 3D world and needs no outline of its own
			for _, stop in { ramp.top, ramp.base, ramp.bottom } do
				atLeast(C.ink, stop, 3, "ink outline on " .. key)
			end
			t.ok(Theme7.luminance(ramp.edge) < Theme7.luminance(ramp.bottom), key .. " edge is darker than its face")
			t.ok(Theme7.luminance(ramp.top) >= Theme7.luminance(ramp.bottom), key .. " gradient runs light to dark")
		end
	end
	atLeast(C.ink, C.paper, 3, "panel outline")
	t.ok(Theme7.luminance(C.paperEdge) < Theme7.luminance(C.paper))
	t.ok(Theme7.luminance(C.cardEdge) < Theme7.luminance(C.card))
end)

t.test("HUD plates and toasts: white and every rarity onDark pass AA on the ink plate", function()
	atLeast(C.white, C.plate, 7, "white on plate")
	atLeast(C.white, C.plateTop, 7, "white on plateTop")
	atLeast(Theme7.accent.gold.base, C.plate, 4.5, "coin gold on plate")
	for _, id in Theme7.rarityOrder do
		atLeast(Theme7.rarity[id].onDark, C.plateTop, 4.5, id .. ".onDark on plate")
	end
end)

t.test("rarity: base pinned to Config and to Theme, text readable on paper, chip labels readable", function()
	local n = 0
	for _, r in (Rarities :: any).list or Rarities do
		if type(r) == "table" and r.id then
			n += 1
			local row = Theme7.rarity[r.id]
			t.ok(row ~= nil, r.id .. " missing")
			t.eq(row.base, r.colour, r.id .. " base")
			t.eq(row.base, (Theme.rarity :: any)[r.id].base, r.id .. " matches Theme")
		end
	end
	t.eq(n, 7)
	t.eq(#Theme7.rarityOrder, 7)
	for _, id in Theme7.rarityOrder do
		local row = Theme7.rarity[id]
		for name, fill in LIGHT do
			atLeast(row.onLight, fill, 4.5, id .. ".onLight on " .. name)
		end
		if row.chipLabel == "ink" then
			atLeast(C.ink, row.top, 4.5, id .. " chip ink on top")
			atLeast(C.ink, row.bottom, 4.5, id .. " chip ink on bottom")
		else
			t.eq(row.chipLabel, "white", id)
		end
		t.ok(row.frame >= 3 and row.frame <= 5, id .. " frame")
	end
	-- Secret's base is near black: its frame and glow never use it
	t.ok(Theme7.rarity.Secret.glow ~= Theme7.rarity.Secret.base)
	t.eq(Theme7.rarity.Secret.animated, "aurora")
	t.eq(Theme7.rarity.Mythic.animated, "mythic")
end)

t.test("islands: one accent set per Config island, names readable on paper, labels readable on the slab", function()
	for _, isl in (Islands :: any).list or Islands do
		if type(isl) == "table" and isl.id then
			local row = Theme7.island[isl.id]
			t.ok(row ~= nil, "island " .. tostring(isl.id) .. " has no Theme7 accent")
		end
	end
	for id, row in Theme7.island do
		for name, fill in LIGHT do
			atLeast(row.onLight, fill, 4.5, id .. ".onLight on " .. name)
		end
		if row.label == "ink" then
			atLeast(C.ink, row.primary, 4.5, id .. " ink label")
			atLeast(C.ink, row.top, 4.5, id .. " ink label on top")
		end
		atLeast(C.ink, row.primary, 3, id .. " outline")
		t.ok(Theme7.luminance(row.deep) < Theme7.luminance(row.primary), id .. " deep")
	end
	-- the four islands must be told apart at a glance
	local ids = { "Meadow", "Candy", "Crystal", "Storm" }
	for i = 1, #ids do
		for j = i + 1, #ids do
			t.ok(Theme7.island[ids[i]].primary ~= Theme7.island[ids[j]].primary)
		end
	end
end)

t.test("roles, features and branches point at real ramps", function()
	for role, key in Theme7.role do
		t.ok(Theme7.accent[key] ~= nil, "role " .. role)
	end
	for feature, key in Theme7.feature do
		t.ok(Theme7.accent[key] ~= nil, "feature " .. feature)
	end
	for _, id in StatTree.branches do
		local b = Theme7.branch[id]
		t.ok(b ~= nil, "branch " .. id)
		t.ok(Theme7.accent[b.accent] ~= nil, "branch accent " .. id)
	end
	local seen: { [string]: boolean } = {}
	for _, id in StatTree.branches do
		local a = Theme7.branch[id].accent
		t.ok(not seen[a], "two branches share " .. a)
		seen[a] = true
	end
	t.eq(Theme7.role.locked, "grey")
	t.eq(Theme7.featureRamp("shop").base, Theme7.accent.gold.base)
	t.eq(Theme7.featureRamp("nope").base, Theme7.accent.blue.base)
	for name, v in Theme7.component.button.variants do
		t.ok(Theme7.accent[v.accent] ~= nil, "button variant " .. name)
		t.eq(v.label, Theme7.accent[v.accent].label, "button variant label " .. name)
	end
end)

t.test("type scale: sizes grow phone to desktop, never under the floor, faces exist", function()
	for token, row in Theme7.typeScale do
		t.ok(row[1] <= row[2] and row[2] <= row[3], token .. " grows")
		t.ok(row[1] >= Theme7.READABLE_FLOOR_PX, token .. " floor")
		t.ok(Theme7.fontFaces[row[4]] ~= nil, token .. " face")
	end
	t.eq(Theme7.type("title", "phone"), 28)
	t.eq(Theme7.type("title", "desktop"), 36)
	t.eq(Theme7.type("nope", "tablet"), 17)
	t.eq(Theme7.type("micro", "phone", 0.7), 18) -- ceil(12 / 0.7)
	t.eq(Theme7.typeFont("mega"), "hero")
	t.eq(Theme7.typeCase("mega"), "upper")
	t.eq(Theme7.strokeFor(16), 2)
	t.eq(Theme7.strokeFor(24), 3)
	t.eq(Theme7.strokeFor(40), 4)
	t.eq(Theme7.strokeFor(56), 5)
	for _, face in Theme7.fontFaces do
		t.ok(string.match(face.family, "^rbxasset://fonts/families/%w+%.json$") ~= nil, face.family)
	end
end)

t.test("coverage: panels take 80 to 90 percent on phones and 65 to 75 percent on PC", function()
	local p, d, tb = Theme7.coverage.phone, Theme7.coverage.desktop, Theme7.coverage.tablet
	t.ok(p.w >= 0.80 and p.w <= 0.90 and p.h >= 0.80 and p.h <= 0.90, "phone")
	-- a phone panel must fit between the top bar row and the bottom edge of an iPhone 14 in landscape
	t.ok(390 * p.h + Theme7.keepOut.topBar <= 390, "phone panel clears the top bar")
	t.ok(d.w >= 0.65 and d.w <= 0.75 and d.h >= 0.65 and d.h <= 0.75, "desktop")
	t.ok(tb.w > d.w and tb.w < p.w, "tablet sits between")
	local w, h = Theme7.panelSize("phone", 844, 390)
	t.eq(w, 756)
	t.eq(h, 316)
	t.ok(w % Theme7.grid == 0 and h % Theme7.grid == 0)
	local dw, dh = Theme7.panelSize("desktop", 1280, 720)
	t.eq(dw, 896)
	t.eq(dh, 516)
	for form, c in Theme7.popupCoverage do
		t.ok(c.w < Theme7.coverage[form].w, form .. " popup is smaller than a panel")
	end
end)

t.test("touch targets: nothing tappable under 48 screen px at any UIScale", function()
	t.ok(Theme7.touch.min >= 48)
	t.eq(Theme7.touchSize(1), 48)
	t.eq(Theme7.touchSize(0.7), 69)
	t.eq(Theme7.touchSize(1.3, "hud"), 50)
	local comp = Theme7.component
	for _, form in { "phone", "tablet", "desktop" } do
		t.ok(Theme7.pick(comp.panel.close.size, form) >= Theme7.touch.min, "close " .. form)
		t.ok(Theme7.pick(comp.hudButton.size, form) >= Theme7.touch.comfortable, "hud button " .. form)
		t.ok(Theme7.pick(comp.button.height.large, form) >= Theme7.touch.min, "large button " .. form)
		t.ok(Theme7.pick(comp.treeNode.size, form) >= Theme7.touch.min, "tree node " .. form)
		t.ok(Theme7.pick(comp.shopCard.priceHeight, form) >= 44, "price button " .. form)
		t.ok(Theme7.pick(comp.panel.tabs.height, form) >= 44, "tab " .. form)
	end
end)

t.test("grid: spacing, radii and edges sit on the system", function()
	for name, v in Theme7.space do
		t.eq(v % Theme7.grid, 0, "space." .. name)
	end
	for kind, depth in Theme7.pressDepth do
		t.ok(depth < (Theme7.edge :: any)[kind], kind .. " press stays inside its edge")
	end
	t.ok(Theme7.outline.panel > Theme7.outline.normal)
	t.eq(Theme7.pick(12, "desktop"), 12)
	t.eq(Theme7.pick({ 1, 2, 3 }, "tablet"), 2)
end)

t.test("flow: one centre moment at a time, pinned to PresentQueue, one toast row, one gate moment", function()
	local f = Theme7.flow
	t.eq(f.minRead, PresentQueue.config.minRead)
	t.eq(f.gap, PresentQueue.config.gap)
	for kind, name in f.present do
		t.ok(name == "hold" or PresentQueue.priority[name] ~= nil, kind .. " uses a real Present priority")
	end
	local pr = PresentQueue.priority
	t.ok(pr[f.present.gate] > pr[f.present.levelUp], "a gate outranks a level-up")
	t.ok(pr[f.present.reward] > pr[f.present.unlock], "rewards outrank loose unlocks")
	t.ok(pr[f.present.unlock] > pr[f.present.offer], "offers come last")
	t.eq(f.toastRows, 1)
	t.eq(f.sideRows, 0)
	t.eq(f.tipSlots, 1)
	local g = f.gateMoment
	t.eq(g.beats[1], "stage")
	t.ok(g.maxUnlockBeats >= 1 and g.maxUnlockBeats <= 3)
	t.ok(g.stageSeconds >= f.minRead, "the stage beat gets its read time")
	t.ok(g.tapGuard > 0 and g.tapGuard < 1)
	-- the whole moment must finish inside the queue's hard limit even if the player never taps
	local worst = g.stageSeconds + (g.maxUnlockBeats + 1) * g.unlockAutoSeconds
	t.ok(worst < PresentQueue.config.maxSeconds, "gate moment fits in maxSeconds")
end)

return t.finish()
