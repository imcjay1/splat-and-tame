--!strict
-- Auto-attack scheduling for equipped pets, pure (PetService owns the clock, the creatures and the
-- CombatService call). Lune-tested.
--
-- Rules (docs/pass4_design.md sections 1 and 3):
--   * Pets only help a player who is painting: they attack while the owner has landed a blaster hit in
--     the last `memory` seconds, and stop when that runs out. An idle player's pets do nothing.
--   * The target is the creature the owner last hit. If it is gone, the nearest valid creature in range.
--   * Each pet attacks once per `interval`. All of one owner's pets share one gate of `minGap` seconds
--     (Config.Combat.pets.minIntervalPerOwner), so no number of pets, no attack-speed stat and no lag
--     spike can land pet hits faster than Combat allows. A pet never banks more than one attack.
--   * Nothing is attacked beyond `range` studs from the owner.

local PetAttack = {}

export type State = {
	targetUid: string?,
	ownerHitAt: number, -- when the owner's blaster last landed
	lastAttackAt: number, -- when any of this owner's pets last attacked (or tried)
	nextAt: { [string]: number }, -- pet uid -> earliest time of its next attack
}

function PetAttack.newState(): State
	return { targetUid = nil, ownerHitAt = -math.huge, lastAttackAt = -math.huge, nextAt = {} }
end

-- The owner's own hit landed (CombatService.onDamaged, kind "blaster"). A hit that tamed the creature
-- keeps the pets awake but leaves them without a target, so they pick the nearest one.
function PetAttack.noteOwnerHit(state: State, uid: string, now: number, tamed: boolean)
	state.ownerHitAt = now
	state.targetUid = if tamed then nil else uid
end

function PetAttack.active(state: State, now: number, memory: number): boolean
	return now - state.ownerHitAt <= memory
end

function PetAttack.clearTarget(state: State, uid: string?)
	if uid == nil or state.targetUid == uid then
		state.targetUid = nil
	end
end

-- Keeps the schedule in line with the equipped list. A newly equipped pet waits its share of one
-- interval (slot i of n waits i/n), so swapping pets in and out can never be used to attack sooner,
-- and a full team is spread evenly instead of firing together.
function PetAttack.sync(state: State, equipped: { string }, now: number, interval: number)
	local keep: { [string]: boolean } = {}
	local n = #equipped
	for i, uid in equipped do
		keep[uid] = true
		if state.nextAt[uid] == nil then
			state.nextAt[uid] = now + interval * i / math.max(1, n)
		end
	end
	for uid in state.nextAt do
		if not keep[uid] then
			state.nextAt[uid] = nil
		end
	end
end

-- The pet whose attack is due, or nil. At most one per call, and none while the owner-wide gate is
-- closed. The longest-waiting pet goes first; ties go to the earlier slot.
function PetAttack.pick(state: State, equipped: { string }, now: number, minGap: number): (string?, number?)
	if now - state.lastAttackAt < minGap then
		return nil, nil
	end
	local best: string? = nil
	local bestAt = math.huge
	local bestSlot: number? = nil
	for slot, uid in equipped do
		local at = state.nextAt[uid]
		if at ~= nil and at <= now and at < bestAt then
			best, bestAt, bestSlot = uid, at, slot
		end
	end
	return best, bestSlot
end

-- The attack landed: the pet waits a full interval and the owner-wide gate closes.
function PetAttack.fired(state: State, uid: string, now: number, interval: number)
	state.nextAt[uid] = now + interval
	state.lastAttackAt = now
end

-- The attempt did not land (no target, out of range, refused). The pet keeps its turn but the gate
-- still closes, so a bad target is retried at most once per minGap, never every frame.
function PetAttack.missed(state: State, now: number)
	state.lastAttackAt = now
end

-- Attack range in studs: the base range grown by the tree's PetRange, never past Combat's hard limit.
function PetAttack.range(base: number, treeRange: number?, hardCap: number): number
	local bonus = if type(treeRange) == "number" and treeRange == treeRange and treeRange > 0 and treeRange ~= math.huge then treeRange else 0
	return math.min(base * (1 + bonus), hardCap)
end

function PetAttack.inRange(ox: number, oy: number, oz: number, tx: number, ty: number, tz: number, range: number): boolean
	local dx, dy, dz = tx - ox, ty - oy, tz - oz
	return dx * dx + dy * dy + dz * dz <= range * range
end

export type Candidate = { uid: string, x: number, y: number, z: number }

-- Nearest candidate within range (ties by uid so the choice is stable).
function PetAttack.nearest(cands: { Candidate }, ox: number, oy: number, oz: number, range: number): string?
	local best: string? = nil
	local bestD = range * range
	for _, c in cands do
		local dx, dy, dz = c.x - ox, c.y - oy, c.z - oz
		local d = dx * dx + dy * dy + dz * dz
		if d < bestD or (d == bestD and best ~= nil and c.uid < best) or (d == bestD and best == nil) then
			best, bestD = c.uid, d
		end
	end
	return best
end

------------------------------------------------------------------------ one pass over the creatures
-- The loop reads every live creature ONCE per tick into plain rows, bucketed by stage, and only on ticks
-- where some pet is actually due. Every player's target then comes from these tables.
export type Creature = { uid: string, stageId: string?, x: number, y: number, z: number, reservedFor: number, paint: number, ref: any }
export type Index = { byUid: { [string]: Creature }, byStage: { [string]: { Creature } }, count: number }

function PetAttack.index(rows: { Creature }): Index
	local out: Index = { byUid = {}, byStage = {}, count = #rows }
	for _, c in rows do
		out.byUid[c.uid] = c
		local key = c.stageId or ""
		local bucket = out.byStage[key]
		if not bucket then
			bucket = {}
			out.byStage[key] = bucket
		end
		table.insert(bucket, c)
	end
	return out
end

-- Reserved creatures (the first tame, lures, Alphas) belong to one player; a full bar is already tamed.
function PetAttack.canAttack(c: Creature, userId: number): boolean
	return (c.reservedFor == 0 or c.reservedFor == userId) and c.paint < 1
end

local function nearestIn(bucket: { Creature }?, userId: number, ox: number, oy: number, oz: number, bestD: number, best: Creature?): (Creature?, number)
	if bucket then
		for _, c in bucket do
			if PetAttack.canAttack(c, userId) then
				local dx, dy, dz = c.x - ox, c.y - oy, c.z - oz
				local d = dx * dx + dy * dy + dz * dz
				if d < bestD or (d == bestD and (best == nil or c.uid < best.uid)) then
					best, bestD = c, d
				end
			end
		end
	end
	return best, bestD
end

-- The creature this owner's pets should paint: the remembered target while it is alive and in range,
-- else the nearest one on the owner's stage (plus creatures with no stage). An owner with no known stage
-- looks at every bucket. Updates state.targetUid.
function PetAttack.target(state: State, index: Index, userId: number, stageId: string?, ox: number, oy: number, oz: number, range: number): Creature?
	if state.targetUid then
		local c = index.byUid[state.targetUid]
		if c and PetAttack.canAttack(c, userId) and PetAttack.inRange(ox, oy, oz, c.x, c.y, c.z, range) then
			return c
		end
		state.targetUid = nil
	end
	local best: Creature? = nil
	local bestD = range * range
	if stageId ~= nil then
		best, bestD = nearestIn(index.byStage[stageId], userId, ox, oy, oz, bestD, best)
		if stageId ~= "" then
			best, bestD = nearestIn(index.byStage[""], userId, ox, oy, oz, bestD, best)
		end
	else
		for _, bucket in index.byStage do
			best, bestD = nearestIn(bucket, userId, ox, oy, oz, bestD, best)
		end
	end
	state.targetUid = if best then best.uid else nil
	return best
end

-- One hit never takes more than `fraction` of the creature's full bar (Combat applies the same clamp;
-- this keeps the number we ask for honest). maxHp unknown: the amount is passed through.
function PetAttack.clampDamage(amount: number, maxHp: any, fraction: number): number
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return 0
	end
	if type(maxHp) == "number" and maxHp == maxHp and maxHp > 0 then
		return math.min(amount, maxHp * fraction)
	end
	return amount
end

-- Where slot `slot` of `count` followers stands in the owner's frame (+x right, +z behind): the same
-- arc the client draws them on (Client/Pets/FormationMath.offsets), so the shot leaves from the pet.
function PetAttack.slotOffset(slot: number, count: number, radius: number, spacing: number, perRow: number?): (number, number)
	local per = math.max(1, perRow or 5)
	local n = math.max(1, count)
	local i = math.clamp(slot, 1, n) - 1
	local row = math.floor(i / per)
	local inRow = math.min(per, n - row * per)
	local k = i - row * per
	local r = radius + row * spacing
	local theta = (k - (inRow - 1) / 2) * (spacing / r)
	return r * math.sin(theta), r * math.cos(theta)
end

return PetAttack
