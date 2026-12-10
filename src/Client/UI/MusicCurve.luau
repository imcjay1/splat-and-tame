--!strict
-- Pure volume curves for the island music.

local MusicCurve = {}

MusicCurve.CROSSFADE = 2 -- seconds when the island changes
MusicCurve.LOOP_FADE = 1.5 -- seconds faded in at the start and out at the end of each loop

-- Equal-power crossfade. progress 0..1 -> (gain of the outgoing track, gain of the incoming track).
function MusicCurve.crossfade(progress: number): (number, number)
	local p = math.clamp(progress, 0, 1)
	return math.cos(p * math.pi / 2), math.sin(p * math.pi / 2)
end

function MusicCurve.progress(elapsed: number, duration: number?): number
	local d = duration or MusicCurve.CROSSFADE
	if d <= 0 then
		return 1
	end
	return math.clamp(elapsed / d, 0, 1)
end

-- Gain at `position` seconds into a looped track of `length` seconds: fades in at the seam and out before it.
-- A track too short for both fades gets proportionally shorter ones. Unknown length (not loaded) -> 1.
function MusicCurve.loopGain(position: number, length: number, fade: number?): number
	if length <= 0 then
		return 1
	end
	local f = math.min(fade or MusicCurve.LOOP_FADE, length / 2)
	if f <= 0 then
		return 1
	end
	local fin = math.clamp(position / f, 0, 1)
	local fout = math.clamp((length - position) / f, 0, 1)
	return math.min(fin, fout)
end

return MusicCurve
