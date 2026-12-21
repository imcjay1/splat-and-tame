--!strict
-- Stage Stamps (pass 9, docs/retention9.md R5). Pure: no requires and no Roblox globals, so Lune tests it and the
-- server (Engine) and the client (UI/StageStamps) read the same answer.
--
-- A stage's stamp set is the species that can actually spawn there without luck-gated rarities: every species in
-- Stage.species whose rarity has a weight above 0 on that stage (Stage.rarityWeights, which already drops what the
-- island band's ceiling forbids) and is no rarer than cfg.maxRarity (Epic). Legendaries, which only come with luck
-- or pity, never block a stamp. A stamp is earned when every species in the set is in the Index; the claimed ones
-- are saved in PlayerData.stamps (StageId -> true) so each is granted once, and every cfg.pointEvery stamps give a
-- skill point.

export type Stage = { id: string, order: number, island: string, species: { string }, rarityWeights: { [string]: number } }
export type Creature = { id: string, rarity: string }
export type Rarity = { id: string, rank: number }
export type Lookups = {
	creatureById: { [string]: Creature },
	rarityById: { [string]: Rarity },
	maxRank: number, -- the rarest rank that counts (Epic = 4)
	isReady: ((c: any) -> boolean)?, -- false for a species whose model is not in the place: it cannot spawn, so it never blocks a stamp
}
export type Progress = {
	stageId: string,
	set: { string }, -- the stamp set, lowest rarity first (Stage.species order)
	caught: { [string]: boolean }, -- species in the set the player has caught
	have: number,
	total: number,
	need: number, -- total - have
	missing: { string }, -- the uncaught species of the set, in set order
	stamped: boolean, -- the stamp is claimed (PlayerData.stamps)
	complete: boolean, -- every species is caught (claimed or about to be)
	eligible: boolean, -- false when the stage has no stamp set at all
}

local StageStamps = {}

StageStamps.DEFAULT_MAX_RANK = 4 -- Epic

-- Rank of the rarest rarity that counts, from the config's rarity id (falls back to Epic).
function StageStamps.maxRank(rarityById: { [string]: Rarity }, maxRarity: string?): number
	local r = if type(maxRarity) == "string" then rarityById[maxRarity] else nil
	return if r then r.rank else StageStamps.DEFAULT_MAX_RANK
end

function StageStamps.set(stage: Stage, lk: Lookups): { string }
	local out: { string } = {}
	local weights = stage.rarityWeights or {}
	for _, id in stage.species or {} do
		local c = lk.creatureById[id]
		local r = if c then lk.rarityById[c.rarity] else nil
		local ready = lk.isReady == nil or c == nil or lk.isReady(c)
		if c and r and ready and r.rank <= lk.maxRank and (weights[c.rarity] or 0) > 0 then
			table.insert(out, id)
		end
	end
	return out
end

local function caughtIn(index: { [string]: any }?, id: string): boolean
	local e = if index then index[id] else nil
	if e == nil then
		return false
	end
	-- an entry is a first catch; an old entry without a count still counts as caught
	return type(e) ~= "table" or e.count == nil or (type(e.count) == "number" and e.count >= 1)
end

function StageStamps.progress(stage: Stage, lk: Lookups, index: { [string]: any }?, stamps: { [string]: any }?): Progress
	local set = StageStamps.set(stage, lk)
	local caught: { [string]: boolean } = {}
	local missing: { string } = {}
	local have = 0
	for _, id in set do
		if caughtIn(index, id) then
			caught[id] = true
			have += 1
		else
			table.insert(missing, id)
		end
	end
	local stamped = stamps ~= nil and stamps[stage.id] == true
	return {
		stageId = stage.id, set = set, caught = caught, have = have, total = #set, need = #set - have, missing = missing,
		stamped = stamped, complete = #set > 0 and have == #set, eligible = #set > 0,
	}
end

-- Stage ids whose set is complete but whose stamp is not claimed yet, in stage order.
function StageStamps.newlyComplete(stages: { Stage }, lk: Lookups, index: { [string]: any }?, stamps: { [string]: any }?): { string }
	local out: { string } = {}
	for _, st in stages do
		if not (stamps and stamps[st.id] == true) then
			local p = StageStamps.progress(st, lk, index, stamps)
			if p.complete then
				table.insert(out, st.id)
			end
		end
	end
	return out
end

-- Stages that have a stamp at all (the book's "of N").
function StageStamps.total(stages: { Stage }, lk: Lookups): number
	local n = 0
	for _, st in stages do
		if #StageStamps.set(st, lk) > 0 then
			n += 1
		end
	end
	return n
end

-- Claimed stamps in a PlayerData.stamps table (only real stages count when `stageById` is given).
function StageStamps.count(stamps: { [string]: any }?, stageById: { [string]: any }?): number
	local n = 0
	for id, v in stamps or {} do
		if v == true and (stageById == nil or stageById[id] ~= nil) then
			n += 1
		end
	end
	return n
end

-- Skill points earned by going from `before` to `after` stamps, one every `every`.
function StageStamps.pointsBetween(before: number, after: number, every: number): number
	if every <= 0 or after <= before then
		return 0
	end
	return math.floor(after / every) - math.floor(before / every)
end

-- Stamps still to earn before the next skill point (every..1).
function StageStamps.untilNextPoint(count: number, every: number): number
	if every <= 0 then
		return 0
	end
	return every - (count % every)
end

-- The hint the gate approach card and the Index stamp card show for a stage: "catch 2 species here for a stamp".
-- nil when the stage has no stamp set. `need` = 0 and `stamped` = true once the stamp is in the book.
export type Hint = { stageId: string, need: number, have: number, total: number, missing: { string }, stamped: boolean }
function StageStamps.hint(stage: Stage?, lk: Lookups, index: { [string]: any }?, stamps: { [string]: any }?): Hint?
	if stage == nil then
		return nil
	end
	local p = StageStamps.progress(stage, lk, index, stamps)
	if not p.eligible then
		return nil
	end
	return { stageId = p.stageId, need = p.need, have = p.have, total = p.total, missing = p.missing, stamped = p.stamped or p.complete }
end

return StageStamps
