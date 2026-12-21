--!strict
-- Pass 11 pet popups (ui/petpop11): the pure rules behind PetPopup, the one world-anchored popup that sits above an
-- animal (Cameron 21 Dec: "the luck pop up should show above the animal, not on top of the screen; same for any
-- other pet UI"). Lune-tested (tests/petpop11.spec.luau):
--   * look(kind, tier)    how big, how long and how loud each popup is; Gold < Rainbow < Cosmic, jackpot on top.
--   * pickAnchor(cands)   which model the popup sits on: the following pet, the tamed creature (kept alive as a
--                          client clone for the popup's life), a pen copy close by, a clone where it was last seen,
--                          a clone beside the player (a hatched pet), and only with no model at all the character.
--   * queue               one visible per pet (the rest wait behind it, best first), at most 3 world popups at once.
--   * billboard(viewH)    the BillboardGui's size (a pixel part plus a small part in studs) so it reads on phone
--                          through PC, near or far.
-- Wordless: icons and numbers only (a 7-year-old with the sound off).

local PetPopupModel = {}

PetPopupModel.MAX_VISIBLE = 3 -- world popups on screen at once
PetPopupModel.MAX_WAITING = 3 -- per pet, behind the one showing
PetPopupModel.MAX_DIST = 140 -- studs: an anchor further than this is treated as gone
PetPopupModel.REF_DIST = 24 -- studs: the distance the popup's target pixel size is set for

-- every kind a producer may show (tests/petpop11 checks each producer uses one of these)
PetPopupModel.KINDS = { "luck", "jackpot", "shiny", "new", "hatch", "caught" }

local TIER_RANK: { [string]: number } = { Normal = 0, Gold = 1, Rainbow = 2, Cosmic = 3 }
PetPopupModel.TIER_RANK = TIER_RANK

export type Look = {
	size: number, -- badge diameter in design px at REF_DIST
	peak: number, -- pop-in overshoot scale
	hold: number, -- seconds shown after landing
	sparkles: number, -- sparkle burst on land
	rays: boolean, -- rotating rays behind the icon
	raySeconds: number, -- seconds per ray turn (smaller = faster)
	rim: number, -- tier-coloured rim glow thickness (px)
	rainbow: boolean, -- the rim and rays cycle a rainbow gradient
	starfield: boolean, -- twinkling stars behind (Cosmic)
	stars: number,
	bob: number, -- px of gentle bob while shown
	spin: boolean, -- ticks through the tier colours before landing (Luck.spinPlan)
	count: boolean, -- counts the multiplier up (x1.5 / x2.5 / x4)
	flyTo: string, -- "pet" (shrink into the animal) or "pets" (fly to the HUD Pets button)
	landSound: string, -- Sounds key on landing (a missing key plays nothing)
	shake: boolean,
	screenFlash: number, -- 0 none; screen-level flash peak (not a card)
	punch: boolean, -- a quick scale punch of the badge on landing (the repeat-catch beat)
}

local function base(): Look
	return {
		size = 92, peak = 1.25, hold = 1.3, sparkles = 8, rays = false, raySeconds = 4, rim = 4, rainbow = false,
		starfield = false, stars = 0, bob = 4, spin = false, count = false, flyTo = "pet", landSound = "Reveal",
		shake = false, screenFlash = 0, punch = false,
	}
end

-- The look per kind and tier. Escalation: every step up is bigger, holds longer, throws more sparkles and spins its
-- rays faster; Rainbow cycles colours, Cosmic adds a starfield. The jackpot is its tier's look plus one more step.
function PetPopupModel.look(kind: string, tier: string?, rarityRank: number?): Look
	local l = base()
	local rank = TIER_RANK[tier or "Normal"] or 0
	if kind == "caught" then
		-- a repeat catch: quick but satisfying (pass 11 QA3: it read as flat): "+1" with a punch, a sparkle burst
		-- and the tame pop, smaller than any new-pet or luck beat
		l.size = 80
		l.peak = 1.35
		l.hold = 1.1
		l.sparkles = 10
		l.bob = 3
		l.landSound = "tameCommon"
		l.punch = true
		return l
	elseif kind == "new" or kind == "hatch" then
		l.flyTo = "pets"
		l.rays = true
		l.sparkles = 12
		l.size = 100
		l.hold = 1.5
	elseif kind == "shiny" then
		l.rays = true
		l.sparkles = 16
		l.size = 100
		l.hold = 1.5
	elseif kind == "luck" or kind == "jackpot" then
		l.spin = rank > 0
		l.count = rank > 0
		l.rays = rank > 0
		l.landSound = if rank >= 3 then "Jackpot" elseif rank == 2 then "LuckLand_Rainbow" else "LuckLand_Gold"
	end
	if rank > 0 then
		-- Gold 1, Rainbow 2, Cosmic 3: each tier strictly bigger than the last
		l.size = math.max(l.size, 96 + 16 * rank)
		l.peak = 1.25 + 0.1 * rank
		l.hold = math.max(l.hold, 1.2 + 0.6 * rank)
		l.sparkles = math.max(l.sparkles, 10 + 10 * rank)
		l.raySeconds = 4.5 - rank
		l.rim = 4 + 2 * rank
		l.rainbow = rank >= 2
		l.starfield = rank >= 3
		l.stars = if rank >= 3 then 14 else 0
		l.bob = 4 + rank
		l.shake = rank >= 2
		l.screenFlash = if rank >= 2 then 0.25 + 0.15 * (rank - 2) else 0
	end
	-- a rarer pet (Common 1 .. Secret 7) is a bigger moment too: a little larger, more sparkles, faster rays
	local rr = math.clamp(rarityRank or 1, 1, 7) - 1
	if rr > 0 and kind ~= "caught" then
		l.size += 3 * rr
		l.sparkles += 2 * rr
		l.hold += 0.1 * rr
		l.raySeconds = math.max(1, l.raySeconds - 0.25 * rr)
		l.rays = true
	end
	if kind == "jackpot" then
		l.size += 16
		l.peak += 0.1
		l.hold += 0.6
		l.sparkles += 12
		l.raySeconds = math.max(1, l.raySeconds - 0.5)
		l.shake = true
		l.screenFlash = math.max(l.screenFlash, 0.45)
		l.landSound = "Jackpot"
		l.stars = math.max(l.stars, 8)
		l.starfield = true
	end
	return l
end

-- The spin's tick colours land on the result; the multiplier counts up in `steps` beats, easing out.
function PetPopupModel.countSteps(target: number, steps: number): { number }
	local out = {}
	local n = math.max(1, math.floor(steps))
	for i = 1, n do
		local k = i / n
		local e = 1 - (1 - k) ^ 3
		table.insert(out, 1 + (target - 1) * e)
	end
	out[n] = target
	return out
end

-- "x1.5", "x2.5", "x4": one decimal, no trailing ".0".
function PetPopupModel.multText(v: number): string
	local r = math.floor(v * 10 + 0.5) / 10
	if r == math.floor(r) then
		return "x" .. tostring(math.floor(r))
	end
	return "x" .. string.format("%.1f", r)
end

------------------------------------------------------------------------ anchor
export type Cand = { kind: string, dist: number, onScreen: boolean }

-- preference order; "character" is the fallback and is never preferred over a real animal on screen
PetPopupModel.ANCHOR_ORDER = { "stage", "follow", "live", "pen", "snap", "beside" }

-- stage: the reveal's own stand-in, always first (one animal on screen, live11).
-- The candidate to sit on (its index in cands) and whether that is the fallback. follow: the pet following the
-- player; live: the tamed creature still in the world (PetPopup clones it so it outlives the server's removal); pen:
-- a pen copy; snap: a clone where the creature was last seen; beside: a clone next to the player (a hatched pet with
-- no model near). Each must be on screen and within MAX_DIST. Only when there is no model at all does the player's
-- character take the popup (fallback = true).
function PetPopupModel.pickAnchor(cands: { Cand }): (number?, boolean)
	for _, kind in PetPopupModel.ANCHOR_ORDER do
		local best: number? = nil
		for i, c in cands do
			if c.kind == kind and c.onScreen and c.dist <= PetPopupModel.MAX_DIST then
				if best == nil or c.dist < cands[best].dist then
					best = i
				end
			end
		end
		if best then
			return best, false
		end
	end
	for i, c in cands do
		if c.kind == "character" then
			return i, true
		end
	end
	return nil, true
end

------------------------------------------------------------------------ queue
export type Item = { kind: string, tier: string?, [string]: any }
export type Queue = { active: { [string]: boolean }, count: number, waiting: { [string]: { Item } }, order: { string }, seen: { [string]: boolean }, seenOrder: { string } }

function PetPopupModel.newQueue(): Queue
	return { active = {}, count = 0, waiting = {}, order = {}, seen = {}, seenOrder = {} }
end

local function rankOf(it: Item): number
	local r = TIER_RANK[it.tier or "Normal"] or 0
	return r + (if it.kind == "jackpot" then 10 else 0)
end

-- true the first time this (pet, kind) is offered: the same tame can reach two producers (the TameResult event and
-- the hatch screen), and a pet never gets the same popup twice. Remembers the last 64.
function PetPopupModel.firstTime(q: Queue, key: string, kind: string): boolean
	local id = key .. ":" .. kind
	if q.seen[id] then
		return false
	end
	q.seen[id] = true
	table.insert(q.seenOrder, id)
	if #q.seenOrder > 64 then
		q.seen[table.remove(q.seenOrder, 1) :: string] = nil
	end
	return true
end

-- "show": start it now. "queued": it waits behind this pet's popup or the 3-at-once cap. "dropped": this pet already
-- has MAX_WAITING better ones waiting.
function PetPopupModel.push(q: Queue, key: string, item: Item): string
	if not q.active[key] and q.count < PetPopupModel.MAX_VISIBLE and (q.waiting[key] == nil or #q.waiting[key] == 0) then
		q.active[key] = true
		q.count += 1
		return "show"
	end
	if item.kind == "caught" then
		return "dropped" -- a repeat catch is only worth showing now; it never waits
	end
	local list = q.waiting[key]
	if list == nil then
		list = {}
		q.waiting[key] = list
		table.insert(q.order, key)
	end
	table.insert(list, item)
	table.sort(list, function(a, b)
		return rankOf(a) > rankOf(b)
	end)
	if #list > PetPopupModel.MAX_WAITING then
		local dropped = table.remove(list)
		return if dropped == item then "dropped" else "queued"
	end
	return "queued"
end

-- A popup for `key` has gone. Returns the next (key, item) to show, if any: this pet's next one first, else the
-- oldest other pet that is waiting.
function PetPopupModel.finish(q: Queue, key: string): (string?, Item?)
	if q.active[key] then
		q.active[key] = nil
		q.count -= 1
	end
	if q.count >= PetPopupModel.MAX_VISIBLE then
		return nil, nil
	end
	local function take(k: string): Item?
		local list = q.waiting[k]
		if list and #list > 0 and not q.active[k] then
			local it = table.remove(list, 1)
			if #list == 0 then
				q.waiting[k] = nil
				local i = table.find(q.order, k)
				if i then
					table.remove(q.order, i)
				end
			end
			q.active[k] = true
			q.count += 1
			return it
		end
		return nil
	end
	local mine = take(key)
	if mine then
		return key, mine
	end
	for _, k in table.clone(q.order) do
		local it = take(k)
		if it then
			return k, it
		end
	end
	return nil, nil
end

------------------------------------------------------------------------ sizing
export type Board = { studs: number, offset: number, px: number }

PetPopupModel.NEAR = 6 -- studs: the closest the camera gets to a pet it is looking at

-- BillboardGui size = UDim2.new(studs, offset, studs, offset): a fixed pixel part (offset) so it never shrinks
-- below a readable size far away, plus a small part in studs (scale) so nearer pets read a little bigger. Clamped by
-- construction: at NEAR it is at most 45% of the screen height, far away never under 72 px. viewH in px, fov the
-- camera's vertical field of view in degrees; px is the size at REF_DIST.
function PetPopupModel.billboard(viewH: number, fovDeg: number, look: Look?): Board
	local h = math.max(viewH, 200)
	local want = math.clamp(h * 0.17, 80, 120) * ((if look then look.size else 92) / 92)
	-- at NEAR the scale part has grown REF/NEAR times: keep the total inside 45% of the screen
	local k = PetPopupModel.REF_DIST / PetPopupModel.NEAR
	want = math.max(90, math.min(want, h * 0.45 / (0.8 + 0.2 * k)))
	local offset = want * 0.8
	local tanHalf = math.tan(math.rad(math.clamp(fovDeg, 20, 120) / 2))
	local studs = (want * 0.2) * 2 * PetPopupModel.REF_DIST * tanHalf / h
	return { studs = studs, offset = offset, px = want }
end

-- On-screen px of the billboard at distance d (what the player sees).
function PetPopupModel.pxAt(b: Board, d: number, viewH: number, fovDeg: number): number
	local dd = math.max(d, PetPopupModel.NEAR)
	return b.studs * viewH / (2 * dd * math.tan(math.rad(fovDeg / 2))) + b.offset
end

PetPopupModel.MAX_SHARE = 0.32 -- the popup's box is never more than this share of the screen height
PetPopupModel.CINE_SHARE = 0.3 -- ... and this while a reveal has the camera (it frames the animal below it)
PetPopupModel.EDGE = 6 -- px kept to every screen edge

-- live11: where the popup's box goes: its bottom-centre on the point above the head (x, y px), its side px, kept whole
-- inside the screen. A point behind the camera gets the middle of the upper half, so the reward is never lost.
function PetPopupModel.seat(x: number, y: number, inFront: boolean, px: number, vw: number, vh: number, cine: boolean, top: number?): (number, number, number)
	local side = math.min(px, vh * (if cine then PetPopupModel.CINE_SHARE else PetPopupModel.MAX_SHARE))
	if not inFront then
		x, y = vw / 2, vh * 0.5
	end
	local e = PetPopupModel.EDGE
	x = math.clamp(x, side / 2 + e, math.max(side / 2 + e, vw - side / 2 - e))
	-- onb1: `top` is the bottom of the HUD's top row (coins). A popup pushed up against it would cover the coins, so
	-- there it is smaller and sits just under the row.
	local t = top or 0
	if t > 0 and y - side < t + e then
		side = math.min(side, math.max(84, vh * 0.24))
		y = math.max(y, t + side + e)
	end
	y = math.clamp(y, side + e, math.max(side + e, vh - e))
	return x, y, side
end

return PetPopupModel
