--!strict
-- approach11 (Cameron 21 Dec, iPad: "each part of the island like the pod shop or the teleports should have a UI popup
-- as you get closer to it, but less big, more as you walk over to it; it shouldn't take up so much of the screen"):
-- the rules for the one compact world label every interactable landmark gets (LandmarkLabels draws them). Pure Luau:
-- tests/approach11.spec.luau.
--
--   * fade and grow in as the player walks up: nothing beyond APPEAR studs, full at FULL studs;
--   * small on every screen: a pill of icon + at most 2 words (or icon + a number), its pixel size capped to a share of
--     the viewport, so a phone (844x390) and an iPad (1194x834 points) see the same small sign;
--   * only the NEAREST few show, one label per landmark (nearby pieces of one place, like the pod stands, share one);
--   * absent for anything the player has not unlocked (the caller passes hidden = true).

local LandmarkModel = {}

LandmarkModel.APPEAR = 30 -- studs: starts fading in here
LandmarkModel.FULL = 12 -- studs: fully shown from here in
LandmarkModel.MAX_SHOWN = 3 -- labels at once
LandmarkModel.MIN_SCALE = 0.8 -- size at the edge of APPEAR (grows to 1 at FULL)
LandmarkModel.MERGE = 20 -- studs: pieces of one landmark kind closer than this share a label

-- base pill, in points (UI units) at scale 1
LandmarkModel.H = 34
LandmarkModel.ICON = 26
LandmarkModel.PAD = 8
LandmarkModel.GAP = 6
LandmarkModel.TEXT = 18
LandmarkModel.CHAR_W = 0.56 -- heading font advance per character, share of TEXT
-- caps: the label's share of the viewport
LandmarkModel.MAX_W_SHARE = 0.17
LandmarkModel.MAX_H_SHARE = 0.085

-- 0 (absent) .. 1 (full) for a distance from the player
function LandmarkModel.alpha(d: number): number
	local a, f = LandmarkModel.APPEAR, LandmarkModel.FULL
	if d ~= d or d >= a then
		return 0
	end
	if d <= f then
		return 1
	end
	return (a - d) / (a - f)
end

-- snapped to 0.05 so a 10 Hz update only writes when the value moves
function LandmarkModel.step(d: number): number
	return math.floor(LandmarkModel.alpha(d) * 20 + 0.5) / 20
end

function LandmarkModel.scale(alpha: number): number
	local m = LandmarkModel.MIN_SCALE
	return m + (1 - m) * math.clamp(alpha, 0, 1)
end

-- At most 2 words (a number counts as a word): longer copy is cut, so no label can grow into a sentence.
function LandmarkModel.words(text: string): string
	local out: { string } = {}
	for w in string.gmatch(text, "%S+") do
		table.insert(out, w)
		if #out == 2 then
			break
		end
	end
	return table.concat(out, " ")
end

export type Size = { w: number, h: number, icon: number, text: number, fit: number }

-- The pill's full-scale size for `text` on a `vw` x `vh` viewport (points). `fit` (<= 1) is the factor the cap
-- applied; multiply by the distance scale for the drawn size.
function LandmarkModel.size(text: string, vw: number, vh: number): Size
	local M = LandmarkModel
	local n = #LandmarkModel.words(text)
	local textW = if n > 0 then math.ceil(n * M.TEXT * M.CHAR_W) else 0
	local w = M.PAD + M.ICON + (if n > 0 then M.GAP + textW else 0) + M.PAD + 4
	local h = M.H
	local fit = 1
	if vw > 0 and vh > 0 then
		fit = math.min(1, (vw * M.MAX_W_SHARE) / w, (vh * M.MAX_H_SHARE) / h)
	end
	return {
		w = math.floor(w * fit + 0.5),
		h = math.floor(h * fit + 0.5),
		icon = math.floor(M.ICON * fit + 0.5),
		text = math.max(11, math.floor(M.TEXT * fit + 0.5)),
		fit = fit,
	}
end

export type Item = { key: string, d: number, hidden: boolean? }

-- The keys to show: not hidden, alpha > 0, nearest first, at most MAX_SHOWN. `suppress` (optional) is a key whose
-- walk-up panel is open (the panel says it already).
function LandmarkModel.pick(items: { Item }, suppress: string?): { [string]: boolean }
	local live: { Item } = {}
	for _, it in items do
		if not it.hidden and it.key ~= suppress and LandmarkModel.alpha(it.d) > 0 then
			table.insert(live, it)
		end
	end
	table.sort(live, function(a, b)
		if a.d == b.d then
			return a.key < b.key
		end
		return a.d < b.d
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(#live, LandmarkModel.MAX_SHOWN) do
		out[live[i].key] = true
	end
	return out
end

-- Group points of one kind into landmarks: each point joins the first group whose centre is within MERGE studs.
-- points: { {x, y, z} } in a stable order; returns group index per point and the groups' centres (top y kept).
export type P = { x: number, y: number, z: number }
function LandmarkModel.group(points: { P }): ({ number }, { P })
	local centres: { P } = {}
	local sums: { { x: number, y: number, z: number, n: number, top: number } } = {}
	local of: { number } = {}
	for i, p in points do
		local hit = 0
		for g, c in centres do
			local dx, dz = p.x - c.x, p.z - c.z
			if math.sqrt(dx * dx + dz * dz) <= LandmarkModel.MERGE then
				hit = g
				break
			end
		end
		if hit == 0 then
			table.insert(sums, { x = 0, y = 0, z = 0, n = 0, top = -math.huge })
			table.insert(centres, { x = p.x, y = p.y, z = p.z })
			hit = #centres
		end
		local s = sums[hit]
		s.x += p.x
		s.z += p.z
		s.n += 1
		s.top = math.max(s.top, p.y)
		centres[hit] = { x = s.x / s.n, y = s.top, z = s.z / s.n }
		of[i] = hit
	end
	return of, centres
end

-- Rect overlap with a gap (screen points), for keeping a label off the HUD plates.
export type Rect = { x: number, y: number, w: number, h: number }
function LandmarkModel.clearOf(r: Rect, avoid: { Rect }, gap: number): boolean
	for _, a in avoid do
		if r.x < a.x + a.w + gap and a.x < r.x + r.w + gap and r.y < a.y + a.h + gap and a.y < r.y + r.h + gap then
			return false
		end
	end
	return true
end

return LandmarkModel
