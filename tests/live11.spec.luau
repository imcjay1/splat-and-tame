--!nocheck
-- live11 (21 Dec, debugged live in Studio): the causes behind the broken stand-in, the lost popup, the summary words,
-- the pen facing and the camera blockers, each pinned where a headless test can catch it.
local t = require("./lib/t")
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Pose = require("../src/Client/UI/StandInPose") :: any
local PM = require("../src/Client/UI/PetPopupModel") :: any
local SM = require("../src/Client/UI/UnlockSummaryModel") :: any
local FG = require("../src/Shared/Logic/FeatureGate") :: any
local PS = require("../src/Server/Creatures/PenShowcase") :: any
local CC = require("../src/Client/UI/CameraClearLogic") :: any
local CT = require("../src/Client/UI/CineFrame") :: any
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

-- Plain tables with real CFrames: Lune hands out a new userdata for the same instance each time, so instances cannot
-- key a table the way StandInPose.rest walks the joints (they can in Roblox).
local BASES = { Part = "BasePart", Motor6D = "JointInstance", WeldConstraint = "WeldConstraint", Model = "Model" }
local Instance = {}
function Instance.new(class: string): any
	local o = { ClassName = class, _kids = {}, _attrs = {} }
	return setmetatable(o, {
		__index = {
			IsA = function(_, c: string): boolean
				return c == class or BASES[class] == c
			end,
			GetDescendants = function(self): { any }
				local out = {}
				local function walk(x: any)
					for _, k in x._kids do
						table.insert(out, k)
						walk(k)
					end
				end
				walk(self)
				return out
			end,
			FindFirstChild = function(self, n: string): any
				for _, k in self._kids do
					if k.Name == n then
						return k
					end
				end
				return nil
			end,
			Destroy = function(self)
				table.remove(self.Parent._kids, table.find(self.Parent._kids, self))
			end,
			GetTags = function(self): { string }
				return table.clone(self._tags or {})
			end,
			RemoveTag = function(self, tag: string)
				table.remove(self._tags, table.find(self._tags, tag))
			end,
			GetAttributes = function(self): any
				return table.clone(self._attrs)
			end,
			GetAttribute = function(self, k: string): any
				return self._attrs[k]
			end,
			SetAttribute = function(self, k: string, v: any)
				self._attrs[k] = v
			end,
		},
		__newindex = function(self, k: string, v: any)
			rawset(self, k, v)
			if k == "Parent" then
				table.insert(v._kids, self)
			end
		end,
	})
end

local function read(p: string): string
	return fs.readFile(p)
end
local function has(p: string, s: string): boolean
	return string.find(read(p), s, 1, true) ~= nil
end

------------------------------------------------------------------------ 1. the stand-in
-- Puff Bun as the client sees it: no PrimaryPart, an ear first, the ear's own frame turned on its side.
local function bun(): (any, any, any, any)
	local m = Instance.new("Model")
	local function part(name: string, cf: any): any
		local p = Instance.new("Part")
		p.Name = name
		p.CFrame = cf
		p.Parent = m
		return p
	end
	local ear = part("EarR", CFrame.new(1, 5, 0) * CFrame.Angles(math.rad(90), 0, 0))
	local root = part("Root", CFrame.new(0, 2, 0))
	local body = part("Body", CFrame.new(0, 1.5, 0))
	local function joint(a: any, b: any)
		local j = Instance.new("Motor6D")
		j.Part0, j.Part1 = a, b
		j.C0 = a.CFrame:Inverse() * b.CFrame
		j.C1 = CFrame.new()
		j.Parent = a
	end
	joint(root, body)
	joint(body, ear)
	return m, root, body, ear
end

t.test("a copy with no PrimaryPart turns about its Root, never its first limb", function()
	local m, root = bun()
	t.eq(m.PrimaryPart, nil)
	t.ok(Pose.prepare(m))
	t.ok(m.PrimaryPart == root, "Root, not the ear that happens to come first")
end)

t.test("a copy taken mid-animation goes back to the rest pose, whole", function()
	local m, root, body, ear = bun()
	local wantBody, wantEar = body.CFrame.Position, ear.CFrame.Position
	body.CFrame = CFrame.new(4, 9, 2) * CFrame.Angles(1, 0, 0) -- thrown about by a clip and the catch spin
	ear.CFrame = CFrame.new(-7, 3, 1)
	Pose.prepare(m)
	t.ok((body.CFrame.Position - wantBody).Magnitude < 1e-3, "body back on the root")
	t.ok((ear.CFrame.Position - wantEar).Magnitude < 1e-3, "ear back on the body")
	t.ok(root.CFrame.Position == Vector3.new(0, 2, 0), "the root itself never moves")
	for _, p in { root, body, ear } do
		t.ok(p.Anchored and not p.CanQuery and not p.CanCollide)
	end
end)

t.test("the catch's own dressing is not copied (its ring made the box 9 studs wide)", function()
	local m = bun()
	for _, n in { "TameBubble", "ReservedRing" } do
		local x = Instance.new(if n == "TameBubble" then "Part" else "Model")
		x.Name = n
		x.Parent = m
	end
	m:SetAttribute("Uid", "c1")
	m._tags = { "LiveCreature", "VoxelAnimal" }
	Pose.prepare(m)
	t.eq(#m:GetTags(), 0, "no system mistakes it for a wild creature by tag")
	for _, d in m:GetDescendants() do
		t.ok(not d:IsA("JointInstance"), "a statue: nothing can move one part on its own")
	end
	t.eq(m:FindFirstChild("TameBubble"), nil)
	t.eq(m:FindFirstChild("ReservedRing"), nil)
	t.eq(m:GetAttribute("Uid"), nil, "nothing mistakes it for a wild creature")
end)

t.test("one stand-in, found by the WILD uid: the server sends it, every client user links it", function()
	local cs = read("src/Server/Creatures/CreatureService.luau")
	local i = string.find(cs, "result.wildUid = live.uid -- live11", 1, true)
	local j = string.find(cs, 'Net.fire("TameResult", player, result)', 1, true)
	t.ok(i ~= nil and j ~= nil and i < j, "wildUid is on the result before it is sent")
	t.ok(has("src/Client/UI/PetPopup.luau", "StandIn.link(spec.uid, spec.wildUid)"))
	t.ok(has("src/Client/UI/LuckSpin.luau", "wildUid"))
	t.ok(has("src/Client/UI/Cinematics.luau", "StandIn.link(result.uid, result.wildUid)"))
	t.ok(has("src/Client/UI/StandIn.luau", 'StandIn.BUBBLES = "CreatureBubbles"'), "the server's bubble folder is searched too")
	for _, f in { "PetPopup", "Cinematics" } do
		t.ok(not has("src/Client/UI/" .. f .. ".luau", ":Clone()"), f .. " builds no copy of its own")
	end
end)

t.test("a spot inside a prop is refused; reward pets stand clear of the player, giants shrunk", function()
	-- a 4 x 3 x 4 pedestal; a bun 3 wide, 4 tall
	t.ok(Pose.touches(1, -1.5, 1, 2, 1.5, 2, 3, 4), "inside it")
	t.ok(not Pose.touches(6, -1.5, 0, 2, 1.5, 2, 3, 4), "beside it")
	t.ok(not Pose.touches(0, 1.5, 0, 2, 1.5, 2, 3, 4), "standing on top is fine")
	t.eq(Pose.besideScale(4), 1)
	t.near(30 * Pose.besideScale(30), Pose.BESIDE_MAX, 1e-6)
	local r, a = Pose.besideOffset(8)
	t.ok(r >= 4 + 2 and a >= 4 + 2, "its edge stays off the player")
end)

------------------------------------------------------------------------ 2. the frame
t.test("tame frame: the whole animal inside the bars with the popup's box above its head", function()
	local bar = 0.1 -- FxScreen's letterbox share, generous
	for _, h in { 3, 6, 30 } do
		for _, dolly in { 1, 0.7, 0.5 } do
			local fov = 70
			local d = CT.distanceFor(h, fov, CT.fillFor(dolly))
			local visible = 2 * d * math.tan(math.rad(fov / 2))
			local look = CT.framedLookY(10, d, fov)
			local function y(worldY: number): number -- share of the screen height from the top
				return 0.5 - (worldY - look) / visible
			end
			local top, bottom = y(10 + h / 2), y(10 - h / 2)
			t.ok(bottom <= 1 - bar, string.format("h %g dolly %g: feet at %.2f", h, dolly, bottom))
			t.ok(top >= PM.CINE_SHARE, string.format("h %g dolly %g: head at %.2f, popup %.2f", h, dolly, top, PM.CINE_SHARE))
		end
	end
end)

t.test("the reveal hides the player, the walk-up cards and other animals, and gives them back", function()
	local src = read("src/Client/UI/CinematicCamera.luau")
	for _, s in { "hide(localPlayer.Character)", "CineTarget.DOCKED", "clearView(subject, model", "showAgain()", "sg.Enabled = true" } do
		t.ok(string.find(src, s, 1, true) ~= nil, s)
	end
	t.ok(has("src/Client/Blaster/FirstPersonBlaster.luau", "Enum.CameraType.Scriptable"), "a hidden player in a reveal is not first person")
end)

------------------------------------------------------------------------ 3. the popup
t.test("popup: always whole on screen, wherever the animal is", function()
	for _, vp in { { 844, 390 }, { 1180, 820 }, { 1280, 720 }, { 1199, 530 } } do
		local vw, vh = vp[1], vp[2]
		for _, p in { { vw / 2, vh / 2, true }, { -300, 50, true }, { vw + 90, vh + 400, true }, { 40, -20, true }, { 100, 100, false } } do
			for _, cine in { true, false } do
				local x, y, side = PM.seat(p[1], p[2], p[3], 260, vw, vh, cine)
				t.ok(x - side / 2 >= 0 and x + side / 2 <= vw and y - side >= 0 and y <= vh, string.format("%dx%d at %d,%d", vw, vh, p[1], p[2]))
				t.ok(side >= 90, "readable")
			end
		end
	end
	local x, y = PM.seat(500, 400, true, 200, 1280, 720, false)
	t.ok(x == 500 and y == 400, "bottom-centre on the point above the head when there is room")
	t.eq(PM.ANCHOR_ORDER[1], "stage", "the reveal's own stand-in first")
end)

------------------------------------------------------------------------ 4. the summary
t.test("summary words: every feature has one chosen word that fits the smallest tile; never a phrase's first word", function()
	for _, f in FG.list() do
		if string.sub(f.id, 1, 2) == "x_" then
			continue -- another spec's test feature
		end
		local w = SM.WORDS[f.id]
		t.ok(type(w) == "string" and not string.find(w, "%s"), f.id .. " has one word")
		t.ok(SM.wordFits(w, SM.TILE_MIN), f.id .. ": " .. tostring(w) .. " fits")
		t.eq(SM.tileWord({ key = "feature:" .. f.id, kind = "feature", icon = "x", label = f.reveal.words, featureId = f.id }, SM.TILE_MIN), w)
	end
	t.eq(SM.tileWord({ key = "a", kind = "feature", icon = "x", label = "Your lucky odds" }, 96), nil, "an unknown phrase is icon only")
end)

t.test("summary: 28 unlocks draw 4 tiles and +24; the header still counts 28", function()
	local list = {}
	for i = 1, 28 do
		list[i] = { key = "k" .. i, kind = "feature", icon = "x", value = i }
	end
	local c = SM.capped(list)
	t.eq(#c, SM.MAX_TILES + 1)
	t.eq(SM.tileWord(c[#c], SM.TILE_MIN), "+24")
	t.eq(#SM.capped({ list[1], list[2] }), 2)
	local five = table.move(list, 1, 5, 1, {})
	t.eq(#SM.capped(five), 5, "a +1 tile would hide the very tile it replaces")
	t.ok(has("src/Client/UI/UnlockSummary.luau", "tostring(#all)"))
end)

------------------------------------------------------------------------ 5. the pen
t.test("pen front: pets look at the gate on all 8 plots (arch on -z, -x or +x of an unrotated floor)", function()
	for _, g in { { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } } do
		for _, floor in { 0, math.pi / 2 } do
			local yaw, swap = PS.frontYaw(floor, g[1], g[2])
			local f = PS.faceYaw(yaw)
			t.near(-math.sin(f), g[1], 1e-6)
			t.near(-math.cos(f), g[2], 1e-6)
			local q = math.abs(math.sin(yaw - floor))
			t.eq(swap, q > 0.5, "width and depth swap on a quarter turn")
		end
	end
	local yaw = PS.frontYaw(0.3, 0, 0)
	t.eq(yaw, 0.3, "no gate known: the floor's own yaw")
	t.ok(has("src/Server/Creatures/PenDisplay.luau", "PenShowcase.frontYaw(floorYaw, gate.X, gate.Z)"))
end)

------------------------------------------------------------------------ 7. the camera
t.test("camera: the pen fence is tested as four walls, so its corner post fades and the open middle does not", function()
	local function hits(ax: number, ay: number, az: number, bx: number, by: number, bz: number): boolean
		for _, w in CC.fenceWalls(28, 10, 28) do
			if CC.segmentHitsBox({ x = ax - w.x, y = ay - w.y, z = az - w.z }, { x = bx - w.x, y = by - w.y, z = bz - w.z },
				{ x = w.sx / 2, y = w.sy / 2, z = w.sz / 2 }, CC.PAD) then
				return true
			end
		end
		return false
	end
	-- the Fire Rate stand shot: camera (-109.7, 9.9, -94.4), head (-112.7, 7.5, -82.5), fence centre (-96, 8, -104)
	t.ok(hits(-13.7, 1.9, 9.6, -16.7, -0.5, 21.5), "the post in the foreground")
	t.ok(not hits(0, 2, 6, 0, -1, -6), "looking across the inside of the pen")
	t.ok(not hits(0, 12, 34, 0, 0, 22), "the spawn pad's own view")
end)

t.test("camera: boards go off with the art and come back; ground pieces are never blockers", function()
	local src = read("src/Client/UI/CameraClear.luau")
	t.ok(string.find(src, "g.Enabled = false", 1, true) ~= nil and string.find(src, "g.Enabled = true", 1, true) ~= nil)
	t.ok(CC.skipPiece("T_Path_Corner_B") and CC.skipPiece("H_Lawn_A") and not CC.skipPiece("P_NestPedestal_A"))
	t.ok(CC.isBlocker(4, 3, 4) and not CC.isBlocker(6.5, 0.5, 6.5) and not CC.isBlocker(96, 4, 96))
	t.eq(CC.target(true, CC.FADE, true, CC.CINE_FADE), CC.CINE_FADE, "a reveal takes a half-faded part further")
	t.eq(CC.target(true, 1, false, CC.CINE_FADE), nil, "a hidden stand stays hidden")
end)

return t.finish()
