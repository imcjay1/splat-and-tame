--!strict
-- Pure part of the blaster hold pose (HoldPose): which joint is the right shoulder and how it raises. Lune-tested
-- (tests/qa9d_fixes). A shoulder is a Motor6D on classic rigs, and an AnimationConstraint on avatars built with the
-- newer joint system (QA pass 9, v144: Cameron's avatar has RightShoulder as an AnimationConstraint, and a Motor6D-
-- only lookup left the blaster hanging at the hip, pointing 79.6 degrees down). Both carry the Transform the
-- Animator writes, so the hold writes the same Transform on either.

local HoldPoseLogic = {}

HoldPoseLogic.JOINT_CLASSES = { Motor6D = true, AnimationConstraint = true } :: { [string]: boolean }

-- find(parent, name) -> child or nil; classOf(inst) -> ClassName. Returns the joint and whether it is the R6 one.
function HoldPoseLogic.shoulderOf(character: any, find: (any, string) -> any?, classOf: (any) -> string): (any?, boolean)
	local upper = find(character, "RightUpperArm")
	local j = upper and find(upper, "RightShoulder")
	if j and HoldPoseLogic.JOINT_CLASSES[classOf(j)] then
		return j, false
	end
	local torso = find(character, "Torso")
	local j6 = torso and find(torso, "Right Shoulder")
	if j6 and HoldPoseLogic.JOINT_CLASSES[classOf(j6)] then
		return j6, true
	end
	return nil, false
end

-- The raise as Euler angles (x, y, z) for CFrame.Angles: R15 about the torso's X axis; R6's joint frame is turned
-- 90 degrees, so the same raise is about its Z axis.
function HoldPoseLogic.raiseAngles(r6: boolean, a: number): (number, number, number)
	if r6 then
		return 0, 0, a
	end
	return a, 0, 0
end

-- feel11 (Cameron 18:17, "gun pointing downwards not forwards"): the raise no longer goes into Transform. The
-- Animator owns Transform and, on AnimationConstraint shoulders, the solver reads it after the Animator's own write,
-- so a render-step write never reached the screen and the arm hung at the hip. The raise now goes into the joint's
-- fixed offset, which no animation touches: Motor6D.C0, or the AnimationConstraint's Attachment0.CFrame (part1 =
-- part0 * C0 * Transform * C1^-1, or Attachment1.World = Attachment0.World * Transform: the raise sits in the
-- same place in the chain either way). Transform only has its swing faded out.
function HoldPoseLogic.offsetProperty(className: string): string?
	if className == "Motor6D" then
		return "C0"
	elseif className == "AnimationConstraint" then
		return "Attachment0"
	end
	return nil
end

-- Pure check of the maths: where the hand's -Y (the nozzle, BlasterRig) points in the character's frame after a
-- raise of `a` radians (Roblox: forward is -Z). R6's joint frame is C0 = Angles(0, pi/2, 0) (C1 the same turn, which
-- leaves the arm's -Y alone), so the raise about its Z ends up about the character's X, same as R15.
function HoldPoseLogic.nozzleDir(r6: boolean, a: number): (number, number, number)
	local x, y, z = 0, -1, 0
	local ax, _, az = HoldPoseLogic.raiseAngles(r6, a)
	if r6 then
		-- about local Z, then the joint frame's +90 degree turn about Y: (x, z) -> (z, -x)
		x, y = x * math.cos(az) - y * math.sin(az), x * math.sin(az) + y * math.cos(az)
		x, z = z, -x
	else
		y, z = y * math.cos(ax) - z * math.sin(ax), y * math.sin(ax) + z * math.cos(ax)
	end
	return x, y, z
end

return HoldPoseLogic
