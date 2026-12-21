--!strict
-- isle5: Main Street. The pet stage's shape (Logic/PetStage) and the hub's plan (hub.json).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local t = require("./lib/t")
local PetStage = require("../src/Shared/Logic/PetStage")
local PenBudget = require("../src/Client/Pen/PenBudget")
local PlotDecor = require("../src/Shared/Config/PlotDecor")
local hub = serde.decode("json", fs.readFile("assets/world/layouts/Hub/hub.json")) :: any

local function pets(n: number): { PetStage.Item }
	local out: { PetStage.Item } = {}
	for i = 1, n do
		table.insert(out, { id = "p" .. i, radius = 2 + i % 3, height = 4 + i % 5, rank = 1 + i % 7 })
	end
	return out
end

t.test("steps follow the pen capacity and rebirths, and never shrink with either", function()
	t.eq(PetStage.rowsFor(8, 0), 2)
	t.eq(PetStage.rowsFor(30, 0), PetStage.MAX_ROWS)
	t.eq(PetStage.rowsFor(8, 2), 4)
	t.eq(PetStage.rowsFor(nil, nil), PetStage.MIN_ROWS)
	local last = 0
	for cap = 0, 60 do
		local r = PetStage.rowsFor(cap, 0)
		t.ok(r >= last, "capacity " .. cap)
		last = r
	end
	for r = PetStage.MIN_ROWS, PetStage.MAX_ROWS - 1 do
		local need = PetStage.nextCapacity(r) :: number
		t.eq(PetStage.rowsFor(need, 0), r + 1, "the ghost step says the truth: " .. need)
		t.eq(PetStage.rowsFor(need - 1, 0), r)
	end
	t.eq(PetStage.nextCapacity(PetStage.MAX_ROWS), nil)
end)

t.test("every pet has its own place, on the stage, for any number and any stage", function()
	for rows = PetStage.MIN_ROWS, PetStage.MAX_ROWS do
		for n = 0, 40 do
			local cells = PetStage.layout(pets(n), rows)
			t.eq(#cells, math.min(n, PetStage.MAX_SHOWN), "all placed")
			for i, a in cells do
				t.ok(math.abs(a.lx) + a.sx / 2 <= PetStage.WIDTH / 2 + 1e-6, "on the stage")
				t.ok(a.row >= 1 and a.row <= rows)
				t.near(a.y, PetStage.rowTop(a.row), 1e-6)
				for j = i + 1, #cells do
					local b = cells[j]
					t.ok(math.abs(a.lx - b.lx) >= (a.sx + b.sx) / 2 - 1e-6 or math.abs(a.lz - b.lz) >= (a.sz + b.sz) / 2 - 1e-6, "cells overlap")
				end
			end
		end
	end
end)

t.test("the best pet is a giant on the top step; a starter's few pets are bigger than the old pen drew them", function()
	local cells = PetStage.layout({
		{ id = "best", radius = 3, height = 6, rank = 1 }, { id = "b", radius = 3, height = 6, rank = 1 }, { id = "c", radius = 3, height = 6, rank = 1 },
	}, 2)
	t.eq(cells[1].id, "best")
	t.ok(cells[1].hero and cells[1].row == 2 and cells[1].lx == 0)
	for i = 2, 3 do
		t.ok(cells[1].radius > cells[i].radius * 1.5, "the best stands out")
		t.ok(cells[i].radius >= 4, "the old cap was 3")
	end
	for _, c in PetStage.layout({ { id = "tall", radius = 1, height = 20, rank = 7 }, { id = "t2", radius = 1, height = 20, rank = 7 } }, 5) do
		t.ok(c.radius * 20 <= math.max(PetStage.HERO_MAX_HEIGHT, PetStage.MIN_RADIUS * 20) + 1e-6, "a tall pet is held to its height limit or the minimum size")
	end
end)

t.test("a look for every tier, a colour for every plot, the same in the layout", function()
	t.eq(#PetStage.THEMES, #PlotDecor.penLevel + 1)
	t.eq(#PlotDecor.penLevel, #PlotDecor.rebirths)
	local seen = {}
	for i = 1, 8 do
		local c = PetStage.plotColour(i)
		t.ok(not seen[c], "distinct")
		seen[c] = true
		local want = string.format("%06X", c)
		local found = false
		for _, q in hub.functional.parts do
			if q.name == "Plot" .. i .. "Border" then
				t.eq(q.colour, want, "plot " .. i)
				found = true
			end
		end
		t.ok(found)
	end
end)

t.test("the hub: plots face each other over the street, the stage fits, nothing stands in the lane", function()
	local n = 0
	for id, pl in hub.functional.plots do
		n += 1
		t.eq(math.abs(pl.centre[1]), 85, id)
		t.ok(pl.front[1] * pl.centre[1] > 0, id .. " the stage is on the outer side, so it faces the street")
		t.eq(math.min(pl.pen.size[1], pl.pen.size[3]), PetStage.WIDTH, id)
		t.eq(math.max(pl.pen.size[1], pl.pen.size[3]), PetStage.DEPTH, id)
		t.ok(math.abs(pl.pen.p[1]) + PetStage.DEPTH / 2 <= 140, id .. " on the island")
		-- pieces never stand on the stage
		for _, pc in hub.pieces do
			if pc.p[2] >= 0 and pc.cls ~= "ground" then
				local dx, dz = math.abs(pc.p[1] - pl.pen.p[1]), math.abs(pc.p[3] - pl.pen.p[3])
				t.ok(dx > pl.pen.size[1] / 2 or dz > pl.pen.size[3] / 2, id .. ": " .. pc.kit .. " on the stage")
			end
		end
	end
	t.eq(n, 8)
	for _, s in hub.functional.signs do
		t.ok(#s.text <= 12, s.text .. " is short enough to read at a glance")
		t.ok(s.size[2] >= 5, "big")
	end
end)

t.test("rates read as +8K/s, not +8000/s", function()
	t.eq(PenBudget.formatRate(8000), "+8K/s")
	t.eq(PenBudget.formatRate(1250), "+1.2K/s")
	t.eq(PenBudget.formatRate(999), "+999/s")
	t.eq(PenBudget.formatRate(9.6), "+9.6/s")
end)

return t.finish()
