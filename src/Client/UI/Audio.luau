--!strict
-- Plays UI and cinematic sounds from Sounds.ids. Empty ids are skipped silently, so the game runs
-- without audio until the art lead delivers it. Respects settings.sfx and settings.music.

local SoundService = game:GetService("SoundService")

local SoundLimit = require(script.Parent.SoundLimit)
local Sounds = require(script.Parent.Sounds)

local Audio = {}

local limiter = SoundLimit.new() -- no key plays more than 8 times a second
local sfxGroup: SoundGroup
local musicGroup: SoundGroup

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

local function ensure()
	if not sfxGroup then
		sfxGroup = group("SplatSfx")
		musicGroup = group("SplatMusic")
	end
end

-- Other roles can parent their own Sounds to these groups to obey the same toggles.
function Audio.applySettings(settings: { sfx: boolean?, music: boolean? })
	ensure()
	sfxGroup.Volume = if settings.sfx == false then 0 else 1
	musicGroup.Volume = if settings.music == false then 0 else 1
end

-- The music group, for the Music module (obeys the music setting).
function Audio.musicGroup(): SoundGroup
	ensure()
	return musicGroup
end

-- minGap: optional minimum seconds between plays of this key (the pen income tick uses 2).
function Audio.play(key: string, volume: number?, minGap: number?): Sound?
	local id = (Sounds.ids :: any)[key]
	if type(id) ~= "string" or id == "" then
		return nil
	end
	if not SoundLimit.allow(limiter, key, os.clock(), minGap) then
		return nil
	end
	ensure()
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 1
	s.SoundGroup = sfxGroup
	s.Parent = SoundService
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	return s
end

return Audio
