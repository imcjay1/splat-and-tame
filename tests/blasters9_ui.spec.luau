--!strict
-- Pass 9 blasters (blasters9): the Blasters shop tab's view-model and layout (BlasterShopModel) at every device
-- with the spacing walker, the copy, the new-blaster moment's first-session class and its analytics strings.
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local T = require("../src/Client/UI/Theme7") :: any
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local M = require("../src/Client/UI/BlasterShopModel")
local ShopModel = require("../src/Client/UI/ShopModel")
local Copy = require("../src/Client/UI/Copy") :: any
local ClientEvents = require("../src/Client/UI/ClientEvents")
local FirstSessionModel = require("../src/Client/UI/FirstSessionModel")
local Analytics = require("../src/Shared/Contracts/Analytics") :: any
local BlasterTiers = require("../src/Shared/Logic/BlasterTiers")
K.use(T)

local Config = {
	Blasters = require("../src/Shared/Config/Blasters") :: any,
	Stages = require("../src/Shared/Config/Stages") :: { any },
	Economy = require("../src/Shared/Config/Economy") :: any,
}
local C = Copy.blasters

local function stageName(order: number): string
	return Config.Stages[order].displayName
end
local function coins(n: number): string
	return tostring(n)
end
local function state(stage: number, c: number, owned: { string }?, equipped: string?, seen: { [string]: boolean }?): any
	local o: { [string]: boolean } = { SplatPistol = true }
	for _, id in owned or {} do
		o[id] = true
	end
	return { highestStage = stage, coins = c, blasters = { owned = o, equipped = equipped or "SplatPistol", seen = seen or {} } }
end

------------------------------------------------------------------------ rows
t.test("rows: one card per tier in order, each in the state the save says, with its stat and unlock lines", function()
	local spr = BlasterTiers.price(Config, BlasterTiers.tier(Config.Blasters, "Sprinkler"))
	local rows = M.rows(Config, BlasterTiers, state(12, spr, nil, nil, { Sprinkler = true }), C, stageName, coins)
	t.eq(#rows, #Config.Blasters.tiers)
	t.eq(rows[1].state, "equipped")
	t.eq(rows[1].buttonText, C.equipped)
	t.eq(rows[1].statText, C.starterStat)
	t.eq(rows[2].state, "buy")
	t.eq(rows[2].buttonText, tostring(spr))
	t.ok(not rows[2].isNew, "its moment was seen")
	t.eq(rows[3].state, "short", "Bubble Blaster: open at Meadow_12, not enough coins")
	t.ok(rows[3].isNew, "open and not seen: NEW")
	t.eq(rows[4].state, "locked")
	t.eq(rows[4].infoText, "Reach " .. Config.Stages[21].displayName)
	t.ok(string.find(rows[3].statText, "Paint x", 1, true) ~= nil and string.find(rows[3].statText, "splash", 1, true) ~= nil)
	local owned = M.rows(Config, BlasterTiers, state(30, 0, { "Sprinkler" }, "Sprinkler"), C, stageName, coins)
	t.eq(owned[1].state, "owned")
	t.eq(owned[1].buttonText, C.equip)
	t.eq(owned[2].state, "equipped")
	t.eq(M.focus(owned), 4, "the shelf opens on the newest tier to act on (Rainbow Repeater, open at Candy_01)")
	t.eq(M.focus(M.rows(Config, BlasterTiers, state(1, 0), C, stageName, coins)), 1)
end)

t.test("paint speed text: one decimal, a faster tier never reads x1.0", function()
	t.eq(M.multText(1.03), "1.1")
	t.eq(M.multText(1.26), "1.3")
	t.eq(M.multText(1.0), "1.0")
end)

t.test("the shelf re-renders only when a tier crosses affordability", function()
	local rows = M.rows(Config, BlasterTiers, state(12, 0), C, stageName, coins)
	local k0 = M.affordKey(rows, 0)
	t.eq(M.affordKey(rows, 10), k0)
	t.ok(M.affordKey(rows, 1e12) ~= k0)
end)

------------------------------------------------------------------------ copy
t.test("copy: names match Config, every key the code uses exists, plain text", function()
	for _, tier in Config.Blasters.tiers do
		t.eq(C.names[tier.id], tier.name, tier.id)
	end
	for _, k in { "starterStat", "paint", "splash", "ownedLine", "buyLine", "opensAt", "equip", "equipped", "locked", "newTag", "intro",
		"boughtToast", "equippedToast", "lockedToast", "revealTitle", "revealBody", "revealButton", "revealLater", "revealToast" } do
		t.ok(type(C[k]) == "string" and #C[k] > 0, k)
		t.ok(not string.find(C[k], "[\128-\255]"), k .. ": plain ASCII (no emoji)")
		t.ok(not string.find(string.lower(C[k]), "bot"), k .. ": no bot wording")
	end
	t.ok(table.find(ShopModel.TABS, "Blasters") ~= nil, "the shop has a Blasters tab")
	t.ok(Copy.ui7shop.tabs.Blasters ~= nil and Copy.ui7shop.caption.Blasters ~= nil)
	t.ok(ShopModel.TAB_ICON.Blasters ~= nil)
end)

------------------------------------------------------------------------ moment and analytics
t.test("the new-blaster moment is an optional unlock card for the first-session budget, with a toast form", function()
	t.eq(FirstSessionModel.classify("unlock_blaster:Sprinkler"), "optional")
	local st = FirstSessionModel.new(true, 0)
	st.tamed = true
	t.eq((FirstSessionModel.decide(st, "optional", 120, true)), "downgrade", "inside the quiet window: the toast")
	t.eq((FirstSessionModel.decide(st, "optional", 700, true)), "show", "after it: the card")
end)

t.test("analytics strings parse", function()
	local v, f = Analytics.parseClientValue("BlastersOpened", ClientEvents.blastersOpened(2, "reveal"))
	t.eq(v, 2)
	t.eq((f :: any)[1], "reveal")
	local v2, f2 = Analytics.parseClientValue("BlasterRevealShown", ClientEvents.blasterReveal(3, "BubbleBlaster", "toast"))
	t.eq(v2, 3)
	t.eq((f2 :: any)[1], "BubbleBlaster")
	t.eq((f2 :: any)[2], "toast")
end)

------------------------------------------------------------------------ layout at every device
local DEVICES = {
	{ name = "iPhone 14 844x390", w = 844, h = 390, touch = true },
	{ name = "iPhone SE 667x375", w = 667, h = 375, touch = true },
	{ name = "iPad 1180x820", w = 1180, h = 820, touch = true },
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1199x655", w = 1199, h = 655, touch = false },
}
for _, s in Spacing.SIZES do
	table.insert(DEVICES, s)
end
for _, s in Spacing.MORE_SIZES do
	table.insert(DEVICES, s)
end
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

t.test("the shelf: nothing touches, everything inside its card and the well, thumb-sized buttons, at every device", function()
	local bleedCard = K.bleed("card")
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, INSET)
		local sh = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(sh, true, false, 0)
		local W = b.contentW - 12 -- the panel list's own padding (Panels LIST_PAD 4 + 8)
		local H = M.wellFor(b.contentH, 0, info.form == "phone") -- Shop's well height with the caption in the tab row
		local sz = { heading = T.type("heading", info.form), label = T.type("label", info.form),
			button = math.max(T.pick(T.component.shopCard.priceHeight, info.form), T.touchSize(nil)), touch = T.touchSize(nil),
			cardSide = bleedCard.side, cardBottom = bleedCard.bottom, phone = info.form == "phone" }
		local l = M.layout(W, H, #Config.Blasters.tiers, sz)
		local where = v.name .. " (" .. info.form .. ", " .. l.mode .. ")"
		t.ok(l.wellH >= H, where .. ": the well never shrinks")
		local cards: { any } = {}
		for i, c in l.cards do
			table.insert(cards, { name = "Card" .. i, rect = c.card, bleed = bleedCard })
			local kids: { any } = {
				{ name = "Art", rect = c.art },
				{ name = "Name", rect = c.name, group = "text" },
				{ name = "Stat", rect = c.stat, group = "text" },
				{ name = "Info", rect = c.info, group = "text" },
				{ name = "Button", rect = c.button, bleed = K.bleed("button") },
			}
			Spacing.check(t, where .. " card " .. i, kids, 8, { text = 4 })
			Spacing.inside(t, where .. " card " .. i, kids, c.card, 8, { "left", "right", "top", "bottom" })
			t.ok(c.button.h >= 44, where .. ": the button is a touch target")
			t.ok(c.art.h >= M.MIN_ART, where .. ": the preview is big enough to read")
			t.ok(c.card.w >= M.MIN_CARD_W or (info.form == "phone" and c.card.w >= M.PHONE_CARD_W), where .. ": card width")
		end
		Spacing.check(t, where, cards, 12)
		-- inside the well: top and bottom always (the carousel scrolls sideways), sides too in a row
		local well = { x = 0, y = 0, w = if l.mode == "carousel" then l.canvasW else W, h = l.wellH - (if l.mode == "carousel" and not l.side then 10 else 0) }
		Spacing.inside(t, where .. " well", cards, well, 12, { "left", "right", "top", "bottom" })
		if info.form == "phone" then
			t.eq(l.mode, "carousel", where .. ": phones scroll the shelf")
			-- QA pass 9, v144: Buy / Equip in view without scrolling the list (the well fits the band)
			if v.h < v.w then
				t.ok(4 + l.wellH <= b.contentH + 1e-6, string.format("%s: the shelf fits the band (%d of %d)", where, 4 + l.wellH, b.contentH))
				for i, c in l.cards do
					t.ok(4 + c.button.y + c.button.h + 3 <= b.contentH, where .. ": card " .. i .. " Buy in view")
				end
			end
			-- the next card peeks in, so the strip reads as scrollable
			local peeks = false
			for _, c in l.cards do
				if c.card.x < W - 24 and c.card.x + c.card.w > W then
					peeks = true
				end
			end
			t.ok(peeks, where .. ": a card peeks in at the right edge")
		end
	end
end)

return t.finish()
