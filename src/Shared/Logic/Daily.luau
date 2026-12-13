--!strict
-- Daily gift streak maths on UTC day numbers (floor(os.time() / 86400)). Pure.

export type Daily = { streak: number, lastClaimDay: number, graceDay: number? }
export type Status = { claimable: boolean, newStreak: number, rewardDay: number, grace: boolean }

local Daily = {}

Daily.SECONDS_PER_DAY = 86400
Daily.CYCLE = 7

function Daily.dayOf(now: number): number
	return math.floor(now / Daily.SECONDS_PER_DAY)
end

-- Claimed yesterday: streak continues. Claimed today: not claimable. Anything older (or never): day 1.
-- rewardDay is 1..7 and wraps after day 7; the streak itself keeps counting past 7.
-- Pass 4 grace (streakCfg = Config.Retention.streak, optional): up to graceDays missed UTC days are forgiven
-- once per graceEveryDays days (daily.graceDay = the UTC day the grace was last used, 0 = never). `grace` is
-- true when this claim would use it; the caller then stores graceDay = today.
export type StreakConfig = { graceDays: number, graceEveryDays: number }
function Daily.status(daily: Daily, today: number, streakCfg: StreakConfig?): Status
	if daily.lastClaimDay == today then
		return { claimable = false, newStreak = daily.streak, rewardDay = ((daily.streak - 1) % Daily.CYCLE) + 1, grace = false }
	end
	local missed = today - daily.lastClaimDay - 1
	local newStreak, grace = 1, false
	if daily.streak > 0 and missed == 0 then
		newStreak = daily.streak + 1
	elseif daily.streak > 0 and streakCfg ~= nil and missed >= 1 and missed <= streakCfg.graceDays then
		local last = daily.graceDay or 0
		if last <= 0 or today - last >= streakCfg.graceEveryDays then
			newStreak, grace = daily.streak + 1, true
		end
	end
	return { claimable = true, newStreak = newStreak, rewardDay = ((newStreak - 1) % Daily.CYCLE) + 1, grace = grace }
end

function Daily.nextClaimAt(today: number): number
	return (today + 1) * Daily.SECONDS_PER_DAY
end

return Daily
