--!strict
-- Pure logic for the camera-local island ambience: which island, how strong each layer is on this device,
-- the dusk weight for fireflies and the distant-lightning schedule. No requires, no Roblox globals.

local FxAmbientModel = {}

-- Island from the player's CurrentStage attribute ("Meadow_05" -> "Meadow"; "Home" or unknown -> nil).
function FxAmbientModel.islandOf(stage: any, islands: { [string]: any }): string?
	if type(stage) ~= "string" then
		return nil
	end
	local id = string.match(stage, "^(%a+)_%d+$")
	if id and islands[id] then
		return id
	end
	return nil
end

-- 0..1 dusk weight for a Lighting.ClockTime. Full from `full` through midnight to `endFull`, ramping in
-- from `start` and out by `stop`; by day it sits at `floor` so a few fireflies always show.
function FxAmbientModel.duskWeight(clock: number, d: any): number
	local c = clock % 24
	local w: number
	if c >= d.full or c <= d.endFull then
		w = 1
	elseif c >= d.start then
		w = (c - d.start) / math.max(0.01, d.full - d.start)
	elseif c > d.endFull and c < d.stop then
		w = 1 - (c - d.endFull) / math.max(0.01, d.stop - d.endFull)
	else
		w = 0
	end
	return math.max(d.floor, math.clamp(w, 0, 1))
end

-- Particles per second for one layer (before the budget's squeeze), or 0 when it is off.
--   form: "desktop" | "tablet" | "phone"; low: Low effects; dusk: duskWeight; legacy: the older Ambient
--   system is running (its layers marked legacy stay off); weight: island crossfade 0..1.
function FxAmbientModel.layerRate(amb: any, layer: any, form: string, low: boolean, lowAmbient: number,
	dusk: number, legacy: boolean, weight: number): number
	if layer.legacy and legacy then
		return 0
	end
	if low and layer.lowOff then
		return 0
	end
	local r = layer.rate * (amb.deviceScale[form] or amb.deviceScale.phone)
	if low then
		r *= lowAmbient
	end
	if layer.dusk then
		r *= dusk
	end
	return r * math.clamp(weight, 0, 1)
end

-- Average lifetime of a layer, for rate -> live-particle loads.
function FxAmbientModel.meanLife(layer: any): number
	return (layer.life[1] + layer.life[2]) * 0.5
end

-- Crossfade weight moving toward target (0 or 1) at 1/seconds per second.
function FxAmbientModel.fade(current: number, target: number, dt: number, seconds: number): number
	local step = dt / math.max(0.01, seconds)
	if current < target then
		return math.min(target, current + step)
	end
	return math.max(target, current - step)
end

-- Seconds until the next distant strike: random in [minGap, maxGap]; never below minGap (photosensitivity).
function FxAmbientModel.nextStrike(rng: () -> number, l: any): number
	return l.minGap + (l.maxGap - l.minGap) * math.clamp(rng(), 0, 1)
end

-- Brightness 0..1 of a distant strike's cloud glow at time t after it starts: a flash, a dip, a flicker.
function FxAmbientModel.strikeGlow(t: number, l: any, reduced: boolean): number
	if t < 0 or t > l.time + l.flickerAt then
		return 0
	end
	if t <= l.time * 0.5 then
		return 1
	elseif t <= l.time then
		return if reduced then 0.4 else 0.15
	end
	return if reduced then 0 else 0.6
end

-- Centre of the camera-local spawn box: `ahead` studs along the flat look direction and `up` above.
function FxAmbientModel.boxCentre(px: number, py: number, pz: number, lx: number, lz: number, box: any): (number, number, number)
	local m = math.sqrt(lx * lx + lz * lz)
	if m < 1e-4 then
		lx, lz, m = 0, -1, 1
	end
	return px + lx / m * box.ahead, py + box.up, pz + lz / m * box.ahead
end

return FxAmbientModel
