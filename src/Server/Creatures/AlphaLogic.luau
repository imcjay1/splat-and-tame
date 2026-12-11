--!strict
-- Stage Alphas (world spec 4.1). Pure: Config rows are passed in.
--
-- An Alpha is a named, bigger, tougher creature reserved for one player on stage 10 and 20 of each
-- island. Which species, and the scale and hit multiplier, come from Config (Stages firstEntry rewards of
-- kind "Alpha", Economy.alpha). It is offered on the player's FIRST entry to the stage. If it is lost
-- before they tame it (they leave the stage and it despawns), it comes back after a respawn delay once
-- they are on the stage again, until it is tamed once.

local AlphaLogic = {}

-- Seconds before a lost Alpha comes back. Economy.alpha.respawnSeconds wins when Economy adds it;
-- until then this default stands. Never shorter than the stage's own respawnSeconds.
AlphaLogic.DEFAULT_RESPAWN_SECONDS = 45
AlphaLogic.DEFAULT_SCALE = 1.6
AlphaLogic.DEFAULT_HITS_MULTIPLIER = 3

-- The Alpha species of a stage: its firstEntry "Alpha" reward, only on a stage that has the Alpha
-- mechanic (Schema already requires the species to be one of the stage's own).
function AlphaLogic.speciesFor(stage: { mechanics: { string }, firstEntry: { { kind: string, creatureId: string? } } }): string?
	if not table.find(stage.mechanics, "Alpha") then
		return nil
	end
	for _, r in stage.firstEntry do
		if r.kind == "Alpha" and r.creatureId then
			return r.creatureId
		end
	end
	return nil
end

function AlphaLogic.scale(econAlpha: { scale: number? }?): number
	return if econAlpha and type(econAlpha.scale) == "number" then econAlpha.scale else AlphaLogic.DEFAULT_SCALE
end

function AlphaLogic.hitsMultiplier(econAlpha: { hitsMultiplier: number? }?): number
	return if econAlpha and type(econAlpha.hitsMultiplier) == "number" then econAlpha.hitsMultiplier else AlphaLogic.DEFAULT_HITS_MULTIPLIER
end

function AlphaLogic.respawnSeconds(econAlpha: { respawnSeconds: number? }?, stageRespawnSeconds: number): number
	local base = if econAlpha and type(econAlpha.respawnSeconds) == "number" then econAlpha.respawnSeconds else AlphaLogic.DEFAULT_RESPAWN_SECONDS
	return math.max(base, stageRespawnSeconds)
end

-- May this player be offered the Alpha? The first entry always; later entries only when the save tracks
-- tamed Alphas (alphasTamed, a PlayerData field Economy has not added yet) and this one is not tamed.
-- Without that field a later entry never re-offers it: nothing could say it was already tamed.
function AlphaLogic.eligible(first: boolean, alphasTamed: { [string]: boolean }?, stageId: string): boolean
	if first then
		return true
	end
	if alphasTamed ~= nil then
		return alphasTamed[stageId] ~= true
	end
	return false
end

-------------------------------------------------------------------------- per player and stage
export type State = {
	phase: string, -- "Idle" | "Waiting" | "Alive" | "Done"
	respawnAt: number, -- Waiting: spawn once now >= this
}

function AlphaLogic.new(): State
	return { phase = "Idle", respawnAt = 0 }
end

-- Entry granted: wait for the first spawn (no delay).
function AlphaLogic.offer(s: State)
	if s.phase == "Idle" then
		s.phase = "Waiting"
		s.respawnAt = 0
	end
end

-- Spawn only while waiting, past the timer, with the player on the stage and the species' art ready.
function AlphaLogic.shouldSpawn(s: State, now: number, playerOnStage: boolean, artReady: boolean): boolean
	return s.phase == "Waiting" and now >= s.respawnAt and playerOnStage and artReady
end

function AlphaLogic.onSpawned(s: State)
	s.phase = "Alive"
end

-- Despawned or removed before the player tamed it: back to waiting, with the delay.
function AlphaLogic.onLost(s: State, now: number, respawnSeconds: number)
	if s.phase == "Alive" then
		s.phase = "Waiting"
		s.respawnAt = now + respawnSeconds
	end
end

function AlphaLogic.onTamed(s: State)
	s.phase = "Done"
end

return AlphaLogic
