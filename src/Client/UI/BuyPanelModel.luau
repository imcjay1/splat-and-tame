--!strict
-- Pure rules for the walk-up buy panel (16 Dec, Cameron: "having to press E for every single upgrade is so annoying").
-- No requires, no Roblox globals: Lune tests load it by path (the dock function comes in from PromptModel.dock). BuyPanel draws what this decides.
--   * layout: one card docked bottom-centre above the XP bar (PromptModel.dock), header row (icon, name and level, the
--     stat now and next, price chip) over a button row (Buy 1, Buy 10, Max), every button a 44 pt target;
--   * hold-to-buy: Buy 1 repeats while held, faster and faster;
--   * prediction: the level and price the panel shows at once, before the server answers (Costs.bulkBuy);
--   * batching: a run of buys becomes ONE toast ("Paint Power +10, now Lv 48") and one pop, after a short quiet gap.

local BuyPanelModel = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Item = { name: string, rect: Rect, bleed: { top: number, side: number, bottom: number } }
export type DockCtx = { viewW: number, viewH: number, form: string, compact: boolean?, xpTop: number, stickRight: number?, jumpLeft: number?, margin: number?, scale: number? }

------------------------------------------------------------------------ layout
-- onb2 (Cameron 21 Dec: "the popup doesn't show you the price for 1x or 10x, it should be red if you can't afford"):
-- every button is two lines, how many over what it costs, so no separate price chip. `one` (a new player's first
-- upgrade, an island portal) is a single wide button.
BuyPanelModel.PAD = 12
BuyPanelModel.IN = 8
BuyPanelModel.W = { 380, 420, 440 } -- phone, tablet, desktop (design px)
BuyPanelModel.ICON = 44
BuyPanelModel.HEAD = 48 -- header row height (two text lines beside the icon tile)
BuyPanelModel.BTN = { 60, 64, 64 } -- two lines of text; never under 44 pt on screen
BuyPanelModel.PHONE_BOTTOM = 6 -- phone: the XP bar steps aside while a card is up, so the card sits on the bottom edge

export type PanelRects = { card: Rect, icon: Rect, title: Rect, stat: Rect, buy1: Rect, buy10: Rect, max: Rect, items: { Item } }

local function pick(t: { number }, form: string): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

-- The line a buy card docks above: the XP bar's drawn top, or the screen's bottom edge on a compact phone.
function BuyPanelModel.dockTop(xpTop: number, viewH: number, compact: boolean?): number
	return if compact then viewH + BuyPanelModel.PHONE_BOTTOM else xpTop
end

function BuyPanelModel.layout(ctx: DockCtx, dock: (DockCtx, number, number) -> Rect, one: boolean?): PanelRects
	local P, IN = BuyPanelModel.PAD, BuyPanelModel.IN
	local btnH = math.max(pick(BuyPanelModel.BTN, ctx.form), math.ceil(44 / (ctx.scale or 1)))
	local h = P + BuyPanelModel.HEAD + IN + 3 + btnH + P
	local card = dock(ctx, pick(BuyPanelModel.W, ctx.form), h)
	local w = card.w
	local icon = { x = P, y = P, w = BuyPanelModel.ICON, h = BuyPanelModel.ICON }
	local textX = icon.x + icon.w + IN + 3
	local textW = w - P - textX
	local title = { x = textX, y = P, w = textW, h = 22 }
	local stat = { x = textX, y = P + 22 + IN - 2, w = textW, h = 20 }
	local by = P + BuyPanelModel.HEAD + IN + 3
	local bw = math.floor((w - 2 * P - 2 * (IN + 6)) / 3)
	local buy1 = { x = P, y = by, w = if one then w - 2 * P else bw, h = btnH }
	local buy10 = { x = P + bw + IN + 6, y = by, w = bw, h = btnH }
	local max = { x = P + 2 * (bw + IN + 6), y = by, w = bw, h = btnH }
	local B3, B2, B0 = { top = 3, side = 3, bottom = 3 }, { top = 2, side = 2, bottom = 2 }, { top = 0, side = 0, bottom = 0 }
	local items = {
		{ name = "icon", rect = icon, bleed = B2 },
		-- the name and the stat under it are one text block
		{ name = "text", rect = { x = textX, y = P, w = textW, h = stat.y + stat.h - P }, bleed = B0 },
		{ name = "buy1", rect = buy1, bleed = B3 },
	}
	if not one then
		table.insert(items, { name = "buy10", rect = buy10, bleed = B3 })
		table.insert(items, { name = "max", rect = max, bleed = B3 })
	end
	return { card = card, icon = icon, title = title, stat = stat, buy1 = buy1, buy10 = buy10, max = max, items = items }
end

------------------------------------------------------------------------ what each button says
export type Offer = { label: string, cost: number, ok: boolean }
-- Buy 1, Buy 10 (or the levels left when there are fewer) and Max: how many, the exact total, and whether the coins
-- cover it. Max shows what the coins buy now, and the next level's price when that is nothing.
function BuyPanelModel.offers(costs: Costs, upgrade: any, level: number, coins: number, maxWord: string): { one: Offer, ten: Offer, max: Offer }
	local _, c1 = costs.bulkBuy(upgrade, level, math.huge, 1, false)
	local n10, c10 = costs.bulkBuy(upgrade, level, math.huge, 10, false)
	local nm, cm = costs.bulkBuy(upgrade, level, coins, 0, false)
	return {
		one = { label = "x1", cost = c1, ok = c1 <= coins },
		ten = { label = "x" .. tostring(math.max(1, n10)), cost = c10, ok = c10 <= coins },
		max = { label = if nm > 0 then maxWord .. " x" .. tostring(nm) else maxWord, cost = if nm > 0 then cm else c1, ok = nm > 0 },
	}
end

------------------------------------------------------------------------ hold to buy
BuyPanelModel.HOLD_FIRST = 0.35 -- seconds before the first repeat
BuyPanelModel.HOLD_DECAY = 0.8 -- each repeat waits this much of the last wait
BuyPanelModel.HOLD_MIN = 0.13 -- fastest repeat (under BuyUpgrade's 8 a second limit)

-- The wait before repeat number n (1 = the first repeat after the press).
function BuyPanelModel.holdInterval(n: number): number
	return math.max(BuyPanelModel.HOLD_MIN, BuyPanelModel.HOLD_FIRST * BuyPanelModel.HOLD_DECAY ^ math.max(0, n - 1))
end

------------------------------------------------------------------------ prediction
export type Costs = { upgradeCost: (any, number) -> number, upgradeValue: (any, number) -> number, bulkBuy: (any, number, number, number, boolean?) -> (number, number) }

-- What a press of `want` (0 = Max) does right now, before the server answers: the levels bought and the coins spent.
-- Same rule as the server (Costs.bulkBuy, strict), so a refused Buy 10 predicts 0.
function BuyPanelModel.predict(costs: Costs, upgrade: any, level: number, coins: number, want: number): (number, number)
	return costs.bulkBuy(upgrade, level, coins, want, true)
end

------------------------------------------------------------------------ batching
BuyPanelModel.QUIET = 0.6 -- seconds with no new buy before the batch toasts

export type Batch = { id: string?, name: string, count: number, level: number, lastAt: number }

function BuyPanelModel.newBatch(): Batch
	return { id = nil, name = "", count = 0, level = 0, lastAt = 0 }
end

-- Add a confirmed buy. Returns a finished batch to toast now when the upgrade changed (the old one is flushed).
function BuyPanelModel.add(b: Batch, id: string, name: string, count: number, newLevel: number, now: number): Batch?
	local out: Batch? = nil
	if b.id ~= nil and b.id ~= id and b.count > 0 then
		out = table.clone(b)
		b.count = 0
	end
	b.id, b.name = id, name
	b.count += count
	b.level = math.max(if b.count == count then 0 else b.level, newLevel)
	b.lastAt = now
	return out
end

-- The batch to toast if it has been quiet long enough (and resets it), else nil.
function BuyPanelModel.due(b: Batch, now: number, force: boolean?): Batch?
	if b.count > 0 and (force or now - b.lastAt >= BuyPanelModel.QUIET) then
		local out = table.clone(b)
		b.count = 0
		return out
	end
	return nil
end

function BuyPanelModel.toastText(template: string, b: Batch): string
	local s = string.gsub(template, "{upgrade}", b.name)
	s = string.gsub(s, "{count}", tostring(b.count))
	s = string.gsub(s, "{level}", tostring(b.level))
	return s
end

return BuyPanelModel
