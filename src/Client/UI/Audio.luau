--!strict
-- Plays UI and cinematic sounds from Sounds.ids. Empty ids are skipped silently, so the game runs
-- without audio until the art lead delivers it. Respects settings.sfx and settings.music.
--
--   Audio.play(key, volume?, minGap?)  one-shot, with the key's variation, combo climb, trim and instance cap
--   Audio.loop(key, volume?, fadeIn?)  looping bed with fades; returns a handle (never nil)
--   Audio.duckMusic(seconds, depth?)   push the music down, then restore it smoothly
--   Audio.musicDuck()                  current music multiplier (Music reads it every frame)
-- Pure rules live in AudioMix and SoundLimit (Lune-tested); profiles and mix levels in Sounds.

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local AudioMix = require(script.Parent.AudioMix)
local SoundLimit = require(script.Parent.SoundLimit)
local Sounds = require(script.Parent.Sounds)

local Audio = {}

export type Loop = {
	stop: (fadeTime: number?) -> (),
	setVolume: (volume: number, fadeTime: number?) -> (),
	isPlaying: () -> boolean,
}

local limiter = SoundLimit.new() -- no key plays more than 8 times a second
local active = SoundLimit.newActive() -- live instances per key, capped by the key's profile
local combo = AudioMix.newCombo()
local rng = Random.new()
local duck = AudioMix.newDuck(Sounds.mix.duckAttack, Sounds.mix.duckRelease)
local sfxGroup: SoundGroup
local musicGroup: SoundGroup
local sfxOn = true
local ready = false

type LoopState = { sound: Sound, fade: AudioMix.Fade, vol: AudioMix.Fade, trim: number, stopping: boolean, dead: boolean }
local loops: { [LoopState]: boolean } = {}

local NO_LOOP: Loop = {
	stop = function() end,
	setVolume = function() end,
	isPlaying = function()
		return false
	end,
}

local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then
		return g
	end
	local new = Instance.new("SoundGroup")
	new.Name = name
	new.Parent = SoundService
	return new
end

local function stepLoops(now: number)
	for l in loops do
		if l.dead then
			loops[l] = nil
		else
			l.sound.Volume = AudioMix.fadeLevel(l.vol, now) * l.trim * AudioMix.fadeLevel(l.fade, now)
			if l.stopping and AudioMix.fadeDone(l.fade, now) then
				l.dead = true
				loops[l] = nil
				l.sound:Destroy()
			end
		end
	end
end

local function ensure()
	if ready then
		return
	end
	ready = true
	sfxGroup = group("SplatSfx")
	musicGroup = group("SplatMusic")
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		AudioMix.duckStep(duck, now, dt)
		stepLoops(now)
	end)
	-- Cinematics duck the music for their whole length; the release is smoothed by the duck itself.
	local ok, Deps = pcall(require, script.Parent.Deps)
	if ok then
		local events = (Deps :: any).Events.client
		events:on((Deps :: any).Events.Names.CinematicStarted, function()
			if sfxOn then
				AudioMix.duckHold(duck, "cinematic", math.huge, Sounds.mix.duckDepth)
			end
		end)
		events:on((Deps :: any).Events.Names.CinematicEnded, function()
			-- a short tail so the last cue's decay is not met by music jumping back in
			AudioMix.duckHold(duck, "cinematic", os.clock() + 0.4, Sounds.mix.duckDepth)
		end)
	end
end

-- Other roles can parent their own Sounds to these groups to obey the same toggles.
function Audio.applySettings(settings: { sfx: boolean?, music: boolean? })
	ensure()
	sfxOn = settings.sfx ~= false
	sfxGroup.Volume = if sfxOn then 1 else 0
	musicGroup.Volume = if settings.music == false then 0 else 1
	-- loops keep their place but stop streaming while sound effects are off
	for l in loops do
		if sfxOn then
			if not l.sound.Playing then
				l.sound:Resume()
			end
		else
			l.sound:Pause()
		end
	end
	if not sfxOn then
		duck.holds = {}
	end
end

-- The music group, for the Music module (obeys the music setting).
function Audio.musicGroup(): SoundGroup
	ensure()
	return musicGroup
end

-- Multiplier for the music volume: 1 normally, about 0.6 while ducked.
function Audio.musicDuck(): number
	return duck.level
end

-- Holds the music down for `seconds` (depth defaults to Sounds.mix.duckDepth); it eases back afterwards.
function Audio.duckMusic(seconds: number, depth: number?)
	ensure()
	if sfxOn then
		AudioMix.duckHold(duck, "manual", os.clock() + seconds, depth or Sounds.mix.duckDepth)
	end
end

-- Ends a run of a combo-climbing key (a counter that finished) so the next play starts low again.
function Audio.comboReset(key: string)
	AudioMix.comboReset(combo, key)
end

-- minGap: optional minimum seconds between plays of this key (the pen income tick uses 2).
function Audio.play(key: string, volume: number?, minGap: number?): Sound?
	local id = (Sounds.ids :: any)[key]
	if type(id) ~= "string" or id == "" then
		local fb = (Sounds.fallback :: any)[key]
		if type(fb) == "string" and fb ~= key then
			return Audio.play(fb, volume, minGap)
		end
		return nil
	end
	ensure()
	if not sfxOn then
		return nil
	end
	local now = os.clock()
	local profile: any = (Sounds.profiles :: any)[key] -- AudioMix.Profile plus trim, maxActive, duck
	if not SoundLimit.allow(limiter, key, now, minGap) then
		return nil
	end
	local maxActive = if profile and profile.maxActive then profile.maxActive else 8
	if not SoundLimit.acquire(active, key, now, maxActive) then
		return nil
	end
	local step = 0
	if profile and profile.comboStep then
		step = AudioMix.comboStep(combo, key, now, profile.comboWindow or 0.5)
	end
	local speed, volMul = AudioMix.resolve(profile, rng:NextNumber(), rng:NextNumber(), step)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 1) * volMul * (if profile and profile.trim then profile.trim else 1)
	s.PlaybackSpeed = speed
	s.SoundGroup = sfxGroup
	s.Parent = SoundService
	local released = false
	local function release()
		if not released then
			released = true
			SoundLimit.release(active, key)
		end
	end
	s.Ended:Once(function()
		release()
		s:Destroy()
	end)
	s.Destroying:Once(release)
	if profile and profile.duck then
		AudioMix.duckHold(duck, "key:" .. key, now + profile.duck, Sounds.mix.duckDepth)
	end
	s:Play()
	return s
end

-- A looping bed (rain, the flock sparkle). Fades in over `fadeIn` seconds (default Sounds.mix.loopFadeIn) and
-- is silent and paused while sound effects are off. Always returns a handle; with no asset it does nothing.
--   handle.stop(fadeTime?)            fades out (default Sounds.mix.loopFadeOut), then removes the Sound
--   handle.setVolume(volume, fade?)   moves to a new volume, easing over `fade` seconds (default 0.5)
--   handle.isPlaying()                false once stopped
function Audio.loop(key: string, volume: number?, fadeIn: number?): Loop
	local id = (Sounds.ids :: any)[key]
	if type(id) ~= "string" or id == "" then
		return NO_LOOP
	end
	ensure()
	local profile: any = (Sounds.profiles :: any)[key]
	local now = os.clock()
	local s = Instance.new("Sound")
	s.Name = "Loop_" .. key
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = sfxGroup
	s.Parent = SoundService
	local state: LoopState = {
		sound = s,
		fade = AudioMix.newFade(0),
		vol = AudioMix.newFade(math.max(volume or 1, 0)),
		trim = if profile and profile.trim then profile.trim else 1,
		stopping = false,
		dead = false,
	}
	AudioMix.fadeTo(state.fade, 1, fadeIn or Sounds.mix.loopFadeIn, now)
	loops[state] = true
	if sfxOn then
		s:Play()
	end
	local handle: Loop = {
		stop = function(fadeTime: number?)
			if state.stopping or state.dead then
				return
			end
			state.stopping = true
			AudioMix.fadeTo(state.fade, 0, fadeTime or Sounds.mix.loopFadeOut, os.clock())
		end,
		setVolume = function(v: number, fadeTime: number?)
			if state.dead then
				return
			end
			AudioMix.fadeTo(state.vol, math.max(v, 0), fadeTime or 0.5, os.clock())
		end,
		isPlaying = function()
			return not state.stopping and not state.dead
		end,
	}
	return handle
end

return Audio
