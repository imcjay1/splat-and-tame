--!strict
-- approach11 (Cameron 21 Dec, iPad: "when going up to the pod shop the UI opens and closes so fast you can't read or do
-- anything"): the one rule for every walk-up panel (the pod shop, egg altars, upgrade stands). Pure Luau, no Roblox
-- calls: tests/approach11.spec.luau drives it with jittering distances.
--
-- Root cause it replaces: the pod shop and altars opened on ProximityPrompt.PromptShown and closed on PromptHidden.
-- Opening a panel turns ProximityPromptService off (Panels.open), which HIDES every prompt, so PromptHidden fired at
-- once and closed the panel it had just opened; the close turned prompts back on, PromptShown fired, and it opened again.
-- Standing on the edge of the reach (or between two pod slots) did the same. Stands opened at d <= reach and closed at
-- d > reach on the same 0.15 s tick, so a player on the edge saw it blink.
--
-- The rule now (distances only, never prompt events):
--   * open: the nearest armed target within its radius R, once per approach, never within REOPEN_LOCK of a close the
--     player made themselves;
--   * close: only when the player has been beyond R + CLOSE_EXTRA for CLOSE_DELAY seconds, and not while they are using
--     the panel (a tap or a buy within BUSY_HOLD seconds);
--   * switch: another target takes over only when it is in its own radius and clearly nearer (SWITCH_MARGIN) while
--     the current one is out of its radius (walking along a row of stands);
--   * a target the player closed themselves re-arms (may open again) only once they have left beyond R + CLOSE_EXTRA;
--     an auto close already needs that, so every open is one approach.

local WalkUp = {}

WalkUp.CLOSE_EXTRA = 6 -- studs past the open radius before a close may start
WalkUp.CLOSE_DELAY = 0.4 -- seconds the player must stay out
WalkUp.REOPEN_LOCK = 0.5 -- seconds after an explicit close before anything opens again
WalkUp.BUSY_HOLD = 1.5 -- seconds a tap or buy on the panel keeps it open
WalkUp.SWITCH_MARGIN = 2 -- studs: a neighbour must be this much nearer to take over

export type Target = { d: number, r: number } -- distance from the player, open radius
export type State = {
	current: string?,
	outSince: number?,
	lockUntil: number,
	busyUntil: number,
	disarmed: { [string]: boolean },
	opens: number,
}
export type Action = { kind: "open" | "close" | "switch", key: string }

function WalkUp.new(): State
	return { current = nil, outSince = nil, lockUntil = -math.huge, busyUntil = -math.huge, disarmed = {}, opens = 0 }
end

-- The player tapped or bought on the open panel: keep it open a while even if they drift away.
function WalkUp.touch(s: State, now: number)
	s.busyUntil = now + WalkUp.BUSY_HOLD
end

-- The panel went away without us (the X, a backdrop tap, another panel opened over it). No re-open this approach.
function WalkUp.closedByPlayer(s: State, now: number)
	local key = s.current
	if key then
		s.disarmed[key] = true
	end
	s.current = nil
	s.outSince = nil
	s.lockUntil = now + WalkUp.REOPEN_LOCK
end

-- One tick. `targets`: every walk-up target in play, by key (missing = gone or hidden). `panelShowing`: whether our
-- panel is still on screen (false after the player closed it). `blocked`: something else owns the screen (a centre
-- moment, another panel, the tutorial): nothing opens, an open panel stays. Returns at most one action.
function WalkUp.step(s: State, now: number, targets: { [string]: Target }, panelShowing: boolean, blocked: boolean?): Action?
	-- re-arm every target the player has properly walked away from
	for key in s.disarmed do
		local t = targets[key]
		if t == nil or t.d > t.r + WalkUp.CLOSE_EXTRA then
			s.disarmed[key] = nil
		end
	end
	local cur = s.current
	if cur and not panelShowing then
		WalkUp.closedByPlayer(s, now)
		cur = nil
	end
	-- the nearest armed target in its radius
	local best: string?, bestD = nil, math.huge
	for key, t in targets do
		if t.d <= t.r and not s.disarmed[key] and t.d < bestD then
			best, bestD = key, t.d
		end
	end
	if cur then
		local t = targets[cur]
		local inside = t ~= nil and t.d <= t.r
		-- walking along a row: a clearly nearer neighbour takes over once we are out of the current one's radius
		if best and best ~= cur and not inside and (t == nil or bestD + WalkUp.SWITCH_MARGIN < t.d) and not blocked then
			s.current = best
			s.outSince = nil
			s.opens += 1
			return { kind = "switch", key = best }
		end
		local out = t == nil or t.d > t.r + WalkUp.CLOSE_EXTRA
		if not out then
			s.outSince = nil
			return nil
		end
		s.outSince = s.outSince or now
		if now - (s.outSince :: number) >= WalkUp.CLOSE_DELAY and now >= s.busyUntil then
			s.current = nil
			s.outSince = nil
			return { kind = "close", key = cur }
		end
		return nil
	end
	if best and not blocked and now >= s.lockUntil then
		s.current = best -- once per approach: it can only open again after a close, which needs R + CLOSE_EXTRA first
		s.outSince = nil
		s.opens += 1
		return { kind = "open", key = best }
	end
	return nil
end

return WalkUp
