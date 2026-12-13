--!strict
-- Hold-to-repeat timing for the Upgrade button. Pure. The first buy fires on press; holding past `delay` fires again
-- every `interval` (kept at or above the UpgradePet rate limit, 4 a second), and instead of firing faster it asks for
-- more levels per call: 1, 1, 2, 2, 3, 5, then 10 (the remote's maximum). Release stops it; a refusal stops it too.

local HoldRepeat = {}

HoldRepeat.config = {
	delay = 0.42, -- seconds before the hold starts repeating
	interval = 0.3, -- seconds between repeats (UpgradePet allows 4/s burst 6)
	batches = { 1, 1, 2, 2, 3, 5, 10 }, -- levels asked for on fire n (the last repeats)
}

export type State = { held: number, fires: number, nextAt: number, active: boolean }

function HoldRepeat.new(): State
	return { held = 0, fires = 0, nextAt = 0, active = false }
end

-- Press: returns the levels for the immediate first fire.
function HoldRepeat.press(s: State): number
	s.active = true
	s.held = 0
	s.fires = 1
	s.nextAt = HoldRepeat.config.delay
	return HoldRepeat.config.batches[1]
end

-- Advance the hold by dt. Returns the levels to ask for when a repeat is due now, else nil. At most one fire per
-- call, so a long frame can never burst past the rate limit.
function HoldRepeat.step(s: State, dt: number): number?
	if not s.active then
		return nil
	end
	s.held += math.max(0, dt)
	if s.held < s.nextAt then
		return nil
	end
	s.fires += 1
	s.nextAt = s.held + HoldRepeat.config.interval
	local b = HoldRepeat.config.batches
	return b[math.min(s.fires, #b)]
end

function HoldRepeat.release(s: State)
	s.active = false
end

return HoldRepeat
