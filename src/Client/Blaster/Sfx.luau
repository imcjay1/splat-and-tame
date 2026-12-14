--!strict
-- Plays blaster and creature sounds. Ids come from UI.Sounds.ids (an empty or missing id is skipped),
-- sounds go through the shared SoundService group "SplatSfx" so the sfx setting applies, each key is limited
-- to 8 plays a second and to its profile's concurrent instances, with pitch and volume variation from the profile.

local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local SfxLogic = require(script.Parent.SfxLogic)

local Sfx = {}

local PER_SECOND = 8
local limiter = SfxLogic.newLimiter()
local rng = Random.new()
local sounds: any = nil
local sfxGroup: SoundGroup? = nil
local mix: any = nil -- UI.AudioMix, pure variation maths
local soundLimit: any = nil -- UI.SoundLimit, concurrent-instance cap
local audio: any = nil -- UI.Audio, the one looping implementation
local active: any = nil
local combo: any = nil

-- The UI modules own the sound data and rules; they are found by path (Blaster never edits them) and a missing
-- one just means plain playback.
local function uiModule(name: string): any
	local ui = script.Parent.Parent:FindFirstChild("UI")
	local mod = ui and ui:FindFirstChild(name)
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			return m
		end
	end
	return nil
end

local function idFor(key: string): string?
	if not sounds then
		sounds = uiModule("Sounds")
		mix = uiModule("AudioMix")
		soundLimit = uiModule("SoundLimit")
		if mix then
			combo = mix.newCombo()
		end
		if soundLimit then
			active = soundLimit.newActive()
		end
	end
	local ids = sounds and sounds.ids
	local id = ids and ids[key]
	if type(id) == "string" and id ~= "" then
		return id
	end
	return nil
end

local function group(): SoundGroup
	if sfxGroup and sfxGroup.Parent then
		return sfxGroup
	end
	local g = SoundService:FindFirstChild("SplatSfx")
	if not g or not g:IsA("SoundGroup") then
		g = Instance.new("SoundGroup")
		g.Name = "SplatSfx"
		g.Parent = SoundService
	end
	sfxGroup = g :: SoundGroup
	return sfxGroup :: SoundGroup
end

-- position nil = plain (not positional). pitchVariation is the fallback jitter for keys with no profile in
-- UI.Sounds.profiles; a profile (jitter, combo climb, trim, instance cap) takes over when there is one.
-- pitchMul (pass 4) multiplies the final pitch, so one asset can voice two distinct cues (hit vs crit).
function Sfx.play(key: string, position: Vector3?, volume: number?, pitchVariation: number?, pitchMul: number?)
	local id = idFor(key)
	local now = os.clock()
	if not id or not SfxLogic.allow(limiter, key, now, PER_SECOND) then
		return
	end
	local profile = sounds and sounds.profiles and sounds.profiles[key]
	if profile and active and not soundLimit.acquire(active, key, now, profile.maxActive or PER_SECOND) then
		return
	end
	local speed, volMul = 1, 1
	if profile and mix then
		local step = 0
		if profile.comboStep then
			step = mix.comboStep(combo, key, now, profile.comboWindow or 0.5)
		end
		speed, volMul = mix.resolve(profile, rng:NextNumber(), rng:NextNumber(), step)
	elseif pitchVariation and pitchVariation > 0 then
		speed = SfxLogic.pitch(rng:NextNumber(), pitchVariation) -- speed change is the pitch change
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 0.7) * volMul * (if profile and profile.trim then profile.trim else 1)
	s.SoundGroup = group()
	s.PlaybackSpeed = speed * (if pitchMul and pitchMul > 0 then pitchMul else 1)
	if profile and active then
		local released = false
		local function release()
			if not released then
				released = true
				soundLimit.release(active, key)
			end
		end
		s.Ended:Once(release)
		s.Destroying:Once(release)
	end
	if position then
		local anchor = Instance.new("Part")
		anchor.Name = "SfxEmitter"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one * 0.2
		anchor.Position = position
		anchor.Parent = Workspace
		s.RollOffMaxDistance = 140
		s.RollOffMinDistance = 12
		s.Parent = anchor
		s:Play()
		Debris:AddItem(anchor, 4)
	else
		s.Parent = SoundService
		s:Play()
		Debris:AddItem(s, 4)
	end
end

-- Looping bed (rain, flock sparkle) with fades; the same handle as UI.Audio.loop: stop(fadeTime?),
-- setVolume(volume, fadeTime?), isPlaying(). Never nil; a missing asset gives a handle that does nothing.
function Sfx.loop(key: string, volume: number?, fadeIn: number?): any
	audio = audio or uiModule("Audio")
	if audio then
		return audio.loop(key, volume, fadeIn)
	end
	return { stop = function() end, setVolume = function() end, isPlaying = function() return false end }
end

-- A Config.Combat.sounds (or .feelSounds) cue: { key, volume, pitch, fallback? }. Pass 9: until the audio agent
-- gives `key` an asset in UI.Sounds.ids, the cue plays `fallback`. pitchMul scales the cue's pitch (combo climb).
function Sfx.cue(cue: any, position: Vector3?, pitchMul: number?)
	if type(cue) == "table" and type(cue.key) == "string" then
		local key = cue.key
		if type(cue.fallback) == "string" and not idFor(key) then
			key = cue.fallback
		end
		Sfx.play(key, position, cue.volume, 0.05, (cue.pitch or 1) * (pitchMul or 1))
	end
end

return Sfx
