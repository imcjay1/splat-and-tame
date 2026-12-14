--!strict
-- The older view of the sound data (ids, fallback, profiles, volumes, mix, cues), kept so Audio, Cinematics, Music,
-- Hud and the Blaster Sfx read it unchanged. Since pass 9 the data lives in Shared/Config/Sounds.luau (one table,
-- with groups, cooldowns and the new moments); Client/Audio/SoundTable reshapes it here. Edit Config.Sounds, not this.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundTable = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("SoundTable"))
local cfg = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Sounds"))

return SoundTable.build(cfg)
