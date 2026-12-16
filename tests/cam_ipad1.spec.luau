--!strict
-- Cameron's iPad screenshots (16 Dec): (1) buying at an upgrade stand looked like it did nothing: the world sign and
-- the buy card stayed on "Lv 1, 60" while the level rose; (2) outlines and edges were cut by clipping containers all
-- through the UI, and the stand's stat board sat behind the coin plate.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Config = Env.Config
local Costs = require("../src/Shared/Logic/Costs") :: any
local BoardText = require("../src/Shared/Logic/BoardText")
local StandInfo = require("../src/Client/UI/StandInfo")
local StandBoard = require("../src/Client/UI/StandBoard")
local PromptModel = require("../src/Client/UI/PromptModel")
local Copy = require("../src/Client/UI/Copy") :: any
local T = require("../src/Client/UI/Theme7") :: any
local K = require("../src/Client/UI/Kit7")
K.use(T)
local L = require("../src/Client/UI/Layout")
local PageLayout = require("../src/Client/UI/PetsUi/PageLayout")
local SP = require("./lib/spacing_panels")

local E = Env.E
local ctx: any = {
	islandName = function(_id: string): string? return nil end,
	stageName = function(_id: string): string? return nil end,
	upgradeName = function(_id: string): string? return nil end,
}

------------------------------------------------------------------------ bug 1: a purchase moves every view
local function views(u: any, level: number, coins: number)
	local nextCost = if level < u.maxLevel then Costs.upgradeCost(u, level + 1) else nil
	local sign = BoardText.standSign(u.displayName, level, u.maxLevel, nextCost, nil, ctx)
	local board = StandInfo.compute(u, level, coins, Costs)
	local object = Copy.render(Copy.prompts.stand.object, { upgrade = board.name, level = board.level })
	local key = PromptModel.cardKey(Copy.prompts.stand.action, object, board.cost or 0, board.canAfford)
	return sign, board, object, key, nextCost
end

for _, id in { "PaintStrength", "FireRate", "BlasterRange", "PenSpace" } do
	t.test("stand " .. id .. ": three buys move the level, the price and every view", function()
		local s, c = Env.newSession(), Env.ctxAt(Env.NOW)
		Env.tame(s, c, "PuffBun")
		Env.openStages(s, 40)
		for k, v in s.data.unlocks or {} do
			s.data.unlocks[k] = v
		end
		local u = Config.UpgradeById[id]
		s.data.coins = 1e9
		local _, _, _, lastKey = views(u, 1, s.data.coins)
		for n = 1, 3 do
			local before = s.data.coins
			local lv = s.data.upgrades[id] or 1
			local r = E.buyUpgrade(s, c, id)
			t.ok(r.ok, id .. " buy " .. n .. " " .. tostring(r.code))
			if not r.ok then
				return
			end
			t.eq(s.data.upgrades[id], lv + 1, "saved level")
			t.eq(r.data.newLevel, lv + 1)
			t.eq(before - s.data.coins, Costs.upgradeCost(u, lv + 1), "coins drop by the Costs price for level " .. (lv + 1))
			local level = s.data.upgrades[id]
			local sign, board, object, key, nextCost = views(u, level, s.data.coins)
			t.eq(sign.level, string.format("Level %d", level), "world sign level")
			t.eq(sign.price, BoardText.abbrev(nextCost :: number), "world sign next price")
			t.eq(board.level, level, "stat board level")
			t.eq(board.cost, nextCost, "stat board next price")
			t.eq(object, string.format("%s Lv %d", u.displayName, level), "buy card object line")
			t.ok(key ~= lastKey, "the buy card redraws after buy " .. n)
			lastKey = key
		end
		t.eq(s.data.upgrades[id], 4)
	end)
end

t.test("the Paint Power curve Cameron saw: Lv 10 asks 310", function()
	local u = Config.UpgradeById.PaintStrength
	t.eq(Costs.upgradeCost(u, 2), 60)
	t.eq(Costs.upgradeCost(u, 11), 310)
	local sign = BoardText.standSign(u.displayName, 10, u.maxLevel, Costs.upgradeCost(u, 11), nil, ctx)
	t.eq(sign.level, "Level 10"); t.eq(sign.price, "310")
end)

t.test("plot index from the Plots.PlotN name (stands on a plot with no PlotIndex attribute)", function()
	t.eq(BoardText.plotIndexFromName("Plot3"), 3)
	t.eq(BoardText.plotIndexFromName("Plot12"), 12)
	t.eq(BoardText.plotIndexFromName("Plots"), nil)
	t.eq(BoardText.plotIndexFromName("Stand3"), nil)
end)

t.test("buy card key: price and readiness changes redraw, nothing else does", function()
	local a = PromptModel.cardKey("Buy", "Paint Power Lv 1", 60, true)
	t.eq(a, PromptModel.cardKey("Buy", "Paint Power Lv 1", 60.2, true))
	t.ok(a ~= PromptModel.cardKey("Buy", "Paint Power Lv 2", 72, true))
	t.ok(a ~= PromptModel.cardKey("Buy", "Paint Power Lv 1", 60, false))
end)

------------------------------------------------------------------------ the stat board never sits on the coin plate
local SIZES = {
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "iPad 1024x768", w = 1024, h = 768, touch = true },
	{ name = "iPad 1366x1024", w = 1366, h = 1024, touch = true },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
}
local OPTS = { quest = true, utility = 5, players = true }

for _, sz in SIZES do
	t.test("stand board vs coin plate @ " .. sz.name, function()
		local info = L.compute(sz.w, sz.h, sz.touch, nil)
		local hud = L.hud(info, 6, OPTS)
		local sc = info.scale
		local plate = { x = hud.coins.x * sc, y = hud.coins.y * sc, w = hud.coins.w * sc, h = hud.coins.h * sc }
		-- the screenshot: the board projected into the top centre, its foot behind the plate
		local cx = sz.w / 2
		local over = { x = cx - 90, y = plate.y - 30, w = 180, h = 90 }
		t.eq(StandBoard.clearOfHud(over, { plate }, StandBoard.HUD_GAP), false, "a board on the plate hides")
		local touching = { x = cx - 90, y = plate.y + plate.h + 4, w = 180, h = 90 }
		t.eq(StandBoard.clearOfHud(touching, { plate }, StandBoard.HUD_GAP), false, "closer than the gap hides")
		local below = { x = cx - 90, y = plate.y + plate.h + StandBoard.HUD_GAP, w = 180, h = 90 }
		t.eq(StandBoard.clearOfHud(below, { plate }, StandBoard.HUD_GAP), true, "clear below the plate shows")
		local beside = { x = plate.x + plate.w + StandBoard.HUD_GAP, y = plate.y, w = 120, h = 60 }
		t.eq(StandBoard.clearOfHud(beside, { plate }, StandBoard.HUD_GAP), true, "clear beside the plate shows")
	end)
end

------------------------------------------------------------------------ bug 2: nothing draws past its clipping parent
local function inside(where: string, items: { any }, clip: any, sides: { string }?)
	local want = sides or { "left", "right", "top", "bottom" }
	for _, it in items do
		local d = K.drawn(it.rect, it.bleed)
		local m = { left = d.x - clip.x, right = clip.x + clip.w - (d.x + d.w), top = d.y - clip.y, bottom = clip.y + clip.h - (d.y + d.h) }
		for _, side in want do
			t.ok((m :: any)[side] >= -0.01, string.format("%s: %s draws %.1f px past its clipping parent's %s edge", where, it.name, -(m :: any)[side], side))
		end
	end
end

local function lineBleed(n: any): any
	local line = n.line or PageLayout.LINE[n.kind] or 0
	return K.bleedOf(line, 0)
end

for _, sz in SIZES do
	t.test("Pets page: every card, tile and button keeps its outline @ " .. sz.name, function()
		local info = L.compute(sz.w, sz.h, sz.touch, nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, nil)
		local b = K.bands(shell, false, false, 0)
		local w, h = b.contentW - 12, b.contentH
		local P = PageLayout.page(w, h, info.form, info.minTouch, 12, 4, T.edge.button, T.edge.card)
		local tree = PageLayout.tree(P, T.edge.button, T.edge.card, 11)
		-- the page sits at the band's origin; the content group is the band grown by CLIP_PAD
		local band = K.clipFrame({ x = 0, y = 0, w = b.contentW, h = b.contentH })
		local top: { any } = {}
		for _, n in tree.children or {} do
			table.insert(top, { name = n.name, rect = n.rect, bleed = lineBleed(n) })
		end
		inside("Pets @ " .. sz.name, top, band)
		for _, n in tree.children or {} do
			if n.name == "DetailColumn" then
				-- a kit scroll area: grown by SCROLL_PAD, content box put back
				local clip = K.clipFrame({ x = 0, y = 0, w = n.rect.w, h = math.max(n.rect.h, n.contentH or 0) }, K.SCROLL_PAD)
				local kids = {}
				for _, k in n.children or {} do
					table.insert(kids, { name = k.name, rect = k.rect, bleed = lineBleed(k) })
				end
				inside("Pets detail column @ " .. sz.name, kids, clip)
			elseif n.name == "UpgradeColumn" then
				local kids = {}
				for _, k in n.children or {} do
					table.insert(kids, { name = k.name, rect = { x = n.rect.x + k.rect.x, y = n.rect.y + k.rect.y, w = k.rect.w, h = k.rect.h }, bleed = lineBleed(k) })
				end
				inside("Pets upgrade column @ " .. sz.name, kids, band)
			elseif n.name == "GridWell" then
				-- tiles scroll inside the well: the sides and the top keep SCROLL_PAD of air past the thickest frame
				local kids = {}
				for _, k in n.children or {} do
					local bl = lineBleed(k)
					table.insert(kids, { name = k.name, rect = k.rect, bleed = { top = bl.top + K.SCROLL_PAD - 2, side = bl.side + K.SCROLL_PAD - 2, bottom = 0 } })
				end
				inside("Pets grid @ " .. sz.name, kids, { x = 0, y = 0, w = n.rect.w - 6, h = 1e9 }, { "left", "right", "top" })
			end
		end
	end)

	t.test("panels: list content stays inside the clip frame @ " .. sz.name, function()
		for _, name in SP.ALL do
			local m = (SP :: any)[name](sz, SP.NOW)
			local info = L.compute(sz.w, sz.h, sz.touch, nil)
			local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, name == "welcome")
			local b = K.bands(shell, name == "quests" or name == "index" or name == "goals" or name == "shop", false, 0)
			local clip = K.clipFrame({ x = b.contentX, y = b.contentY, w = b.contentW, h = b.contentH })
			-- Skills' model is in the band's own coordinates; the Shop shelf scrolls sideways (only its start is checked)
			local dx, dy = if name == "skills" then b.contentX else 0, if name == "skills" then b.contentY else 0
			local items = {}
			for _, it in m.items do
				if not string.find(it.name, "^tab ") and it.name ~= "Close" and it.name ~= "Home" then
					table.insert(items, { name = it.name, rect = { x = it.rect.x + dx, y = it.rect.y + dy, w = it.rect.w, h = it.rect.h }, bleed = it.bleed })
				end
			end
			inside(name .. " @ " .. sz.name, items, clip, if name == "shop" then { "left", "top" } else { "left", "right", "top" })
		end
	end)

	t.test("HUD: every block's outline and edge stay inside its own group and the screen @ " .. sz.name, function()
		local info = L.compute(sz.w, sz.h, sz.touch, nil)
		local hud = L.hud(info, 6, OPTS)
		local W, H = info.viewW, info.viewH
		local BLEED = L.SPACING.hudBleed
		-- every HUD block (Hud.newBlock pads): the quest card ("Claim reward"), the stage pill and the Next gate bar
		-- (both in the Strip block), the coin plate with the Rush / flock pill under it, the rail, the utility row,
		-- the pen chip, the paint meter and the XP bar
		local blocks = { { "coins", 28 }, { "goal", 20 }, { "side", 28 }, { "utility", 28 }, { "quest", 12 },
			{ "flock", 20 }, { "pen", 20 }, { "paint", 20 }, { "xp", 8 } }
		local screen = { x = 0, y = 0, w = W, h = H }
		for _, bl in blocks do
			local r = (hud :: any)[bl[1]]
			if r and r.w > 0 and r.h > 0 then
				local g = L.blockBounds(r, bl[2], W, H)
				-- the XP bar's blocks carry their edge inside their box (Blocks7): its outline is all it draws outside
				local bleed = if bl[1] == "xp" then K.bleedOf(T.outline.normal, 0) else BLEED
				inside("HUD " .. bl[1] .. " @ " .. sz.name, { { name = bl[1], rect = r, bleed = bleed } }, g)
				inside("HUD " .. bl[1] .. " on screen @ " .. sz.name, { { name = bl[1], rect = r, bleed = bleed } }, screen)
			end
		end
		-- the stage pill and the Next gate bar each stay inside the Strip block's group
		local sg = L.blockBounds(L.stripSpan(hud.strip, hud.stage, hud.gateChip), 24, W, H)
		for _, k in { "stage", "gateChip" } do
			local r = (hud :: any)[k]
			if r and r.w > 0 and r.h > 0 then
				inside("HUD " .. k .. " @ " .. sz.name, { { name = k, rect = r, bleed = BLEED } }, sg)
			end
		end
	end)
end

------------------------------------------------------------------------ every scroll area (fix/cam-ipad2)
local ShopModel = require("../src/Client/UI/ShopModel")
local BlasterShopModel = require("../src/Client/UI/BlasterShopModel")
local RebirthFit = require("../src/Client/UI/RebirthFit")

for _, sz in SIZES do
	local info = L.compute(sz.w, sz.h, sz.touch, nil)
	local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, nil)
	local b = K.bands(shell, true, false, 0)
	local cw, ch = b.contentW - 12, b.contentH
	local phone = info.form == "phone"
	local cardB = K.bleed("card")

	t.test("Shop carousel: cards keep their top and bottom edges @ " .. sz.name, function()
		local wellH = math.max(220, ch - 16) -- Panels/Shop: the well the shelf is given
		local btnH = math.max(T.pick(T.component.shopCard.priceHeight, info.form), T.touchSize(nil))
		local l = ShopModel.layout(info.form, cw, wellH, 6, btnH)
		-- the carousel is a kit scroll area grown SCROLL_PAD up and down inside the well
		local clip = { x = 0, y = -K.SCROLL_PAD, w = l.canvasW, h = wellH + 2 * K.SCROLL_PAD }
		local items = {}
		for i = 1, 6 do
			table.insert(items, { name = "shop card " .. i, rect = { x = ShopModel.cardX(l, i, 6), y = l.pad + l.topRoom - l.breakout, w = l.cardW, h = l.cardH + l.breakout }, bleed = K.bleedOf(3, 0) })
		end
		inside("Shop @ " .. sz.name, items, clip)
	end)

	t.test("Blasters shelf: cards keep their outlines @ " .. sz.name, function()
		local wellH = BlasterShopModel.wellFor(ch, 0, phone)
		local l = BlasterShopModel.layout(cw, wellH, 6, {
			heading = T.type("heading", info.form), label = T.type("label", info.form),
			button = math.max(T.pick(T.component.shopCard.priceHeight, info.form), T.touchSize(nil)), touch = T.touchSize(nil),
			cardSide = cardB.side, cardBottom = cardB.bottom, phone = phone,
		})
		local clip = { x = 0, y = -K.SCROLL_PAD, w = l.canvasW, h = l.wellH + 2 * K.SCROLL_PAD }
		local items = {}
		for i, c in l.cards do
			table.insert(items, { name = "blaster card " .. i, rect = c.card, bleed = cardB })
		end
		inside("Blasters @ " .. sz.name, items, clip)
	end)

	t.test("Rebirth perks column: perk cards keep their outlines @ " .. sz.name, function()
		local Lr = RebirthFit.layout(cw, ch, info.form, info.minTouch, T.component.button.edge, T.edge.card)
		local clip = K.clipFrame({ x = 0, y = 0, w = Lr.right.w, h = math.max(Lr.right.h, Lr.rightContentH) }, K.SCROLL_PAD)
		local items = {}
		for i, pk in Lr.perks do
			table.insert(items, { name = "perk " .. i, rect = pk.card, bleed = cardB })
		end
		inside("Rebirth perks @ " .. sz.name, items, clip)
	end)

	t.test("panel list scroll area: a full-width card keeps its outline and edge @ " .. sz.name, function()
		-- Panels/init: Content is a kit scroll area as big as the grown group, padded back by CLIP_PAD plus LIST_PAD
		local clip = K.clipFrame({ x = 0, y = 0, w = b.contentW, h = b.contentH })
		local w = b.contentW - 4 - 8
		inside("list @ " .. sz.name, { { name = "full-width card", rect = { x = 4, y = 4 + cardB.top, w = w, h = 80 }, bleed = cardB } }, clip)
	end)
end

return t.finish()
