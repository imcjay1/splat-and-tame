--!strict
-- Pure rules for the sound system (pass 9): key validation and fallback, per-key cooldowns, pitch and volume
-- variation with combo climbs, group volumes from Settings, the rarity jingle, the egg hatch build-up, the reveal
-- time inside a cinematic, ambient bed and waterfall picks. No requires, no Roblox globals: Lune tests it
-- (tests/audio9_logic.spec.luau); SoundService does the Roblox wiring. `cfg` is always Config.Sounds.

local SoundLogic = {}

export type Entry = {
	id: string,
	group: string,
	volume: number?,
	trim: number?,
	pitch: number?,
	pitchVar: number?,
	volVar: number?,
	comboStep: number?,
	comboMax: number?,
	comboWindow: number?,
	maxActive: number?,
	cooldown: number?,
	duck: number?,
	loop: boolean?,
	fallback: string?,
}
export type Note = { t: number, key: string, pitch: number, volume: number }

-- Speed multiplier for a number of semitones (12 = an octave).
function SoundLogic.semitones(n: number): number
	return 2 ^ (n / 12)
end

-- Is `key` declared in the config at all (with or without an id)? Callers use this to catch typos early.
function SoundLogic.isKey(keys: { [string]: any }, key: any): boolean
	return type(key) == "string" and type(keys[key]) == "table"
end

-- An id that can play: a library asset id or a built-in rbxasset:// sound.
function SoundLogic.isAssetId(id: any): boolean
	return type(id) == "string" and (string.match(id, "^rbxassetid://%d+$") ~= nil or string.match(id, "^rbxasset://.+") ~= nil)
end

local function hasId(e: any): boolean
	return type(e) == "table" and SoundLogic.isAssetId(e.id)
end

-- The key that actually plays for `key` and its entry: itself when it has an id, else its fallback (one level, the
-- fallback must have an id). nil for an unknown key or one with nothing to play.
function SoundLogic.resolveKey(keys: { [string]: any }, key: any): (string?, Entry?)
	if not SoundLogic.isKey(keys, key) then
		return nil, nil
	end
	local e = keys[key]
	if hasId(e) then
		return key, e
	end
	local fb = e.fallback
	if type(fb) == "string" and fb ~= key and hasId(keys[fb]) then
		return fb, keys[fb]
	end
	return nil, nil
end

------------------------------------------------------------------------ cooldowns
export type Cooldowns = { [string]: number } -- key -> last allowed play time

function SoundLogic.newCooldowns(): Cooldowns
	return {}
end

-- True (and records the play) when `seconds` have passed since the last allowed play of `key`. A cooldown of 0 or
-- nil always allows. A clock that went backwards (a new session) allows too.
function SoundLogic.cooldownOk(cd: Cooldowns, key: string, now: number, seconds: number?): boolean
	local s = seconds or 0
	local last = cd[key]
	if s > 0 and last and now >= last and now - last < s then
		return false
	end
	cd[key] = now
	return true
end

------------------------------------------------------------------------ variation
-- base * (1 +- variance) from a [0, 1) random number; variance is clamped to 0..0.5 so a typo cannot squeal.
function SoundLogic.variedPitch(base: number, variance: number?, r: number): number
	local v = math.clamp(variance or 0, 0, 0.5)
	return base * (1 + (math.clamp(r, 0, 1) * 2 - 1) * v)
end

-- 1 down to (1 - variance): a varied play is never louder than asked.
function SoundLogic.volumeDip(variance: number?, r: number): number
	local v = math.clamp(variance or 0, 0, 1)
	return 1 - math.clamp(r, 0, 1) * v
end

-- Combo bookkeeping per key: plays in a row with gaps under the window.
export type Combo = { [string]: { step: number, last: number } }

function SoundLogic.newCombo(): Combo
	return {}
end

function SoundLogic.comboStep(c: Combo, key: string, now: number, window: number): number
	local e = c[key]
	if not e or now - e.last > window or now < e.last then
		c[key] = { step = 0, last = now }
		return 0
	end
	e.step += 1
	e.last = now
	return e.step
end

-- Final (playback speed, volume multiplier) for one play of an entry: base pitch, the caller's pitch multiplier,
-- the variation, and the combo climb (capped at comboMax steps). Trim is included in the volume multiplier.
function SoundLogic.resolve(e: Entry, r1: number, r2: number, step: number?, pitchMul: number?): (number, number)
	local climb = math.min(step or 0, e.comboMax or (step or 0)) * (e.comboStep or 0)
	local speed = SoundLogic.variedPitch((e.pitch or 1) * (if pitchMul and pitchMul > 0 then pitchMul else 1), e.pitchVar, r1)
		* SoundLogic.semitones(climb)
	return speed, SoundLogic.volumeDip(e.volVar, r2) * (e.trim or 1)
end

------------------------------------------------------------------------ settings
-- A group's SoundGroup volume from the saved settings: 0 when its switch is off, else its volume level (0..1).
-- Missing fields mean on and full volume (a v4 save, or a client still loading).
function SoundLogic.groupVolume(cfg: any, settings: { [string]: any }?, group: string): number
	local s = settings or {}
	local switch = cfg.switchSetting[group]
	if switch and s[switch] == false then
		return 0
	end
	local field = cfg.volumeSetting[group]
	local v = if field then s[field] else nil
	if type(v) ~= "number" or v ~= v then
		return cfg.defaultVolume or 1
	end
	return math.clamp(v, 0, 1)
end

-- Snap a level onto the nearest step.
function SoundLogic.snap(steps: { number }, level: number): number
	local best, bestD = steps[#steps], math.huge
	for _, s in steps do
		local d = math.abs(s - level)
		if d < bestD then
			best, bestD = s, d
		end
	end
	return best
end

-- The next level one step down (dir -1) or up (dir 1), held at the ends.
function SoundLogic.stepVolume(steps: { number }, level: number, dir: number): number
	local cur = SoundLogic.snap(steps, level)
	local i = table.find(steps, cur) or #steps
	return steps[math.clamp(i + (if dir < 0 then -1 else 1), 1, #steps)]
end

-- Index of a level on the steps (1-based), for the meter.
function SoundLogic.stepIndex(steps: { number }, level: number): number
	return table.find(steps, SoundLogic.snap(steps, level)) or #steps
end

------------------------------------------------------------------------ moments
-- The rarity jingle: notes climbing the scale, one more per rank, then the rank's sting (if any).
function SoundLogic.jingle(j: any, rank: number): { Note }
	local out: { Note } = {}
	local r = math.clamp(math.floor(rank), 1, #j.notes)
	local n = math.clamp(j.notes[r] or 1, 1, #j.scale)
	for i = 1, n do
		table.insert(out, {
			t = (i - 1) * j.gap,
			key = j.key,
			pitch = SoundLogic.semitones(j.scale[i]),
			volume = math.min(1, j.volume + (i - 1) * j.volumeStep),
		})
	end
	local sting = j.stings[r]
	if sting then
		table.insert(out, { t = (n - 1) * j.gap + j.stingGap, key = sting, pitch = 1, volume = 1 })
	end
	return out
end

-- Egg hatch build-up: cracks that climb, before the reveal. Ends before the cinematic's own reveal sounds.
function SoundLogic.eggBuildUp(e: any, rank: number): { Note }
	local out: { Note } = {}
	local r = math.clamp(math.floor(rank), 1, #e.cracks)
	for i = 1, e.cracks[r] do
		table.insert(out, { t = (i - 1) * e.gap, key = e.crackKey, pitch = SoundLogic.semitones((i - 1) * e.pitchStep), volume = e.volume })
	end
	return out
end

-- Seconds into a cinematic plan where its reveal lands: the first phase named in `names` that the plan has.
-- `phases` is CinematicTimeline's list of { name, t0, t1 }. 0 when none match (play at once).
function SoundLogic.revealAt(phases: any, names: { string }): number
	if type(phases) ~= "table" then
		return 0
	end
	for _, want in names do
		for _, p in phases do
			if type(p) == "table" and p.name == want and type(p.t0) == "number" then
				return math.max(0, p.t0)
			end
		end
	end
	return 0
end

-- The ambient bed key for an island id (nil: none, e.g. between islands).
function SoundLogic.bedFor(beds: any, islandId: string?): string?
	if islandId == nil then
		return nil
	end
	return beds.byIsland[islandId]
end

-- Playback speed of a waterfall emitter for a kit id, or nil when the piece is not a (sounding) waterfall.
function SoundLogic.waterfallSpeed(w: any, kitId: any): number?
	if type(kitId) ~= "string" then
		return nil
	end
	for _, pat in w.silent do
		if string.find(kitId, pat, 1, true) then
			return nil
		end
	end
	for pat, speed in w.patterns do
		if string.find(kitId, pat, 1, true) then
			return speed
		end
	end
	return nil
end

-- Indexes of the `max` nearest points within `radius` of the listener, nearest first. points: { {x, y, z} }.
function SoundLogic.nearest(points: { { number } }, lx: number, ly: number, lz: number, max: number, radius: number): { number }
	local scored: { { i: number, d: number } } = {}
	for i, p in points do
		local dx, dy, dz = p[1] - lx, p[2] - ly, p[3] - lz
		local d = dx * dx + dy * dy + dz * dz
		if d <= radius * radius then
			table.insert(scored, { i = i, d = d })
		end
	end
	table.sort(scored, function(a, b)
		if a.d == b.d then
			return a.i < b.i
		end
		return a.d < b.d
	end)
	local out = {}
	for k = 1, math.min(max, #scored) do
		out[k] = scored[k].i
	end
	return out
end

-- Volume for a wild creature appearing `dist` studs away at `rank`, or nil when it should stay quiet.
function SoundLogic.rareSpawnVolume(r: any, rank: number, dist: number): number?
	if rank < r.minRank or dist > r.radius then
		return nil
	end
	return if rank >= r.loudRank then r.loudVolume else r.volume
end

return SoundLogic
