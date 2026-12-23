--!strict
-- 23 Dec: pets go to the animal, stand spread round it, and come home.
local t = require("./lib/t")
local Chase = require("../src/Client/Pets/PetChase")
local Formation = require("../src/Client/Pets/FormationMath")
local Pets = require("../src/Shared/Config/Pets") :: any

t.test("a full team stands spread round the animal, clear of it, of each other and of the line of fire", function()
	local pts = {}
	for i = 1, 7 do
		local x, z = Chase.spot(i, 100, 50, 0, 50, 2, 1.5)
		pts[i] = { x, z }
		t.near(math.sqrt((x - 100) ^ 2 + (z - 50) ^ 2), 2 + 1.5 + Chase.CLEAR, 1e-6)
		-- the owner is at -x: nothing within 40 degrees of that line
		local off = math.abs(math.deg(math.atan2(z - 50, -(x - 100))))
		t.ok(off >= 40, "pet " .. i .. " is " .. off .. " degrees off the line of fire")
	end
	for i = 1, 7 do
		for j = i + 1, 7 do
			local d = math.sqrt((pts[i][1] - pts[j][1]) ^ 2 + (pts[i][2] - pts[j][2]) ^ 2)
			t.ok(d >= 2.4, i .. " and " .. j .. " are " .. d .. " apart")
		end
	end
	local a, b = pts[1], pts[2]
	t.ok(math.abs(a[2] - b[2]) > 8, "the first two take opposite flanks")
end)

t.test("it runs, never jumps, and gets there", function()
	local x, z = 0, 0
	local left, frames = 1e9, 0
	while left > 0.5 and frames < 600 do
		local px = x
		x, z, left = Chase.step(x, z, 80, 0, 1 / 60, Chase.RUN)
		t.ok(x - px <= Chase.RUN / 60 + 1e-6)
		frames += 1
	end
	t.ok(frames < 60 * 2.6, "80 studs in " .. frames / 60 .. " s")
end)

t.test("home again: a little after the last shot, or at once when it is tamed", function()
	t.ok(Chase.fighting(10, 9, true)); t.ok(not Chase.fighting(10, 9.9, false)); t.ok(not Chase.fighting(10, 10 - Chase.LINGER - 0.1, true))
	local PetPower = require("../src/Shared/Config/PetPower") :: any
	t.ok(Chase.LINGER > PetPower.attack.attackSeconds, "one pet on its own must not run home between its shots")
end)

t.test("behind the owner a team no longer walks through itself", function()
	local o = Formation.offsets(5, Pets.followRadius, Pets.followSpacing)
	for i = 2, #o do
		local d = math.sqrt((o[i].x - o[i - 1].x) ^ 2 + (o[i].z - o[i - 1].z) ^ 2)
		t.ok(d >= 4.5, "gap " .. d)
	end
end)

return t.finish()
