--!strict
-- The HUD buff chip: total pet buffs as short text. Pure; names and number format come from the caller.

local BuffModel = {}

-- Traits in the order the chip lists them when space is short: income first, then the rest.
BuffModel.order = { "Coins", "Luck", "Paint", "Speed", "Reach" }

-- Whole percent, no clamp (Paint can pass 100). 0.245 -> 25.
function BuffModel.percent(fraction: number): number
	return math.floor(math.max(fraction, 0) * 100 + 0.5)
end

export type Entry = { trait: string, percent: number }

-- Non-zero traits, strongest first within the fixed order's ties.
function BuffModel.entries(buffs: { [string]: number }?): { Entry }
	local out: { Entry } = {}
	if not buffs then
		return out
	end
	for _, trait in BuffModel.order do
		local p = BuffModel.percent(buffs[trait] or 0)
		if p > 0 then
			table.insert(out, { trait = trait, percent = p })
		end
	end
	return out
end

-- Chip text. `names` maps trait -> shown name. Shows at most `maxShown` traits and "+N more" for the rest.
function BuffModel.text(buffs: { [string]: number }?, names: { [string]: string }, maxShown: number, moreTemplate: string): string?
	local list = BuffModel.entries(buffs)
	if #list == 0 then
		return nil
	end
	local parts: { string } = {}
	for i = 1, math.min(#list, maxShown) do
		table.insert(parts, string.format("%s +%d%%", names[list[i].trait] or list[i].trait, list[i].percent))
	end
	local text = table.concat(parts, "  ")
	if #list > maxShown then
		local more = string.gsub(moreTemplate, "{n}", tostring(#list - maxShown))
		text ..= "  " .. more
	end
	return text
end

------------------------------------------------------------------------ placement
export type Rect = { x: number, y: number, w: number, h: number }
BuffModel.CHIP_H = 28
BuffModel.MIN_W = 84

-- Where the chip sits among the HUD blocks (all design px, `r` is Layout.hud's result). Landscape: in the pen chip's
-- row, left of it, in the free space between the coins pill and the chips. Portrait: under the stage strip, right of
-- the side buttons. nil when there is not room for at least MIN_W, so it never overlaps another block.
function BuffModel.place(landscape: boolean, viewW: number, marginRight: number, gap: number, r: { coins: Rect, pen: Rect, strip: Rect, side: Rect }): Rect?
	local h = BuffModel.CHIP_H
	-- pass 7: the Paintbox HUD has no standing buff chip (pet boosts live in the Pets panel); its layout retires the
	-- pen chip to a zero rect, which is the signal
	if r.pen.w <= 0 then
		return nil
	end
	if landscape then
		local right = r.pen.x - gap
		local left = r.coins.x + r.coins.w + gap
		local w = math.min(160, right - left)
		if w < BuffModel.MIN_W then
			return nil
		end
		return { x = right - w, y = r.pen.y + math.floor((r.pen.h - h) / 2), w = w, h = h }
	end
	local left = r.side.x + r.side.w + gap
	local right = viewW - marginRight
	local w = math.min(190, right - left)
	if w < BuffModel.MIN_W then
		return nil
	end
	return { x = right - w, y = r.strip.y + r.strip.h + gap, w = w, h = h }
end

-- How many traits fit the chip text at this width (about 74 px per "Coins +12%" item at the small label size).
function BuffModel.fitCount(width: number): number
	return math.clamp(math.floor((width - 40) / 74), 1, 3)
end

return BuffModel
