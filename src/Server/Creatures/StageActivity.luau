--!strict
-- Which stages are running creatures right now. Pure.
--
-- 80 stages must not all spawn at once (world spec 3.4): a stage spawns only while a player is in it or
-- within 64 studs of it, and keeps its creatures for 30 s after it empties. "Present" is decided by the
-- caller (player stage attribute, zone distance); this module holds the grace timer and the budgets.

local StageActivity = {}

StageActivity.NEAR_STUDS = 64 -- spec 3.4: spawn while a player is within this of the stage
StageActivity.GRACE_SECONDS = 30 -- spec 3.4: despawn this long after it empties
StageActivity.AMBIENT_RESERVE = 12 -- of the server-wide cap, kept free for flock, Alphas and lures

export type State = {
	lastPresent: { [string]: number },
	active: { [string]: boolean },
}

function StageActivity.new(): State
	return { lastPresent = {}, active = {} }
end

-- present: set of stage ids with a player in or near them this tick. Returns the stages that just became
-- active and the stages that just went inactive (their grace ran out).
function StageActivity.update(state: State, present: { [string]: boolean }, now: number, grace: number): ({ string }, { string })
	local activated: { string } = {}
	local deactivated: { string } = {}
	for id in present do
		state.lastPresent[id] = now
		if not state.active[id] then
			state.active[id] = true
			table.insert(activated, id)
		end
	end
	for id in state.active do
		if not present[id] and now - (state.lastPresent[id] or -math.huge) >= grace then
			state.active[id] = nil
			table.insert(deactivated, id)
		end
	end
	table.sort(activated)
	table.sort(deactivated)
	return activated, deactivated
end

function StageActivity.isActive(state: State, id: string): boolean
	return state.active[id] == true
end

function StageActivity.activeCount(state: State): number
	local n = 0
	for _ in state.active do
		n += 1
	end
	return n
end

-- One more ambient spawn on a stage? Under the stage's maxAlive, past its respawn timer, and under the
-- server cap minus the reserve (so a full server still has room for a flock or an Alpha).
function StageActivity.canSpawnAmbient(
	stageAlive: number,
	stageMax: number,
	serverLive: number,
	serverCap: number,
	now: number,
	nextSpawnAt: number
): boolean
	return stageAlive < stageMax and now >= nextSpawnAt and serverLive < serverCap - StageActivity.AMBIENT_RESERVE
end

-- Golden Flock per stage: perPlayer creatures in each player's current stage ("Home" at the hub),
-- total clamped to [minCount, maxCount], dealt round-robin so a cap trims every player evenly.
-- keys: one entry per player (their stage id or "Home"), already in the order the caller wants.
-- Returns { [key]: count }.
function StageActivity.flockPlan(keys: { string }, perPlayer: number, minCount: number, maxCount: number): { [string]: number }
	local plan: { [string]: number } = {}
	if #keys == 0 then
		return plan
	end
	local total = math.clamp(#keys * perPlayer, minCount, maxCount)
	local i = 0
	while total > 0 do
		local key = keys[(i % #keys) + 1]
		plan[key] = (plan[key] or 0) + 1
		i += 1
		total -= 1
	end
	return plan
end

return StageActivity
