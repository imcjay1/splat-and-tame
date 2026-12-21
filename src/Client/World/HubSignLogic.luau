--!strict
-- Pure helpers for the hub's world signs (pass 9): signpost roles and the pen sign text. No requires, no Roblox
-- globals (tests/world_hubsigns.spec.luau loads it by path).

local HubSignLogic = {}

-- "waypost:Bridge:Shop" -> "Bridge", "Shop"; nil when the role is not a signpost role. An empty side is nil.
function HubSignLogic.parseWaypost(role: any): (string?, string?)
	if type(role) ~= "string" then
		return nil, nil
	end
	local a, b = string.match(role, "^waypost:([%w]*):([%w]*)$")
	if a == nil then
		return nil, nil
	end
	return (if a == "" then nil else a), (if b == "" then nil else b)
end

-- Board sockets on H_WayPost (tools/voxel/defs/hub/H_WayPost.py META sockets), studs from the piece pivot.
-- Variant A: lower board points -X (centre x -2.75); B: both point +X.
HubSignLogic.BOARD = { w = 5.5, h = 1.5, depth = 1.0, upper = { 2.75, 8.75 }, lowerA = { -2.75, 6.25 }, lowerB = { 2.75, 6.25 } }

function HubSignLogic.lowerCentre(kitId: string?): { number }
	return if kitId == "H_WayPost_B" then HubSignLogic.BOARD.lowerB else HubSignLogic.BOARD.lowerA
end

-- Replace {key} with values (plain text, no patterns from user names).
function HubSignLogic.fill(template: string, vars: { [string]: string }): string
	return (string.gsub(template, "{(%w+)}", function(k)
		local v = vars[k]
		return if v ~= nil then v else "{" .. k .. "}"
	end))
end

-- Owner name shortened for the pen sign (bytes; Roblox display names are plain).
function HubSignLogic.clip(name: string, max: number): string
	if #name <= max then
		return name
	end
	return string.sub(name, 1, max - 3) .. "..."
end

-- The two lines over a pen: title and rate ("" when the plot is free or earns nothing yet).
function HubSignLogic.penLines(
	copy: { penOwner: string, penYours: string, penRate: string, penFree: string },
	ownerName: string?,
	mine: boolean,
	rateText: string?
): (string, string)
	if ownerName == nil or ownerName == "" then
		return copy.penFree, ""
	end
	local title = if mine then copy.penYours else HubSignLogic.fill(copy.penOwner, { name = HubSignLogic.clip(ownerName, 16) })
	local rate = if rateText and rateText ~= "" then HubSignLogic.fill(copy.penRate, { rate = rateText }) else ""
	return title, rate
end

-- Coin stream particles per second over a pen: none at 0 income, then a gentle log ramp from 0.6/s to 3/s (1e6+/s).
function HubSignLogic.coinRate(income: number): number
	if type(income) ~= "number" or income ~= income or income <= 0 then
		return 0
	end
	return math.clamp(0.6 + 0.4 * math.log10(1 + income), 0.6, 3)
end

-- Where the pen sign stands, as an { x, z } offset from the pen's centre (QA pass 9 m2: over the pen's centre it sat
-- straight ahead of the spawn pad and covered the "Puff Bridge" waypost on the spur out of the pen's far gate). It
-- moves onto the middle of the pen's side fence, the side away from the Paint Nest (so it does not crowd the nest's
-- own board); with no nest, the left side as seen from the pad. No spawn pad known: the centre, as before.
-- spawn, pen and nest are { x, z } positions; halfWidth is half the pen's side.
function HubSignLogic.signSpot(spawn: { number }?, pen: { number }, halfWidth: number, nest: { number }?): { number }
	if not spawn then
		return { 0, 0 }
	end
	local fx, fz = pen[1] - spawn[1], pen[2] - spawn[2]
	local len = math.sqrt(fx * fx + fz * fz)
	if len < 1e-6 then
		return { 0, 0 }
	end
	fx, fz = fx / len, fz / len
	-- right of the view from the pad (y up): (-fz, fx) rotated so that facing -z, right is +x
	local rx, rz = -fz, fx
	local sx, sz = -rx, -rz -- left by default
	if nest then
		local nx, nz = nest[1] - spawn[1], nest[2] - spawn[2]
		if nx * rx + nz * rz < 0 then
			sx, sz = rx, rz -- the nest is on the left: the sign goes right
		end
	end
	return { sx * halfWidth, sz * halfWidth }
end

-- Pass 11 QA1: "Your Pen" / "Free Plot" sat behind HUD cards. A sign tries its spots in order (its side fence at
-- the usual height, lower, the other fence, then low over the pen's middle) and takes the first whose screen rect is
-- clear of every HUD rect by `gap` px. The current spot is kept while it is clear (no flicker); when none is clear,
-- the one with the least overlap wins.
export type Rect = { x: number, y: number, w: number, h: number }

function HubSignLogic.overlap(a: Rect, b: Rect, gap: number): number
	local w = math.min(a.x + a.w, b.x + b.w + gap) - math.max(a.x, b.x - gap)
	local h = math.min(a.y + a.h, b.y + b.h + gap) - math.max(a.y, b.y - gap)
	if w <= 0 or h <= 0 then
		return 0
	end
	return w * h
end

local function covered(r: Rect, avoid: { Rect }, gap: number): number
	local n = 0
	for _, a in avoid do
		n += HubSignLogic.overlap(r, a, gap)
	end
	return n
end

-- rects[i] is spot i's screen rect (nil when off screen). Returns the spot to use.
function HubSignLogic.pickSpot(rects: { Rect? }, avoid: { Rect }, gap: number, current: number?): number
	local cur = current or 1
	local cr = rects[cur]
	if cr and covered(cr, avoid, gap) == 0 then
		return cur
	end
	local best, bestCover = cur, math.huge
	for i = 1, #rects do
		local r = rects[i]
		if r then
			local c = covered(r, avoid, gap)
			if c == 0 then
				return i
			end
			if c < bestCover then
				best, bestCover = i, c
			end
		end
	end
	return best
end

-- The spots a sign tries, as { x, y, z } stud offsets from the pen anchor: `side` is signSpot's { x, z }.
function HubSignLogic.spots(side: { number }, height: number): { { number } }
	return {
		{ side[1], height, side[2] },
		{ side[1], height - 3, side[2] },
		{ -side[1], height, -side[2] },
		{ -side[1], height - 3, -side[2] },
		{ 0, height - 4, 0 },
	}
end

return HubSignLogic
