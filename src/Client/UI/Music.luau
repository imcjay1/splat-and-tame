--!strict
-- Island music: plays the track of the island the player stands on, crossfading over 2 s when it changes.
-- Tracks are long library tracks, so each loops with its seam faded out and in (MusicCurve). Sounds live in the
-- music SoundGroup, so the Settings music toggle silences them; Audio.musicDuck lowers them under cinematics. Pure rules: IslandPick, MusicCurve. Roblox runtime.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local Deps = require(script.Parent.Deps)
local IslandPick = require(script.Parent.IslandPick)
local MusicCurve = require(script.Parent.MusicCurve)
local Sounds = require(script.Parent.Sounds)

local Music = {}

type Track = { sound: Sound, gain: number } -- gain: crossfade share, 0..1

local tracks: { [string]: Track } = {}
local current: string? = nil
local fadeFrom: string? = nil
local fadeElapsed = 0
local grounds: { IslandPick.Ground } = {}
local groundsAt = -math.huge
local started = false

local function track(key: string): Track?
	local t = tracks[key]
	if t then
		return t
	end
	local id = (Sounds.ids :: any)[key]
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

local function groundOf(model: Instance?, id: string)
	local part = if model then model:FindFirstChild("Ground", true) else nil
	if part and part:IsA("BasePart") then
		local p, sz = part.Position, part.Size
		table.insert(grounds, { id = id, x = p.X, z = p.Z, hx = sz.X / 2, hz = sz.Z / 2, topY = p.Y + sz.Y / 2 })
	end
end

-- Island Grounds are found in the world (Workspace.Islands.<id>, plus the player's plot as Home); refreshed every
-- few seconds because streaming can bring parts in late.
local function refreshGrounds(now: number)
	if now - groundsAt < 3 then
		return
	end
	groundsAt = now
	grounds = {}
	local islands = workspace:FindFirstChild(Deps.World.Folders.Islands)
	if islands then
		for _, m in islands:GetChildren() do
			groundOf(m, m.Name)
		end
	end
	local lp = Players.LocalPlayer
	local idx = if lp then lp:GetAttribute(Deps.World.PlayerAttributes.PlotIndex) else nil
	local plots = workspace:FindFirstChild(Deps.World.Folders.Plots)
	if plots and idx ~= nil then
		groundOf(plots:FindFirstChild("Plot" .. tostring(idx)), "Home")
	end
end

local function switchTo(key: string)
	if key == current then
		return
	end
	local incoming = track(key)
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
	local lp = Players.LocalPlayer
	local root = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		refreshGrounds(os.clock())
		local p = root.Position
		local island = IslandPick.pick(p.X, p.Y, p.Z, grounds)
		if island then
			switchTo(IslandPick.trackKey(island))
		end
	end
	if not current then
		switchTo(IslandPick.trackKey("Home")) -- spawn on the home plot before any ground is known
	end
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
