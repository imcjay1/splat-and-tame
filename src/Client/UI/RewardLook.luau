--!strict
-- Pass 9: the size and layout of the combined Rewards card (RewardCard.luau draws it). Pure maths so Lune can run the
-- spacing walker over it. The card is sized to its content (no empty paper), centred, and never taller than the
-- space left clear of the HUD; rows that do not fit scroll inside the card.

local RewardLook = {}

RewardLook.PAD = 16 -- card edge to content (cards sit 12 pt from drawn edges; the ink and block edge take the rest)
RewardLook.GAP = 12 -- between siblings, clear of the ink outline on both
RewardLook.ROW_H = 48 -- a reward row: icon, title and line (a touch target when it is the "+N more" row)
RewardLook.HEAD_H = 34
RewardLook.MORE_H = 44 -- the "+N more" button is a touch target
RewardLook.TOTALS_H = 28
RewardLook.BUTTON_H = 48
-- What each piece draws past its rect (ink outline, block edge): text and the inset rows draw nothing, the "+N more" well a
-- thin outline, the Continue button its outline and block edge. The spacing walker measures drawn bounds.
RewardLook.BLEED = { text = { top = 0, side = 0, bottom = 0 }, well = { top = 2, side = 2, bottom = 2 }, button = { top = 3, side = 3, bottom = 8 } }

export type Rect = { x: number, y: number, w: number, h: number }
export type Layout = {
	card: { w: number, h: number },
	head: Rect, rows: Rect, more: Rect?, totals: Rect?, button: Rect,
	visibleRows: number, scrolls: boolean,
}

function RewardLook.cardWidth(viewW: number, form: string?): number
	local share = if form == "desktop" then 0.28 elseif form == "tablet" then 0.38 else 0.50
	return math.clamp(math.floor(viewW * share), 300, 400)
end

-- `rowCount` rows to show of which `more` more are folded; `hasTotals` when any coins or gems are summed.
-- `maxH` is the tallest the card may be (design px, already clear of the HUD).
function RewardLook.layout(viewW: number, maxH: number, form: string?, rowCount: number, more: number, hasTotals: boolean): Layout
	local P, G = RewardLook.PAD, RewardLook.GAP
	local w = RewardLook.cardWidth(viewW, form)
	local innerW = w - 2 * P
	local fixed = P + RewardLook.HEAD_H + G + G + RewardLook.BUTTON_H + P -- a gap above the rows and one below
	if hasTotals then
		fixed += RewardLook.TOTALS_H + G
	end
	if more > 0 then
		fixed += RewardLook.MORE_H + G
	end
	local perRow = RewardLook.ROW_H + G
	local want = math.max(1, rowCount)
	local fit = math.max(1, math.floor((maxH - fixed + G) / perRow))
	local visible = math.min(want, fit)
	local rowsH = visible * RewardLook.ROW_H + (visible - 1) * G
	local y = P
	local head = { x = P, y = y, w = innerW, h = RewardLook.HEAD_H }
	y += RewardLook.HEAD_H + G
	local rows = { x = P, y = y, w = innerW, h = rowsH }
	y += rowsH + G
	local moreRect: Rect? = nil
	if more > 0 then
		moreRect = { x = P, y = y, w = innerW, h = RewardLook.MORE_H }
		y += RewardLook.MORE_H + G
	end
	local totals: Rect? = nil
	if hasTotals then
		totals = { x = P, y = y, w = innerW, h = RewardLook.TOTALS_H }
		y += RewardLook.TOTALS_H + G
	end
	local button = { x = P, y = y, w = innerW, h = RewardLook.BUTTON_H }
	y += RewardLook.BUTTON_H + P
	return { card = { w = w, h = y }, head = head, rows = rows, more = moreRect, totals = totals, button = button, visibleRows = visible, scrolls = want > visible }
end

-- Row interiors (card-local): icon at the left, text beside it.
function RewardLook.rowIcon(rowH: number): number
	return rowH - 12
end

return RewardLook
