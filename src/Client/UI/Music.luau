--!strict
-- Island music: plays the track of the island the player is on, crossfading over 2 s when it changes. The island
-- comes from Ambient's AmbientZone (the CurrentStage attribute, Config.Islands bounds as fallback; the old
-- Ground-part search found only one collision box in the stage world, so music never switched). Track per
-- island: Ambient/AmbientAudio (hub track, meadow fallback).
-- Tracks are long library tracks, so each loops with its seam faded out and in (MusicCurve). Sounds live in the
-- music SoundGroup, so the Settings music toggle silences them; Audio.musicDuck lowers them under cinematics. Pure rules: AmbientAudio, MusicCurve. Roblox runtime.

local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local MusicCurve = require(script.Parent.MusicCurve)
local Sounds = require(script.Parent.Sounds)
local AmbientFolder = script.Parent.Parent:WaitForChild("Ambient")
local AmbientAudio = require(AmbientFolder:WaitForChild("AmbientAudio"))
local AmbientZone = require(AmbientFolder:WaitForChild("AmbientZone"))

local Music = {}

type Track = { sound: Sound, gain: number } -- gain: crossfade share, 0..1

local tracks: { [string]: Track } = {}
local current: string? = nil
local fadeFrom: string? = nil
local fadeElapsed = 0
local started = false

local function track(key: string, id: string?): Track?
	local t = tracks[key]
	if t then
		return t
	end
	if type(id) ~= "string" or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = key
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = Audio.musicGroup()
	s.Parent = Audio.musicGroup()
	s:Play()
	t = { sound = s, gain = 0 }
	tracks[key] = t :: Track
	return t
end

local function switchTo(islandId: string?)
	local key, id = AmbientAudio.trackFor(islandId, Sounds.ids :: any)
	if key == current then
		return
	end
	local incoming = track(key, id)
	if not incoming then
		return
	end
	-- a fade already in flight: the old outgoing track simply finishes silent
	if fadeFrom and fadeFrom ~= current and tracks[fadeFrom] then
		tracks[fadeFrom].gain = 0
	end
	fadeFrom, current, fadeElapsed = current, key, 0
end

local function step(dt: number)
	switchTo(AmbientZone.get().island) -- "Home" until the server places us, so the hub track starts at once
	fadeElapsed += dt
	local out, into = MusicCurve.crossfade(MusicCurve.progress(fadeElapsed))
	local duckLevel = Audio.musicDuck() -- eases down under cinematics and rare reveals, and back after
	for key, t in tracks do
		if key == current then
			t.gain = into
		elseif key == fadeFrom then
			t.gain = out
		else
			t.gain = 0
		end
		local sound = t.sound
		local loop = MusicCurve.loopGain(sound.TimePosition, sound.TimeLength)
		sound.Volume = Sounds.volumes.music * t.gain * loop * duckLevel
		if t.gain == 0 and sound.Playing and key ~= current then
			sound:Pause() -- silent tracks stop costing streaming bandwidth; resumed on the next switch
		elseif t.gain > 0 and not sound.Playing then
			sound:Resume()
		end
	end
end

function Music.start()
	if started then
		return
	end
	started = true
	RunService.Heartbeat:Connect(step)
end

return Music
