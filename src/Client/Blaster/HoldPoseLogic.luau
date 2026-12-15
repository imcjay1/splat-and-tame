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

return HoldPoseLogic
