--!strict
-- Pass 11 penview11: pen pets are shown near wild size, rarer a bit bigger, in a no-overlap showcase.
local t = require("./lib/t")
local PenShowcase = require("../src/Server/Creatures/PenShowcase") :: any
local Rarities = require("../src/Shared/Config/Rarities") :: any

local PEN_W, PEN_D = 28, 28

local function items(nMain: number, nRest: number, radiusOf: (number) -> number, rankOf: (number) -> number): { any }
	local out = {}
	for i = 1, nMain do
		local rank = rankOf(i)
		table.insert(out, { id = "m" .. i, radius = radiusOf(i), rank = rank, still = PenShowcase.isPedestal(rank, nil), rest = false })
	end
	for i = 1, nRest do
		table.insert(out, { id = "r" .. i, radius = 3, rank = 1, still = true, rest = true })
	end
	return out
end

t.test("pen scale: near wild, rarer is bigger, Secret not huge", function()
	local prev = 0
	for _, r in Rarities do
		local s = PenShowcase.penScale(r.rank, r.scale)
		t.ok(s >= r.scale * 0.4 and s >= 1, r.id .. " is at least wild-ish and never tiny")
		t.ok(s >= prev, r.id .. " is not smaller than the rarity below")
		prev = s
	end
	t.near(PenShowcase.penScale(1, 1), 1, 1e-9, "Common is exactly wild")
	t.ok(PenShowcase.penScale(7, 4) < 4 and PenShowcase.penScale(7, 4) > PenShowcase.penScale(6, 2.5), "Secret bigger than Mythic, smaller than wild")
	local prevExt = 0
	for rank = 1, 7 do
		local e = PenShowcase.maxExtent(rank)
		t.ok(e >= prevExt and e >= 6, "extent cap grows with rarity")
		prevExt = e
	end
end)

t.test("a full pen (18 showcase + 8 resting) never overlaps and stays inside the floor", function()
	local its = items(PenShowcase.MAX_MAIN, PenShowcase.MAX_REST, function(i) return 1.5 + (i % 5) * 0.5 end, function(i) return 1 + (i % 7) end)
	local cells, shrink, fits = PenShowcase.layout(its, PEN_W, PEN_D)
	t.ok(fits, "fits")
	t.eq(#cells, 26)
	t.ok(not PenShowcase.overlaps(cells), "no two cells overlap")
	t.ok(shrink > 0.4 and shrink <= 1)
	for _, c in cells do
		t.ok(math.abs(c.lx) + c.sx * 0.5 <= PEN_W * 0.5 + 1e-6, "inside x")
		t.ok(math.abs(c.lz) + c.sz * 0.5 <= PEN_D * 0.5 + 1e-6, "inside z")
		t.ok(c.radius <= c.sx * 0.5 + 1e-6 and c.radius <= c.sz * 0.5 + 1e-6, "body fits its cell")
	end
end)

t.test("big Secrets and Mythics still do not overlap (shrink or drop, never overlap)", function()
	local its = items(PenShowcase.MAX_MAIN, PenShowcase.MAX_REST, function(i) return if i <= 4 then 6.5 else 2.5 end, function(i) return if i <= 4 then 7 else 3 end)
	local cells = PenShowcase.layout(its, PEN_W, PEN_D)
	t.ok(#cells >= 8)
	t.ok(not PenShowcase.overlaps(cells))
end)

t.test("best pets are in the front row, resting pets on the back bench", function()
	local its = items(12, 6, function() return 2 end, function(i) return if i <= 3 then 6 else 2 end)
	local cells = PenShowcase.layout(its, PEN_W, PEN_D)
	local sign = PenShowcase.FRONT_SIGN
	local front, restMin = {}, math.huge
	local m1 = cells[1]
	t.eq(m1.id, "m1")
	t.eq(m1.row, 1)
	for _, c in cells do
		if c.id == "m1" or c.id == "m2" or c.id == "m3" then
			table.insert(front, c)
		end
		if c.rest then
			restMin = math.min(restMin, c.row)
		end
	end
	for _, c in front do
		t.eq(c.row, 1, "top three share the front row")
	end
	local backMostMain = 0
	for _, c in cells do
		if not c.rest then
			backMostMain = math.max(backMostMain, c.row)
		end
	end
	t.ok(restMin > backMostMain, "bench rows come after every showcase row")
	for _, c in cells do
		if c.rest then
			t.ok(c.still and c.radius <= PenShowcase.REST_RADIUS + 1e-9, "bench pets hold still and stay small")
			t.ok(sign * c.lz < sign * m1.lz, "bench is behind the front row")
		end
	end
end)

t.test("display count is capped", function()
	local its = items(60, 40, function() return 1.5 end, function() return 1 end)
	local cells = PenShowcase.layout(its, PEN_W, PEN_D)
	t.ok(#cells <= PenShowcase.MAX_SHOWN, "never more than MAX_SHOWN cells")
	t.eq(PenShowcase.MAX_SHOWN, PenShowcase.MAX_MAIN + PenShowcase.MAX_REST)
	t.ok(PenShowcase.MAX_SHOWN <= 32, "client animation budget stays small")
	t.ok(not PenShowcase.overlaps(cells))
end)

t.test("small pens drop the weakest instead of overlapping", function()
	local its = items(18, 8, function() return 3 end, function() return 1 end)
	local cells, _, _ = PenShowcase.layout(its, 14, 14)
	t.ok(not PenShowcase.overlaps(cells))
	t.eq(cells[1].id, "m1", "the best pet always survives")
end)

t.test("pedestal rule, facing and plinth colours", function()
	t.ok(not PenShowcase.isPedestal(3, nil))
	t.ok(PenShowcase.isPedestal(4, nil))
	t.ok(PenShowcase.isPedestal(1, "Gold"), "a luck tier gets a plinth at any rarity")
	t.ok(not PenShowcase.isPedestal(1, "Normal"))
	-- facing: looks along (-sin yaw, -cos yaw); must point along the pen's local front axis
	for _, pyaw in { 0, 0.7, math.pi / 2, 2.5 } do
		local y = PenShowcase.faceYaw(pyaw)
		local fx, fz = -math.sin(y), -math.cos(y)
		local wx, wz = math.sin(pyaw) * PenShowcase.FRONT_SIGN, math.cos(pyaw) * PenShowcase.FRONT_SIGN
		t.near(fx, wx, 1e-9)
		t.near(fz, wz, 1e-9)
	end
	local g = PenShowcase.plinthColour("Gold", 0)
	t.ok(g[1] > 0.9 and g[3] < 0.4)
	local c = PenShowcase.plinthColour(nil, 0xFF8000)
	t.near(c[1], 1, 1e-9)
	t.near(c[3], 0, 1e-9)
end)

return t.finish()
