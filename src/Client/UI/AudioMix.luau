--!strict
-- Pure maths for the sound mix: variation (pitch and volume jitter), rising-pitch combos, music ducking and loop
-- fades. No requires and no Roblox globals, so Lune tests it; Audio and Sfx do the Roblox wiring.

local AudioMix = {}

-- Profile fields (all optional; see Sounds.profiles):
--   pitch        base playback speed (1 = as recorded), for reusing one asset as another sound
--   pitchJitter  plus or minus fraction of speed per play (0.05 = 5 percent)
--   volumeJitter plus or minus fraction of volume per play, never louder than the caller asked for
--   comboStep    semitones added per consecutive play inside comboWindow seconds
--   comboMax     steps after which the climb stops
--   comboWindow  seconds of silence that end a combo
export type Profile = {
	pitch: number?,
	pitchJitter: number?,
	volumeJitter: number?,
	comboStep: number?,
	comboMax: number?,
	comboWindow: number?,
}

-- Speed multiplier for a number of semitones (12 = an octave).
function AudioMix.semitones(n: number): number
	return 2 ^ (n / 12)
end

-- r1 and r2 are [0, 1) random numbers. Returns (pitch multiplier, volume multiplier). The volume only ever
-- dips (1 - volumeJitter .. 1) so a jittered play is never louder than the mix level chosen for the key.
function AudioMix.jitter(r1: number, r2: number, pitchJitter: number?, volumeJitter: number?): (number, number)
	local pj = pitchJitter or 0
	local vj = volumeJitter or 0
	return 1 + (r1 * 2 - 1) * pj, 1 - r2 * vj
end

-- Combo bookkeeping, per key: how many plays in a row, with gaps under the window.
export type Combo = { [string]: { step: number, last: number } }

function AudioMix.newCombo(): Combo
	return {}
end

-- Registers a play of `key` at `now` and returns its step (0 for the first of a run).
function AudioMix.comboStep(c: Combo, key: string, now: number, window: number): number
	local e = c[key]
	if not e or now - e.last > window then
		c[key] = { step = 0, last = now }
		return 0
	end
	e.step += 1
	e.last = now
	return e.step
end

function AudioMix.comboReset(c: Combo, key: string)
	c[key] = nil
end

-- Final (playback speed, volume multiplier) for one play. `step` is the combo step (0 when no combo applies).
function AudioMix.resolve(p: Profile?, r1: number, r2: number, step: number): (number, number)
	if not p then
		return 1, 1
	end
	local jp, jv = AudioMix.jitter(r1, r2, p.pitchJitter, p.volumeJitter)
	local climb = math.min(step, p.comboMax or step) * (p.comboStep or 0)
	return (p.pitch or 1) * jp * AudioMix.semitones(climb), jv
end

------------------------------------------------------------------------ music ducking
-- Holds push the music down by `depth` (0.4 = 40 percent quieter); the level follows with exponential smoothing,
-- quick going down and slow coming back, so it never pumps.

export type Duck = {
	holds: { [string]: { untilT: number, depth: number } },
	level: number,
	attack: number, -- time constant in seconds going down
	release: number, -- time constant in seconds coming back
}

function AudioMix.newDuck(attack: number?, release: number?): Duck
	return { holds = {}, level = 1, attack = attack or 0.2, release = release or 0.7 }
end

-- Hold until `untilT` (use math.huge to hold until released). Re-holding a token replaces it.
function AudioMix.duckHold(d: Duck, token: string, untilT: number, depth: number)
	d.holds[token] = { untilT = untilT, depth = math.clamp(depth, 0, 1) }
end

function AudioMix.duckRelease(d: Duck, token: string)
	d.holds[token] = nil
end

-- Deepest live hold wins (holds do not stack, so overlapping cues never duck to silence).
function AudioMix.duckTarget(d: Duck, now: number): number
	local deepest = 0
	for token, h in d.holds do
		if h.untilT <= now then
			d.holds[token] = nil
		elseif h.depth > deepest then
			deepest = h.depth
		end
	end
	return 1 - deepest
end

-- Advances the level by dt seconds and returns it (1 = full volume).
function AudioMix.duckStep(d: Duck, now: number, dt: number): number
	local target = AudioMix.duckTarget(d, now)
	local tau = if target < d.level then d.attack else d.release
	local k = if tau <= 0 then 1 else 1 - math.exp(-math.max(dt, 0) / tau)
	d.level += (target - d.level) * k
	if math.abs(d.level - target) < 0.001 then
		d.level = target
	end
	return d.level
end

------------------------------------------------------------------------ loop fades
-- A fade is a smoothstep from one level to another over a duration; retargeting starts from the current level,
-- so a stop during a fade-in does not jump.

export type Fade = { from: number, to: number, start: number, duration: number }

function AudioMix.newFade(level: number): Fade
	return { from = level, to = level, start = 0, duration = 0 }
end

function AudioMix.fadeLevel(f: Fade, now: number): number
	if f.duration <= 0 or now >= f.start + f.duration then
		return f.to
	end
	local p = math.clamp((now - f.start) / f.duration, 0, 1)
	local s = p * p * (3 - 2 * p)
	return f.from + (f.to - f.from) * s
end

function AudioMix.fadeTo(f: Fade, target: number, duration: number, now: number)
	f.from = AudioMix.fadeLevel(f, now)
	f.to = target
	f.start = now
	f.duration = math.max(duration, 0)
end

function AudioMix.fadeDone(f: Fade, now: number): boolean
	return f.duration <= 0 or now >= f.start + f.duration
end

return AudioMix
