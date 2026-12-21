--!strict
-- feel11 (Cameron 21 Dec 18:16/18:17): the tame camera frames the real creature, the blaster points forward, and the
-- crosshair is never under the UI.
local t = require("./lib/t")
local fs = require("@lune/fs")
local CineTarget = require("../src/Client/UI/CineTarget")
local Rig = require("../src/Client/UI/CameraRig")
local Style = require("../src/Client/UI/CinematicStyle")
local HPL = require("../src/Client/Blaster/HoldPoseLogic")
local PointerMode = require("../src/Client/Blaster/PointerMode")

------------------------------------------------------------------------ 1. tame camera target
t.test("resolution order: stage, live, snap, beside, pen", function()
	local all: { CineTarget.Cand } = {
		{ kind = "pen", alive = true },
		{ kind = "beside", alive = true, hasArt = true },
		{ kind = "snap", alive = true, age = 1, hasArt = true },
		{ kind = "live", alive = true },
		{ kind = "stage", alive = true },
	}
	t.eq(all[CineTarget.pick(all) :: number].kind, "stage")
	all[5].alive = false
	t.eq(all[CineTarget.pick(all) :: number].kind, "live", "the wild model before any snapshot")
	all[4].alive = false
	t.eq(all[CineTarget.pick(all) :: number].kind, "snap")
	all[3].age = 25
	t.eq(all[CineTarget.pick(all) :: number].kind, "beside", "a stale snapshot is never framed")
	all[2].hasArt = false
	all[3].age = 1
	all[3].hasArt = false
	t.eq(all[CineTarget.pick(all) :: number].kind, "pen", "no template art: the pen copy")
end)

t.test("a reward tame (no wild model, no snapshot) frames a stage beside the player, not the pen across the island", function()
	local i = CineTarget.pick({
		{ kind = "stage", alive = false },
		{ kind = "live", alive = false },
		{ kind = "snap", alive = true, age = nil, hasArt = true },
		{ kind = "beside", alive = true, hasArt = true },
		{ kind = "pen", alive = true },
	})
	t.eq(i, 4)
	local r, a = CineTarget.besideOffset()
	t.ok(r > 0 and a > 0 and r + a <= 10, "close to the player and in front of them")
end)

t.test("never targets a destroyed instance; nothing alive means the camera is not taken", function()
	t.eq(CineTarget.pick({ { kind = "stage", alive = false }, { kind = "live", alive = false }, { kind = "pen", alive = false } }), nil)
	t.ok(CineTarget.needsResolve(true, false), "a framed model that was destroyed is resolved again")
	t.ok(CineTarget.needsResolve(false, false))
	t.ok(not CineTarget.needsResolve(true, true))
end)

t.test("framing by size: every creature fills a readable share of the screen at the reveal's closest dolly", function()
	for _, size in { { 1, 1, 1 }, { 1.5, 1.5, 1.5 }, { 3, 2.5, 3 }, { 5, 4, 5 }, { 13, 9, 10 } } do
		local r = Rig.boundingRadius(size[1], size[2], size[3])
		for _, dolly in { 0.55, 1.0 } do
			local d = Rig.distance(size[1], size[2], size[3], dolly, Style.camera)
			local f = CineTarget.fill(r, d, Style.camera.baseFov)
			t.ok(f >= 0.08, ("size %g too small on screen at dolly %g (%.2f)"):format(size[1], dolly, f))
			t.ok(f <= 1.0, ("size %g overflows the screen at dolly %g (%.2f)"):format(size[1], dolly, f))
			t.ok(d > r * 1.1, "camera outside the creature")
		end
	end
end)

t.test("look point is the body, focus band holds the whole creature", function()
	local _, y = CineTarget.lookPoint(0, 10, 0, 4)
	t.ok(y > 10 and y < 12, "just above the box centre, below the top")
	local fd, fr = CineTarget.focus(9, 2)
	t.eq(fd, 9)
	t.ok(fr >= 2, "the in-focus radius covers the bounding sphere")
end)

t.test("Cinematics frames through CineTarget, makes a stage copy, focuses DoF and drops the stage", function()
	local src = fs.readFile("src/Client/UI/Cinematics.luau")
	for _, s in { "CineTarget.pick(", "CineTarget.needsResolve(", "takeStage(uid, result.creatureId", "DepthOfFieldEffect", "dropStage(result.uid)", "takeCamera = false" } do
		t.ok(string.find(src, s, 1, true) ~= nil, s)
	end
	t.ok(not string.find(src, "pivot = root.Position + root.CFrame.LookVector * CinematicStyle.camera.fallbackDistance", 1, true), "no orbit round an empty spot")
end)

------------------------------------------------------------------------ 2. blaster points forward
t.test("nozzle points forward (-Z) and level after the hold raise, R15 and R6", function()
	for _, r6 in { false, true } do
		local x, y, z = HPL.nozzleDir(r6, math.rad(88))
		t.near(x, 0, 1e-6, "no sideways")
		t.ok(z < -0.99, "forward on " .. (if r6 then "R6" else "R15"))
		t.ok(math.abs(y) < 0.05, "level, not down")
		local _, y0 = HPL.nozzleDir(r6, 0)
		t.near(y0, -1, 1e-9, "unraised hangs down (the reported bug)")
	end
end)

t.test("the raise goes into the joint offset the Animator never writes", function()
	t.eq(HPL.offsetProperty("Motor6D"), "C0")
	t.eq(HPL.offsetProperty("AnimationConstraint"), "Attachment0")
	t.eq(HPL.offsetProperty("Weld"), nil)
	local src = fs.readFile("src/Client/Blaster/HoldPose.luau")
	t.ok(string.find(src, "HoldPoseLogic.offsetProperty(", 1, true) ~= nil)
	t.ok(string.find(src, "e.base:Lerp(CFrame.identity, e.weight)\n", 1, true) ~= nil, "Transform only fades the swing; no raise in it")
end)

------------------------------------------------------------------------ 3. crosshair on top
local function luauFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			luauFiles(p, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, p)
		end
	end
end

t.test("the crosshair's DisplayOrder is above every other ScreenGui in the codebase", function()
	local files: { string } = {}
	luauFiles("src", files)
	local maxOther, seen = -math.huge, 0
	for _, f in files do
		local src = fs.readFile(f)
		for v in string.gmatch(src, "DisplayOrder%s*=%s*(%-?%d+)") do
			seen += 1
			maxOther = math.max(maxOther, tonumber(v) :: number)
		end
	end
	t.ok(seen > 20, "scan found the game's ScreenGuis")
	t.ok(PointerMode.DISPLAY_ORDER > maxOther, ("crosshair %d vs highest other %d"):format(PointerMode.DISPLAY_ORDER, maxOther))
	local ret = fs.readFile("src/Client/Blaster/Reticle.luau")
	t.ok(string.find(ret, "gui.DisplayOrder = PointerMode.DISPLAY_ORDER", 1, true) ~= nil)
	t.ok(string.find(ret, "gui.IgnoreGuiInset = true", 1, true) ~= nil)
end)

t.test("over clickable UI the crosshair hides and the arrow comes back", function()
	t.ok(PointerMode.overUi({ { className = "ImageButton", active = true, visible = true } }))
	t.ok(PointerMode.overUi({ { className = "Frame", active = true, visible = true } }), "an Active panel")
	t.ok(not PointerMode.overUi({ { className = "Frame", active = false, visible = true } }), "decoration does not count")
	t.ok(not PointerMode.overUi({ { className = "TextButton", active = true, visible = true, own = true } }), "the crosshair's own gui")
	local cross, icon = PointerMode.decide(true, true, false, true)
	t.eq(cross, false)
	t.eq(icon, true)
	cross, icon = PointerMode.decide(true, true, false, false)
	t.eq(cross, true)
	t.eq(icon, false, "over the world the crosshair replaces the arrow")
	cross, icon = PointerMode.decide(true, true, true, true)
	t.eq(cross, true, "shift lock: centre crosshair stays")
	cross, icon = PointerMode.decide(false, true, false, false)
	t.eq(cross, false)
	t.eq(icon, true)
	cross, icon = PointerMode.decide(true, false, false, true)
	t.eq(cross, true, "touch: unchanged")
end)

return t.finish()
