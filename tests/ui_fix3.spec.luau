--!strict
-- QA 11 Dec retest 2 fixes (fix3): ambient spawn clamp and rain shape, plus the layout and colour rules below.
local t = require("./lib/t")
local AmbientModel = require("../src/Client/Ambient/AmbientModel")

-- Distance from a point to an oriented box (centre, heading h, half extents hw across, hd along the heading).
local function distToBox(px: number, pz: number, cx: number, cz: number, hx: number, hz: number, hw: number, hd: number): number
	local dx, dz = px - cx, pz - cz
	local along = dx * hx + dz * hz
	local across = -dx * hz + dz * hx
	local ox, oz = math.max(math.abs(across) - hw, 0), math.max(math.abs(along) - hd, 0)
	return math.sqrt(ox * ox + oz * oz)
end

t.test("ambient box starts at least MIN_SPAWN_DIST from the camera for any heading", function()
	for deg = 0, 350, 30 do
		local a = math.rad(deg)
		local x, y, z, hx, hz = AmbientModel.spawnCentre(10, 5, -20, math.cos(a) * 0.7, math.sin(a) * 0.7, 0, 0, 12)
		t.near(hx * hx + hz * hz, 1, 1e-9)
		t.eq(y, 17)
		local d = distToBox(10, -20, x, z, hx, hz, 30, AmbientModel.BOX_HALF_DEPTH)
		t.ok(d >= AmbientModel.MIN_SPAWN_DIST - 1e-6, "heading " .. deg .. " distance " .. d)
	end
end)

t.test("looking straight down keeps the previous heading", function()
	local _, _, _, hx, hz = AmbientModel.spawnCentre(0, 0, 0, 0.01, 0.0, 0, 1, 12)
	t.eq(hx, 0)
	t.eq(hz, 1)
	local _, _, _, fx, fz = AmbientModel.spawnCentre(0, 0, 0, 0, 0, 0, 0, 12)
	t.eq(fx, 0)
	t.eq(fz, -1)
end)

t.test("rain streak uses a positive Squash and a visible size", function()
	t.ok(AmbientModel.RAIN.squash > 0, "negative Squash makes particles wider and shorter")
	t.ok(AmbientModel.RAIN.size >= 0.15 and AmbientModel.RAIN.size <= 0.3)
	t.ok(AmbientModel.RAIN.transparency <= 0.5)
end)

return t.finish()
