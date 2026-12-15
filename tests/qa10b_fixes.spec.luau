--!strict
-- Pass 10, Studio v155: the More fan crashed in Hud (an if-expression kept one of fanCell's two values) and opened
-- as one row off the screen. This runs Hud's own placement path (Layout.utilOffset, the function Hud calls, with
-- Hud's Players branch) at 7 phone frames with 5 to 7 tiles, and scans src for the same two-value trap.
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")

local function apart(a: any, b: any): boolean
	return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
end

-- Hud's loop over the utility slots, in slot order, Players last (Hud.applyLayout).
local function placeLikeHud(rects: any, ids: { string }): { [string]: any }
	local out = {}
	local ux, uy = rects.utility.x, rects.utility.y
	local utilI = 0
	for _, id in ids do
		local p = rects.players
		if id == "players" and p.w > 0 and (p.x < ux or p.y < uy or p.x >= ux + rects.utility.w) then
			out[id] = { x = p.x, y = p.y, w = p.w, h = p.h }
		else
			utilI += 1
			if not (rects.utilCount and utilI > rects.utilCount) then -- Hud hides a tile with no cell
				local dx, dy = L.utilOffset(rects, utilI)
				out[id] = { x = ux + dx, y = uy + dy, w = rects.utilSize, h = rects.utilSize }
			end
		end
	end
	return out
end

t.test("the More fan, through Hud's own placement path: no error, on screen, clear of fire, jump and the centre box", function()
	local all = { "map", "daily", "goals", "rebirth", "settings", "achievements" }
	local frames = { { 667, 317 }, { 750, 330 }, { 844, 332 }, { 838, 372 }, { 667, 375 }, { 844, 390 }, { 932, 430 } }
	for _, v in frames do
		for util = 4, 6 do
			local info = L.compute(v[1], v[2], true, nil)
			local rects = L.hud(info, 5, { quest = true, utility = util, players = true })
			local ids = table.move(all, 1, util, 1, {})
			table.insert(ids, "players")
			local where = string.format("%dx%d, %d tiles", v[1], v[2], util + 1)
			local ok, placed = pcall(placeLikeHud, rects, ids)
			t.ok(ok, where .. ": " .. tostring(placed))
			if ok then
				local z = L.phoneZones(info)
				-- QA pass 10, v156: "more" stays tappable, never under a fan tile
				for id, r in placed :: any do
					t.ok(apart(r, rects.more) and not rects.fanOverMore, where .. ": " .. id .. " covers the More button")
					t.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= info.viewW + 1e-6 and r.y + r.h <= info.viewH + 1e-6,
						string.format("%s: %s at x %.0f..%.0f is off a %.0f wide frame", where, id, r.x, r.x + r.w, info.viewW))
					t.ok(L.fanClear(info, r), where .. ": " .. id .. " on the fire button or in the jump zone")
					t.ok(apart(r, z.centre), where .. ": " .. id .. " in the centre box")
					t.ok(apart(r, z.stick), where .. ": " .. id .. " in the thumbstick zone")
				end
			end
		end
	end
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, "Layout.utilOffset(rects, utilI)", 1, true) ~= nil, "Hud places the fan with utilOffset")
end)

t.test("no two-value call hides in an if-expression (it keeps only the first value)", function()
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
	walk("src", files)
	for _, path in files do
		local n = 0
		for line in string.gmatch(fs.readFile(path), "[^\n]+") do
			n += 1
			-- local a, b = if ... then f(...) ...
			if string.match(line, "^%s*local [%w_]+%s*,%s*[%w_]+[^=]*=%s*if .- then [%w_%.:]+%(") then
				t.ok(false, string.format("%s:%d: two names from an if-expression call: %s", path, n, line))
			end
		end
	end
end)

t.test("the arrival drop waits for the character and camera, holds Scriptable for its run, splash only with reduced motion", function()
	local src = fs.readFile("src/Client/UI/FirstSessionArrival.luau")
	t.ok(string.find(src, "cam.CameraSubject == hum", 1, true) ~= nil, "waits for the camera subject")
	t.ok(string.find(src, "cam.CameraType = Enum.CameraType.Scriptable", 1, true) ~= nil and string.find(src, "BindToRenderStep", 1, true) ~= nil,
		"re-asserts Scriptable every frame of the drop")
	t.ok(string.find(src, 'CameraLease.release("arrival", lease)', 1, true) ~= nil, "hands the camera back through its lease")
	t.ok(not string.find(src, "skipCinematics", 1, true), "skip cinematics no longer turns the drop into the splash")
	t.ok(not string.find(src, "cam.CameraType ~= Enum.CameraType.Custom then", 1, true), "a camera not yet Custom no longer means splash")
	t.ok(not string.find(src, "ContextActionService", 1, true) and not string.find(src, "Anchored = true\n\troot", 1, true), "input stays free")
end)

return t.finish()
