--!strict
-- Plays blaster and creature sounds. Pass 9: a thin wrapper over Client/Audio/SoundService (ids, groups, variation,
-- cooldowns and caps from Shared/Config/Sounds). Without that module it falls back to plain playback in "SplatSfx".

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
local svcModule: any = nil
local svcTried = false

-- Client/Audio/SoundService (pass 9) plays everything; found by path so Blaster never edits it. The plain
-- playback below is only a safety net for a place without it.
local function soundService(): any
	if not svcTried then
		svcTried = true
		local folder = script.Parent.Parent:FindFirstChild("Audio")
		local mod = folder and folder:FindFirstChild("SoundService")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok then
				svcModule = m
			end
		end
	end
	return svcModule
end

local function idFor(key: string): string?
	if not sounds then
		local ui = script.Parent.Parent:FindFirstChild("UI")
		local mod = ui and ui:FindFirstChild("Sounds")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok then
				sounds = m
			end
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

-- position nil = plain (not positional). pitchVariation is the fallback jitter for keys with no variation of their
-- own in Config.Sounds; the key's config (variation, combo climb, trim, cooldown, cap) takes over when it has one.
-- pitchMul (pass 4) multiplies the final pitch, so one asset can voice two distinct cues (hit vs crit).
-- Pass 9: plays through Client/Audio/SoundService (shared pool and limits, the SFX group and its volume).
function Sfx.play(key: string, position: Vector3?, volume: number?, pitchVariation: number?, pitchMul: number?)
	local svc = soundService()
	if svc then
		svc.play(key, { position = position, volume = volume or 0.7, pitchVar = pitchVariation, pitch = pitchMul })
		return
	end
	local id = idFor(key)
	local now = os.clock()
	if not id or not SfxLogic.allow(limiter, key, now, PER_SECOND) then
		return
	end
	local speed = if pitchVariation and pitchVariation > 0 then SfxLogic.pitch(rng:NextNumber(), pitchVariation) else 1
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.7
	s.SoundGroup = group()
	s.PlaybackSpeed = speed * (if pitchMul and pitchMul > 0 then pitchMul else 1)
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
	local svc = soundService()
	if svc then
		return svc.loop(key, volume, fadeIn)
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
