--!strict
-- Pure: should a TravelToStage request go ahead. The cooldown and busy hold are checked separately
-- (Cooldown.luau) and only after this passes, so a wrong stage id never costs the player a cooldown.

local TravelLogic = {}

export type Request = {
	known: boolean, -- stageId is "Home" or a Config.Stages id
	isHome: boolean,
	unlocked: boolean,
	visited: boolean, -- stageVisited: the waypoint is attuned (reached on foot)
	alive: boolean, -- has a living character to move
}

-- Result codes follow Remotes.TravelToStage: Invalid, Locked, Busy.
function TravelLogic.decide(r: Request): string
	if not r.known then
		return "Invalid"
	end
	if not r.alive then
		return "Busy"
	end
	if r.isHome then
		return "Ok"
	end
	-- Any unlocked stage is a valid target (Continue jumps to the newest gate you opened); visited only attunes art
	if not r.unlocked then
		return "Locked"
	end
	return "Ok"
end

return TravelLogic
