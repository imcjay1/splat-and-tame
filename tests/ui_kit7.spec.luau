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
			t.ok(cw > 0.88 and cw <= 0.9, v.name .. " width " .. cw)
			t.ok(ch > 0.70 and ch <= 0.82, v.name .. " height " .. ch)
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
			t.ok(info.form ~= "phone", v.name .. ": no Team well on phones (equipped pets lead the grid instead)")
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
		t.ok(r.bar.h * info.scale >= 35.5, v.name .. ": the Claim button that replaces the bar is tappable")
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

return t.finish()
