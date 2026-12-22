--!strict
-- The skyways: moving roads that join the hub to Sugar Shelf, Glassreach and Thunderhead (Puffmeadow has the Puff
-- Bridge). Pure: no requires, no Roblox globals, so the server, the client, the Studio builder and Lune share it.
--
-- Why roads and not islands pushed up against the hub: a phone streams everything within 512 studs, so four islands
-- touching spawn would all load at once. The islands stay where they are and the road brings the player to them.
--
-- The builder (tools/studio/world/Skyways.luau) lays the deck along path(); the server asks onRoad() so that riding
-- down from an island 140 studs up is not taken for a fall, and so that the ride is not logged as speeding.

local Skyways = {}

export type Point = { x: number, y: number, z: number }

Skyways.SPEED = 80 -- studs a second the moving lanes carry a player
Skyways.HALF_WIDTH = 10.5 -- half the deck, both lanes
Skyways.WALL = 14 -- height of the unseen side walls
Skyways.LANDING = 26 -- studs of still deck at each end
Skyways.ORDER = { "Candy", "Crystal", "Storm" }

-- A road is a chain of straight runs (2 points) and cubic curves (4 points), each starting where the last one ended.
local ROUTES: { [string]: { { { number } } } } = {
	Candy = {
		{ { 124, 0.1, -109 }, { 139, 1.6, -109 } }, -- up and over the lawn's raised lip
		{ { 139, 1.6, -109 }, { 190, 3, -109 } },
		{ { 190, 3, -109 }, { 520, 3, -109 }, { 800, 40, -300 }, { 800, 40, -660 } },
		{ { 800, 40, -660 }, { 800, 40, -721 } },
	},
	Crystal = {
		{ { -124, 0.1, -109 }, { -139, 1.6, -109 } },
		{ { -139, 1.6, -109 }, { -190, 3, -109 } },
		{ { -190, 3, -109 }, { -520, 3, -109 }, { -800, 80, -300 }, { -800, 80, -660 } },
		{ { -800, 80, -660 }, { -800, 80, -721 } },
	},
	Storm = {
		{ { -114, 0.1, -124 }, { -114, 1.6, -139 } },
		{ { -114, 1.6, -139 }, { -114, 2, -160 } },
		{ { -114, 2, -160 }, { -114, 3, -206 }, { -160, 6, -206 }, { -210, 10, -206 } },
		{ { -210, 10, -206 }, { -300, 18, -206 }, { -404, 26, -240 }, { -404, 44, -390 } },
		{ { -404, 44, -390 }, { -404, 118, -920 } },
		{ { -404, 118, -920 }, { -404, 140, -1080 }, { 0, 140, -960 }, { 0, 140, -1140 } },
		{ { 0, 140, -1140 }, { 0, 140, -1201 } },
	},
}

local function lerp(a: { number }, b: { number }, t: number): { number }
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function curve(p: { { number } }, t: number): { number }
	if #p == 2 then
		return lerp(p[1], p[2], t)
	end
	local a, b, c = lerp(p[1], p[2], t), lerp(p[2], p[3], t), lerp(p[3], p[4], t)
	return lerp(lerp(a, b, t), lerp(b, c, t), t)
end

local cache: { [string]: { Point } } = {}

-- Points down the middle of the deck, evenly spaced (about `STEP` studs), hub end first.
Skyways.STEP = 15
function Skyways.path(id: string): { Point }
	if cache[id] then
		return cache[id]
	end
	local route = ROUTES[id]
	if not route then
		return {}
	end
	local fine: { { number } } = {}
	for _, piece in route do
		for i = (if #fine == 0 then 0 else 1), 200 do
			table.insert(fine, curve(piece, i / 200))
		end
	end
	local dist = { 0 }
	for i = 2, #fine do
		local a, b = fine[i - 1], fine[i]
		dist[i] = dist[i - 1] + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
	end
	local total = dist[#dist]
	local n = math.max(2, math.floor(total / Skyways.STEP + 0.5))
	local out: { Point } = {}
	local k = 1
	for i = 0, n do
		local want = total * i / n
		while k < #dist - 1 and dist[k + 1] < want do
			k += 1
		end
		local span = dist[k + 1] - dist[k]
		local p = lerp(fine[k], fine[k + 1], if span > 0 then math.clamp((want - dist[k]) / span, 0, 1) else 0)
		table.insert(out, { x = p[1], y = p[2], z = p[3] })
	end
	cache[id] = out
	return out
end

function Skyways.length(id: string): number
	local p, d = Skyways.path(id), 0
	for i = 2, #p do
		d += math.sqrt((p[i].x - p[i - 1].x) ^ 2 + (p[i].y - p[i - 1].y) ^ 2 + (p[i].z - p[i - 1].z) ^ 2)
	end
	return d
end

-- Lane speed on segment i of n: still landings, then easing up and down so nobody is thrown at either end.
function Skyways.laneSpeed(i: number, n: number): number
	local fromEnd = math.min(i - 1, n - i) * Skyways.STEP
	if fromEnd < Skyways.LANDING - 1 then
		return 0
	end
	return Skyways.SPEED * math.clamp((fromEnd - Skyways.LANDING + Skyways.STEP) / 72, 0.35, 1)
end

-- Is this point on (or just over) a road? Returns the road, or nil.
function Skyways.onRoad(x: number, y: number, z: number): string?
	for _, id in Skyways.ORDER do
		local p = Skyways.path(id)
		for i = 2, #p do
			local a, b = p[i - 1], p[i]
			local dx, dz = b.x - a.x, b.z - a.z
			local len2 = dx * dx + dz * dz
			local t = if len2 > 0 then math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1) else 0
			local ex, ez = x - (a.x + dx * t), z - (a.z + dz * t)
			if ex * ex + ez * ez < (Skyways.HALF_WIDTH + 3) ^ 2 then
				local deck = a.y + (b.y - a.y) * t
				if y > deck - 4 and y < deck + 40 then
					return id
				end
			end
		end
	end
	return nil
end

return Skyways
