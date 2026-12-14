--!strict
-- Pass 4 collect rule (Cameron, 13 Dec: "the UI that pops up every time collecting a pet is too much"). Pure.
--
--   * The first time a player gets a species, and separately the first time they get a variant of it (a finish such
--     as Shiny or Gold), the full reveal plays, scaled to rarity: Common and Uncommon short and clean, Rare to
--     Legendary build up, Mythic and Secret get the full show.
--   * Every later catch is one small toast at the top, "<Pet name> collected", tinted by rarity. Repeats merge ("x3").
--
-- "First" comes from the server, which reads the saved index: TameResult.isNewToIndex (species) and
-- TameResult.isNewFinish (variant; isNewVariant is accepted too). Against an older server that sends no variant flag,
-- a per-session memory seeded from the index stands in. The client never decides a reward here, only what to show.

local CollectRule = {}

-- Tunable by the design pass.
CollectRule.config = {
	buildRank = 3, -- Rare and above build up through the cinematic system
	fullRank = 6, -- Mythic and Secret get the full show
	deferCap = 8, -- first-time reveals waiting behind an open panel; overflow becomes a toast
	toastSeconds = 2.2,
	toastRows = 2, -- collect toasts on screen at once; a third species replaces the oldest collect row
}

export type State = { seen: { [string]: boolean }, seeded: boolean }
export type Verdict = {
	action: "reveal" | "defer" | "toast",
	kind: "species" | "variant" | nil, -- what is new
	scale: "short" | "build" | "full" | nil, -- how big the reveal is
}

function CollectRule.new(): State
	return { seen = {}, seeded = false }
end

-- The variant of a tame, or nil for the plain creature. `variant` wins when the design pass adds one; `finish` is the
-- field today.
function CollectRule.variantOf(result: any): string?
	if type(result) ~= "table" then
		return nil
	end
	for _, v in { result.variant, result.finish } do
		if type(v) == "string" and v ~= "" and v ~= "None" then
			return v
		end
	end
	return nil
end

local function key(creatureId: string, variant: string?): string
	return if variant then creatureId .. "|" .. variant else creatureId
end

-- Seeds the session memory from the saved index ({ [CreatureId] = { finishes = { [FinishId] = true } } }), so the
-- fallback never calls an old variant new. Safe to call more than once.
function CollectRule.seed(s: State, index: any)
	if type(index) ~= "table" then
		return
	end
	for creatureId, entry in index do
		if type(creatureId) == "string" then
			s.seen[creatureId] = true
			if type(entry) == "table" and type(entry.finishes) == "table" then
				for finish, on in entry.finishes do
					if on == true and type(finish) == "string" and finish ~= "None" then
						s.seen[key(creatureId, finish)] = true
					end
				end
			end
		end
	end
	s.seeded = true
end

-- "species", "variant" or nil (a repeat). Records what it saw, so the same thing is never first twice in a session.
function CollectRule.firstKind(s: State, result: any): string?
	if type(result) ~= "table" or type(result.creatureId) ~= "string" then
		return nil
	end
	local id: string = result.creatureId
	local variant = CollectRule.variantOf(result)
	local seenSpecies = s.seen[id] == true
	local seenVariant = variant ~= nil and s.seen[key(id, variant)] == true
	s.seen[id] = true
	if variant then
		s.seen[key(id, variant)] = true
	end
	-- species: the server's word, plus the session memory so a replayed result cannot reveal twice
	if result.isNewToIndex == true and not seenSpecies then
		return "species"
	end
	if variant == nil or seenVariant then
		return nil
	end
	local flag = result.isNewVariant
	if flag == nil then
		flag = result.isNewFinish
	end
	if flag ~= nil then
		return if flag == true then "variant" else nil
	end
	-- no flag from the server: trust the session memory only once it has been seeded from the index
	return if s.seeded then "variant" else nil
end

-- How big a first-time reveal is. rank is Config.Rarities rank (1 Common .. 7 Secret).
function CollectRule.scale(rank: number): string
	local c = CollectRule.config
	if rank >= c.fullRank then
		return "full"
	elseif rank >= c.buildRank then
		return "build"
	end
	return "short"
end

-- What to do with one TameResult. A first-time reveal waits for an open panel to close instead of covering it.
function CollectRule.decide(s: State, result: any, rank: number, panelOpen: boolean): Verdict
	local kind = CollectRule.firstKind(s, result)
	if kind == nil then
		return { action = "toast" }
	end
	return { action = if panelOpen then "defer" else "reveal", kind = kind :: any, scale = CollectRule.scale(rank) :: any }
end

-- Adds a deferred reveal; returns the oldest one pushed out when the cap is exceeded (the caller toasts it).
function CollectRule.defer(list: { any }, item: any): any?
	table.insert(list, item)
	if #list > CollectRule.config.deferCap then
		return table.remove(list, 1)
	end
	return nil
end

-- True for a team tame (pass 9 Team Tame: TameResult.teamUserIds lists the other players).
function CollectRule.isTeam(result: any): boolean
	return type(result) == "table" and type(result.teamUserIds) == "table" and #result.teamUserIds > 0
end

-- The small toast: merge key, copy key and params. Same species and variant share a key, so repeats count up.
-- A team tame gets none: its one toast is the server's Notify TeamTame, which names the creature and the team.
function CollectRule.toast(result: any, creatureName: string?, variantName: string?): { key: string, copyKey: string, params: { [string]: any } }?
	if type(result) ~= "table" or type(result.creatureId) ~= "string" or CollectRule.isTeam(result) then
		return nil
	end
	local variant = CollectRule.variantOf(result)
	local shown = if variant and variantName and variantName ~= "" then variantName else nil
	return {
		key = "Collected:" .. key(result.creatureId, variant),
		copyKey = if shown then "CollectedVariant" else "Collected",
		params = { creature = creatureName or result.creatureId, variant = shown, creatureId = result.creatureId },
	}
end

return CollectRule
