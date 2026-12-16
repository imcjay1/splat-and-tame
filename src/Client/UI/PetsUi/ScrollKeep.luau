--!strict
-- The Pets grid is rebuilt on every state patch and every selection (the panel redraws its body), and a fresh
-- ScrollingFrame starts at the top: that was the "tapping a pet jumps the grid to the top" bug (Cameron, 16 Dec).
-- This holds the scroll position outside the rebuilt frame and puts it back, clamped to the new canvas. Pure: a
-- "frame" is anything with a CanvasPosition Vector2-like { X, Y }; Roblox passes the real ScrollingFrame.

local ScrollKeep = {}

export type State = { y: number }

function ScrollKeep.new(): State
	return { y = 0 }
end

-- The panel opened afresh: start at the top.
function ScrollKeep.reset(state: State)
	state.y = 0
end

-- The player scrolled (CanvasPosition changed): remember it.
function ScrollKeep.note(state: State, y: number)
	if y == y and y >= 0 then
		state.y = y
	end
end

-- The saved position, kept inside the canvas: 0 .. contentH - viewH.
function ScrollKeep.clamp(y: number, contentH: number, viewH: number): number
	local most = math.max(0, contentH - viewH)
	return math.clamp(y, 0, most)
end

-- Puts the saved position on a rebuilt frame. Returns the position set. Never writes back to `state` (a frame that
-- is still sizing itself must not overwrite what the player chose); only ScrollKeep.note does that, on a real scroll.
-- vec2 builds the position (Vector2.new in Roblox; a table in tests).
function ScrollKeep.apply(state: State, frame: any, contentH: number, viewH: number, vec2: (number, number) -> any): number
	local y = ScrollKeep.clamp(state.y, contentH, viewH)
	frame.CanvasPosition = vec2(0, y)
	return y
end

return ScrollKeep
