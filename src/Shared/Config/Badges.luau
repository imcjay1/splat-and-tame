--!strict
-- Roblox badges granted by stage first-entry rewards ({ kind = "Badge", badgeKey }). robloxId = 0 until
-- Cameron creates the badge on the Creator Dashboard; the awarding role must treat 0 as "skip".
-- Pure data.

export type Badge = {
	id: string, -- badgeKey
	displayName: string,
	robloxId: number,
}

local Badges: { Badge } = {
	{ id = "SummitMeadow", displayName = "Puff Tree Crown", robloxId = 0 },
	{ id = "SummitCandy", displayName = "Sugarloaf Crown", robloxId = 0 },
	{ id = "SummitCrystal", displayName = "Glass Crown", robloxId = 0 },
	{ id = "SummitStorm", displayName = "Thunder Anvil", robloxId = 0 },
}

return Badges
