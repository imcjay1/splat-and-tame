--!strict
-- QA4 (Studio, 21 Dec: "at the Fire Rate stand the camera clips into the stand model and hides the player").
-- Root cause: Roblox's Poppercam only pulls the camera in front of parts that are CanCollide and less than 25%
-- transparent. Stand, altar, pod shop and portal art is non-colliding (its collision is invisible boxes, which the
-- popper ignores as transparent), so the camera sat inside the art and the art hid the character. The art also has
-- CanQuery off, so a raycast cannot find it either.
-- Fix (UI/CameraClear): every 0.1 s, each tagged stand-like model near the player is tested as a box against the
-- camera-to-head segment (and the camera point itself); a model in the way fades to FADE, then comes back. Pure maths
-- here, in the box's own space, so Lune tests it. No Roblox types.
local CameraClearLogic = {}

CameraClearLogic.FADE = 0.75 -- LocalTransparencyModifier for art in the way (the player shows through clearly)
CameraClearLogic.PAD = 0.75 -- studs added round each box (the camera's near plane, the character's shoulders)
CameraClearLogic.RANGE = 70 -- only models whose box centre is this close to the character are tested
CameraClearLogic.MAX_MODEL = 40 -- a tagged part's parent model bigger than this (a plot) is not faded as a whole
CameraClearLogic.INTERVAL = 0.1 -- seconds between checks (a task loop, not a per-frame handler)
CameraClearLogic.HEAD_INSET = 0.6 -- the segment stops this far short of the head (the character's own box is not "in the way")
-- Tags whose models are faded (World.Tags names plus the pass 11 extras).
CameraClearLogic.TAGS = { "UpgradeStand", "EggStand", "EggAltar", "RebirthStand", "LuckStand", "SkillShrine", "FusionForge", "IslandPortal", "IslandGate", "PaintNest", "DailyGiftChest", "IndexBoard", "GroupBoard" }

export type V = { x: number, y: number, z: number }

-- Does the segment a->b (in the box's own space, the box centred at the origin with half sizes h) touch the box grown
-- by pad? Slab test; a point inside counts.
function CameraClearLogic.segmentHitsBox(a: V, b: V, h: V, pad: number): boolean
	local tmin, tmax = 0, 1
	local A = { a.x, a.y, a.z }
	local B = { b.x, b.y, b.z }
	local H = { h.x + pad, h.y + pad, h.z + pad }
	for i = 1, 3 do
		local d = B[i] - A[i]
		if math.abs(d) < 1e-9 then
			if A[i] < -H[i] or A[i] > H[i] then
				return false
			end
		else
			local t1 = (-H[i] - A[i]) / d
			local t2 = (H[i] - A[i]) / d
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin = math.max(tmin, t1)
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return false
			end
		end
	end
	return true
end

-- The segment end: HEAD_INSET short of the head, towards the camera.
function CameraClearLogic.segmentEnd(cam: V, head: V): V
	local dx, dy, dz = cam.x - head.x, cam.y - head.y, cam.z - head.z
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len <= CameraClearLogic.HEAD_INSET then
		return head
	end
	local k = CameraClearLogic.HEAD_INSET / len
	return { x = head.x + dx * k, y = head.y + dy * k, z = head.z + dz * k }
end

-- The transparency modifier to write on a part: FADE while in the way, 0 when not; nil = leave it alone (a part
-- someone else hid, WorldHide's 1, or a part we did not fade).
function CameraClearLogic.target(inWay: boolean, current: number, ours: boolean): number?
	if current >= 0.99 and not ours then
		return nil -- hidden by StandGate / WorldHide: never shown by us
	end
	if inWay then
		return if current < CameraClearLogic.FADE then CameraClearLogic.FADE else nil
	end
	if ours then
		return 0
	end
	return nil
end

return CameraClearLogic
