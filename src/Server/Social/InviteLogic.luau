--!strict
-- Pure rules for the invite reward. No requires, no Roblox globals.
--
-- The reward is "double income for Economy.inviteDoubleSeconds" for the inviter and for the friend who joined. It is
-- built so it cannot be farmed:
--   * the joiner must arrive through the invite: Roblox's own ReferredByPlayerId, or our LaunchData tag with the
--     inviter in the same server (the friend-in-server check);
--   * they must be friends (checked by the runtime), the joiner's account must be old enough and this must be their
--     first session in the game, so a fresh alt cannot be recycled and an existing player cannot be "invited" again;
--   * a joiner is rewarded once ever (an atomic claim in a DataStore, keyed by the joiner), and an inviter/joiner pair
--     once ever;
--   * an inviter earns at most DAILY_CAP rewards a day and LIFETIME_CAP in all;
--   * the boost never stacks past STACK_CAP_SECONDS from now, so back-to-back invites cannot bank hours.

local InviteLogic = {}

InviteLogic.MIN_ACCOUNT_AGE_DAYS = 14
InviteLogic.DAILY_CAP = 3
InviteLogic.LIFETIME_CAP = 20
InviteLogic.STACK_CAP_SECONDS = 2 * 60 * 60
InviteLogic.LAUNCH_PREFIX = "inv:"

-- The inviter id a joiner claims, from their join data: { ReferredByPlayerId, LaunchData }. Returns (userId, source)
-- where source is "referred" (Roblox set it, trusted) or "launch" (client-supplied, needs the inviter in the server).
function InviteLogic.claimedInviter(joinData: any): (number?, string?)
	if type(joinData) ~= "table" then
		return nil, nil
	end
	local ref = joinData.ReferredByPlayerId
	if type(ref) == "number" and ref > 0 and ref == math.floor(ref) then
		return ref, "referred"
	end
	local launch = joinData.LaunchData
	if type(launch) == "string" and #launch <= 40 and string.sub(launch, 1, #InviteLogic.LAUNCH_PREFIX) == InviteLogic.LAUNCH_PREFIX then
		local id = tonumber(string.sub(launch, #InviteLogic.LAUNCH_PREFIX + 1))
		if id and id > 0 and id == math.floor(id) then
			return id, "launch"
		end
	end
	return nil, nil
end

-- The LaunchData string the invite button sends.
function InviteLogic.launchData(inviterUserId: number): string
	return InviteLogic.LAUNCH_PREFIX .. tostring(math.floor(inviterUserId))
end

export type Facts = {
	inviterId: number,
	joinerId: number,
	source: string, -- "referred" | "launch"
	inviterInServer: boolean,
	areFriends: boolean,
	joinerAgeDays: number,
	joinerSessions: number, -- stats.sessions after this load: 1 on the very first session
}

-- Static checks before touching any store. Returns (ok, reason).
function InviteLogic.check(f: Facts): (boolean, string)
	if f.inviterId == f.joinerId then
		return false, "Self"
	end
	if not f.inviterInServer then
		return false, "InviterAway"
	end
	if not f.areFriends then
		return false, "NotFriends"
	end
	if f.joinerAgeDays < InviteLogic.MIN_ACCOUNT_AGE_DAYS then
		return false, "AccountTooNew"
	end
	if f.joinerSessions > 1 then
		return false, "NotNew"
	end
	return true, "Ok"
end

-- The inviter's stored record: { total: number, day: number, today: number, pairs: { [joinerId string]: true } }.
export type Record = { total: number, day: number, today: number, pairs: { [string]: boolean } }

function InviteLogic.emptyRecord(): Record
	return { total = 0, day = 0, today = 0, pairs = {} }
end

-- Apply a claim to the inviter's record. Returns (newRecord, ok, reason); the record is unchanged when not ok.
-- `dayNumber` is floor(os.time() / 86400).
function InviteLogic.claim(rec: any, joinerId: number, dayNumber: number): (Record, boolean, string)
	local r: Record = InviteLogic.emptyRecord()
	if type(rec) == "table" then
		r.total = tonumber(rec.total) or 0
		r.day = tonumber(rec.day) or 0
		r.today = tonumber(rec.today) or 0
		if type(rec.pairs) == "table" then
			for k, v in rec.pairs do
				if v == true then
					r.pairs[tostring(k)] = true
				end
			end
		end
	end
	local key = tostring(math.floor(joinerId))
	if r.pairs[key] then
		return r, false, "PairUsed"
	end
	if r.total >= InviteLogic.LIFETIME_CAP then
		return r, false, "LifetimeCap"
	end
	if r.day ~= dayNumber then
		r.day = dayNumber
		r.today = 0
	end
	if r.today >= InviteLogic.DAILY_CAP then
		return r, false, "DailyCap"
	end
	r.total += 1
	r.today += 1
	r.pairs[key] = true
	return r, true, "Ok"
end

-- Seconds to add to a player's invite boost, given the time it already has left. Never lifts the total above the stack
-- cap; 0 means "already at the cap", so nothing is granted.
function InviteLogic.grantSeconds(baseSeconds: number, remaining: number): number
	local room = InviteLogic.STACK_CAP_SECONDS - math.max(remaining, 0)
	return math.max(0, math.min(baseSeconds, room))
end

return InviteLogic
