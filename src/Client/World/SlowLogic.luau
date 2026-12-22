--!strict
-- When a device counts as slow (22 Dec). Pure: no requires, no Roblox globals. World/DeviceTuning feeds it frames.
-- A device is slow when it holds under SLOW_FPS for BAD windows of WINDOW seconds in a row. One long frame (a loading
-- hitch, the app in the background) is thrown away, and nothing counts until the first SETTLE seconds have passed,
-- because everyone stutters while the world streams in. It only ever says "slow" once.

local SlowLogic = {}

SlowLogic.SLOW_FPS = 27 -- under a phone locked to 30, so a healthy 30 fps phone keeps its effects
SlowLogic.WINDOW = 2
SlowLogic.BAD = 4
SlowLogic.SETTLE = 12
SlowLogic.HITCH = 0.4 -- seconds: longer than this is not a frame rate
SlowLogic.WATCH = 240 -- seconds of play watched, then it stops looking

export type State = { age: number, time: number, frames: number, bad: number, slow: boolean, done: boolean }

function SlowLogic.new(): State
	return { age = 0, time = 0, frames = 0, bad = 0, slow = false, done = false }
end

-- One frame. True on the frame the device is found slow.
function SlowLogic.frame(s: State, dt: number): boolean
	if s.done then
		return false
	end
	s.age += dt
	if s.age < SlowLogic.SETTLE or dt > SlowLogic.HITCH then
		return false
	end
	s.time += dt
	s.frames += 1
	if s.time >= SlowLogic.WINDOW then
		s.bad = if s.frames / s.time < SlowLogic.SLOW_FPS then s.bad + 1 else 0
		s.time, s.frames = 0, 0
		if s.bad >= SlowLogic.BAD then
			s.slow, s.done = true, true
			return true
		end
	end
	if s.age > SlowLogic.WATCH and s.bad == 0 then
		s.done = true
	end
	return false
end

-- How far and how often animals move, by device ("phone" | "tablet" | "desktop") and Low effects. distance: studs past
-- which they keep their last pose; the rest is the kit's Animator.Detail.
export type Detail = { distance: number, near: number, mid: number, midStep: number, farStep: number, unseenStep: number }
local DETAIL: { [string]: Detail } = {
	desktop = { distance = 300, near = 100, mid = 180, midStep = 1 / 30, farStep = 1 / 15, unseenStep = 1 / 8 },
	tablet = { distance = 220, near = 70, mid = 140, midStep = 1 / 20, farStep = 1 / 10, unseenStep = 1 / 5 },
	phone = { distance = 180, near = 55, mid = 110, midStep = 1 / 15, farStep = 1 / 8, unseenStep = 1 / 4 },
	low = { distance = 130, near = 30, mid = 70, midStep = 1 / 12, farStep = 1 / 6, unseenStep = 0.3 },
}

function SlowLogic.detail(form: string, low: boolean): Detail
	return if low then DETAIL.low else DETAIL[form] or DETAIL.phone
end

return SlowLogic
