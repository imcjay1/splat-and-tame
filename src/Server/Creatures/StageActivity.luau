--!strict
-- Which stages are running creatures right now. Pure.
--
-- 80 stages must not all spawn at once (world spec 3.4): a stage spawns only while a player is in it or
-- within a short edge margin of its spawn zones, and spawning pauses GRACE_SECONDS after it empties. Wild
-- creatures left on an empty stage are removed DESPAWN_SECONDS after it emptied (QA found 40 live
-- creatures across four stages the player had left). "Present" is decided by the
-- caller (player stage attribute, zone distance); this module holds the grace timer and the budgets.

local StageActivity = {}

StageActivity.NEAR_STUDS = 8 -- was 64: neighbouring stages are closer than that, so half the map stayed live
StageActivity.GRACE_SECONDS = 10 -- spawning on a stage pauses this long after it empties
StageActivity.DESPAWN_SECONDS = 60 -- wild creatures on a stage empty this long are removed
StageActivity.AMBIENT_RESERVE = 12 -- of the server-wide cap, kept free for flock, Alphas and lures

export type State = {
	lastPresent: { [string]: number },
	active: { [string]: boolean },
	emptySince: { [string]: number },
}

function StageActivity.new(): State
	return { lastPresent = {}, active = {}, emptySince = {} }
end

-- Tracks how long each stage has been empty. `ids` is every stage that has creatures to judge (the caller
-- passes the home stage of each live creature); a stage first seen empty starts its clock then, so a
-- creature left over from before a player arrived is still cleared on schedule.
function StageActivity.trackEmpty(state: State, present: { [string]: boolean }, ids: { string }, now: number)
	for id in present do
		state.emptySince[id] = nil
	end
	for _, id in ids do
		if not present[id] and state.emptySince[id] == nil then
			state.emptySince[id] = now
		end
	end
end

-- Should a live creature go because its stage is empty? Wild ambient creatures, stage flock and the
-- stage Alpha (which goes back to waiting) do; reserved lures and first-tame spawns (reservedFor set, no
-- Alpha) follow their player, not a stage, and tamed ones are never touched.
function StageActivity.shouldDespawn(
	state: State,
	homeStage: string?,
	reservedFor: number,
	isAlpha: boolean,
	tamed: boolean,
	now: number,
	after: number
): boolean
	if tamed or homeStage == nil then
		return false
	end
	if reservedFor ~= 0 and not isAlpha then
		return false
	end
	local since = state.emptySince[homeStage]
	return since ~= nil and now - since >= after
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

-- Players in or near each stage. `perPlayer` has one list of stage ids per player (their own stage plus any stage
-- they are within NEAR_STUDS of); a stage listed twice for one player counts once. Spawning.forStage scales the
-- stage's maxAlive and respawn by this (Economy.spawn).
function StageActivity.playersByStage(perPlayer: { { string } }): { [string]: number }
	local out: { [string]: number } = {}
	for _, ids in perPlayer do
		local seen: { [string]: boolean } = {}
		for _, id in ids do
			if not seen[id] then
				seen[id] = true
				out[id] = (out[id] or 0) + 1
			end
		end
	end
	return out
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
