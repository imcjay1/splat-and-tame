--!strict
-- spawn11: when a character is made, and where. Pure (tests/spawn11.spec.luau); World/SpawnHold.server is the wiring.
-- A new player spawned on another player's pad (265 studs from their first creature): Players.CharacterAutoLoads made
-- the character the moment they joined, before DataService had given them a plot and a RespawnLocation, and with no
-- RespawnLocation Roblox picks any of the 8 pads. Now the server owns spawning: the first character waits until the
-- player's own pad is known (it needs the plot, never the save, so a slow data load does not delay it), and nobody
-- waits longer than MAX_HOLD, pad or no pad.

local SpawnHold = {}

SpawnHold.MAX_HOLD = 6 -- seconds; the join cover lifts at 10 s whatever happens (Client/Intro/FadeModel.MAX_WAIT)
SpawnHold.LOAD_TIMEOUT = 20 -- a LoadCharacter that has not answered by then is asked for again
SpawnHold.OFF_PAD = 12 -- studs (flat) from the pad: further than this, a first spawn landed on the wrong pad

export type State = {
	padReady: boolean, -- the player's own RespawnLocation is set
	hasCharacter: boolean, -- a character with a root is in the world
	dead: boolean, -- that character's Humanoid has died
	spawnedBefore: boolean, -- they have had a character this session
	waited: number, -- seconds with no living character (since the join, the death or the removal)
	loadingFor: number?, -- seconds since LoadCharacter was asked for, nil = not asked
	placed: boolean, -- this session's first spawn has been checked against the pad
	padDistance: number?, -- flat studs from the pad, nil = unknown
}

-- "wait": nothing to do yet. "load": make a character. "move": put the character that is there on its own pad (it was
-- made before the pad was known: Studio, or the MAX_HOLD fallback). "placed": the first spawn is right, stop checking.
function SpawnHold.decide(s: State, respawnTime: number): string
	if s.hasCharacter and not s.dead then
		if s.placed or not s.padReady or s.padDistance == nil then
			return "wait"
		end
		return if s.padDistance > SpawnHold.OFF_PAD then "move" else "placed"
	end
	if s.loadingFor ~= nil and s.loadingFor < SpawnHold.LOAD_TIMEOUT then
		return "wait"
	end
	if s.spawnedBefore then
		return if s.waited >= respawnTime then "load" else "wait"
	end
	return if s.padReady or s.waited >= SpawnHold.MAX_HOLD then "load" else "wait"
end

return SpawnHold
