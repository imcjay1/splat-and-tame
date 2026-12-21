--!strict
-- Framing maths of the unlock moments (Cinematics, CinematicCamera). Split from CineTarget on 21 Dec so two builders do
-- not edit one file; CineTarget stays as it was for its other users.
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

------------------------------------------------------------------------ QA4 framing (21 Dec)
-- Studio: the tame reveal showed only the bunny's body. Root cause: the orbit radius came from the box extent times a
-- dolly that punches to 0.5, at a FOV narrowed by up to 9 degrees, so a small creature filled the whole screen (and
-- the look point was the box centre, not the face). Now the radius comes from the field of view: the creature's
-- silhouette fills FILL_MIN..FILL_MAX of the screen height whatever the FOV, the dolly only moves inside that band,
-- the look point sits between the box centre and the head, and the camera sits a little below the face, looking up.
CineTarget.FILL_MIN = 0.36 -- live11: was 0.45 to 0.55, no room for the popup above the head
CineTarget.FILL_MAX = 0.42
CineTarget.LOOK_UP_DEG = 2 -- the camera looks up at the face by this much
CineTarget.GROUND_CLEAR = 1 -- studs the camera keeps above the bottom of the creature's box

-- Height on screen of a box seen from the side: its height, or half its length when it is long and low (a snake).
function CineTarget.silhouette(sx: number, sy: number, sz: number): number
	return math.max(sy, 0.5 * math.max(sx, sz), 0.5)
end

-- The screen-height share to aim for at a dolly multiplier (1 = wide, 0.5 or less = the punch-in).
function CineTarget.fillFor(dolly: number): number
	local k = math.clamp((1 - dolly) / 0.5, 0, 1)
	return CineTarget.FILL_MIN + (CineTarget.FILL_MAX - CineTarget.FILL_MIN) * k
end

-- Distance from the look point that makes a silhouette `h` tall fill `fill` of the screen height at `fovDeg`.
function CineTarget.distanceFor(h: number, fovDeg: number, fill: number): number
	local tanHalf = math.tan(math.rad(math.clamp(fovDeg, 10, 120)) / 2)
	return (h / 2) / (math.max(fill, 0.05) * tanHalf)
end

-- Look point between the box centre and the head (or 75% up the box when the model has no head), so the face and
-- the whole body are in frame. Returns the look Y.
function CineTarget.faceLookY(centreY: number, sizeY: number, headY: number?): number
	local face = headY or (centreY + sizeY * 0.25)
	face = math.clamp(face, centreY - sizeY * 0.5, centreY + sizeY * 0.5)
	return centreY + (face - centreY) * 0.5
end

-- live11 (seen in Studio): the animal sat dead centre with its popup over its face or off the top. FRAME_Y is where
-- its middle goes, as a share of the screen height from the top; the popup's box (PetPopupModel.CINE_SHARE) fits
-- between the top letterbox bar and the head.
CineTarget.FRAME_Y = 0.62
-- The Mythic and Secret orbit ran half way round: handing the camera back then flew straight through the animal
-- (seen in Studio). Half of it is a quarter turn, and the way back passes beside it.
CineTarget.ORBIT_SHARE = 0.5
CineTarget.DOCKED = { "SplatBuyPanel", "SplatPortalPanel", "SplatPrompt", "SplatBossBar", "SplatXp", "SplatCombo" } -- walk-up cards hidden while the camera orbits
CineTarget.CLEAR_RADIUS = 30 -- studs round the animal in which the other creatures are not drawn during the orbit
-- frameY: another place for its middle than FRAME_Y (the stage's layout leaves a gap for it, CinematicLayout.stage).
function CineTarget.framedLookY(centreY: number, dist: number, fovDeg: number, frameY: number?): number
	local visible = 2 * dist * math.tan(math.rad(fovDeg) / 2)
	return centreY + ((frameY or CineTarget.FRAME_Y) - 0.5) * visible
end

-- Distance at which a body w wide and h tall takes at most `fill` of the screen height and `fillW` of its width. On a
-- phone held upright the width decides: a long animal framed by its height alone ran off both sides.
function CineTarget.distanceToFit(w: number, h: number, fovDeg: number, aspect: number, fill: number, fillW: number): number
	local tanHalf = math.tan(math.rad(math.clamp(fovDeg, 10, 120)) / 2)
	local byHeight = (h / 2) / (math.max(fill, 0.05) * tanHalf)
	local byWidth = (w / 2) / (math.max(fillW, 0.05) * tanHalf * math.max(aspect, 0.2))
	return math.max(byHeight, byWidth)
end
CineTarget.TURN_DEG = 18 -- the animal stands this far off straight at the camera: three quarters, planted for good

-- Camera height relative to the look point at orbit distance `dist`: slightly below (looking up at the face), but
-- never under the box bottom + GROUND_CLEAR.
function CineTarget.cameraRise(dist: number, lookY: number, boxBottomY: number): number
	local rise = -dist * math.tan(math.rad(CineTarget.LOOK_UP_DEG))
	local minRise = boxBottomY + CineTarget.GROUND_CLEAR - lookY
	return math.max(rise, minRise)
end

-- Share of the screen height the whole box takes at this framing (vertical extent of the silhouette / visible height).
function CineTarget.screenShare(h: number, dist: number, fovDeg: number): number
	return h / (2 * dist * math.tan(math.rad(fovDeg) / 2))
end

return CineTarget
