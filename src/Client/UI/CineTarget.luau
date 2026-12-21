--!strict
-- Pass 11 feel11 (Cameron 18:16: "the zoom in goes off pan, nowhere near the actual pet and you don't see anything").
-- Pure rules for what the tame / new-species / jackpot camera frames. No Roblox types, so Lune tests it.
--
-- Root cause: the server removes the tamed creature as it is caught, so the reveal orbited either a stale aim
-- snapshot, a pen copy across the island (reward and starter tames have no wild model at all), or an empty point in
-- front of the player. Now the reveal always frames a real model: a client-only "stage" copy of the creature, put
-- where it was caught (or beside the player for rewards and hatches), alive for the whole reveal.
--
-- Resolution order (first alive candidate wins):
--   stage  - our own client copy, already standing (re-used across frames)
--   live   - the wild model, still in Workspace: copied to a stage at its pivot before the server removes it
--   snap   - where it was last seen (aim target, <= maxAge seconds): a stage from the creature's template there
--   beside - nothing seen (reward, starter, egg hatch): a stage from the template beside the player, on the ground
--   pen    - no template art: the pen copy in the player's own pen
--   none   - nothing: the camera is NOT taken (the player's own view beats an orbit round an empty spot)

local CineTarget = {}

CineTarget.ORDER = { "stage", "live", "snap", "beside", "pen" }
CineTarget.SNAP_MAX_AGE = 20

export type Cand = {
	kind: string,
	alive: boolean, -- the instance still has a Parent (never frame a destroyed model)
	age: number?, -- seconds since seen (snap only)
	hasArt: boolean?, -- a template exists for snap / beside stages
}

local function usable(c: Cand, maxAge: number): boolean
	if c.kind == "snap" then
		return (c.age or math.huge) <= maxAge and c.hasArt == true
	elseif c.kind == "beside" then
		return c.hasArt == true
	end
	return c.alive
end

-- Index into `cands` of the candidate to frame, or nil (do not take the camera).
function CineTarget.pick(cands: { Cand }, maxAge: number?): number?
	local age = maxAge or CineTarget.SNAP_MAX_AGE
	for _, kind in CineTarget.ORDER do
		for i, c in cands do
			if c.kind == kind and usable(c, age) then
				return i
			end
		end
	end
	return nil
end

-- True when a framed target must be resolved again this frame (it was destroyed or re-parented to nil).
function CineTarget.needsResolve(haveTarget: boolean, alive: boolean): boolean
	return not haveTarget or not alive
end

-- Where the camera looks: the model's box centre, a little up so the face, not the feet, sits on the thirds line.
function CineTarget.lookPoint(cx: number, cy: number, cz: number, sizeY: number): (number, number, number)
	return cx, cy + sizeY * 0.12, cz
end

-- Share of the screen height a model of bounding radius `r` fills at `dist` with vertical field of view `fovDeg`.
function CineTarget.fill(r: number, dist: number, fovDeg: number): number
	local half = dist * math.tan(math.rad(fovDeg) / 2)
	return if half > 0 then r / half else math.huge
end

-- Depth of field focused on the subject: focus at the camera distance, in-focus band the model's radius plus a margin,
-- so the creature is sharp and the scenery behind it softens (Cameron: "you don't actually see anything").
function CineTarget.focus(dist: number, r: number): (number, number)
	return dist, r + 2
end

-- The stage spot beside the player for a reward / hatch: right and ahead of the root, at the ground below.
function CineTarget.besideOffset(): (number, number)
	return 4, 5 -- studs right, studs ahead
end

return CineTarget
