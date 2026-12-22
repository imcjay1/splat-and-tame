--!strict
-- Every animal has its own unlock layer (Fx/RareSetSpec, RareSetLooks), scaled by rank; and the sky is left alone.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Creatures = require("../src/Shared/Config/Creatures")
local Looks = require("../src/Client/Fx/RareSetLooks")
local Spec = require("../src/Client/Fx/RareSetSpec")
local Style = require("../src/Client/UI/CinematicStyle")

t.test("every species in Config has hand-chosen colours, a real emblem and a finale", function()
	-- pets of a later set have their row in its own RevealData module
	local later = if fs.isFile("src/Client/Fx/RevealData/Set3.luau") then fs.readFile("src/Client/Fx/RevealData/Set3.luau") else ""
	for _, c in Creatures do
		local known = Looks.pets[c.id] ~= nil or Spec.pets[c.id] ~= nil or string.find(later, c.id, 1, true) ~= nil
		t.ok(known, c.id .. " has a row")
		local s = Spec.build(c, Looks, {}, nil)
		t.eq(#s.emblem, 9, c.id)
		t.ok(table.find(Spec.FINALES, s.finale) ~= nil, c.id .. " finale " .. tostring(s.finale))
		t.ok(#s.paints >= 3, c.id)
		local cells = #Spec.cells(s)
		t.ok(cells >= 20 and cells <= 72, c.id .. " cells " .. cells)
	end
end)

t.test("emblems are 9 by 9 and small enough for a phone", function()
	for name, e in Looks.emblems do
		t.eq(#e, 9, name)
		local n = 0
		for _, line in e do
			t.eq(#line, 9, name)
			for i = 1, 9 do
				if string.sub(line, i, i) ~= "." then
					n += 1
				end
			end
		end
		t.ok(n >= 20 and n <= 60, name .. " " .. n)
	end
	for id, row in Looks.pets do
		t.ok(Looks.emblems[row[5]] ~= nil, id .. " emblem")
	end
end)

t.test("a pet nobody has written a row for still gets a whole one", function()
	local s = Spec.build({ id = "Newbie", island = "Candy", petTrait = "Paint" }, Looks, {}, { 0x111111, 0x222222, 0x333333 })
	t.eq(s.main, 0x111111)
	t.eq(s.finale, "geysers", "its trait shows")
	t.eq(#s.emblem, 9)
	local none = Spec.build(nil, Looks, {}, nil)
	t.eq(#none.emblem, 9)
end)

t.test("a RevealData row wins, takes art's hex strings, and a broken one falls back", function()
	local def = { id = "Skyroot", rareIslands = { "Meadow" }, petTrait = "Luck" }
	local good = { burst = 3, clipEnd = 8.5, main = "#7BC96F", light = 0xFFFFFF, deep = "2F6E36", accent = "#FFD166", paints = { "#010203", 4, 5 },
		emblem = Looks.emblems.leaf, finale = "leaves", beats = { 3, 4 } }
	local s = Spec.build(def, Looks, { Skyroot = good }, nil)
	t.eq(s.main, 0x7BC96F)
	t.eq(s.deep, 0x2F6E36)
	t.eq(s.paints[1], 0x010203)
	t.eq(s.burst, 3)
	t.eq(s.finale, "leaves")
	local bad = Spec.build(def, Looks, { Skyroot = { main = {}, emblem = { "x" }, finale = "boom", paints = "no" } }, nil)
	t.eq(#bad.emblem, 9)
	t.ok(table.find(Spec.FINALES, bad.finale) ~= nil)
	t.eq(#bad.beats, 0)
end)

t.test("the first six keep their hand-made burst and beats", function()
	local s = Spec.build({ id = "Moonmoth" }, Looks, {}, nil)
	t.eq(s.burst, 2.0)
	t.eq(s.finale, "moondust")
	t.eq(#s.beats, 3)
end)

t.test("the layer climbs with the rank; only the stage builds the emblem", function()
	local prev = Spec.layer(1, false, false, false, false)
	for rank = 2, 7 do
		local l = Spec.layer(rank, rank >= 5, false, false, false)
		t.ok(l.rings >= prev.rings and l.drops > prev.drops and l.sparks > prev.sparks and l.finale >= prev.finale, "rank " .. rank)
		t.eq(l.emblem, rank >= 5)
		prev = l
	end
	t.eq(Spec.layer(7, false, false, false, false).emblem, false, "a skipped Secret is an Epic's worth")
	local low = Spec.layer(7, true, true, true, false)
	t.eq(low.cubes + low.rays + low.shafts + low.streaks + low.orbs, 0)
	t.eq(low.emblem, false)
	t.eq(Spec.layer(4, false, false, false, true).cubes, 0)
	t.ok(Spec.layer(4, false, true, false, false).cubes < Spec.layer(4, false, false, false, false).cubes, "fewer on a phone")
	t.eq(Spec.layer(4, false, false, false, false).cubes, 22, "asking never changes the table")
end)

t.test("the sky is a hint: a few percent, no atmosphere, one slim beam", function()
	t.ok(Style.skyTakeover.tintStrength <= 0.06 and Style.skyTakeover.saturationBoost <= 0.03 and Style.skyTakeover.brightnessDip == 0)
	local src = fs.readFile("src/Client/Blaster/SkyTakeover.luau")
	for _, gone in { "Atmosphere\")", "s.atmosphere", "buildRibbons", "PILLAR_WIDTH" } do
		t.ok(string.find(src, gone, 1, true) == nil, gone)
	end
	t.ok(string.find(src, "width = 2.2", 1, true) ~= nil)
end)

return t.finish()
