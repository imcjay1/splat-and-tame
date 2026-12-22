--!strict
-- isle5, hub13: the shape of the pen on every plot (Logic/PetStage). Where things stand is tests/hub13.
local t = require("./lib/t")
local PetStage = require("../src/Shared/Logic/PetStage")
local PenBudget = require("../src/Client/Pen/PenBudget")
local PlotDecor = require("../src/Shared/Config/PlotDecor")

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

t.test("a look for every tier, a colour for every plot", function()
	t.eq(#PetStage.THEMES, #PlotDecor.penLevel + 1)
	t.eq(#PlotDecor.penLevel, #PlotDecor.rebirths)
	local seen = {}
	for i = 1, 8 do
		local c = PetStage.plotColour(i)
		t.ok(not seen[c], "distinct")
		seen[c] = true
	end
end)

t.test("rates read as +8K/s, not +8000/s", function()
	t.eq(PenBudget.formatRate(8000), "+8K/s")
	t.eq(PenBudget.formatRate(1250), "+1.2K/s")
	t.eq(PenBudget.formatRate(999), "+999/s")
	t.eq(PenBudget.formatRate(9.6), "+9.6/s")
end)

return t.finish()
