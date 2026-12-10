--!strict
-- Plays blaster and creature sounds. Ids come from UI.Sounds.ids (an empty or missing id is skipped),
-- sounds go through the shared SoundService group "SplatSfx" so the sfx setting applies, and each key
-- is limited to 8 plays a second.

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

-- position nil = plain (not positional). pitchVariation 0 = none.
function Sfx.play(key: string, position: Vector3?, volume: number?, pitchVariation: number?)
	local id = idFor(key)
	if not id or not SfxLogic.allow(limiter, key, os.clock(), PER_SECOND) then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.7
	s.SoundGroup = group()
	if pitchVariation and pitchVariation > 0 then
		s.PlaybackSpeed = SfxLogic.pitch(rng:NextNumber(), pitchVariation) -- speed change is the pitch change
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

return Sfx
