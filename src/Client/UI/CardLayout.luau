--!strict
-- Pure height of the tier card from its visible rows. The card used to be AutomaticSize.Y with scale-sized FillBg and
-- ShineLayer children, which fed back into the size and could leave a Common card at 328 px with 124 px of content
-- (QA 11 Dec retest 2 issue 6). The card is now sized from this sum, so nothing inside it can change its height.

local CardLayout = {}

CardLayout.PAD_TOP = 12
CardLayout.PAD_BOTTOM = 18 -- 14 left the last line ("+2/s") on the card edge (QA pass 9 m3)
CardLayout.GAP = 2

-- rows: heights in px of the rows that are visible, in layout order.
function CardLayout.height(rows: { number }): number
	local sum = CardLayout.PAD_TOP + CardLayout.PAD_BOTTOM
	for i, h in rows do
		sum += h
		if i > 1 then
			sum += CardLayout.GAP
		end
	end
	return sum
end

-- Centre y for the card: 30 percent down, never higher than `safeTop` (below the coins pill and the toast rows) plus
-- half its own height. Uses the card's real height, so it no longer overlaps the second toast row.
function CardLayout.centreY(vh: number, cardH: number, safeTop: number): number
	return math.max(0.30 * vh, safeTop + cardH / 2 + 4)
end

-- Where the tame's coins start while the tier card shows (QA pass 9 m3: they rose through the card's last line).
-- from: the creature on screen or nil; card: the card's rect, screen px. A start outside the card (and not under it)
-- is kept; otherwise the coins start `gap` px beside the card, on the creature's side (the right without one), level
-- with the card's middle.
function CardLayout.coinStart(from: { x: number, y: number }?, card: { x: number, y: number, w: number, h: number }, gap: number): { x: number, y: number }
	local cx = card.x + card.w / 2
	if from then
		local beside = from.x < card.x - gap or from.x > card.x + card.w + gap
		if beside or from.y < card.y then
			return from
		end
	end
	local left = from ~= nil and from.x < cx
	return { x = if left then card.x - gap else card.x + card.w + gap, y = card.y + card.h / 2 }
end

export type Span = { top: number, bottom: number }

-- Centre y for the unlock ribbon. It keeps `base` unless it would overlap the tier card; then it moves below the
-- card, or above it when there is no room below, so the island name is never covered (QA 11 Dec retest 2 issue 6).
function CardLayout.ribbonCentre(base: number, ribbonH: number, card: Span?, vh: number, safeTop: number): number
	if not card then
		return base
	end
	local half = ribbonH / 2
	local gap = 6
	if base + half <= card.top - gap or base - half >= card.bottom + gap then
		return base
	end
	local below = card.bottom + gap + half
	local above = card.top - gap - half
	if below + half + 8 <= vh then
		return below
	elseif above - half >= safeTop then
		return above
	end
	return below
end

return CardLayout
