--!strict
-- Pure: does the player want to sprint, and when should the client tell the server (14 Dec movement). No requires,
-- no Roblox globals (tests/move_logic.spec.luau).
--
-- Sources, any one is enough: LeftShift held (PC), the sprint toggle (touch button and the Always sprint setting share
-- it), and the gamepad latch (an L3 click sprints until the stick has rested padLatchIdleSeconds).

local SprintLogic = {}

export type Inputs = { keyHeld: boolean, toggle: boolean, padLatch: boolean }

function SprintLogic.wants(i: Inputs): boolean
	return i.keyHeld or i.toggle or i.padLatch
end

export type Pad = { latch: boolean, idle: number }

function SprintLogic.newPad(): Pad
	return { latch = false, idle = 0 }
end

-- An L3 click flips the latch (a second click turns it off early).
function SprintLogic.padClick(p: Pad)
	p.latch = not p.latch
	p.idle = 0
end

-- Every frame: the latch lets go once the stick has been still for idleSeconds, like most console games.
function SprintLogic.padStep(p: Pad, moving: boolean, dt: number, idleSeconds: number)
	if not p.latch then
		p.idle = 0
		return
	end
	if moving then
		p.idle = 0
	else
		p.idle += dt
		if p.idle >= idleSeconds then
			p.latch = false
			p.idle = 0
		end
	end
end

export type Sender = { sent: boolean, lastAt: number }

function SprintLogic.newSender(): Sender
	-- the server starts every player not sprinting
	return { sent = false, lastAt = -math.huge }
end

-- True when the client should send `want` now: only on a change, and never twice within `interval`, so holding and
-- tapping Shift cannot trip the remote's rate limit. A change inside the interval is sent on a later frame.
function SprintLogic.shouldSend(s: Sender, want: boolean, now: number, interval: number): boolean
	if want == s.sent or now - s.lastAt < interval then
		return false
	end
	s.sent = want
	s.lastAt = now
	return true
end

-- Camera kick and dust only while really running fast: sprint wanted, on the ground and moving.
function SprintLogic.showFeel(want: boolean, grounded: boolean, horizSpeed: number, minSpeed: number): boolean
	return want and grounded and horizSpeed >= minSpeed
end

-- Eases `current` toward `target` (exponential, about 95 % of the way in `seconds`). dt in seconds.
function SprintLogic.ease(current: number, target: number, dt: number, seconds: number): number
	if seconds <= 0 then
		return target
	end
	local k = 1 - math.exp(-3 * dt / seconds)
	local v = current + (target - current) * k
	if math.abs(v - target) < 0.01 then
		return target
	end
	return v
end

return SprintLogic
