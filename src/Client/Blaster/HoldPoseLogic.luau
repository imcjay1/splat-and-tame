--!strict
-- Pure part of the blaster hold pose (HoldPose): which parts make the right arm and where the hand is held.

local HoldPoseLogic = {}

HoldPoseLogic.RAISE = math.rad(90) -- the hand's -Y is the nozzle (BlasterRig): 90 degrees points it dead ahead

HoldPoseLogic.RIG_PARTS = {
	UpperTorso = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	Torso = true,
	["Right Arm"] = true,
} :: { [string]: boolean }

export type Rig = { r6: boolean, torso: any, upper: any, hand: any, arm: { any } }

-- find(name) -> the character's child or nil. nil until every part of the arm is there.
function HoldPoseLogic.rigOf(find: (string) -> any?): Rig?
	local torso, upper, lower, hand = find("UpperTorso"), find("RightUpperArm"), find("RightLowerArm"), find("RightHand")
	if torso and upper and lower and hand then
		return { r6 = false, torso = torso, upper = upper, hand = hand, arm = { upper, lower } }
	end
	local t6, a6 = find("Torso"), find("Right Arm")
	if t6 and a6 then
		return { r6 = true, torso = t6, upper = a6, hand = a6, arm = { a6 } }
	end
	return nil
end

-- Where the hand is held, in the torso's frame: in line with the shoulder, a little under full reach so the elbow
-- never locks and pops.
function HoldPoseLogic.targetOffset(torsoX: number, torsoY: number, armX: number, _armY: number, reach: number, r6: boolean): (number, number, number)
	local x = (torsoX + armX) / 2
	local y = torsoY * (if r6 then 0.25 else 0.35)
	return x, y, -reach * 0.95
end

-- Where the nozzle (the hand's -Y) points in the character's frame at the target. Roblox: forward is -Z.
function HoldPoseLogic.nozzleDir(): (number, number, number)
	return 0, -math.cos(HoldPoseLogic.RAISE), -math.sin(HoldPoseLogic.RAISE)
end

return HoldPoseLogic
