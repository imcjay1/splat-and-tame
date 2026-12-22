--!strict
-- UI pass 7 kit (Paintbox): the variant map covers every key the code base passes, labels read on their faces, the
-- panel shell has the brief's sizes and anchors on every device, the close button is inside the header, and the ui7
-- icon keys match the manifest.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local Assets = require("../src/Client/UI/Assets")
local L = require("../src/Client/UI/Layout")
local IndexLook = require("../src/Client/UI/IndexLook")
K.use(T)

local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
end

------------------------------------------------------------------------ variants
t.test("every variant key passed anywhere in the client resolves to a Paintbox fill", function()
	local files: { string } = {}
	walk("src/Client", files)
	local seen: { [string]: string } = {}
	for _, path in files do
		local src = fs.readFile(path)
		for _, pat in { 'variant = "([%w_:]+)"', 'fill = "([%w_:]+)"', 'accent = "([%w_:]+)"', 'setVariant%([%w_%.]+, "([%w_:]+)"' } do
			for key in string.gmatch(src, pat) do
				seen[key] = path
			end
		end
	end
	local n = 0
	for key, path in seen do
		n += 1
		-- a key built at run time ends in ":" here ("rarity:" .. id): check it with a real id
		local probe = key
		if string.sub(key, -1) == ":" then
			local kind = string.sub(key, 1, -2)
			probe = key .. (if kind == "island" then "Meadow" elseif kind == "feature" then "pets" else "Epic")
		end
		t.ok(K.fill(probe) ~= nil, "no Paintbox fill for '" .. key .. "' (" .. path .. ")")
	end
	t.ok(n >= 20, "the scan found the variant keys (" .. n .. ")")
end)

t.test("legacy keys map to the brief's colours", function()
	local want = {
		button = "blue", good = "green", gold = "gold", coin = "gold", bad = "red", warn = "orange", flock = "orange",
		buttonAlt = "teal", pink = "pink", neutral = "grey", disabled = "grey", surface = "paper", card = "card",
		sunk = "well", coinsPill = "plate",
	}
	for old, new in want do
		t.eq(K.LEGACY[old], new, old)
		local a, b = K.fill(old) :: any, K.fill(new) :: any
		t.eq(a.top, b.top, old); t.eq(a.edge, b.edge, old)
	end
	for _, key in { "green", "blue", "pink", "gold", "orange", "red", "violet", "teal", "grey", "paper", "plate" } do
		local f = K.fill(key) :: any
		t.eq(f.top, T.accent[key].top, key); t.eq(f.edge, T.accent[key].edge, key)
	end
	t.eq((K.fill("feature:shop") :: any).top, T.accent.gold.top)
	t.eq((K.fill("feature:pets") :: any).top, T.accent.pink.top)
	t.eq((K.fill("island:Candy") :: any).flat, T.island.Candy.primary)
	t.eq((K.fill("rarity:Legendary") :: any).edge, T.rarity.Legendary.edge)
	t.eq((K.fill("rarity:Mythic") :: any).animated, "mythic")
	t.eq(K.fill("nope"), nil)
	t.eq(K.fill("rarity:Nope"), nil)
end)

t.test("the label on every fill reads: ink unstroked or white with the ink stroke", function()
	local keys = { "green", "blue", "pink", "gold", "orange", "red", "violet", "teal", "grey", "paper", "plate", "card", "well" }
	for _, id in T.rarityOrder do
		table.insert(keys, "rarity:" .. id)
	end
	for id in T.island do
		table.insert(keys, "island:" .. id)
	end
	for _, key in keys do
		local f = K.fill(key) :: any
		t.ok(f.label == T.colours.ink or f.label == T.colours.white, key .. " label is ink or white")
		t.eq(f.stroked, f.label == T.colours.white, key .. ": white is stroked, ink is not")
		if not f.stroked then
			-- ink text has no outline to lean on, so it must pass on both ends of the face
			t.ok(T.contrast(f.label, f.top) >= 4.5 and T.contrast(f.label, f.bottom) >= 4.5, key .. " ink label contrast")
		end
	end
	-- per ramp, as the brand book table says
	t.eq((K.fill("gold") :: any).stroked, false)
	t.eq((K.fill("paper") :: any).stroked, false)
	t.eq((K.fill("green") :: any).stroked, true)
	t.eq((K.fill("plate") :: any).stroked, true)
end)

t.test("raw colours and text: light fills take ink, dark fills take white; only light text is outlined", function()
	t.eq(K.flatFill(0xFFFFFF).label, T.colours.ink)
	t.eq(K.flatFill(0x101020).label, T.colours.white)
	t.ok(K.flatFill(0x3DA5FF).edge ~= 0x3DA5FF)
	t.ok(not K.textStroked(T.colours.ink) and not K.textStroked(T.colours.inkSoft) and not K.textStroked(T.colours.inkFaint))
	t.ok(K.textStroked(T.colours.white) and K.textStroked(T.accent.gold.base))
	for _, ramp in T.accent :: any do
		t.ok(not K.textStroked(ramp.onLight) or T.luminance(ramp.onLight) < 0.25, "an onLight colour is text on paper")
	end
end)

t.test("block measures by elevation", function()
	t.eq(K.block(0).edge, 0)
	t.eq(K.block(1).edge, T.edge.chip)
	t.eq(K.block(2).edge, T.edge.button); t.eq(K.block(2).press, T.pressDepth.button)
	t.eq(K.block(3).edge, T.edge.panel); t.ok(K.block(3).shadow)
	t.ok(not K.block(2).shadow)
	t.eq(K.block(3).outline, T.outline.panel)
	t.eq(K.block(99).edge, T.edge.panel)
end)

------------------------------------------------------------------------ panel shell
local DEVICES = {
	{ name = "phone landscape", w = 844, h = 390, touch = true, form = "phone" },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true, form = "phone" },
	{ name = "phone portrait", w = 390, h = 844, touch = true, form = "phone" },
	{ name = "tablet landscape", w = 1180, h = 820, touch = true, form = "tablet" },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false, form = "desktop" },
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false, form = "desktop" },
}
-- the panels gui ignores the engine inset, so the top bar row comes in as a margin (Panels.applyLayout)
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

t.test("panel size and anchor per form: phones 90 x 82 percent under the top bar, PC 70 x 72 percent centred", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		t.eq(info.form, v.form, v.name)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local cw, ch = s.w / info.viewW, s.h / info.viewH
		if info.form == "phone" then
			t.eq(s.anchor, "top", v.name)
			-- landscape 90 percent; held upright the width is the scarce side and the panel takes 94 percent (pass 9)
			t.ok(cw > 0.88 and cw <= (if v.w < v.h then 0.94 else 0.9), v.name .. " width " .. cw)
			-- (and, 22 Dec, all the height there is: a third of an upright phone was left empty under the panel)
			t.ok(ch > 0.70 and ch <= (if v.w < v.h then 0.95 else 0.82), v.name .. " height " .. ch)
			t.ok(s.y * info.scale >= 58, v.name .. ": starts under the Roblox top bar row")
		else
			t.eq(s.anchor, "centre", v.name)
			local c = T.coverage[info.form]
			t.ok(cw > c.w - 0.01 and cw <= c.w, v.name .. " width " .. cw)
			t.ok(ch > c.h - 0.01 and ch <= c.h, v.name .. " height " .. ch)
			t.near(s.y + s.h / 2, info.viewH / 2, 3, v.name .. " centred")
		end
		t.near(s.x + s.w / 2, info.viewW / 2, 3, v.name .. " centred across")
		t.ok(s.x >= 0 and s.y >= 0 and s.x + s.w <= info.viewW and s.y + s.h <= info.viewH - info.margin.bottom + 0.5, v.name .. " on screen")
	end
	local dw, dh = T.panelSize("desktop", 1920, 1080)
	t.ok(dw / 1920 >= 0.65 and dw / 1920 <= 0.75 and dh / 1080 >= 0.65 and dh / 1080 <= 0.75)
end)

t.test("the close button is inside the header, big enough to tap, and never off the window", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		for _, tabs in { false, true } do
			local b = K.bands(s, tabs, false)
			t.ok(b.closeX >= 0 and b.closeX + s.close <= s.w, v.name .. ": close inside the window across")
			t.ok(b.closeY >= 0 and b.closeY + s.close <= s.header, v.name .. ": close inside the header")
			t.ok(s.close * info.scale >= T.touch.min - 0.5, v.name .. ": close is a full touch target")
			t.ok(b.titleX + b.titleW <= b.closeX, v.name .. ": the title stops before the close button")
			t.ok(b.iconX >= 0 and b.iconY + s.icon <= s.header + 4, v.name .. ": icon in the header")
		end
	end
end)

t.test("bands: header, tabs and content stack without overlap and fill the window", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local plain, tabbed = K.bands(s, false, false), K.bands(s, true, false)
		t.ok(plain.contentY >= s.header + 4, v.name)
		t.eq(plain.tabsH, 0)
		t.ok(tabbed.tabsY >= s.header + 4 and tabbed.contentY >= tabbed.tabsY + tabbed.tabsH, v.name .. ": content under the tabs")
		t.ok(tabbed.contentH < plain.contentH)
		for _, b in { plain, tabbed } do
			t.near(b.contentY + b.contentH, s.h - s.padding, 0.5, v.name .. ": content reaches the bottom padding")
			t.near(b.contentX + b.contentW, s.w - s.padding, 0.5, v.name)
			t.ok(b.contentH >= 120, v.name .. ": room for a first decision without scrolling (" .. b.contentH .. ")")
		end
		-- the phone rail: tabs down the left, content beside them at full height
		local rail = K.bands(s, true, true)
		if info.form == "phone" then
			t.ok(rail.tabsW == s.rail and rail.contentX >= rail.tabsX + rail.tabsW, v.name .. ": rail beside the content")
			t.eq(rail.contentY, plain.contentY, v.name .. ": the rail costs no height")
			t.ok(s.rail * info.scale >= T.touch.min, v.name .. ": rail tiles are touch targets")
		else
			t.eq(rail.contentX, tabbed.contentX, v.name .. ": no rail off phones")
		end
	end
end)

t.test("tabs sit at their natural width, left-aligned, and shrink only when they must", function()
	local cells = K.tabRow({ 80, 40, 40 }, 600, 8, 12, 30)
	t.eq(cells[1].x, 0)
	t.eq(cells[1].w, 80 + 24 + 30)
	t.eq(cells[2].x, cells[1].w + 8)
	t.ok(cells[3].x + cells[3].w < 600, "the right end of the row is free for context chips")
	local tight = K.tabRow({ 200, 200, 200 }, 300, 8, 12, 30)
	t.ok(tight[3].x + tight[3].w <= 300, "narrowed to fit")
	t.ok(tight[1].w < 200 + 24 + 30)
	t.eq(#K.tabRow({}, 300, 8, 12, 0), 0)
end)

------------------------------------------------------------------------ assets
t.test("Assets has one ui7 entry per manifest icon, plus the three tiles", function()
	local manifest = serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json"))
	local n = 0
	for key in manifest.icons do
		n += 1
		local e = Assets.ui7[key]
		t.ok(e ~= nil and e.colour == true, "ui7 entry for " .. key)
	end
	t.eq(#Assets.UI7_KEYS, n)
	for key, file in Assets.UI7_TILES do
		t.ok(Assets.ui7[key] ~= nil, key)
		t.ok(fs.isFile("assets/ui7/tiles/" .. file .. ".png"), file)
	end
end)

t.test("ui7 art wins over an old glyph once its id is set; until then the glyph is the fallback", function()
	local before = Assets.get("lock") :: any
	t.ok(before ~= nil and before.colour ~= true, "the atlas glyph while the ui7 id is empty")
	Assets.setUi7("lock", "rbxassetid://123")
	local after = Assets.get("lock") :: any
	t.eq(after.id, "rbxassetid://123"); t.eq(after.colour, true)
	Assets.setUi7("lock", "")
	t.ok((Assets.get("lock") :: any).colour ~= true)
	-- a ui7-only key with no id yet still returns its entry (the kit draws a shape)
	local node = Assets.get("node_bigsplat") :: any
	t.ok(node ~= nil and node.id == "" and node.colour == true)
	t.ok(not Assets.has("node_bigsplat"))
end)

------------------------------------------------------------------------ panels (Pets, Quests, Daily)
local PetsModel = require("../src/Client/UI/PetsUi/PetsModel")
local QuestModel = require("../src/Client/UI/QuestModel")
local PanelModels = require("../src/Client/UI/PanelModels")

local function inside(r: any, w: number, h: number): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.5 and r.y + r.h <= h + 0.5
end
local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
-- the body each device gives a tabbed panel (design px), and its touch target
local function bodyFor(v: any): (number, number, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
	local b = K.bands(s, true, false)
	return b.contentW, b.contentH, info
end

-- what the shell gives the Pets tab: the body, and the side column when the screen is wide enough for one
local function petsFor(v: any): (number, number, number, number, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
	local full = K.bands(s, true, false, 0)
	local b = K.bands(s, true, false, PetsModel.sideWidth(full.contentW, info.form))
	return b.contentW, b.contentH, if b.side then b.side.w else 0, if b.side then b.side.h else 0, info
end

t.test("the shell's side column runs beside the tabs and the content, never over them", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(s, true, false, 260)
		local side = b.side :: any
		t.ok(side ~= nil, v.name)
		t.ok(side.x >= b.contentX + b.contentW and side.x >= b.tabsX + b.tabsW, v.name .. ": right of the tabs and the content")
		t.eq(side.y, b.tabsY, v.name .. ": it starts level with the tab row")
		t.near(side.y + side.h, b.contentY + b.contentH, 0.5, v.name .. ": and ends with the content")
		t.ok(side.x + side.w <= s.w - s.padding + 0.5, v.name .. ": inside the window")
		t.ok(side.w <= (s.w - s.padding * 2) * 0.5 + 0.5, v.name .. ": never more than half the body")
		t.eq(K.bands(s, true, false, 0).side, nil)
	end
end)

t.test("Pets body: the grid well (and the Team well on big screens) fit, with the detail card in its own column", function()
	for _, v in DEVICES do
		local w, h, sideW, sideH, info = petsFor(v)
		local lay = PetsModel.panelLayout(w, h, info.form, 8, sideW > 0)
		t.ok(inside(lay.grid, w, h), v.name .. ": grid inside the body")
		if sideW > 0 then
			t.ok(not lay.stacked, v.name)
			t.ok(sideH > h, v.name .. ": the detail column is taller than the body (it has the tab row's height too)")
		else
			t.ok(lay.stacked and inside(lay.detail, w, h) and not overlap(lay.detail, lay.grid), v.name .. ": stacked, apart")
			t.ok(v.w < v.h, v.name .. ": only portrait phones stack")
		end
		if lay.team then
			t.ok(inside(lay.team, w, h) and not overlap(lay.team, lay.grid), v.name .. ": team well apart")
			if info.form == "phone" then
				t.eq(lay.team.h, PetsModel.TEAM_COMPACT_H, v.name .. ": a phone gets the compact Team strip")
				t.ok(lay.grid.h >= lay.cellH, v.name .. ": and still a full row of pets under it (" .. lay.grid.h .. " for " .. lay.cellH .. ")")
			end
		end
		t.ok(lay.cols >= 3 and lay.cols <= 7, v.name .. " columns " .. lay.cols)
		t.ok(lay.cols * lay.cellW + (lay.cols - 1) * lay.cellGap <= lay.grid.w - lay.wellPad * 2, v.name .. ": the cells fit the well")
		t.ok(lay.cellW * info.scale >= 48, v.name .. ": a pet block is a touch target (" .. lay.cellW * info.scale .. " px)")
		t.ok(lay.grid.h >= lay.cellH, v.name .. ": at least one full row shows")
	end
	t.ok(PetsModel.panelLayout(900, 620, "desktop", 12, true).team ~= nil, "PC has the Team well")
	t.eq(PetsModel.sideWidth(324, "phone"), 0)
	t.ok(PetsModel.sideWidth(732, "phone") >= 236)
end)

t.test("Pets detail card: everything placed, nothing overlapping, Equip largest and Release smallest", function()
	for _, v in DEVICES do
		local w, h, sideW, sideH, info = petsFor(v)
		local lay = PetsModel.panelLayout(w, h, info.form, 8, sideW > 0)
		local dw, dh = if sideW > 0 then sideW else lay.detail.w, if sideW > 0 then sideH else lay.detail.h
		local cardH = dh - PetsModel.EDGE
		local D = PetsModel.detailLayout(dw, cardH, info.minTouch, 6)
		local parts: { [string]: any } = { art = D.art, name = D.name, level = D.level, xp = D.xp, equip = D.equip, levelUp = D.levelUp, release = D.release }
		for i, r in D.stats do
			parts["stat" .. i] = r
		end
		local names = {}
		for name, r in parts do
			t.ok(inside(r, dw, cardH), v.name .. ": " .. name .. " inside the card")
			table.insert(names, name)
		end
		for i = 1, #names do
			for j = i + 1, #names do
				local a, b = names[i], names[j]
				-- the rarity tag sits on the art by design; everything else must be clear of everything else
				t.ok(not overlap(parts[a], parts[b]), v.name .. ": " .. a .. " over " .. b)
			end
		end
		-- the block edge under each button stays inside the card too
		t.ok(D.equip.y + D.equip.h + 6 <= D.levelUp.y, v.name .. ": Equip and its edge clear the second row")
		t.ok(D.levelUp.y + D.levelUp.h + 6 <= cardH, v.name .. ": the second row and its edge fit")
		for _, b in { D.equip, D.levelUp, D.release } do
			t.ok(b.h * info.scale >= 39.5, v.name .. ": a button is tall enough to tap")
		end
		t.ok(D.release.w * info.scale >= 47.5, v.name .. ": Release is still a touch target")
		t.ok(D.art.w >= 44 and D.art.h >= 44, v.name .. ": the creature is still shown (" .. D.art.h .. ")")
		local area = function(r: any): number
			return r.w * r.h
		end
		t.ok(area(D.equip) > area(D.levelUp) and area(D.levelUp) > area(D.release), v.name .. ": Equip > Level up > Release")
	end
	local tall = PetsModel.detailLayout(400, 620, 48, 6)
	t.ok(tall.tall and tall.statRows and #tall.stats == 3, "PC: the art block on top and three stat rows")
	local compact = PetsModel.detailLayout(250, 270, 64, 6)
	t.ok(not compact.tall, "phone: the compact card")
end)

t.test("Quest card: tile, title, bar and reward chip never collide; Claim takes the bar's place", function()
	for _, v in DEVICES do
		local w, _, info = bodyFor(v)
		local r = QuestModel.cardRects(w - 8, info.form, info.minTouch)
		for name, rect in { tile = r.tile, title = r.title, bar = r.bar, reward = r.reward } :: any do
			t.ok(inside(rect, w - 8, r.h), v.name .. ": " .. name .. " inside the card")
		end
		t.ok(not overlap(r.tile, r.title) and not overlap(r.tile, r.bar), v.name)
		t.ok(not overlap(r.reward, r.title) and not overlap(r.reward, r.bar), v.name .. ": the reward chip is clear")
		t.ok(not overlap(r.title, r.bar), v.name)
		-- polish pass 8: the Claim button takes the reward chip's place (the reward rides inside it), not the bar's
		t.ok(r.claim.h * info.scale >= 35.5, v.name .. ": the Claim button that replaces the reward is tappable")
		t.ok(not overlap(r.claim, r.title) and not overlap(r.claim, r.bar) and not overlap(r.claim, r.tile), v.name .. ": Claim is clear")
		t.ok(r.h <= 140, v.name .. ": three quests fit a screen (" .. r.h .. ")")
	end
end)

t.test("Quests tabs: Today always; Rush and Weekly locked until their features open", function()
	local tabs = QuestModel.tabs(function(feature: string): boolean
		return feature == "WeeklyQuests"
	end)
	t.eq(#tabs, 3)
	t.eq(tabs[1].id, "today"); t.eq(tabs[1].locked, false)
	t.eq(tabs[2].feature, "RushQuests"); t.eq(tabs[2].locked, false)
	t.eq(tabs[3].feature, "WeeklyQuests"); t.eq(tabs[3].locked, true)
end)

t.test("Daily: seven tiles in one row, no scrolling, on every device", function()
	for _, v in DEVICES do
		local w, h, info = bodyFor(v)
		local room = h - 80
		local tiles, rowH = PanelModels.dailyRow(w, room, PanelModels.DAILY7_GAP)
		t.eq(#tiles, 7, v.name)
		for i, tile in tiles do
			t.eq(tile.day, i)
			t.eq(tile.y, 0, v.name .. ": one row")
			t.ok(tile.x >= 0 and tile.x + tile.w <= w + 0.5, v.name .. ": day " .. i .. " on the panel")
			if i > 1 then
				t.ok(tile.x >= tiles[i - 1].x + tiles[i - 1].w + PanelModels.DAILY7_GAP - 0.5, v.name .. ": tiles apart")
			end
			t.ok(tile.h <= math.max(72, tile.w * 1.4) + 0.5, v.name .. ": not a sliver")
		end
		t.ok(rowH >= 72, v.name)
		if info.form ~= "phone" or v.w > v.h then
			t.ok(tiles[1].w * info.scale >= 48, v.name .. ": a tile is a touch target")
		end
	end
end)

------------------------------------------------------------------------ ui7/kit2
t.test("Pets tab chips: Sort always has a place, and nothing is drawn wider than the room there is", function()
	for _, form in { "phone", "tablet", "desktop" } do
		for _, room in { 0, 60, 76, 100, 148, 160, 228, 240, 600 } do
			local chips, sortInGrid = PetsModel.tabChips(room, form, 8)
			local used, hasSort = 0, false
			for i, c in chips do
				used += c.w + (if i > 1 then 8 else 0)
				hasSort = hasSort or c.id == "sort"
			end
			t.ok(used <= room, form .. " " .. room .. ": chips fit (" .. used .. ")")
			t.eq(sortInGrid, not hasSort, form .. " " .. room .. ": Sort is in the row or floats on the grid")
			if hasSort then
				t.eq(chips[1].id, "sort", form .. ": Sort is the first chip in the row")
			end
		end
	end
	local phone = PetsModel.tabChips(240, "phone", 8)
	t.eq(#phone, 3); t.ok(phone[1].compact, "phones get the compact Sort chip")
	local tight = PetsModel.tabChips(130, "phone", 8)
	t.eq(tight[1].id, "sort"); t.eq(#tight, 1, "130 px: Sort alone (76), the team chip would not fit beside it")
	local pc = PetsModel.tabChips(400, "desktop", 8)
	t.eq(pc[1].w, 132); t.eq(pc[2].id, "count")
end)

t.test("Release confirm: covers the three buttons only, Keep larger than Release, both tappable", function()
	for _, v in DEVICES do
		local w, h, sideW, sideH, info = petsFor(v)
		local lay = PetsModel.panelLayout(w, h, info.form, 8, sideW > 0)
		local dw, dh = if sideW > 0 then sideW else lay.detail.w, if sideW > 0 then sideH else lay.detail.h
		local cardH = dh - PetsModel.EDGE
		local D = PetsModel.detailLayout(dw, cardH, info.minTouch, 6)
		local C = PetsModel.releaseConfirm(D, info.minTouch, 6)
		t.ok(inside(C.box, dw, cardH + 0.5), v.name .. ": the confirm stays on the card")
		for _, b in { D.equip, D.levelUp, D.release } do
			t.ok(b.x >= C.box.x and b.y >= C.box.y and b.x + b.w <= C.box.x + C.box.w and b.y + b.h <= C.box.y + C.box.h, v.name .. ": every action is covered")
		end
		t.ok(C.box.y > D.xp.y + D.xp.h - 0.5 or not D.tall, v.name .. ": the pet and its bar stay visible")
		for name, r in { text = C.text, keep = C.keep, release = C.release } :: any do
			t.ok(inside(r, C.box.w, C.box.h), v.name .. ": " .. name .. " inside the confirm")
		end
		t.ok(not overlap(C.keep, C.release) and not overlap(C.text, C.keep) and not overlap(C.text, C.release), v.name)
		t.ok(C.keep.w > C.release.w, v.name .. ": Keep is the larger button")
		t.ok(C.keep.h * info.scale >= 39.5 and C.release.w * info.scale >= 47.5, v.name .. ": both are tappable")
		t.ok(C.text.h >= 16, v.name .. ": room for the question (" .. C.text.h .. ")")
	end
end)

t.test("no old dark fills are left in the fuse ceremony or the Index panel", function()
	for _, path in { "src/Client/UI/PetsUi/FuseCeremony.luau", "src/Client/UI/Panels/Index.luau", "src/Client/UI/PetsUi/DetailCard.luau" } do
		local src = fs.readFile(path)
		for _, old in { "C%.sunk", "C%.sunkDeep", "C%.panelLight", "C%.cardTop", "C%.panel%f[%W]", "C%.scrim", "Theme%.darken", "Theme%.grad%." } do
			t.ok(string.find(src, old) == nil, path .. " still uses " .. old)
		end
	end
	local ceremony = fs.readFile("src/Client/UI/PetsUi/FuseCeremony.luau")
	t.ok(string.find(ceremony, "require%(script%.Parent%.Parent%.Theme%)") == nil, "the ceremony reads Theme7 only")
	t.ok(string.find(ceremony, "0x%x%x%x%x%x%x") == nil, "no hex literal in the ceremony")
end)

------------------------------------------------------------------------ QA fix round (qa/ui7_report.md)
local FuseModel = require("../src/Client/UI/PetsUi/FuseModel")
local Icons7 = require("../src/Shared/Ui/Icons7")

local FIX_SCREENS = { { 844, 390, true }, { 667, 375, true }, { 932, 430, true }, { 1024, 768, true }, { 1280, 720, false }, { 1920, 1080, false } }

t.test("fix: the panel block never runs off the bottom (edge, outline and shadow are reserved)", function()
	for _, s in FIX_SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		t.ok(shell.y + shell.h + K.shellUnder(info.form) <= info.viewH + 0.01, s[1] .. "x" .. s[2] .. " bottom " .. (shell.y + shell.h + K.shellUnder(info.form)))
		t.ok(shell.y >= info.margin.top - K.PHONE_LIFT - 0.01, "top inside the margin (a phone may lift 4 px)")
	end
end)

t.test("fix: a popup shell is a compact centred card, smaller than the panel", function()
	for _, s in FIX_SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local full = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local pop = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, true)
		t.ok(pop.w < full.w, s[1] .. " popup narrower: " .. pop.w .. " < " .. full.w)
		t.ok(pop.h <= full.h, "popup no taller")
		t.ok(pop.y + pop.h + K.shellUnder(info.form) <= info.viewH + 0.01, "popup on screen")
		t.ok(math.abs((pop.x + pop.w / 2) - info.viewW / 2) <= 1, "popup centred")
		-- welcome back fits its body with no scroll: what the budget uses is never more than the body
		local body = K.bands(pop, false, false, 0).contentH
		local btn = T.pick(T.component.button.height.large, info.form) + 4 + T.edge.button
		local chip = T.pick(T.component.chip.height, info.form) + 4
		local sceneH, _, used = PanelModels.offlineBudget(body, T.type("bodyL", info.form) + 8, T.type("hero", info.form) + 12, chip, btn)
		t.ok(used <= body, s[1] .. "x" .. s[2] .. " welcome back fits: " .. used .. " <= " .. body)
		t.ok(sceneH == 0 or sceneH >= 56, "the scene is whole or absent")
	end
end)

t.test("fix: welcome back drops the scene first, then the line, and keeps the amount and Collect", function()
	local scene, line, used = PanelModels.offlineBudget(400, 30, 60, 36, 70)
	t.ok(scene >= 56 and line, "roomy: everything")
	t.ok(used <= 400)
	scene, line = PanelModels.offlineBudget(250, 30, 60, 36, 70)
	t.eq(scene, 0, "tight: no scene")
	t.eq(line, true, "tight: the line stays")
	scene, line = PanelModels.offlineBudget(210, 30, 60, 36, 70)
	t.eq(scene, 0)
	t.eq(line, false, "very tight: the line goes too")
end)

t.test("fix: the Pets grid fills its well and PC 720p has the Team well", function()
	for _, s in FIX_SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local sideW = PetsModel.sideWidth(shell.w - shell.padding * 2, info.form)
		local b = K.bands(shell, true, false, sideW)
		local lay = PetsModel.panelLayout(b.contentW, b.contentH, info.form, shell.gap, sideW > 0)
		local usable = lay.grid.w - lay.wellPad * 2 - PetsModel.GRID_SCROLL_PAD
		local row = lay.cols * lay.cellW + (lay.cols - 1) * lay.cellGap
		t.ok(row <= usable, s[1] .. " the row fits, so no column wraps: " .. row .. " <= " .. usable)
		t.ok(usable - row < lay.cols, "and it fills the well: " .. (usable - row) .. " px spare")
		if info.form ~= "phone" and sideW > 0 then
			t.ok(lay.team ~= nil, s[1] .. "x" .. s[2] .. " has the Team well (body " .. b.contentH .. ")")
			t.ok(lay.grid.h >= lay.cellH, "and still at least one full row of pets")
		end
	end
end)

t.test("fix: quest Claim and bar stop clear of the reward chip, which is wide enough", function()
	for _, s in FIX_SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local r = QuestModel.cardRects(K.bands(shell, true, false, 0).contentW - 8, info.form, info.minTouch)
		t.ok(r.bar.x + r.bar.w + QuestModel.REWARD_GAP <= r.reward.x + 0.01, s[1] .. " gap before the chip")
		t.ok(r.title.x + r.title.w <= r.reward.x, "title clear of the chip")
		t.ok(r.reward.w >= 112, "chip width " .. r.reward.w)
	end
end)

t.test("fix: quest kind icons and the warn toast are ui7 art", function()
	local function isUi7(key: string): boolean
		return (Assets.ui7 :: any)[key] ~= nil or (Icons7.ids :: any)[key] ~= nil
	end
	for kind, key in QuestModel.kindIcons do
		t.ok(isUi7(key), "quest kind " .. kind .. " -> " .. key)
	end
	for _, kind in { "Coins", "LuckBoost", "PetXp", "Egg", "Chest", "Other" } do
		t.ok(isUi7(PanelModels.rewardIcon(kind)), "reward icon for " .. kind)
	end
	local toasts = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(toasts, 'warn = "warning"', 1, true) ~= nil and isUi7("warning"), "the warn toast uses the ui7 warning")
	t.ok(string.find(toasts, 'info = "info"', 1, true) ~= nil and isUi7("info"), "the info toast uses the ui7 info badge")
end)

t.test("fix: Index shows two full rows of creatures on a PC, and rewards are a row of chips", function()
	for _, s in { { 1280, 720 }, { 1920, 1080 } } do
		local info = L.compute(s[1], s[2], false, nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(shell, true, false, 0)
		local cell = PanelModels.indexCell(info.form)
		t.ok(4 + cell.h * 2 + cell.pad <= b.contentH, s[1] .. ": two rows (" .. (cell.h * 2 + cell.pad) .. ") in a body of " .. b.contentH)
	end
	-- polish pass 8 (Index item 2): the collection header leads now; it is one 64 px band, so two full rows still fit
	for _, s in { { 1280, 720 }, { 1920, 1080 } } do
		local info = L.compute(s[1], s[2], false, nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(shell, true, false, 0)
		local cell = PanelModels.indexCell(info.form)
		local head = IndexLook.header(b.contentW, info.form, true)
		-- the real stack, on drawn edges: the list's top padding, the header card in its slot, the 12 px list gap
		local card = K.bleed("card")
		local used = 4 + K.slot(head.h, card).h + K.space("card") + cell.h * 2 + cell.pad
		t.ok(used <= b.contentH, s[1] .. ": header and two rows (" .. used .. ") in " .. b.contentH)
	end
	local index = fs.readFile("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(index, "AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 }, content)", 1, true) ~= nil, "the grid follows the header")
	for _, w in { 300, 480, 560, 900 } do
		for n = 1, 4 do
			local rects, h = PanelModels.rewardChips(w, n, "phone")
			t.eq(#rects, n)
			for i, r in rects do
				t.ok(r.x >= 0 and r.x + r.w <= w and r.y + r.h <= h, "chip " .. i .. " inside at " .. w)
				t.ok(r.w >= 120, "chip wide enough for a label and a bar: " .. r.w)
				for j = i + 1, n do
					local o = rects[j]
					t.ok(r.x + r.w <= o.x or o.x + o.w <= r.x or r.y + r.h <= o.y or o.y + o.h <= r.y, "chips apart")
				end
			end
		end
	end
end)

t.test("fix: the Fuse tab puts an action above the picker; on phones above the pet card too", function()
	local phone, pc = FuseModel.rowOrder("phone"), FuseModel.rowOrder("desktop")
	t.ok(phone.firstAction < phone.head and phone.head < phone.picker)
	t.ok(pc.head < pc.firstAction and pc.firstAction < pc.picker)
	for _, o in { phone, pc } do
		t.ok(o.restActions + 2 > o.firstAction and o.restActions + 2 > o.head and o.restActions + 9 < o.pickTitle, "other actions between")
	end
end)

t.test("fix: source rules the QA round set", function()
	local present = fs.readFile("src/Client/UI/Present.luau")
	t.ok(string.find(present, 'Cursor.hold("centre")', 1, true) ~= nil and string.find(present, 'Cursor.release("centre")', 1, true) ~= nil, "Present frees the cursor for a centre item")
	local locks = fs.readFile("src/Client/UI/Locks.luau")
	t.ok(string.find(locks, 'Ui.setVariant(button, "grey")', 1, true) ~= nil, "a locked face goes grey")
	t.ok(string.find(locks, "icon.AnchorPoint = Vector2.new(1, 0)", 1, true) ~= nil, "the padlock is on the corner")
	t.ok(string.find(locks, "fromScale(0.5, if withLabel", 1, true) == nil, "and never centred over the label")
	local toasts = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(toasts, "local modal = panelOpen or Cursor.isFree()", 1, true) ~= nil, "toasts hold while anything modal is up")
	local director = fs.readFile("src/Client/Onboarding/Director.luau")
	t.ok(string.find(director, "cinematicPlaying() or Present.isBusy()", 1, true) ~= nil, "the coach hides during centre moments")
	local quests = fs.readFile("src/Client/UI/Panels/Quests.luau")
	t.ok(string.find(quests, 'not api.tabsRight:FindFirstChild("Claimed")', 1, true) == nil, "the claimed chip is rebuilt each render")
	t.ok(string.find(quests, "locked = tab.locked == true", 1, true) ~= nil, "locked quest tabs are marked locked (grey, corner padlock)")
	local kit = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(kit, 'Ui.setVariant(t.face, if locked then "grey"', 1, true) ~= nil, "a locked tab is grey")
	local offline = fs.readFile("src/Client/UI/Panels/Offline.luau")
	t.ok(string.find(offline, "popup = true", 1, true) ~= nil and string.find(offline, "noScroll = true", 1, true) ~= nil, "welcome back is a compact card with no scroll")
end)

------------------------------------------------------------------------ QA round 2 (qa/ui7_report2.md)
local Throttle = require("../src/Client/UI/NoticeThrottle")
local Copy = require("../src/Client/UI/Copy")
local RC = require("../src/Client/Retention/RetentionCopy")

t.test("fix2: Goals is a Panels module, not its own gui (N1)", function()
	local goals = fs.readFile("src/Client/Retention/GoalsPanel.luau")
	t.ok(string.find(goals, 'Instance.new("ScreenGui")', 1, true) == nil, "no ScreenGui of its own")
	t.ok(string.find(goals, 'panels.register("goals"', 1, true) ~= nil, "registered with the panel host")
	local host = fs.readFile("src/Client/UI/Panels/init.luau")
	t.ok(string.find(host, "function Panels.register(", 1, true) ~= nil)
	for track, key in { tames = "tame", species = "index", shinies = "shiny", stars = "star", WeekFuse = "fuse", Chest = "chest" } do
		t.ok(string.find(goals, track .. ' = "' .. key .. '"', 1, true) ~= nil and (Icons7.ids :: any)[key] ~= nil, "row icon " .. track)
	end
end)

t.test("fix2: plurals read right at 1 and at many (N19, N21)", function()
	t.eq(Copy.render(RC.streak.line, { n = 1 }), "Streak 1 day")
	t.eq(Copy.render(RC.streak.line, { n = 3 }), "Streak 3 days")
	t.eq(Copy.render(RC.milestones.shinies, { n = 1 }), "Own 1 Shiny pet")
	t.eq(Copy.render(RC.milestones.shinies, { n = 5 }), "Own 5 Shiny pets")
	t.eq(Copy.render(RC.weekly.WeekFuse, { n = 1 }), "Fuse pets 1 time")
	t.eq(Copy.render(RC.milestones.tames, { n = 10 }), "Tame 10 creatures")
end)

t.test("fix2: scroll bars, padlocks and the pen-full throttle (N24, N20, N18)", function()
	t.eq(K.needsScrollBar(227.4, 225.6), false, "layout rounding is not a scroll (the Welcome back case)")
	t.eq(K.needsScrollBar(225.6, 225.6), false)
	t.eq(K.needsScrollBar(400, 225.6), true)
	t.eq(K.needsScrollBar(10, 0), false, "an unmeasured frame shows no bar")
	for _, scale in { 1, 0.79, 0.55 } do
		for _, side in { 44, 52, 64, 96 } do
			local px = K.padlock(side, scale) * scale
			t.ok(px >= 23.5 and px <= 28.5 or K.padlock(side, scale) >= math.floor(side * 0.6) - 1, "padlock " .. px .. " px on a " .. side .. " tile at " .. scale)
			t.ok(K.padlock(side, scale) <= side * 0.6 + 0.01, "never over 60 percent of the tile")
		end
	end
	t.eq(Throttle.PEN_FULL_SECONDS, 180)
	local s = Throttle.new()
	t.ok(Throttle.allow(s, "repeat:DailyGiftReady", "Your daily gift is ready", 10, Throttle.REPEAT_SECONDS))
	t.ok(not Throttle.allow(s, "repeat:DailyGiftReady", "Your daily gift is ready", 14, Throttle.REPEAT_SECONDS), "back to back: dropped")
	t.ok(Throttle.allow(s, "repeat:DailyGiftReady", "Your daily gift is ready", 40, Throttle.REPEAT_SECONDS))
	t.ok(#(Copy.toast("DailyGiftClaimed") :: any).text <= 24, "the daily toast is short now")
	t.ok(string.find(fs.readFile("src/Client/Retention/RetentionCopy.luau"), 'firstEarn = "Your pen earns for {hours}h while away"', 1, true) ~= nil, "and the pen one")
end)

t.test("fix2: a locked quest tab fills the body (N22)", function()
	for _, s in FIX_SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(shell, true, false, 0)
		local r = QuestModel.lockedRects(b.contentW - 8, b.contentH)
		t.ok(r.h >= b.contentH * 0.75 or r.h == 150, s[1] .. ": the card takes the body (" .. r.h .. " of " .. b.contentH .. ")")
		t.ok(r.tile.w >= 56 and r.tile.y >= 0 and r.text.y + r.text.h <= r.h, s[1] .. ": tile, name and requirement inside")
		t.ok(r.tile.y + r.tile.h <= r.title.y and r.title.y + r.title.h <= r.text.y, "stacked, apart")
	end
	local quests = fs.readFile("src/Client/UI/Panels/Quests.luau")
	t.ok(string.find(quests, 'if tab.id == "rush" then "rush" else "weekly")', 1, true) ~= nil, "the tab's own icon")
end)

t.test("fix2: Daily streak card and colour roles (N19, N14)", function()
	local tiers = { { days = 3 }, { days = 7 } }
	local cur, nxt, ratio = PanelModels.dailyStreak(1, tiers)
	t.eq(cur, nil)
	t.eq(nxt.days, 3)
	t.near(ratio, 1 / 3, 0.001)
	cur, nxt, ratio = PanelModels.dailyStreak(5, tiers)
	t.eq(cur.days, 3)
	t.eq(nxt.days, 7)
	t.near(ratio, 0.5, 0.001)
	local _, top, full = PanelModels.dailyStreak(9, tiers)
	t.eq(top, nil)
	t.eq(full, 1)
	t.eq(PanelModels.dailyStreakCardH(340, 150, 62, 12), 76)
	t.eq(PanelModels.dailyStreakCardH(300, 150, 62, 12), 64, "never under 64")
	t.eq(PanelModels.dailyStreakCardH(520, 180, 62, 12), 120)
	t.ok(T.feature.settings ~= "grey", "grey is for locked, never a header")
	local map = fs.readFile("src/Client/UI/Panels/Map.luau")
	-- polish pass 8 (Map 4) replaced the half-width blue Home slab: Home is a quiet paper action in the header and the
	-- card's one action is the panel's only green button
	t.ok(string.find(map, 'variant = "quiet", text = Copy.buttons.home', 1, true) ~= nil, "Home is a quiet header action")
	t.eq(string.find(map, 'variant = "blue"', 1, true), nil, "no blue Home slab")
	t.ok(string.find(map, 'variant = "primary", text = "", icon = "arrow_right", form = form, Size = btnSize, Position = btnPos, ZIndex = 6, audio = api.audio, Name = "Travel"', 1, true) ~= nil, "Travel is the primary (pass 11: an arrow, no words)")
end)

------------------------------------------------------------------------ QA round 3 (qa/ui7_report3.md)
t.test("fix3: scroll bars need a real overflow, and every scroller follows the rule (m3)", function()
	t.eq(K.needsScrollBar(349, 340), false, "9 px over (Skills on PC): no bar")
	t.eq(K.needsScrollBar(356, 340), false)
	t.eq(K.needsScrollBar(357, 340), true)
	local kit = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(kit, "function Ui.watchScrollers(", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Client/UI/Panels/init.luau"), "Ui.watchScrollers(", 1, true) ~= nil, "the host watches the whole PlayerGui")
end)

t.test("fix3: the Index grid starts at the left edge and fills the row (m7)", function()
	for _, w in { 420, 560, 700, 880, 1100 } do
		for _, form in { "phone", "desktop" } do
			local g = PanelModels.indexGrid(w, form)
			local row = g.cols * g.cellW + (g.cols - 1) * g.pad
			t.ok(row <= w and w - row < g.cols, form .. " " .. w .. ": " .. row .. " of " .. w)
			t.ok(g.cellW >= PanelModels.indexCell(form).w, "cells only ever widen")
		end
	end
	local index = fs.readFile("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(index, "HorizontalAlignment = Enum.HorizontalAlignment.Left", 1, true) ~= nil)
	-- polish pass 8: the header leads on every tab (Rares too) and carries the next milestone, so rewards follow
	t.ok(string.find(index, "setCard(content, api, g, 1)", 1, true) ~= nil, "the header leads on every tab")
	local sil = fs.readFile("src/Client/UI/Silhouette.luau")
	t.ok(string.find(sil, "0.15", 1, true) == nil or string.find(sil, "p.transparency or 0.15", 1, true) == nil, "silhouettes are opaque")
	t.ok(string.find(sil, "Color3.new(0, 0, 0)", 1, true) ~= nil, "and one flat colour")
end)

------------------------------------------------------------------------ polish pass 8 (docs/ui_polish8.md)
local LockModel = require("../src/Client/UI/LockModel")
local Curves = require("../src/Client/UI/MotionCurves")

t.test("polish8 #1: unlocking restores the colour the button was built with", function()
	-- the bug: Locks saved "" (the face had no Variant) and restored nothing, so the HUD rail stayed grey
	t.eq(LockModel.restoreVariant({ "", nil, nil, "grey", "feature:quests" }), "feature:quests", "nothing saved: the built colour comes back")
	t.eq(LockModel.restoreVariant({ "feature:pets", nil, nil, "grey", "feature:pets" }), "feature:pets")
	t.eq(LockModel.restoreVariant({ "grey", "feature:map" }), "feature:map", "a saved grey is never restored; Ui.lockTile's record is used")
	t.eq(LockModel.restoreVariant({ "", "grey", "disabled", "locked" }), nil, "no real colour known: leave it")
	for _, v in { "grey", "disabled", "locked", "neutral" } do
		t.ok(LockModel.isLockedLook(v), v .. " is a locked look")
	end
	t.ok(not LockModel.isLockedLook("feature:skills") and not LockModel.isLockedLook("green"))
	local kit = fs.readFile("src/Client/UI/UiKit.luau")
	local a = string.find(kit, "local function buildSurface", 1, true) :: number
	local b = string.find(kit, "\nend\n", a, true) :: number
	local body = string.sub(kit, a, b)
	t.ok(string.find(body, 'face:SetAttribute("Variant", built)', 1, true) ~= nil, "buildSurface records the Variant it built")
	t.ok(string.find(body, 'face:SetAttribute("BuiltVariant", built)', 1, true) ~= nil, "and a copy nothing overwrites")
	local locks = fs.readFile("src/Client/UI/Locks.luau")
	t.ok(string.find(locks, "LockModel.restoreVariant({", 1, true) ~= nil, "Locks restores through the model")
	t.ok(string.find(locks, 'b.button:GetAttribute("BuiltVariant")', 1, true) ~= nil, "with the built colour as the last resort")
end)

t.test("polish8 #2: toast text is the plate's label colour; the flock is a toast", function()
	local plate = K.fill("plate") :: any
	t.eq(plate.label, T.colours.white, "white on the ink plate")
	t.ok(T.contrast(plate.label, T.colours.plate) >= 7, "and it passes 7:1")
	local toasts = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(toasts, 'Kit7.fill("plate")', 1, true) ~= nil)
	t.ok(string.find(toasts, "ensureContrast", 1, true) == nil, "no tone-coloured text any more")
	t.ok(string.find(fs.readFile("src/Client/UI/Banners.luau"), "flockToast(text, seconds)", 1, true) ~= nil, "the flock banner goes to the toast stack")
	t.ok(string.find(fs.readFile("src/Client/UI/UI.client.luau"), "Banners.setFlockToast(", 1, true) ~= nil)
	t.eq(K.strokeAllowed(true, "green"), false, "ink text never has a stroke")
	t.eq(K.strokeAllowed(false, "paper"), false)
	t.eq(K.strokeAllowed(false, "card"), false)
	t.eq(K.strokeAllowed(false, "plate"), false, "text on the ink plate has no stroke")
	t.eq(K.strokeAllowed(false, "green"), true, "white on a colour face does")
end)

t.test("polish8 #6 and #15: button anatomy, press depth and the progress state (A4)", function()
	for _, c in { { "large", "phone", 56, 7, 5 }, { "large", "desktop", 64, 7, 5 }, { "medium", "tablet", 52, 6, 4 }, { "small", "phone", 40, 4, 2 } } do
		local b = K.buttonSpec(c[1], c[2])
		t.eq(b.height, c[3], c[1] .. " " .. c[2] .. " height")
		t.eq(b.edge, c[4])
		t.eq(b.sink, c[5], c[1] .. ": the face drops by the edge less 2")
		t.ok(b.edge - b.sink == 2, "2 px of edge always shows")
	end
	t.eq(Curves.press.downScale, 0.96)
	t.eq(Curves.press.hoverLift, 2)
	t.eq(Curves.press.idleShine, 3.5)
	local s = K.progressState(0, 10, 200, 44)
	t.eq(s.fillW, 0, "0 percent: an empty face, not a stub")
	t.eq(s.complete, false)
	s = K.progressState(1, 100, 200, 44)
	t.eq(s.fillW, 44, "never thinner than the face is tall")
	s = K.progressState(7, 10, 200, 44)
	t.eq(s.fillW, 140)
	t.near(s.ratio, 0.7, 0.0001)
	s = K.progressState(12, 10, 200, 44)
	t.eq(s.complete, true)
	t.eq(s.fillW, 200)
	t.ok(T.type("value", "desktop") == 24 and T.type("value", "phone") == 20, "the value token (A2)")
	local kit = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(kit, "function Ui.stateButton(", 1, true) ~= nil)
	local goals = fs.readFile("src/Client/Retention/GoalsPanel.luau")
	t.ok(string.find(goals, 'state = "progress"', 1, true) ~= nil, "Goals uses the progress state")
	t.ok(string.find(goals, '"locked"', 1, true) == nil, "and has no locked Claim button")
	local daily = fs.readFile("src/Client/UI/Panels/Daily.luau")
	t.ok(string.find(daily, 'state = "waiting"', 1, true) ~= nil, "Daily's timer is the waiting state")
	t.ok(string.find(daily, '"disabled"', 1, true) == nil, "no grey slab on Daily")
end)

t.test("polish8: goals sort claimable first, then nearest to done", function()
	local rows = K.sortGoals({
		{ id = "a", have = 0, need = 1 }, { id = "b", have = 7, need = 10 }, { id = "c", have = 5, need = 5, ready = true },
		{ id = "d", have = 3, need = 3, claimed = true }, { id = "e", have = 7, need = 10 },
	})
	local order = {}
	for i, r in rows do
		order[i] = r.id
	end
	t.eq(table.concat(order, ""), "cbead")
end)

t.test("polish8 #9 and #11: Settings tiles and Daily's prize row", function()
	local rects, h = K.settingsGrid(700, 5, "desktop")
	t.eq(#rects, 5)
	t.eq(rects[1].h, 96)
	t.ok(rects[2].x >= rects[1].x + rects[1].w + 8 and rects[2].y == rects[1].y, "two across, at least 8 apart")
	-- 12 px between DRAWN tiles: each draws a 3 px outline outside its box
	t.eq(rects[3].y - (rects[1].y + rects[1].h), 12 + 3 + 3)
	t.eq(h, 3 + 3 * 96 + 2 * 18 + 3)
	t.ok(rects[2].x + rects[2].w <= 700)
	local phone = K.settingsGrid(380, 5, "phone")
	t.ok(phone[2].x == phone[1].x and phone[2].y > phone[1].y, "phones: one column")
	local settings = fs.readFile("src/Client/UI/Panels/Settings.luau")
	t.ok(string.find(settings, "settingsOff", 1, true) == nil and string.find(settings, '"grey"', 1, true) == nil, "no Off button, no grey face")
	t.ok(string.find(settings, "Ui.toggle(", 1, true) ~= nil)
	for _, w in { 420, 560, 760, 1000 } do
		local tiles, th = K.dailyPrizeRow(w, 200, 8)
		t.eq(#tiles, 7)
		t.near(tiles[7].w / tiles[1].w, 1.4, 0.12, "day 7 is about 1.4 times as wide at " .. w)
		t.ok(tiles[7].x + tiles[7].w <= w, "inside the row")
		for i = 2, 7 do
			t.eq(tiles[i].x - (tiles[i - 1].x + tiles[i - 1].w), 8, "8 px apart")
		end
		t.ok(th >= 72)
	end
end)

------------------------------------------------------------------------ QA round 4 (qa/ui7_report4.md)
local TierStyle = require("../src/Client/UI/TierStyle")
local ToastQueue = require("../src/Client/UI/ToastQueue")

t.test("qa4: every toast tone reads at 4.5:1 on the ink plate, and contrast works both ways", function()
	local plate = T.colours.plate
	local label = (K.fill("plate") :: any).label
	for tone in ToastQueue.TONES do
		-- the text of every tone is the plate's label colour
		t.ok(T.contrast(label, plate) >= 4.5, tone .. " text on the plate: " .. T.contrast(label, plate))
	end
	for tone, pair in ToastQueue.TONES do
		-- and a tone colour used ON the plate (a key word, an accent) is lifted until it reads, never darkened
		local c = TierStyle.ensureContrast(pair[1], plate, 4.5)
		t.ok(TierStyle.contrast(plate, c) >= 4.5, tone .. " on the plate: " .. TierStyle.contrast(plate, c))
		local deep = TierStyle.ensureContrast(pair[2], plate, 4.5)
		t.ok(TierStyle.contrast(plate, deep) >= 4.5, tone .. " (deep) on the plate")
	end
	-- the old direction still holds: a light fill is darkened until white text reads on it
	local fill = TierStyle.ensureContrast(0xFFE23A, 0xFFFFFF, 4.5)
	t.ok(TierStyle.contrast(0xFFFFFF, fill) >= 4.5, "white on a darkened yellow")
	t.eq(TierStyle.ensureContrast(0x1B1D42, 0xFFFFFF, 4.5), 0x1B1D42, "already fine: untouched")
end)

t.test("qa4: the toast pill hugs its text and never clips; held toasts wait out a card run", function()
	local w, fits = ToastQueue.pillWidth(90, 50, false, 600)
	t.eq(w, 220, "a short toast is the minimum pill")
	t.ok(fits)
	w, fits = ToastQueue.pillWidth(260, 50, false, 600)
	t.eq(w, 326, "icon block + text + 16")
	t.ok(w <= 600 and fits)
	w = ToastQueue.pillWidth(260, 50, true, 600)
	t.eq(w, 326 + ToastQueue.COUNT_W, "room for the count pill")
	w, fits = ToastQueue.pillWidth(700, 50, false, 420)
	t.eq(w, 420, "never wider than the room")
	t.eq(fits, false, "the text shrinks then")
	t.eq(ToastQueue.pillWidth(40, 44, false, 180), 180, "a narrow phone stack: the room wins over the minimum")
	t.eq(Throttle.settled(10, 10.3), false, "the 0.35 s gap between two cards is not settled")
	t.eq(Throttle.settled(10, 10.5), false)
	t.eq(Throttle.settled(10, 11), true)
	local toasts = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(toasts, "NoticeThrottle.settled(lastModalAt, os.clock())", 1, true) ~= nil)
	t.ok(string.find(toasts, "fitRow(views[item.id], item)", 1, true) ~= nil)
	t.ok(string.find(toasts, 'flock = "flock"', 1, true) ~= nil, "the flock toast has the flock icon")
end)

------------------------------------------------------------------------ polish 8 leftovers (ui8/kit2)
t.test("kit2: toasts sit 8 px under the coin plate and never overlap it", function()
	for _, c in { { 12, 12, 260, 60, 1280 }, { 8, 8, 220, 48, 844 }, { 300, 10, 340, 56, 700 } } do
		local coins = { x = c[1], y = c[2], w = c[3], h = c[4] }
		local r = ToastQueue.underPlate({ x = 400, y = 200, w = 420, h = 52 }, coins, c[5], 8)
		t.eq(r.y, coins.y + coins.h + 8)
		t.ok(r.x >= 8 and r.x + r.w <= c[5] - 8 + 0.5, "inside the view at " .. c[5])
		t.ok(r.y >= coins.y + coins.h, "below the plate, so no overlap")
	end
	local narrow = ToastQueue.underPlate({ x = 0, y = 0, w = 500, h = 52 }, { x = 8, y = 8, w = 200, h = 48 }, 390, 8)
	t.eq(narrow.w, 374, "never wider than the view")
end)

t.test("kit2: hover lightens 8 percent, streak pips, goal rewards without sentences", function()
	local r, g, b = Curves.lighten(0.5, 0, 1, Curves.press.hoverLighten)
	t.near(r, 0.54, 0.0001)
	t.near(g, 0.08, 0.0001)
	t.near(b, 1, 0.0001)
	local total, filled = PanelModels.streakPips(1, nil, { days = 3 })
	t.eq(total, 3)
	t.eq(filled, 1)
	total, filled = PanelModels.streakPips(5, { days = 3 }, { days = 7 })
	t.eq(total, 4)
	t.eq(filled, 2)
	total, filled = PanelModels.streakPips(20, { days = 7 }, { days = 30 })
	t.eq(total, 7, "a long stretch is scaled to 7 pips")
	t.ok(filled >= 1 and filled <= 6, "and never looks finished early")
	total = PanelModels.streakPips(40, { days = 30 }, nil)
	t.eq(total, 0, "top tier: no pips")
	local goals = fs.readFile("src/Client/Retention/GoalsPanel.luau")
	t.ok(string.find(goals, "RC.panel.reward,", 1, true) == nil and string.find(goals, "RC.panel.chestBody", 1, true) == nil, "no reward sentence with 'and'")
	t.ok(string.find(goals, 'icon = "stat_xp"', 1, true) ~= nil and (Icons7.ids :: any).stat_xp ~= nil)
end)

return t.finish()
