--!strict
-- Daily gift streak maths on UTC day numbers (floor(os.time() / 86400)). Pure.

export type Daily = { streak: number, lastClaimDay: number }
export type Status = { claimable: boolean, newStreak: number, rewardDay: number }

local Daily = {}

Daily.SECONDS_PER_DAY = 86400
Daily.CYCLE = 7

function Daily.dayOf(now: number): number
	return math.floor(now / Daily.SECONDS_PER_DAY)
end

-- Claimed yesterday: streak continues. Claimed today: not claimable. Anything older (or never): day 1.
-- rewardDay is 1..7 and wraps after day 7.
function Daily.status(daily: Daily, today: number): Status
	if daily.lastClaimDay == today then
		return { claimable = false, newStreak = daily.streak, rewardDay = ((daily.streak - 1) % Daily.CYCLE) + 1 }
	end
	local newStreak = if daily.lastClaimDay == today - 1 and daily.streak > 0 then daily.streak + 1 else 1
	return { claimable = true, newStreak = newStreak, rewardDay = ((newStreak - 1) % Daily.CYCLE) + 1 }
end

function Daily.nextClaimAt(today: number): number
	return (today + 1) * Daily.SECONDS_PER_DAY
end

return Daily
