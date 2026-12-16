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
BuyPanelModel.PAD = 12
BuyPanelModel.IN = 8
BuyPanelModel.W = { 360, 400, 420 } -- phone, tablet, desktop (design px)
BuyPanelModel.ICON = 40
BuyPanelModel.HEAD = 51 -- header row height (two text lines; the icon tile and its outline fit with the 8 pt gap)
BuyPanelModel.PRICE_W = 88
BuyPanelModel.BTN = 44 -- design px floor; scaled to 44 pt

export type PanelRects = { card: Rect, icon: Rect, title: Rect, stat: Rect, price: Rect, buy1: Rect, buy10: Rect, max: Rect, items: { Item } }

local function pick(t: { number }, form: string): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

function BuyPanelModel.layout(ctx: DockCtx, dock: (DockCtx, number, number) -> Rect): PanelRects
	local P, IN = BuyPanelModel.PAD, BuyPanelModel.IN
	local btnH = math.max(BuyPanelModel.BTN, math.ceil(44 / (ctx.scale or 1)))
	local h = P + BuyPanelModel.HEAD + IN + btnH + P
	local card = dock(ctx, pick(BuyPanelModel.W, ctx.form), h)
	local w = card.w
	local icon = { x = P, y = P + 2, w = BuyPanelModel.ICON, h = BuyPanelModel.ICON }
	local price = { x = w - P - BuyPanelModel.PRICE_W, y = P + 8, w = BuyPanelModel.PRICE_W, h = 28 }
	local textX = icon.x + icon.w + IN + 3
	local textW = price.x - IN - 2 - textX
	local title = { x = textX, y = P, w = textW, h = 22 }
	local stat = { x = textX, y = P + 22 + IN, w = textW, h = 18 }
	local by = P + BuyPanelModel.HEAD + IN
	local bw = math.floor((w - 2 * P - 2 * (IN + 6)) / 3)
	local buy1 = { x = P, y = by, w = bw, h = btnH }
	local buy10 = { x = P + bw + IN + 6, y = by, w = bw, h = btnH }
	local max = { x = P + 2 * (bw + IN + 6), y = by, w = bw, h = btnH }
	local B3, B2, B0 = { top = 3, side = 3, bottom = 3 }, { top = 2, side = 2, bottom = 2 }, { top = 0, side = 0, bottom = 0 }
	return {
		card = card, icon = icon, title = title, stat = stat, price = price, buy1 = buy1, buy10 = buy10, max = max,
		items = {
			{ name = "icon", rect = icon, bleed = B2 },
			{ name = "title", rect = title, bleed = B0 },
			{ name = "stat", rect = stat, bleed = B0 },
			{ name = "price", rect = price, bleed = B2 },
			{ name = "buy1", rect = buy1, bleed = B3 },
			{ name = "buy10", rect = buy10, bleed = B3 },
			{ name = "max", rect = max, bleed = B3 },
		},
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
