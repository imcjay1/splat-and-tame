--!strict
-- Client side of the invite reward. Pure: the LaunchData string the invite carries and the copy numbers. The server
-- (Server/Social/InviteLogic) decides who is rewarded; tests pin the two strings together.

local InviteModel = {}

InviteModel.LAUNCH_PREFIX = "inv:"

function InviteModel.launchData(userId: number): string
	return InviteModel.LAUNCH_PREFIX .. tostring(math.floor(userId))
end

-- Whole minutes of the boost, for the button's sub-line.
function InviteModel.minutes(inviteDoubleSeconds: number): number
	return math.max(1, math.floor(inviteDoubleSeconds / 60 + 0.5))
end

return InviteModel
