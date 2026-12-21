--!strict
-- Where the unlock moment's pieces sit, in design px (docs/unlock_moments.md). Pure: no requires, no Roblox types.
-- stage() lays out the full-screen moment and says which part of the screen is left for the animal, and the camera
-- frames the animal inside that gap, so the two can never overlap. sticker() seats the small ribbon above a head.

local CinematicLayout = {}

export type Rect = { x: number, y: number, w: number, h: number } -- x, y: top left
export type Stage = {
	word: Rect,
	wordSize: number, -- glyph px
	ribbon: Rect,
	nameSize: number,
	chips: Rect,
	skip: Rect,
	centreY: number, -- share of the screen height where the animal's middle goes
	fill: number, -- share of the screen height its body may take
	fillW: number, -- share of the screen width its body may take
}

CinematicLayout.CHIP_H = 34
CinematicLayout.GAP = 10
CinematicLayout.SKIP = { w = 112, h = 48 }
CinematicLayout.STAMP = 20 -- px the NEW stamp stands above the ribbon

-- vw, vh: the screen in design px. top, bottom: px at the edges that belong to the device or Roblox. letters: how long
-- the tier word is. mega: the type scale's biggest size here.
function CinematicLayout.stage(vw: number, vh: number, top: number, bottom: number, letters: number, mega: number): Stage
	local portrait = vh > vw
	local wordSize = math.floor(math.min(mega, vw * 0.88 / (math.max(letters, 4) * 0.66)))
	local wordH = wordSize * 1.25
	local wordW = math.min(vw * 0.94, math.max(letters, 4) * wordSize * 0.66 * 1.3) -- with its splat
	local wordY = math.max(top + 6, (if portrait then 0.17 else 0.15) * vh - wordH / 2)
	local ribbonW = math.min(vw * 0.78, 440) -- its tails reach 35 px further on both sides
	local ribbonH = if vh < 480 then 52 else 64
	local chipH = CinematicLayout.CHIP_H
	local lowest = vh - bottom - 8 - chipH - CinematicLayout.GAP - 8 - ribbonH -- 8: the ribbon's block edge
	local ribbonY = math.min((if portrait then 0.70 else 0.74) * vh - ribbonH / 2, lowest)
	local chipsW = math.min(vw - 24, 380)
	local skip = CinematicLayout.SKIP
	local zoneTop = wordY + wordH + 6
	local zoneBottom = ribbonY - CinematicLayout.STAMP - 6
	local zone = math.max(zoneBottom - zoneTop, 40)
	return {
		word = { x = (vw - wordW) / 2, y = wordY, w = wordW, h = wordH },
		wordSize = wordSize,
		ribbon = { x = (vw - ribbonW) / 2, y = ribbonY, w = ribbonW, h = ribbonH },
		nameSize = if ribbonH < 60 then 28 else 34,
		chips = { x = (vw - chipsW) / 2, y = ribbonY + ribbonH + 8 + CinematicLayout.GAP, w = chipsW, h = chipH },
		-- upright: in the middle under the plates, clear of the thumbstick and the jump button. Sideways: top right
		skip = if portrait
			then { x = (vw - skip.w) / 2, y = math.min(ribbonY + ribbonH + 8 + CinematicLayout.GAP + chipH + 26, vh - bottom - skip.h - 8), w = skip.w, h = skip.h }
			else { x = vw - skip.w - 12, y = top + 8, w = skip.w, h = skip.h },
		centreY = (zoneTop + zoneBottom) / 2 / vh,
		fill = math.clamp(zone * 0.8 / vh, 0.18, 0.4),
		fillW = if portrait then 0.72 else 0.4,
	}
end

-- Top-left of a w x h sticker whose bottom middle sits at (px, py), kept whole on the screen. A point behind the
-- camera gets the middle of the upper half, so the news is never lost. avoid: the coin bar; the sticker steps the
-- shortest way clear of it, right, left or down.
function CinematicLayout.sticker(px: number, py: number, inFront: boolean, w: number, h: number, vw: number, vh: number, top: number, avoid: Rect?): (number, number)
	local e = 8
	if not inFront then
		px, py = vw / 2, vh * 0.45
	end
	local x = math.clamp(px - w / 2, e, math.max(e, vw - w - e))
	local y = math.clamp(py - h, top + e, math.max(top + e, vh - h - e))
	if avoid and x < avoid.x + avoid.w + e and x + w > avoid.x - e and y < avoid.y + avoid.h + e and y + h > avoid.y - e then
		local right, left, down = avoid.x + avoid.w + e, avoid.x - w - e, avoid.y + avoid.h + e
		local bestX, bestY, best = x, y, math.huge
		if right + w <= vw - e and right - x < best then
			bestX, bestY, best = right, y, right - x
		end
		if left >= e and x - left < best then
			bestX, bestY, best = left, y, x - left
		end
		if down + h <= vh - e and down - y < best then
			bestX, bestY = x, down
		end
		return bestX, bestY
	end
	return x, y
end

-- Lays letters out side by side. widths: px of each glyph at the wanted size. Returns each one's centre from the
-- middle of the word, the total width and the factor the size must shrink by to fit maxW.
function CinematicLayout.letters(widths: { number }, maxW: number): ({ number }, number, number)
	local sum = 0
	for _, w in widths do
		sum += w
	end
	local k = if sum > maxW and sum > 0 then maxW / sum else 1
	local out: { number } = {}
	local x = -sum * k / 2
	for _, w in widths do
		table.insert(out, x + w * k / 2)
		x += w * k
	end
	return out, sum * k, k
end

return CinematicLayout
