--!strict
-- One tap, counted once, from two signals. Pure.
-- QA pass 4 B4: a click on the panel's close X did nothing in four tries while Escape always worked. A GuiButton's
-- Activated only fires when the engine pairs the press and the release on the same button, and the button is moving
-- under the pointer while it is pressed (scale, sink, squash). So the X also listens to its own press and release:
-- whichever signal arrives first closes, and the other is ignored.

local TapModel = {}

TapModel.MAX_HOLD = 1.5 -- a release this long after the press is not a tap
TapModel.DEDUPE = 0.35 -- two signals inside this window are the same tap

export type State = { downAt: number?, firedAt: number }

function TapModel.new(): State
	return { downAt = nil, firedAt = -math.huge }
end

function TapModel.down(s: State, now: number)
	s.downAt = now
end

-- The pointer left the button while held: the release will not count.
function TapModel.cancel(s: State)
	s.downAt = nil
end

local function fire(s: State, now: number): boolean
	if now - s.firedAt < TapModel.DEDUPE then
		return false
	end
	s.firedAt = now
	return true
end

-- A release over the button. True when this is a tap that has not been counted yet.
function TapModel.up(s: State, now: number): boolean
	local downAt = s.downAt
	s.downAt = nil
	if downAt == nil or now - downAt > TapModel.MAX_HOLD then
		return false
	end
	return fire(s, now)
end

-- The engine's Activated. True unless the release already counted this tap.
function TapModel.activated(s: State, now: number): boolean
	s.downAt = nil
	return fire(s, now)
end

return TapModel
