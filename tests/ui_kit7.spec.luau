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

return t.finish()
