--!strict
-- live1: the held blaster jittered on live servers. The server builds and welds it once (BlasterRig.equip) and never
-- moves it again; per-frame posing is client-only at render step Camera+1.
local t = require("./lib/t")
local fs = require("@lune/fs")

local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			walk(p, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, p)
		end
	end
end

t.test("no server file writes a blaster CFrame or C0 outside the one-time build", function()
	local files = {}
	walk("src/Server", files)
	for _, p in files do
		local src = fs.readFile(p)
		local n = 0
		for line in string.gmatch(src, "[^\n]+") do
			local lower = string.lower(line)
			if string.find(lower, "blaster", 1, true) or string.find(line, "handle", 1, true) or string.find(line, "motor", 1, true) then
				if string.find(line, "%.CFrame%s*=") or string.find(line, "%.C0%s*=") or string.find(line, "PivotTo") then
					n += 1
				end
			end
		end
		if string.find(p, "BlasterRig.luau", 1, true) then
			t.eq(n, 2, "BlasterRig sets the handle CFrame and grip C0 once in equip only")
			for _, bad in { "Heartbeat", "Stepped", "RenderStepped", "PreSimulation", "PostSimulation", "while true" } do
				t.ok(not string.find(src, bad, 1, true), "BlasterRig has no per-frame loop: " .. bad)
			end
		else
			t.eq(n, 0, p .. " writes a blaster CFrame/C0")
		end
	end
end)

t.test("shared weld makes every blaster part massless with no collision, touch or query", function()
	local src = fs.readFile("src/Shared/Art/BlasterBuild.luau")
	for _, s in { "d.CanCollide = false", "d.CanQuery = false", "d.CanTouch = false", "d.Massless = true" } do
		t.ok(string.find(src, s, 1, true) ~= nil, s)
	end
end)

t.test("gun11: the hold pose is an engine-solved IKControl; no script ever writes a shoulder joint", function()
	local src = fs.readFile("src/Client/Blaster/HoldPose.luau")
	t.ok(string.find(src, 'Instance.new("IKControl")', 1, true) ~= nil)
	for _, s in { "BindToRenderStep", "Heartbeat", "Stepped", ".Transform =", "C0", "Attachment0" } do
		t.ok(not string.find(src, s, 1, true), "no " .. s)
	end
end)

return t.finish()
