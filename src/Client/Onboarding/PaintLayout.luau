--!strict
-- Where the onboarding pieces sit and what colour they take, in the Paintbox system (pass 7, docs/ui_brand.md).
-- Pure: viewport numbers and Theme7 tables in, rects and colour choices out (tests/onboard_paint.spec.luau).
--   tip       the coach bubble in the tip lane: bottom centre, above the XP bar, clear of the touch controls
--   callout   the coach bubble pointing at a HUD button: beside it, never in Roblox's top bar row
--   card      a step or unlock card: popup coverage for the form, grown to fit, never larger than a panel
--   accents   which feature colour and 3D icon each card wears
--   plates    the world billboards (stands, gates, chests, prompts): ink plate, white text, gold price chip

local PaintLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type View = {
	w: number, h: number, -- design px
	form: string, -- "phone" | "tablet" | "desktop"
	touch: boolean,
	topClear: number, -- design px from the top of the viewport that is Roblox's (top bar row plus our gap)
	xpTop: number?, -- design px y of the top of the XP bar (the tip sits above it); nil = h - xpReserve
}

PaintLayout.look = {
	gap = 8, -- design px between the bubble and anything it avoids
	xpReserve = 64, -- design px kept for the XP bar when its real top is unknown
	tail = 14, -- the bubble's pointer triangle
	tipMax = { 460, 520, 560 }, -- tip bubble width cap per form
	calloutW = { 248, 280, 300 },
}

local function formIndex(form: string): number
	return if form == "tablet" then 2 elseif form == "desktop" then 3 else 1
end

local function overlap(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
PaintLayout.overlap = overlap

-- Every rect the coach must never cover: the top bar row, and on touch the thumbstick and jump zones.
-- keepOut is Theme7.keepOut; the zones are in screen px there and the view is in design px, so `scale` converts.
function PaintLayout.keepOuts(view: View, keepOut: any, scale: number): { Rect }
	local s = math.max(scale, 0.01)
	local out: { Rect } = { { x = 0, y = 0, w = view.w, h = view.topClear } }
	if view.touch then
		local sw, sh = keepOut.touchStick.w / s, keepOut.touchStick.h / s
		local jw, jh = keepOut.touchJump.w / s, keepOut.touchJump.h / s
		table.insert(out, { x = 0, y = view.h - sh, w = sw, h = sh })
		table.insert(out, { x = view.w - jw, y = view.h - jh, w = jw, h = jh })
	end
	return out
end

-- The tip lane: bottom centre, its bottom edge `gap` above the XP bar. Its width is capped so it never reaches the
-- touch zones beside it (they sit lower, but a wide bubble would still clip their corners on short phones).
-- A rect moved (never resized past the view) so it sits inside a w x h view with `gap` to spare on every side.
function PaintLayout.insideView(r: Rect, w: number, h: number, gap: number): Rect
	local rw, rh = math.min(r.w, w - gap * 2), math.min(r.h, h - gap * 2)
	return {
		x = math.clamp(r.x, gap, math.max(gap, w - gap - rw)), y = math.clamp(r.y, gap, math.max(gap, h - gap - rh)),
		w = rw, h = rh,
	}
end

function PaintLayout.tip(view: View, wantW: number, h: number, keepOut: any, scale: number, avoid: { Rect }?): Rect
	local L = PaintLayout.look
	local maxW = L.tipMax[formIndex(view.form)]
	if view.touch then
		local s = math.max(scale, 0.01)
		local side = math.max(keepOut.touchStick.w, keepOut.touchJump.w) / s
		maxW = math.min(maxW, view.w - 2 * (side + L.gap))
	end
	local w = math.clamp(wantW, math.min(200, maxW), math.max(200, maxW))
	local xpTop = view.xpTop or (view.h - L.xpReserve)
	local y = xpTop - L.gap - h
	-- never into the top bar row, whatever the phone
	y = math.max(y, view.topClear + L.gap)
	local r: Rect = { x = math.floor((view.w - w) / 2), y = math.floor(y), w = w, h = h }
	return PaintLayout.clearOf(r, avoid or {}, view)
end

-- Moves a bubble off every HUD rect it lands on (QA ui7b N7: the tip lay across the rail tiles). First it climbs
-- above the rects it overlaps; when that would reach the top bar row it narrows round its centre to the free gap
-- between them instead. Rects are read at runtime (the HUD is re-laid out per device), never hard-coded.
function PaintLayout.clearOf(r: Rect, avoid: { Rect }, view: View): Rect
	local L = PaintLayout.look
	local out: Rect = { x = r.x, y = r.y, w = r.w, h = r.h }
	for _ = 1, 8 do
		local hits: { Rect } = {}
		for _, a in avoid do
			if overlap(out, a) then
				table.insert(hits, a)
			end
		end
		if #hits == 0 then
			return out
		end
		local top = math.huge
		for _, a in hits do
			top = math.min(top, a.y)
		end
		local upY = top - L.gap - out.h
		if upY >= view.topClear + L.gap then
			out.y = math.floor(upY)
		else
			-- narrow to the free gap round the centre at this height
			local cx = out.x + out.w / 2
			local left, right = 0, view.w
			for _, a in hits do
				if a.x + a.w <= cx then
					left = math.max(left, a.x + a.w + L.gap)
				elseif a.x >= cx then
					right = math.min(right, a.x - L.gap)
				else
					return out -- a rect straddles the centre: nothing better than where it is
				end
			end
			if right - left < 120 then
				return out
			end
			out.x = math.floor(left)
			out.w = math.floor(right - left)
			-- one more pass: the narrowed bubble may still touch something
		end
	end
	return out
end

export type Callout = { rect: Rect, tail: string, tailAt: number } -- tail: "left" | "right" | "up" | "down"; tailAt: px along that edge

-- A bubble pointing at `target` (design px): to its right if it fits, then its left, then below, then above. It is
-- pushed out of the top bar row and the touch zones, and kept on screen; the tail still points at the target.
function PaintLayout.callout(view: View, target: Rect, w: number, h: number, keepOut: any, scale: number, avoid: { Rect }?): Callout
	local L = PaintLayout.look
	local zones = PaintLayout.keepOuts(view, keepOut, scale)
	for _, a in avoid or {} do
		if not overlap(a, target) then -- the button it points at is the one rect it may sit beside
			table.insert(zones, a)
		end
	end
	local cx, cy = target.x + target.w / 2, target.y + target.h / 2
	local function fits(r: Rect): boolean
		if r.x < L.gap or r.y < L.gap or r.x + r.w > view.w - L.gap or r.y + r.h > view.h - L.gap then
			return false
		end
		for _, z in zones do
			if overlap(r, z) then
				return false
			end
		end
		return not overlap(r, target)
	end
	local top = math.max(cy - h / 2, view.topClear + L.gap)
	local options: { { rect: Rect, tail: string } } = {
		{ rect = { x = target.x + target.w + L.tail + L.gap, y = top, w = w, h = h }, tail = "left" },
		{ rect = { x = target.x - L.tail - L.gap - w, y = top, w = w, h = h }, tail = "right" },
		{ rect = { x = math.clamp(cx - w / 2, L.gap, view.w - L.gap - w), y = target.y + target.h + L.tail + L.gap, w = w, h = h }, tail = "up" },
		{ rect = { x = math.clamp(cx - w / 2, L.gap, view.w - L.gap - w), y = target.y - L.tail - L.gap - h, w = w, h = h }, tail = "down" },
	}
	-- then the same four sides of the whole cluster of HUD rects round the target (the rail's 2 x 3 tiles): beside the
	-- button there may be another tile (QA ui7c B1, the bubble lay on Index and took its taps), beside the cluster not
	local cl: Rect = { x = target.x, y = target.y, w = target.w, h = target.h }
	local near = 16
	local grew = true
	local guard = 0
	while grew and guard < 64 do
		grew = false
		guard += 1
		for _, a in avoid or {} do
			local inside = a.x >= cl.x and a.y >= cl.y and a.x + a.w <= cl.x + cl.w and a.y + a.h <= cl.y + cl.h
			if not inside and a.x < cl.x + cl.w + near and cl.x - near < a.x + a.w and a.y < cl.y + cl.h + near and cl.y - near < a.y + a.h then
				local x0, y0 = math.min(cl.x, a.x), math.min(cl.y, a.y)
				local x1, y1 = math.max(cl.x + cl.w, a.x + a.w), math.max(cl.y + cl.h, a.y + a.h)
				cl = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
				grew = true
			end
		end
	end
	if cl.w > target.w or cl.h > target.h then
		table.insert(options, { rect = { x = cl.x + cl.w + L.tail + L.gap, y = top, w = w, h = h }, tail = "left" })
		table.insert(options, { rect = { x = math.clamp(cx - w / 2, L.gap, view.w - L.gap - w), y = cl.y + cl.h + L.tail + L.gap, w = w, h = h }, tail = "up" })
		table.insert(options, { rect = { x = cl.x - L.tail - L.gap - w, y = top, w = w, h = h }, tail = "right" })
		table.insert(options, { rect = { x = math.clamp(cx - w / 2, L.gap, view.w - L.gap - w), y = cl.y - L.tail - L.gap - h, w = w, h = h }, tail = "down" })
	end
	-- the first option that fits; when none does, the one covering the least of the HUD and the keep-outs
	local function cost(r: Rect): number
		local c = 0
		for _, z in zones do
			if overlap(r, z) then
				local ix = math.min(r.x + r.w, z.x + z.w) - math.max(r.x, z.x)
				local iy = math.min(r.y + r.h, z.y + z.h) - math.max(r.y, z.y)
				c += ix * iy
			end
		end
		if r.x < 0 or r.y < view.topClear or r.x + r.w > view.w or r.y + r.h > view.h then
			c += 1e9
		end
		return c
	end
	local pick = nil
	for _, o in options do
		if fits(o.rect) then
			pick = o
			break
		end
	end
	if not pick then
		local best = math.huge
		for _, o in options do
			local c = cost(o.rect)
			if c < best then
				best, pick = c, o
			end
		end
	end
	pick = pick or options[1]
	local r = pick.rect
	-- whatever was picked, keep it on screen and under the top bar row
	r.x = math.clamp(r.x, L.gap, math.max(L.gap, view.w - L.gap - r.w))
	r.y = math.clamp(r.y, view.topClear + L.gap, math.max(view.topClear + L.gap, view.h - L.gap - r.h))
	local tailAt = if pick.tail == "left" or pick.tail == "right" then math.clamp(cy - r.y, 16, r.h - 16) else math.clamp(cx - r.x, 16, r.w - 16)
	return { rect = { x = math.floor(r.x), y = math.floor(r.y), w = r.w, h = r.h }, tail = pick.tail, tailAt = tailAt }
end

-- A centre card: Theme7.popupCoverage of the screen, at least the content height, never beyond the panel share.
function PaintLayout.card(view: View, contentH: number, popup: any, panel: any): Rect
	local pc = popup[view.form] or popup.phone
	local pn = panel[view.form] or panel.phone
	local w = math.floor(view.w * pc.w)
	local maxH = view.h * pn.h
	local h = math.min(math.max(contentH, view.h * pc.h * 0.6), maxH)
	local top = view.topClear + PaintLayout.look.gap
	local y = math.max(top, (view.h - h) / 2)
	return { x = math.floor((view.w - w) / 2), y = math.floor(y), w = w, h = math.floor(h) }
end

------------------------------------------------------------------------ colours and icons
-- Feature colour (a Theme7.accent key) and ui7 icon key for each onboarding card. A card wears the colour of the thing
-- it introduces, so the Pets card is the Pets pink and the HUD button it points at is the same pink.
PaintLayout.stepCards = {
	Welcome = { accent = "green", icon = "pets" },
	PenIntro = { accent = "green", icon = "pen" },
	FirstUpgrade = { accent = "orange", icon = "stat_firerate" },
	AwayEarnings = { accent = "teal", icon = "clock" },
	QuestsIntro = { accent = "orange", icon = "quests" },
	SkillsIntro = { accent = "violet", icon = "skills" },
	PetsIntro = { accent = "pink", icon = "pets" },
	PetUpgradeIntro = { accent = "pink", icon = "stat_petpower" },
	GoalChip = { accent = "teal", icon = "goals" },
} :: { [string]: { accent: string, icon: string } }

PaintLayout.unlockCards = {
	DailyGift = { accent = "red", icon = "daily", hud = "daily" },
	EggShop = { accent = "pink", icon = "egg", hud = nil },
	TravelMap = { accent = "green", icon = "map", hud = "map" },
	RushQuests = { accent = "orange", icon = "rush", hud = "quests" },
	Fusion = { accent = "pink", icon = "fuse", hud = "pets" },
	WeeklyQuests = { accent = "orange", icon = "weekly", hud = "quests" },
	MakeShiny = { accent = "pink", icon = "shiny", hud = "pets" },
	MakeGold = { accent = "gold", icon = "golden", hud = "pets" },
	Rebirth = { accent = "teal", icon = "rebirth", hud = "rebirth" },
} :: { [string]: { accent: string, icon: string, hud: string? } }

-- The 3D icon in the coach bubble for a step's guide (Config.Onboarding guide text).
function PaintLayout.hintIcon(guide: string, waiting: boolean?): string
	if waiting then
		return "skillpoint"
	end
	if guide == "FirstCreature" or guide == "Creatures" then
		return "tame" -- pass 11: the wordless bubble shows the act (paint and tame), not the Pets button

	elseif guide == "Bridge" then
		return "island"
	end
	local stand = string.match(guide, "^Stand:(%w+)$")
	if stand then
		return ({ FireRate = "stat_firerate", PaintPower = "stat_paint", Range = "stat_range", PenSpace = "pen" } :: any)[stand] or "coin"
	end
	if string.match(guide, "^Gate:") or guide == "Hud:Goal" then
		return "gate" -- pass 11 QA2: the goal card is the first gate's button during the tutorial
	end
	local hud = string.match(guide, "^Hud:(%w+)$")
	if hud then
		return string.lower(hud)
	end
	return "star"
end

-- Colour, 3D icon and HUD button for EVERY Config.Unlocks feature (the gate's unlock beats, QA ui7b N5). The
-- later features reuse their unlock card look; the rest follow the brand's colour jobs (Pets pink, Away earnings
-- teal, Quests orange, Skills violet, Index blue).
PaintLayout.featureLooks = {
	StandFireRate = { accent = "orange", icon = "stat_firerate", hud = nil },
	StandPaint = { accent = "pink", icon = "stat_paint", hud = nil },
	OfflineEarnings = { accent = "teal", icon = "clock", hud = nil },
	Quests = { accent = "orange", icon = "quests", hud = "quests" },
	Index = { accent = "blue", icon = "index", hud = "index" },
	StatTree = { accent = "violet", icon = "skills", hud = "skills" },
	Pets = { accent = "pink", icon = "pets", hud = "pets" },
	StandRange = { accent = "orange", icon = "stat_range", hud = nil },
	PetUpgrade = { accent = "pink", icon = "stat_petpower", hud = "pets" },
	StandPen = { accent = "green", icon = "pen", hud = nil },
	StandPetRange = { accent = "pink", icon = "stat_range", hud = nil },
	StandPetPower = { accent = "pink", icon = "stat_petpower", hud = nil },
} :: { [string]: { accent: string, icon: string, hud: string? } }
for id, look in PaintLayout.unlockCards do
	PaintLayout.featureLooks[id] = look
end

-- Where a gate's prompt hangs, as a y offset from the barrier's centre: about 4 studs above its base (never above
-- its centre on a short barrier). At the gate the player's eye is about 5 studs up, so the card sits a little below
-- the middle of the screen instead of at its top edge (QA ui7c B2).
PaintLayout.PROMPT_HEIGHT = 4
function PaintLayout.promptLift(barrierHeight: number): number
	local h = math.max(barrierHeight, 0)
	return math.min(PaintLayout.PROMPT_HEIGHT, h / 2) - h / 2
end

-- Text colour on a ramp face: "ink" (no stroke) or "white" (with the ink stroke Theme7.strokeFor gives).
function PaintLayout.labelOn(accent: any, key: string): string
	local r = accent[key]
	return if r and r.label == "ink" then "ink" else "white"
end

-- World billboards (stand boards, gate signs, chest hints, prompts). Ink plate, white text. The price sits in a gold
-- chip when the player can pay, and turns to red text on the plate when they cannot; a locked thing shows the
-- padlock and its requirement on a grey chip.
export type Plate = { fill: string, text: string, chip: string, chipText: string, priceColour: string, icon: string? }
function PaintLayout.plate(state: "ready" | "short" | "locked" | "maxed" | "info"): Plate
	if state == "locked" then
		return { fill = "plate", text = "white", chip = "grey", chipText = "white", priceColour = "white", icon = "lock" }
	elseif state == "short" then
		return { fill = "plate", text = "white", chip = "plate", chipText = "redOnDark", priceColour = "redOnDark", icon = "coin" }
	elseif state == "maxed" then
		return { fill = "plate", text = "white", chip = "green", chipText = "white", priceColour = "white", icon = "check" }
	elseif state == "info" then
		return { fill = "plate", text = "white", chip = "blue", chipText = "white", priceColour = "white", icon = nil }
	end
	return { fill = "plate", text = "white", chip = "gold", chipText = "ink", priceColour = "ink", icon = "coin" }
end

-- Red text on an ink plate: the red ramp's light top (passes 4.5:1 on the plate; pinned by the test).
PaintLayout.RED_ON_DARK = 0xFF8A8F

return PaintLayout
