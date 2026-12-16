--!strict
-- Pre-publish 1: the egg altar panel drew off screen. Its Window y crept from about 16k to 27k and grew on every open:
-- an open that starts while the previous slide is still running took the displaced position as its rest.
local t = require("./lib/t")
local PanelNav = require("../src/Client/UI/PanelNav")
local Kit7 = require("../src/Client/UI/Kit7")
local AltarModel = require("../src/Client/UI/AltarModel")

-- the host's open, modelled on Motion.open + Panels.open: slide from rest + from, then settle on rest
local function simulate(fixed: boolean): { number }
	local rest = 300 -- shell centre y
	local pos = rest
	local pending: number? = nil
	local out = {}
	for _ = 1, 5 do
		local ageBeforeNext = 0.05 -- reopened while the 0.2 s slide is still running
		local base = if fixed then PanelNav.openBase(pending, ageBeforeNext, pos) else pos
		pos = base + 24 -- Motion.open displaces the frame by `from`, and the cut-short slide leaves it there
		pending = base
		table.insert(out, pos)
	end
	return out
end

t.test("opening five times mid-slide: the buggy open drifts, the fixed one holds the same rest", function()
	local bad = simulate(false)
	t.ok(bad[5] > bad[1], "the old behaviour creeps")
	local good = simulate(true)
	for i = 2, 5 do
		t.eq(good[i], good[1], "open " .. i)
	end
end)

t.test("a finished slide lets the real position become the rest again (a resize between opens)", function()
	t.eq(PanelNav.openBase(300, 1.0, 340), 340)
	t.eq(PanelNav.openBase(300, 0.05, 324), 300)
	t.eq(PanelNav.openBase(nil, 0, 324), 324)
end)

t.test("the altar window rect is identical on five opens at each form", function()
	for _, v in { { "phone", 844, 390 }, { "tablet", 1366, 1024 }, { "desktop", 1920, 1080 } } do
		local first: any = nil
		for i = 1, 5 do
			local s = Kit7.shell(v[1], v[2], v[3], 1, { top = 0, bottom = 0 }, nil, true, 320, false)
			local r = { x = s.x, y = s.y, w = s.w, h = s.h }
			if i == 1 then
				first = r
				t.ok(r.y >= 0 and r.y + r.h <= v[3] + 1, v[1] .. ": on screen")
			else
				t.eq(r.x, first.x)
				t.eq(r.y, first.y)
				t.eq(r.w, first.w)
				t.eq(r.h, first.h)
			end
		end
	end
	t.ok(AltarModel.bodyHeight ~= nil)
end)

return t.finish()
