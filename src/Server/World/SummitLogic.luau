--!strict
-- Summit badge rules. Pure: the Roblox calls are passed in as deps, so Lune tests use a test double.

local SummitLogic = {}

SummitLogic.REACH_XZ_PAD = 2 -- studs past the part's half size that still counts as standing on the summit
SummitLogic.REACH_UP = 10 -- studs above the part that still count
SummitLogic.REACH_DOWN = 4

-- Summit parts are not guaranteed CanTouch, so reaching is a position check, not a Touched event.
function SummitLogic.reached(partX: number, partY: number, partZ: number, sizeX: number, sizeZ: number, rootX: number, rootY: number, rootZ: number): boolean
	if math.abs(rootX - partX) > sizeX * 0.5 + SummitLogic.REACH_XZ_PAD then
		return false
	end
	if math.abs(rootZ - partZ) > sizeZ * 0.5 + SummitLogic.REACH_XZ_PAD then
		return false
	end
	local dy = rootY - partY
	return dy <= SummitLogic.REACH_UP and dy >= -SummitLogic.REACH_DOWN
end

-- Badge key for a Summit: its Badge attribute, else the Badge reward on the stage's first entry.
function SummitLogic.badgeKey(attr: any, stage: { firstEntry: { { kind: string, badgeKey: string? } } }?): string?
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	if stage then
		for _, r in stage.firstEntry do
			if r.kind == "Badge" and r.badgeKey then
				return r.badgeKey
			end
		end
	end
	return nil
end

export type Deps = {
	badgeById: { [string]: { id: string, robloxId: number } },
	hasBadge: (userId: number, robloxId: number) -> boolean, -- Roblox: BadgeService:UserHasBadgeAsync
	awardBadge: (userId: number, robloxId: number) -> boolean, -- Roblox: BadgeService:AwardBadge, same call DataService uses
	log: (message: string) -> (),
}

-- awarded: { [userId]: { [badgeKey]: true } } this session. Returns what happened:
-- "Awarded" | "Already" | "Unknown" (key not in Config.Badges) | "NoId" (robloxId 0, creator dashboard not done) | "Failed".
function SummitLogic.award(awarded: { [number]: { [string]: boolean } }, userId: number, key: string, deps: Deps): string
	local mine = awarded[userId]
	if mine and mine[key] then
		return "Already"
	end
	local badge = deps.badgeById[key]
	if not badge then
		deps.log("Summit: unknown badge key " .. key)
		return "Unknown"
	end
	-- remember the attempt either way so a player standing on the summit is not re-checked every poll
	if not mine then
		mine = {}
		awarded[userId] = mine
	end
	mine[key] = true
	if badge.robloxId == 0 then
		deps.log(("Summit: user %d reached the summit, badge %s has no Roblox id yet (not awarded)"):format(userId, key))
		return "NoId"
	end
	if deps.hasBadge(userId, badge.robloxId) then
		deps.log(("Summit: user %d already owns badge %s"):format(userId, key))
		return "Already"
	end
	if deps.awardBadge(userId, badge.robloxId) then
		deps.log(("Summit: awarded badge %s to user %d"):format(key, userId))
		return "Awarded"
	end
	deps.log(("Summit: badge %s not awarded to user %d"):format(key, userId))
	return "Failed"
end

return SummitLogic
