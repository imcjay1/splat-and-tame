--!strict
-- Pure: glider rules. The glide itself is a server-timed 4 s trip from the Summit pad to the next
-- island's stage 1 landing; the server teleports the player to the landing at the end, so the
-- result never depends on the client animation.

local GliderLogic = {}

GliderLogic.GLIDE_SECONDS = 4
GliderLogic.PAD_REACH = 16 -- studs from the pad the root must be within to start

-- The island after `islandId` in Config.Islands order, or nil after the last (and for "Home").
function GliderLogic.nextIsland(islands: { any }, islandId: string): string?
	local cur = nil
	for _, isl in islands do
		if isl.id == islandId then
			cur = isl
		end
	end
	if not cur or cur.order < 1 then
		return nil
	end
	for _, isl in islands do
		if isl.order == cur.order + 1 then
			return isl.id
		end
	end
	return nil
end

function GliderLogic.landingStageId(islandId: string): string
	return islandId .. "_01"
end

export type Start = {
	nextIsland: string?,
	landingUnlocked: boolean,
	gliding: boolean,
	alive: boolean,
	distance: number, -- root to pad, studs
}

-- "Ok" or the ResultCode-style reason it cannot start (the server turns Locked into a toast key).
function GliderLogic.canStart(s: Start): string
	if s.gliding or not s.alive then
		return "Busy"
	end
	if s.nextIsland == nil then
		return "Invalid"
	end
	if s.distance > GliderLogic.PAD_REACH then
		return "TooFar"
	end
	if not s.landingUnlocked then
		return "Locked"
	end
	return "Ok"
end

return GliderLogic
