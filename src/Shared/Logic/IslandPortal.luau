--!strict
-- Pass 11 island11: the island portals (Cameron, 21 Dec: "there is currently no way to purchase onto the second island
-- ... there should be the teleport at the very end which allows to purchase the new island with a cool animation").
-- Pure rules, no requires and no Roblox globals, so the server, the client and Lune share them.
--
-- Where they stand (layout functional.islandPortal, built by tools/studio/BuildStages, tag IslandPortal):
--   * every island but the last: on its summit (stage 20), To = the next island's stage 1;
--   * every island but the first: on its stage 1, To = the previous island's summit, Back = true (the way home).
--   The hub's island arches (tag IslandGate, attribute IslandId) act as portals to that island's stage 1 too.
-- What a portal does:
--   * open (To unlocked): walk in and it carries you there (TravelToStage), both ways, free;
--   * shut: walk up and a buy card docks at the bottom (the same look as the stand BuyPanel); Buy sends UnlockStage
--     for To (the server accepts it within PORTAL_RADIUS of the portal), then the unlock sequence plays (SEQUENCE) and
--     carries the player across.

local IslandPortal = {}

IslandPortal.ISLAND_ORDER = { "Meadow", "Candy", "Crystal", "Storm" } -- Config.Islands travel order (Home is 0)
IslandPortal.NEAR = 14 -- studs: the buy card's walk-up radius R (UI/WalkUp: opens within R, closes past R + 6)
IslandPortal.ENTER = 4.5 -- studs from the doorway centre (flat): walking in carries an open portal's traveller
IslandPortal.RADIUS = 24 -- the server's UnlockStage reach from a portal: at least NEAR + WalkUp.CLOSE_EXTRA (6) + 2, so a
-- buy from a card that is still open is never refused (tests/world_island11.spec.luau pins it)
-- Coming home (Server/Data/Travel): studs out from the hub doorway where the player appears, clear of the part that
-- would carry them straight back, and where their steps end.
IslandPortal.EXIT = { from = 5, to = 12 }
IslandPortal.TRAVEL_COOLDOWN = 4 -- seconds before the same player can be carried again (arrivals never bounce back)
IslandPortal.FEATURE = "island_portal" -- FeatureGate id: the buy card and the beacon guidance wait for it

-- The unlock sequence, seconds from the server's yes. Every beat is a world or camera effect, never a centre card:
-- the island tile lands on the one unlock summary afterwards (StageBanner.summaryTiles: kind "island").
IslandPortal.SEQUENCE = {
	ignite = 0, -- riser; the swirl takes the new island's colours and spins up, beams climb the arch
	burst = 1.3, -- light burst, particle explosion, camera punch, the Jackpot stinger
	travel = 2.3, -- whoosh, a colour wash over the screen, the teleport
	arrive = 2.6, -- arrival burst round the player at the new island's waypoint, the Reveal stinger
	done = 3.6,
}
-- The open-portal hop (already bought): a short version.
IslandPortal.HOP = { whoosh = 0, travel = 0.35, arrive = 0.6, done = 1.2 }

-- "Candy_01" -> "Candy", 1. nil for an id that is not <Island>_<NN>.
function IslandPortal.split(stageId: string?): (string?, number?)
	if type(stageId) ~= "string" then
		return nil, nil
	end
	local isl, n = string.match(stageId, "^(%a+)_(%d+)$")
	if not isl or not n then
		return nil, nil
	end
	return isl, tonumber(n)
end

function IslandPortal.islandIndex(islandId: string?): number?
	if islandId == nil then
		return nil
	end
	return table.find(IslandPortal.ISLAND_ORDER, islandId)
end

-- The portal a stage carries ({ to, back }), or nil: the same rule tools/voxel/validate_layout.py checks.
function IslandPortal.wanted(stageId: string): { to: string, back: boolean }?
	local isl, n = IslandPortal.split(stageId)
	local k = IslandPortal.islandIndex(isl)
	if not k or not n then
		return nil
	end
	local order = IslandPortal.ISLAND_ORDER
	if n == 20 and k < #order then
		return { to = order[k + 1] .. "_01", back = false }
	elseif n == 1 and k > 1 then
		return { to = order[k - 1] .. "_20", back = true }
	end
	return nil
end

-- Is this stage an island's first stage past Puffmeadow (a gate a portal sells)?
function IslandPortal.isIslandGate(stageId: string?): boolean
	local isl, n = IslandPortal.split(stageId)
	local k = IslandPortal.islandIndex(isl)
	return k ~= nil and k > 1 and n == 1
end

-- The coins a stage's gate spends (its Coins requirements; every other kind is only checked).
function IslandPortal.coinCost(stage: any): number
	local sum = 0
	for _, r in (if type(stage) == "table" then stage.gate else nil) or {} do
		if r.kind == "Coins" and type(r.amount) == "number" then
			sum += r.amount
		end
	end
	return sum
end

export type View = {
	targetUnlocked: boolean, -- To is open
	previousUnlocked: boolean, -- the stage before To is open (the summit for an island gate)
	requirementsMet: boolean, -- every non-coin requirement of To holds
	coins: number,
	cost: number,
}

-- "open" (walk in to travel), "buy" (one tap opens it), "short" (the summit is yours but coins or another
-- requirement are short: the card shows what), "far" (the island before is not finished: nothing to buy yet).
function IslandPortal.state(v: View): string
	if v.targetUnlocked then
		return "open"
	end
	if not v.previousUnlocked then
		return "far"
	end
	if v.requirementsMet and v.coins >= v.cost then
		return "buy"
	end
	return "short"
end

-- May the buy card show at all (UI/WalkUp decides when, from distance): never for an open or far portal, never before
-- the feature is unlocked.
function IslandPortal.cardEligible(state: string, featureOpen: boolean): boolean
	return featureOpen and (state == "buy" or state == "short")
end

-- Walking into an open portal carries the player: within ENTER of the doorway (flat), a live character, not busy
-- and not inside the cooldown since the last hop.
function IslandPortal.shouldHop(state: string, flatDist: number, dy: number, now: number, lastHop: number, busy: boolean): boolean
	return state == "open" and not busy and flatDist <= IslandPortal.ENTER and math.abs(dy) <= 9
		and now - lastHop >= IslandPortal.TRAVEL_COOLDOWN
end

-- The goal guidance points at the summit portal (instead of the next island's gate, which is out of reach on the
-- next island) whenever the next gate to open is an island gate; the beam is bright once one tap buys it.
function IslandPortal.guideStyle(state: string): string?
	if state == "buy" then
		return "bright"
	elseif state == "short" then
		return "dim"
	end
	return nil
end

-- The world beacon over a summit portal: tall and gold while shut (you can see where to go from anywhere on the
-- island), a slim island-coloured thread once open. nil: no beacon (a way-back portal, or before the feature).
function IslandPortal.beacon(state: string, back: boolean, featureOpen: boolean): string?
	if back or not featureOpen then
		return nil
	end
	if state == "open" then
		return "thread"
	end
	return "beacon"
end

-- Does a server-side portal record cover an UnlockStage for stageId from `dist` studs away?
--   rec = { to: string?, islandId: string? }: an IslandPortal (To) or a hub IslandGate (IslandId).
function IslandPortal.covers(rec: { to: string?, islandId: string? }, stageId: string, dist: number?): boolean
	if dist == nil or dist > IslandPortal.RADIUS or not IslandPortal.isIslandGate(stageId) then
		return false
	end
	if rec.to ~= nil then
		return rec.to == stageId
	end
	if rec.islandId ~= nil then
		return IslandPortal.isIslandGate(stageId) and rec.islandId .. "_01" == stageId
	end
	return false
end

-- QA4 (Studio, 21 Dec: the beacon drew as a thin diagonal white streak). Root cause: BuildStages set the top
-- attachment's WorldPosition before parenting it to the Keystone, which is turned 45 degrees about Z; unparented, the
-- world position was stored as the local position, so once parented the top end sat 400 studs out along the
-- keystone's tilted axis plus its whole world offset: a diagonal line. The beacon's ends are now WORLD-vertical,
-- set after parenting (and re-set by the client, so an old build is fixed without a rebuild).
IslandPortal.BEACON = {
	height = 420, -- studs above the keystone
	base = 3, -- studs above the keystone centre
	width = { beacon = { 7, 4 }, thread = { 1.2, 0.6 }, burst = { 10, 6 } },
	transparency = { { 0, 0.05 }, { 0.75, 0.35 }, { 1, 0.85 } },
	brightness = 3,
}

-- World positions (x, y, z tuples) of the beacon's two ends for a keystone centred at (kx, ky, kz).
function IslandPortal.beaconEnds(kx: number, ky: number, kz: number): ({ number }, { number })
	local B = IslandPortal.BEACON
	return { kx, ky + B.base, kz }, { kx, ky + B.base + B.height, kz }
end

return IslandPortal
