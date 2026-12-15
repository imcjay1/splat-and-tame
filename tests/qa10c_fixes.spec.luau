--!strict
-- Pass 10, Studio v156: the camera lease and its watchdog, and the More fan's close rules.
local fs = require("@lune/fs")
local t = require("./lib/t")
local CL = require("../src/Client/UI/CameraLeaseLogic")
local HudModel = require("../src/Client/UI/HudModel")

t.test("the camera lease: owners, tokens, timeouts, Custom back with the last release", function()
	local s = CL.new()
	local a = CL.take(s, "cinematic", 0, 10)
	local b = CL.take(s, "director", 1, 2)
	t.ok(CL.active(s, 1.5))
	t.eq(CL.release(s, "director", b), false, "the cinematic still holds it")
	t.eq(CL.release(s, "cinematic", a - 99), false, "a stale token does not end a newer take")
	t.eq(CL.release(s, "cinematic", a), true, "the last release: restore Custom")
	-- a lease that is never released ends at its timeout
	CL.take(s, "arrival", 10, 1.9)
	t.ok(CL.active(s, 11.8))
	t.ok(not CL.active(s, 12.0), "timed out")
	-- a newer take by the same owner wins over the older token
	local s2 = CL.new()
	local old = CL.take(s2, "cinematic", 0, 5)
	local new = CL.take(s2, "cinematic", 1, 5)
	t.eq(CL.release(s2, "cinematic", old), false, "the old run's cleanup leaves the new run's lease")
	t.eq(CL.release(s2, "cinematic", new), true)
end)

t.test("the watchdog: a scripted camera with no lease goes back to Custom after 0.5 s", function()
	local s = CL.new()
	t.eq(CL.watch(s, "Custom", nil, 0), "ok")
	t.eq(CL.watch(s, "Scriptable", nil, 0), "wait", "first seen: give a taker a moment")
	t.eq(CL.watch(s, "Scriptable", 0, 0.3), "wait")
	t.eq(CL.watch(s, "Scriptable", 0, 0.5), "restore")
	t.eq(CL.watch(s, "Fixed", 0, 0.6), "restore", "Fixed counts too")
	CL.take(s, "cinematic", 0, 10)
	t.eq(CL.watch(s, "Scriptable", 0, 5), "ok", "a live lease keeps it scripted")
	t.eq(CL.watch(s, "Scriptable", 0, 11), "restore", "until the lease times out")
end)

t.test("every client place that scripts the camera goes through the lease", function()
	local function walk(dir: string, out: { string })
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path, out)
			elseif string.sub(name, -5) == ".luau" then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	walk("src/Client", files)
	for _, path in files do
		local src = fs.readFile(path)
		local n = 0
		for line in string.gmatch(src, "[^\n]+") do
			n += 1
			if not string.match(line, "^%s*%-%-") then
				-- only the lease sets Custom or the subject; a Scriptable write must sit inside a held lease
				if string.find(line, "CameraType = Enum.CameraType.Custom", 1, true) or string.find(line, "CameraSubject = ", 1, true) then
					t.ok(path == "src/Client/UI/CameraLease.luau", string.format("%s:%d restores the camera outside the lease", path, n))
				end
				if string.find(line, "CameraType = prevType", 1, true) then
					t.ok(false, string.format("%s:%d restores a remembered camera type", path, n))
				end
			end
		end
	end
	for _, f in { "src/Client/Onboarding/Director.luau", "src/Client/UI/Cinematics.luau", "src/Client/UI/FirstSessionArrival.luau" } do
		local src = fs.readFile(f)
		t.ok(string.find(src, "CameraLease.take(", 1, true) ~= nil and string.find(src, "CameraLease.release(", 1, true) ~= nil, f)
	end
	t.ok(string.find(fs.readFile("src/Client/UI/UI.client.luau"), "CameraLease).start()", 1, true) ~= nil, "the watchdog starts with the UI")
end)

t.test("the More fan: the opening tap never closes it, a tap on a tile runs the tile", function()
	t.ok(HudModel.FAN_GUARD >= 0.2)
	t.eq(HudModel.fanCloseOnRelease(true, 0.05, false), false, "the opening tap's own release")
	t.eq(HudModel.fanCloseOnRelease(true, 0.19, false), false)
	t.eq(HudModel.fanCloseOnRelease(true, 0.6, true), false, "over a tile: the tile acts")
	t.eq(HudModel.fanCloseOnRelease(true, 0.6, false), true, "elsewhere: close")
	t.eq(HudModel.fanCloseOnRelease(false, 5, false), false)
	t.ok(string.find(fs.readFile("src/Client/UI/Hud.luau"), "HudModel.fanCloseOnRelease(", 1, true) ~= nil)
end)

return t.finish()
