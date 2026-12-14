--!strict
-- Paintbox shop (brief 4): rows, ribbons, art keys, the PC row and the phone carousel, against the real Products.
local t = require("./lib/t")
local fs = require("@lune/fs")
local ShopModel = require("../src/Client/UI/ShopModel")
local Products = require("../src/Shared/Config/Products") :: any
local Theme7 = require("../src/Client/UI/Theme7") :: any
local Icons7 = require("../src/Shared/Ui/Icons7") :: any

local function hasIcons7(key: string): boolean
	return Icons7.get(key) ~= ""
end

t.test("every product has a tile colour and ui7 art with an uploaded id", function()
	for _, p in Products do
		t.ok(ShopModel.TILE[p.id] ~= nil and Theme7.accent[ShopModel.TILE[p.id]] ~= nil, "tile " .. p.id)
		t.ok(Icons7.get(ShopModel.ART[p.id] or "") ~= "", "art id " .. p.id)
		t.eq(ShopModel.artKey(p.id, hasIcons7), ShopModel.ART[p.id])
		t.eq(Icons7.get("product", p.id) ~= "", true, "Icons7 product map " .. p.id)
	end
	t.ok(Icons7.get("shop_egg") ~= "" and Icons7.get("tiles", "burst") ~= "", "egg art and burst tile")
	for _, key in ShopModel.TAB_ICON do
		t.ok(Icons7.get(key) ~= "", "tab icon " .. key)
	end
	-- before ids: the old uploaded art, then the ui7 key (a shape fallback)
	t.eq(ShopModel.artKey("VIP", function(k)
		return k == "shop_VIP"
	end), "shop_VIP")
	t.eq(ShopModel.artKey("VIP", function()
		return false
	end), "shop_vip")
end)

t.test("passes and boosts rows: owned, soon, ribbons, phone copy", function()
	local rows = ShopModel.products(Products, { AutoTag = true }, "Pass", { DoubleCoins = "Long" }, { DoubleCoins = "Short" }, false, hasIcons7)
	t.eq(#rows, 5)
	local by = {}
	for _, r in rows do
		by[r.id] = r
	end
	t.eq(by.AutoTag.state, "owned"); t.eq(by.DoubleCoins.state, "buy"); t.eq(by.DoubleCoins.blurb, "Long")
	t.eq(by.DoubleCoins.ribbon, "popular"); t.eq(by.VIP.ribbon, "best"); t.eq(by.BiggerPen.ribbon, nil)
	t.eq(by.DoubleCoins.currency, "Robux"); t.eq(ShopModel.priceText(by.VIP), "399")
	local phone = ShopModel.products(Products, nil, "Pass", { DoubleCoins = "Long" }, { DoubleCoins = "Short" }, true, hasIcons7)
	t.eq(phone[1].blurb, "Short")
	local boosts = ShopModel.products(Products, { LuckyLure = true }, "Product", nil, nil, false, hasIcons7)
	t.eq(#boosts, 2)
	t.eq(boosts[1].state, "buy", "products are never owned")
	local unsold = ShopModel.products({ { id = "X", kind = "Pass", displayName = "X", priceRobux = 5, robloxId = 0 } }, nil, "Pass", nil, nil, false, hasIcons7)
	t.eq(unsold[1].state, "soon")
	-- passes order matches the mock: 2x Coins, Auto Tag, Bigger Pen, VIP, +2 Pet Slots
	local ids = {}
	for _, r in rows do
		table.insert(ids, r.id)
	end
	t.eq(table.concat(ids, ","), "DoubleCoins,AutoTag,BiggerPen,VIP,PetSlots")
end)

t.test("eggs rows from pod rows; at most two ribbons a screen", function()
	local pods = {
		{ slot = 1, eggId = "MeadowPod", name = "Meadow Pod", islandName = "Puffmeadow", price = 500, stock = 3, soldOut = false, canAfford = true, locked = false, best = true, confirm = {} },
		{ slot = 2, eggId = "CandyPod", name = "Candy Pod", islandName = "Sugar Shelf", price = 9000, stock = 0, soldOut = true, canAfford = false, locked = false, best = false, confirm = {} },
		{ slot = 3, eggId = "X", name = "X", islandName = "Glassreach", price = 1e9, stock = 2, soldOut = false, canAfford = false, locked = true, best = false, confirm = {} },
		{ slot = 4, eggId = "Y", name = "Y", islandName = "Puffmeadow", price = 1e9, stock = 2, soldOut = false, canAfford = false, locked = false, best = false, confirm = {}, valueText = "About 12/s" },
	}
	local rows = ShopModel.eggs(pods)
	t.eq(rows[1].state, "buy"); t.eq(rows[1].currency, "Coins"); t.eq(rows[1].ribbon, "best"); t.eq(rows[1].slot, 1)
	t.eq(rows[2].state, "soldOut"); t.eq(rows[3].state, "locked"); t.eq(rows[4].state, "poor"); t.eq(rows[4].blurb, "About 12/s")
	t.eq(ShopModel.priceText(rows[1], function(n)
		return "c" .. n
	end), "c500")
	local many = ShopModel.capRibbons({ { ribbon = "best" } :: any, { ribbon = "popular" } :: any, { ribbon = "best" } :: any })
	t.eq(many[3].ribbon, nil)
end)

t.test("layout: one row of five on PC and tablet, a peeking carousel on phones", function()
	-- PC panel 1344 x 774 design px: content about 1300 wide
	local pc = ShopModel.layout("desktop", 1280, 500, 5, 52)
	t.eq(pc.mode, "row")
	t.ok(pc.cardW >= 200, "PC cards are big: " .. pc.cardW)
	t.ok(ShopModel.cardX(pc, 1, 5) >= pc.pad and ShopModel.cardX(pc, 5, 5) + pc.cardW <= pc.viewW - pc.pad + 1, "five fit inside the well")
	t.ok(pc.artH / pc.cardH > 0.4 and pc.artH / pc.cardH < 0.5, "art tile about 46 percent")
	t.ok(pc.btnY + pc.btnH <= pc.cardH, "price button inside the card")
	t.ok(pc.blurbY + pc.blurbH <= pc.btnY, "blurb above the button")
	local tab = ShopModel.layout("tablet", 900, 420, 5, 48)
	t.eq(tab.mode, "row")
	-- phone panel 756 x 316: content about 720 x 230 for the well
	local ph = ShopModel.layout("phone", 720, 230, 5, 44)
	t.eq(ph.mode, "carousel")
	t.ok(ph.cardW >= ShopModel.PHONE_CARD_W, "phone card at least 158")
	t.ok(ph.canvasW > ph.viewW, "it scrolls")
	local visible = (ph.viewW - ph.pad) / (ph.cardW + ph.gap)
	t.ok(visible > 2 and visible < 3.5, "the next card peeks in: " .. visible)
	t.ok(ph.artH / ph.cardH > 0.3 and ph.artH / ph.cardH < 0.42, "phone art tile about 36 percent")
	t.ok(ph.btnH >= 44 and ph.btnY + ph.btnH <= ph.cardH)
	t.eq(ph.blurbLines, 1, "one line on phones")
	-- two boosts on a phone fit without scrolling
	t.eq(ShopModel.layout("phone", 720, 230, 2, 44).mode, "row")
end)

t.test("shop panel keeps the purchase plumbing and uses Theme7 only", function()
	local src = fs.readFile("src/Client/UI/Panels/Shop.luau")
	t.ok(string.find(src, "PromptGamePassPurchase", 1, true) ~= nil and string.find(src, "PromptProductPurchase", 1, true) ~= nil)
	t.ok(string.find(src, "PromptGamePassPurchaseFinished", 1, true) ~= nil)
	t.ok(string.find(src, "robloxId <= 0", 1, true) ~= nil, "unsold items never prompt")
	t.ok(string.find(src, "require(script.Parent.Parent.Theme)", 1, true) == nil, "no old Theme")
	t.ok(string.find(src, "0x%x%x%x%x%x%x") == nil, "no hex literals")
	local blocks = fs.readFile("src/Client/UI/Blocks7.luau")
	t.ok(string.find(blocks, "0x%x%x%x%x%x%x") == nil, "Blocks7: no hex literals")
end)

t.test("brief 4 screens read Theme7 only and keep their plumbing", function()
	for _, f in { "Panels/Shop", "Panels/Eggs", "Panels/StageEgg", "Panels/Map", "Panels/Rebirth", "Panels/Settings", "Panels/Offline", "Panels/Unlock", "Offers", "ShopShelf", "PodBuy", "Blocks7" } do
		local src = fs.readFile("src/Client/UI/" .. f .. ".luau")
		t.ok(string.find(src, "require(script.Parent.Parent.Theme)", 1, true) == nil and string.find(src, "require(script.Parent.Theme)\n", 1, true) == nil, f .. ": no old Theme")
		t.ok(string.find(src, "Theme.colours", 1, true) == nil, f .. ": no old colours")
	end
	local off = fs.readFile("src/Client/UI/Panels/Offline.luau")
	t.ok(string.find(off, "ClaimOfflineEarnings", 1, true) ~= nil and string.find(off, "noClose = true", 1, true) ~= nil, "welcome back: Collect is the way out")
	t.ok(string.find(off, "Motion.countTo", 1, true) ~= nil, "the amount ticks up")
	local reb = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(reb, "api.net.invoke(\"Rebirth\"", 1, true) ~= nil and string.find(reb, "holdProgress", 1, true) ~= nil, "rebirth hold-to-confirm kept")
	local offers = fs.readFile("src/Client/UI/Offers.luau")
	t.ok(string.find(offers, "robloxId <= 0", 1, true) ~= nil and string.find(offers, "PromptProductPurchase", 1, true) ~= nil, "offers never prompt unsold items")
	local copy = require("../src/Client/UI/Copy") :: any
	for _, p in Products do
		t.ok(copy.ui7shop.blurbs[p.id] ~= nil and copy.ui7shop.short[p.id] ~= nil, "copy for " .. p.id)
		t.ok(#copy.ui7shop.short[p.id] <= 24, "phone line fits one line: " .. p.id)
	end
end)

t.test("QA ui7 M3: price digits fit the gold button on every form", function()
	for _, form in { "phone", "tablet", "desktop" } do
		local btnH = math.max(Theme7.pick(Theme7.component.shopCard.priceHeight, form), 48)
		local faceH = btnH - Theme7.component.button.edge
		local size = ShopModel.labelSize(Theme7.type("hero", form), faceH)
		t.ok(size <= faceH * 0.6, form .. ": digits shorter than the face (" .. size .. " in " .. faceH .. ")")
		t.ok(size >= 20, form .. ": still a big number")
		-- the narrowest card on the form still holds glyph + 3 digits at that size (the runtime also scales down)
		local w = ShopModel.layout(form, if form == "phone" then 720 else 1280, 400, 5, btnH).cardW - 2 * 12 - 16
		t.ok(ShopModel.priceWidth("399", size) <= w, form .. ": 399 fits in " .. w)
	end
	t.eq(ShopModel.labelSize(40, 0), 40, "unknown face height keeps the token")
	t.eq(ShopModel.labelSize(40, 10), 12, "never under the floor")
end)

t.test("QA ui7 M6: the rebirth hold button is above the fold", function()
	local PanelModels = require("../src/Client/UI/PanelModels") :: any
	local Fit = require("../src/Client/UI/RebirthFit")
	for _, avail in { 230, 260, 300, 360, 500 } do
		for _, perks in { true, false } do
			local base = PanelModels.rebirthLayout(avail, 48, perks)
			local f = Fit.fit(base, avail, 48, 10, 6, perks)
			t.ok(f.decision <= avail, string.format("decision %d fits %d (perks %s)", f.decision, avail, tostring(perks)))
			t.ok(f.button >= 48 + 6, "button keeps its touch size")
			if perks and f.perkInfo then
				t.ok(Fit.perkLineY(f, 6) >= f.chip + 6, "perk line under the buttons and their edge")
				t.ok(Fit.perkLineY(f, 6) + 20 <= f.perks, "perk line inside its row")
			end
		end
	end
	local big = Fit.fit(PanelModels.rebirthLayout(500, 48, true), 500, 48, 10, 6, true)
	t.ok(big.perkInfo and big.bar >= Fit.BAR, "room to spare keeps the perk line and the full labelled bar")
	local src = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	-- decision rows come first (hero 1, perks 2, bar 4, button 5), reading rows after
	t.ok(string.find(src, "Kit.row(content, r.button, 5)", 1, true) ~= nil and string.find(src, "Kit.row(content, r.lists, 6)", 1, true) ~= nil)
end)

t.test("QA ui7 N12: rebirth perks are tiles with icons, picked in blue; the bar is filled and labelled; keep/reset are icon lists", function()
	local PanelModels = require("../src/Client/UI/PanelModels") :: any
	local Fit = require("../src/Client/UI/RebirthFit")
	local src = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(src, 'if on then "gold"', 1, true) == nil, "the picked perk is not gold (gold is money)")
	t.ok(string.find(src, "T.accent.blue", 1, true) ~= nil and string.find(src, "SelectRing", 1, true) ~= nil, "blue selection ring")
	for _, k in { "stat_coins", "stat_luck", "stat_paint", "pen", "pets", "index", "map", "coin", "upgrade" } do
		t.ok(string.find(src, '"' .. k .. '"', 1, true) ~= nil, "icon " .. k)
		t.ok(string.find(Icons7.get(k), "^rbxassetid://%d+$") ~= nil, k .. " is uploaded ui7 art")
	end
	t.ok(string.find(src, "rebirthProgress", 1, true) ~= nil and string.find(src, "UIGradient", 1, true) ~= nil, "labelled, filled bar")
	t.ok(string.find(src, "TIGHT", 1, true) == nil, "no keep/reset sentence")
	local copy = require("../src/Client/UI/Copy") :: any
	t.eq(#copy.panels.rebirthKeepShort, 4)
	t.eq(#copy.panels.rebirthLoseShort, 2)
	-- the tiles, their ring and the line under them fit their row on every screen
	for _, avail in { 230, 300, 500 } do
		local f = Fit.fit(PanelModels.rebirthLayout(avail, 48, true), avail, 48, 10, 6, true)
		t.ok(f.chip >= 48, "tiles keep the touch size")
		t.ok(Fit.tileY() >= Fit.RING, "room for the ring above the tiles")
		t.ok(Fit.perkLineY(f, 6) >= Fit.tileY() + f.chip + 6 + Fit.RING, "line under the ring")
		t.ok(f.bar >= 20, "the bar still holds its label")
	end
end)

t.test("QA ui7 m5 / m4: every pod and egg has its own art; every island tab has its own icon", function()
	local Eggs = require("../src/Shared/Config/Eggs") :: any
	local seen: { [string]: string } = {}
	local function check(id: string)
		local k = ShopModel.eggArt(id, Icons7)
		t.ok(k ~= "shop_egg", id .. " has its own art")
		t.ok(seen[k] == nil, id .. " art not shared with " .. tostring(seen[k]))
		seen[k] = id
		t.ok(string.find(Icons7.get(k), "^rbxassetid://%d+$") ~= nil, k .. " uploaded")
	end
	for _, e in Eggs.Eggs or Eggs.eggs or {} do
		check(e.id)
	end
	for _, e in Eggs.StageEggs or Eggs.stageEggs or {} do
		check(e.id)
	end
	t.ok(next(seen) ~= nil, "eggs found")
	t.eq(ShopModel.eggArt("NoSuchEgg", Icons7), "shop_egg", "fallback")
	t.eq(ShopModel.eggArt("MeadowPod"), "shop_egg", "no Icons7: the generic egg")
	local Islands = require("../src/Shared/Config/Islands") :: any
	local icons: { [string]: boolean } = {}
	for _, isl in Islands.list or Islands.Islands or Islands do
		if type(isl) == "table" and isl.id and isl.id ~= "Home" then
			local k = ShopModel.islandIcon(isl.id, Icons7)
			t.ok(k ~= "island" and not icons[k], isl.id .. " has its own icon")
			icons[k] = true
		end
	end
	t.ok(icons.island_meadow and icons.island_candy and icons.island_crystal and icons.island_storm, "four islands")
	local map = fs.readFile("src/Client/UI/Panels/Map.luau")
	local index = fs.readFile("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(map, 'Icons7.key("island", isl.id', 1, true) ~= nil, "map tabs per island")
	t.ok(string.find(index, 'Icons7.key("island", t.id', 1, true) ~= nil, "index tabs per island")
	-- (Pets has no pod shelf of its own since the one-page panel: "Get more pets" opens Shop > Eggs)
	for _, f in { "Eggs", "Shop" } do
		t.ok(string.find(fs.readFile("src/Client/UI/Panels/" .. f .. ".luau"), "ShopModel.eggs(podRows, ", 1, true) ~= nil, f .. " passes Icons7")
	end
	t.ok(string.find(fs.readFile("src/Client/UI/Panels/StageEgg.luau"), "ShopModel.eggArt(egg.id", 1, true) ~= nil, "stage egg art")
end)

t.test("QA ui7 m4 (round 3): slots that rolled the same pod share one card", function()
	local rows = {
		{ slot = 1, eggId = "MeadowPod", stock = 0, price = 150, best = false, soldOut = true },
		{ slot = 2, eggId = "MeadowPod", stock = 3, price = 150, best = true, soldOut = false },
		{ slot = 3, eggId = "MeadowPod", stock = 2, price = 150, best = false, soldOut = false },
		{ slot = 4, eggId = "PrismPod", stock = 1, price = 750, best = false, soldOut = false },
	}
	local m = ShopModel.mergePods(rows)
	t.eq(#m, 2, "one Meadow Pod card and the Prism Pod")
	t.eq(m[1].eggId, "MeadowPod")
	t.eq(m[1].stock, 5, "stock summed")
	t.eq(m[1].slot, 2, "bought from the first slot with stock")
	t.ok(m[1].best and not m[1].soldOut)
	t.eq(#m[1].slots, 3)
	t.eq(m[2].slot, 4)
	t.eq(rows[1].stock, 0, "input untouched")
	local empty = ShopModel.mergePods({ { slot = 1, eggId = "CandyPod", stock = 0 }, { slot = 2, eggId = "CandyPod", stock = 0 } })
	t.ok(#empty == 1 and empty[1].soldOut and empty[1].slot == 1, "all sold out: one sold-out card")
	-- the merged cards are distinct pods with distinct art and names
	local cards = ShopModel.eggs(m, Icons7)
	t.ok(cards[1].art ~= cards[2].art, "distinct art")
	t.ok(string.find(fs.readFile("src/Client/UI/PodBuy.luau"), "ShopModel.mergePods(PanelModels.podRows(", 1, true) ~= nil, "every pod shelf merges")
end)

t.test("QA ui7 m8 (round 3): big perk icons, labelled keep/reset icons, no empty band", function()
	local PanelModels = require("../src/Client/UI/PanelModels") :: any
	local Fit = require("../src/Client/UI/RebirthFit")
	for _, avail in { 230, 300, 420, 560, 760 } do
		local f = Fit.fit(PanelModels.rebirthLayout(avail, 48, true), avail, 48, 10, 6, true)
		t.ok(f.decision <= avail, "decision fits " .. avail)
		t.ok(f.lists >= Fit.LISTS_MIN, "captioned lists at " .. avail)
		t.ok(f.tier == "full" or f.tier == "compact", "no caption-less tier")
		if f.total < avail then
			t.ok(f.chip == Fit.TILE_MAX and f.lists == Fit.LISTS_MAX and f.hero == Fit.HERO_MAX, "spare height is used at " .. avail)
		end
	end
	local pc = Fit.fit(PanelModels.rebirthLayout(560, 48, true), 560, 48, 10, 6, true)
	t.ok(pc.chip >= 100, "PC tiles grow (" .. pc.chip .. ")")
	t.ok(pc.total >= 560 * 0.95, "no empty band at the bottom (" .. pc.total .. " of 560)")
	local src = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(src, "w * 0.4", 1, true) ~= nil, "perk icon about 40 percent of a wide tile")
	t.ok(string.find(src, "tight", 1, true) == nil, "no caption-less keep/reset row")
end)

t.test("QA follow-up: pods of islands not open yet are grey promise cards with faded art", function()
	local Eggs = require("../src/Shared/Config/Eggs") :: any
	local Islands = require("../src/Shared/Config/Islands") :: any
	local byId: { [string]: any } = {}
	for _, i in Islands do
		byId[i.id] = i
	end
	local open = { Meadow = true }
	local locked = ShopModel.lockedPods(Eggs.Eggs, byId, function(id: string): boolean
		return open[id] == true
	end, { MeadowPod = true, PrismPod = true }, function(name: string): string
		return "Opens at " .. name
	end)
	t.eq(#locked, 3, "Candy, Crystal and Storm pods")
	t.eq(locked[1].eggId, "CandyPod", "island order")
	t.eq(locked[3].eggId, "StormPod")
	t.eq(locked[1].promise, "Opens at Sugar Shelf")
	for _, r in locked do
		t.ok(r.eggId ~= "PrismPod", "never the rare pod")
	end
	local cards = ShopModel.eggs(locked, Icons7)
	for _, c in cards do
		t.eq(c.state, "locked")
		t.eq(c.tile, "grey", "grey is locked only")
		t.ok(c.ribbon == nil, "no ribbon on a promise")
		t.ok(string.find(c.art, "_locked$") ~= nil, c.id .. " faded art")
		t.ok(string.find(Icons7.get(c.art), "^rbxassetid://%d+$") ~= nil, c.art .. " uploaded")
		t.eq(c.blurb, c.promise)
	end
	open.Candy = true
	local later = ShopModel.lockedPods(Eggs.Eggs, byId, function(id: string): boolean
		return open[id] == true
	end, { MeadowPod = true }, function(n: string): string
		return n
	end)
	t.eq(#later, 2, "an open island's pod is never a promise, even if the shop did not roll it")
	local pb = fs.readFile("src/Client/UI/PodBuy.luau")
	t.ok(string.find(pb, 'islandId .. "_01"', 1, true) ~= nil, "open = the island's _01 stage, as on the server")
	local shelf = fs.readFile("src/Client/UI/ShopShelf.luau")
	t.ok(string.find(shelf, 'Blocks7.icon("lock"', 1, true) ~= nil, "corner padlock")
end)

t.test("QA follow-up: the next-rebirth bonus preview sits inside the hero", function()
	local src = fs.readFile("src/Client/UI/Panels/Rebirth.luau")
	t.ok(string.find(src, "perkEffect(p, p.perLevel)", 1, true) ~= nil, "the picked perk's gain")
	t.ok(string.find(src, 'Name = "Bonus"', 1, true) ~= nil and string.find(src, "h >= 104", 1, true) ~= nil, "a chip, only in a tall hero")
end)

return t.finish()
