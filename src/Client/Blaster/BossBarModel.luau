--!strict
-- Boss bar model (creatures/big1). While you fight a big creature or an Alpha, a bar pinned top-centre shows
-- its name and paint percentage, under the coin plate and stage banner and clear of the HUD. Pure (Lune-tested):
-- which creature to show, the percentage text, and where the bar's top edge goes given the HUD blocks it must
-- clear. The runtime lives in HealthRing (same per-frame handler, so no new one).

local BossBarModel = {}

BossBarModel.FIGHT_SECONDS = 6 -- a hit within this long counts as fighting it
BossBarModel.AIM_COUNTS = true -- aiming at it also counts
BossBarModel.BIG_RADIUS = 5 -- hit radius (studs) from which an ordinary creature gets the bar too
BossBarModel.GAP = 8 -- px under the lowest HUD block it must clear
BossBarModel.MIN_TOP = 64 -- px: never higher than this (Roblox top bar plus margin)

export type Cand = {
	key: any,
	alpha: boolean,
	radius: number, -- hit-volume horizontal radius
	paint: number, -- 0..1
	lastHitAge: number?, -- seconds since our last hit on it (nil = never)
	aimed: boolean,
	dist: number,
}

function BossBarModel.qualifies(c: Cand): boolean
	if c.paint >= 1 then
		return false
	end
	if not (c.alpha or c.radius >= BossBarModel.BIG_RADIUS) then
		return false
	end
	local hit = c.lastHitAge ~= nil and c.lastHitAge <= BossBarModel.FIGHT_SECONDS
	return hit or (BossBarModel.AIM_COUNTS and c.aimed)
end

-- The creature to show: Alphas first, then the one hit most recently, then the nearest.
function BossBarModel.pick(cands: { Cand }): Cand?
	local best: Cand? = nil
	local function score(c: Cand): number
		return (if c.alpha then 0 else 1000) + (c.lastHitAge or 100) * 10 + c.dist * 0.01
	end
	for _, c in cands do
		if BossBarModel.qualifies(c) and (best == nil or score(c) < score(best)) then
			best = c
		end
	end
	return best
end

-- Whole-number percent painted, never 100 before the tame lands.
function BossBarModel.percent(paint: number): number
	if paint ~= paint then
		return 0
	end
	local p = math.floor(math.clamp(paint, 0, 1) * 100)
	if paint < 1 and p >= 100 then
		p = 99
	end
	return p
end

export type Rect = { x: number, y: number, w: number, h: number }

-- Top edge (px) for a bar of width barW centred on a screen of width screenW: under every HUD block in the top
-- 40% of the screen (screenH) that overlaps its horizontal span, at least MIN_TOP. Blocks lower down (XP bar,
-- fire button) are not above it, so they never push it down.
function BossBarModel.top(blocks: { Rect }, screenW: number, barW: number, screenH: number?): number
	local left, right = (screenW - barW) / 2, (screenW + barW) / 2
	local limit = (screenH or math.huge) * 0.4
	local y = BossBarModel.MIN_TOP
	for _, r in blocks do
		if r.w > 0 and r.h > 0 and r.y < limit and r.x < right and r.x + r.w > left then
			y = math.max(y, r.y + r.h + BossBarModel.GAP)
		end
	end
	return math.floor(y + 0.5)
end

-- The HUD blocks that are not buttons, so HudRects.list never reports them: the coin plate and the stage banner
-- (Layout.hud rects, design px). The bar sat underneath the coin plate without these (pre-publish 1, Studio v167).
function BossBarModel.plateBlocks(hud: any): { Rect }
	local out: { Rect } = {}
	if type(hud) == "table" then
		for _, key in { "coins", "stage" } do
			local r = hud[key]
			if type(r) == "table" and r.w > 0 and r.h > 0 then
				table.insert(out, { x = r.x, y = r.y, w = r.w, h = r.h })
			end
		end
	end
	return out
end

-- Bar width: 46% of the screen, between 220 and 420 px.
function BossBarModel.width(screenW: number): number
	return math.floor(math.clamp(screenW * 0.46, 220, 420))
end

return BossBarModel
