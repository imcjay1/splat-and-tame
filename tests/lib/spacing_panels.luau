--!strict
-- Layout models of the panels as sibling items for tests/lib/spacing.luau. One builder per panel; each returns
-- { items, frame } for a screen size, in the panel window's own coordinates (design px, origin at the window's
-- top-left). `P` are the spacing parameters, so the same builders can report what the gaps were BEFORE the
-- drawn-edge pass (Panels.OLD) and what they are now (Panels.NOW, read from the kit).
local T = require("../../src/Client/UI/Theme7")
local K = require("../../src/Client/UI/Kit7")
K.use(T)
local L = require("../../src/Client/UI/Layout")
local PanelModels = require("../../src/Client/UI/PanelModels")
local QuestModel = require("../../src/Client/UI/QuestModel")
local IndexLook = require("../../src/Client/UI/IndexLook")
local ShopModel = require("../../src/Client/UI/ShopModel")
local OfflineModel = require("../../src/Client/UI/OfflineModel")
local TreeModel = require("../../src/Client/StatTree/TreeModel")

local Panels = {}

export type Params = {
	listGap: number, slots: boolean, listLeft: number, listRight: number, rowBleed: number,
	tabGap: number, gridPad: number, dailyGap: number, settingsOld: boolean, headerGap: number, shopGap: number, offlineGap: number,
}

local tab, btn = K.bleed("tab"), K.bleed("button")
Panels.NOW = {
	listGap = K.space("card"), slots = true, listLeft = 4, listRight = 8, rowBleed = K.bleed("row").top,
	tabGap = K.pad(K.space("sibling"), tab, tab, "x"), gridPad = PanelModels.GRID_PAD, dailyGap = PanelModels.DAILY7_GAP, settingsOld = false,
	headerGap = K.pad(K.space("header"), btn, btn, "x"), shopGap = ShopModel.GAP, offlineGap = 12,
} :: Params
-- the values before ui8/spacing2 (main c364881f), for the before / after table
Panels.OLD = {
	listGap = 10, slots = false, listLeft = 0, listRight = 8, rowBleed = 0,
	tabGap = 8, gridPad = 10, dailyGap = 8, settingsOld = true, headerGap = 8, shopGap = 12, offlineGap = 10,
} :: Params

local CARD, TILE, ROW = K.bleed("card"), K.bleed("tile"), K.bleed("row")

type Ctx = { info: any, shell: any, bands: any, x: number, y: number, w: number, frame: any, form: string }
local function ctx(size: any, hasTabs: boolean, P: Params, popup: boolean?): Ctx
	local info = L.compute(size.w, size.h, size.touch, nil)
	local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, popup)
	local b = K.bands(shell, hasTabs, false, 0)
	return {
		info = info, shell = shell, bands = b, form = info.form,
		x = b.contentX + P.listLeft, y = b.contentY + 4, w = b.contentW - P.listLeft - P.listRight,
		frame = { x = 0, y = 0, w = shell.w, h = shell.h },
	}
end

-- a vertical list as the host builds it: cards in slots (or not, before), rows with their outline room
local function list(c: Ctx, P: Params, entries: { { name: string, h: number, kind: string, w: number?, group: string? } }): { any }
	local items = {}
	local y = c.y
	for i, e in entries do
		local bleed = if e.kind == "card" then CARD elseif e.kind == "button" then btn elseif e.kind == "tile" then TILE else nil
		local top, bottom = 0, 0
		if e.kind == "card" and P.slots then
			top, bottom = CARD.top, CARD.bottom
		elseif e.kind ~= "card" then
			top, bottom = P.rowBleed, P.rowBleed
		end
		local w = e.w or c.w
		table.insert(items, { name = e.name, rect = { x = c.x + (c.w - w) / 2, y = y + top, w = w, h = e.h }, bleed = bleed, group = e.group })
		y += top + e.h + bottom + (if i < #entries then P.listGap else 0)
	end
	return items
end

local function tabs(c: Ctx, P: Params, n: number): { any }
	local widths = {}
	for i = 1, n do
		widths[i] = 56 + i * 6
	end
	local items = {}
	for i, cell in K.tabRow(widths, c.bands.tabsW, P.tabGap, 12, 34) do
		items[i] = { name = "tab " .. i, rect = { x = c.bands.tabsX + cell.x, y = c.bands.tabsY, w = cell.w, h = c.shell.tabs }, bleed = tab, group = "tabs" }
	end
	return items
end

local function join(a: { any }, b: { any }): { any }
	local out = table.clone(a)
	for _, v in b do
		table.insert(out, v)
	end
	return out
end

function Panels.quests(size: any, P: Params)
	local c = ctx(size, true, P)
	local h = QuestModel.cardRects(c.w, c.form, c.info.minTouch).h
	local cards = list(c, P, { { name = "quest card 1", h = h, kind = "card", group = "cards" }, { name = "quest card 2", h = h, kind = "card", group = "cards" }, { name = "quest card 3", h = h, kind = "card", group = "cards" } })
	return { items = join(tabs(c, P, 3), cards), cards = cards, frame = c.frame }
end

function Panels.goals(size: any, P: Params)
	local c = ctx(size, true, P)
	local h = if c.form == "phone" then 76 else 88
	local cards = list(c, P, { { name = "goal row 1", h = h, kind = "card", group = "cards" }, { name = "goal row 2", h = h, kind = "card", group = "cards" }, { name = "goal row 3", h = h, kind = "card", group = "cards" } })
	return { items = join(tabs(c, P, 3), cards), cards = cards, frame = c.frame }
end

function Panels.index(size: any, P: Params)
	local c = ctx(size, true, P)
	local head = IndexLook.header(c.w, c.form, true)
	local items = list(c, P, { { name = "collection header", h = head.h, kind = "card" } })
	local cell = PanelModels.indexCell(c.form)
	local cols = math.max(1, math.floor((c.w - 4 + P.gridPad) / (cell.w + P.gridPad)))
	local cw = math.floor((c.w - 4 - (cols - 1) * P.gridPad) / cols)
	local top = items[1].rect.y + head.h + (if P.slots then CARD.bottom else 0) + P.listGap
	for row = 0, 1 do
		for col = 0, math.min(cols, 3) - 1 do
			table.insert(items, { name = string.format("tile %d,%d", row + 1, col + 1), rect = { x = c.x + col * (cw + P.gridPad), y = top + row * (cell.h + P.gridPad), w = cw, h = cell.h }, bleed = TILE, group = "tiles" })
		end
	end
	return { items = join(tabs(c, P, 5), items), cards = { items[1] }, frame = c.frame }
end

function Panels.daily(size: any, P: Params)
	local c = ctx(size, false, P)
	local btnH = math.max(T.pick(T.component.button.height.large, c.form), c.info.minTouch)
	local tiles, rowH = K.dailyPrizeRow(c.w - 6, 120, P.dailyGap)
	local daysTop = if P.slots then 8 else 0
	local items = {}
	for i, t in tiles do
		items[i] = { name = "day " .. i, rect = { x = c.x + 3 + t.x, y = c.y + daysTop + t.y, w = t.w, h = rowH + T.edge.button }, bleed = TILE, group = "tiles" }
	end
	local y = c.y + daysTop + rowH + T.edge.button + 4 + P.listGap
	local cardTop = if P.slots then CARD.top else 0
	local card = { name = "streak card", rect = { x = c.x, y = y + cardTop, w = c.w, h = 64 }, bleed = CARD }
	y += cardTop + 64 + (if P.slots then CARD.bottom else 0) + P.listGap
	local button = { name = "Claim button", rect = { x = c.x + (c.w - 320) / 2, y = y + P.rowBleed, w = math.min(320, c.w), h = btnH + T.edge.button }, bleed = btn }
	table.insert(items, card)
	table.insert(items, button)
	return { items = items, cards = { card }, frame = c.frame }
end

function Panels.settings(size: any, P: Params)
	local c = ctx(size, false, P)
	local items = list(c, P, { { name = "invite card", h = 92, kind = "card" } })
	local top = items[1].rect.y + 92 + (if P.slots then CARD.bottom else 0) + P.listGap + P.rowBleed
	if P.settingsOld then
		-- the grid before: 12 px (phones 8) between tile BOXES, each tile 96 (76) tall
		local phone = c.form == "phone"
		local cols = if phone or c.w - 8 < 520 then 1 else 2
		local gap = if phone then 8 else 12
		local th = if phone then 76 else 96
		local tw = math.floor((c.w - 8 - (cols - 1) * gap) / cols)
		for i = 1, 4 do
			local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
			table.insert(items, { name = "setting " .. i, rect = { x = c.x + 2 + col * (tw + gap), y = top + row * (th + gap), w = tw, h = th }, bleed = TILE, group = "tiles" })
		end
	else
		for i, r in (K.settingsGrid(c.w - 8, 4, c.form)) do
			table.insert(items, { name = "setting " .. i, rect = { x = c.x + 2 + r.x, y = top + r.y, w = r.w, h = r.h }, bleed = TILE, group = "tiles" })
		end
	end
	return { items = items, cards = { items[1] }, frame = c.frame }
end

-- Map: the header's Home button against Close
function Panels.map(size: any, P: Params)
	local c = ctx(size, false, P)
	local s, b = c.shell, c.bands
	local close = { name = "Close", rect = { x = b.closeX, y = b.closeY, w = s.close, h = s.close }, bleed = btn }
	local right = s.w - (s.close + s.closeInset + P.headerGap)
	local home = { name = "Home", rect = { x = right - 120, y = b.closeY, w = 120, h = s.close }, bleed = btn }
	return { items = { home, close }, cards = {}, frame = c.frame }
end

function Panels.shop(size: any, P: Params)
	local c = ctx(size, true, P)
	local lay = ShopModel.layout(c.form, c.w, c.bands.contentH - 8, 4, 48)
	local gap = P.shopGap
	local items = {}
	for i = 1, 3 do
		items[i] = { name = "shop card " .. i, rect = { x = c.x + ShopModel.PAD + (i - 1) * (lay.cardW + gap), y = c.y + 30, w = lay.cardW, h = lay.cardH }, bleed = K.bleedOf(3, 0), group = "cards" }
	end
	return { items = items, cards = {}, frame = c.frame }
end

-- Skills on every form: the branch tabs (a rail on phones, a row on tablet and PC) as one group, the board, the
-- detail card and Reset. Every block there draws a 3 px outline outside its rect (TreeDraw.block; Reset's is 2).
-- On the phone rail Reset sits inside the board's corner, so it is not a sibling there.
function Panels.skills(size: any, _P: Params)
	local c = ctx(size, false, _P)
	local scr = TreeModel.screen7(T, c.bands.contentW - 8, math.max(200, c.bands.contentH - 14), c.form, 4, { "Blaster", "Taming", "Fortune", "Companion" }, { 3, 0, 1, 0 })
	local o = K.bleedOf(T.outline.normal, 0)
	local items: { any } = { { name = "board", rect = scr.board, bleed = o }, { name = "detail card", rect = scr.detail, bleed = o } }
	for i, r in scr.tabs do
		table.insert(items, { name = "branch tab " .. i, rect = r, bleed = o, group = "tabs" })
	end
	if scr.mode ~= "rail" then
		table.insert(items, { name = "reset", rect = scr.reset, bleed = K.bleedOf(T.outline.thin, 0) })
	end
	return { items = items, cards = {}, frame = c.frame, mode = scr.mode }
end

function Panels.welcome(size: any, P: Params)
	local c = ctx(size, false, P, true)
	local c2 = table.clone(c)
	c2.w = c.bands.contentW - 2 * (if P.slots then 4 else 6)
	c2.x = c.bands.contentX + (if P.slots then 4 else 6)
	local rows = OfflineModel.layout(T, c.form, c.bands.contentH)
	local entries = {}
	if rows.scene > 0 then
		table.insert(entries, { name = "scene", h = rows.scene, kind = "tile" })
	end
	table.insert(entries, { name = "chips", h = rows.chipH + T.component.chip.edge, kind = "tile", w = math.min(c2.w, 300) })
	table.insert(entries, { name = "Collect", h = rows.btnH + T.edge.button, kind = "button" })
	local p2 = table.clone(P)
	p2.listGap = P.offlineGap
	return { items = list(c2 :: any, p2, entries :: any), cards = {}, frame = c.frame }
end

Panels.ALL = { "quests", "index", "daily", "goals", "settings", "map", "shop", "skills", "welcome" }

return Panels
