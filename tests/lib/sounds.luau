--!strict
-- The UI.Sounds view (ids, fallback, profiles, volumes, mix, cues) as the game builds it: Config.Sounds reshaped by
-- Client/Audio/SoundTable (pass 9). UI/Sounds.luau itself needs Roblox to find the config, so tests use this.
local SoundTable = require("../../src/Client/Audio/SoundTable")
local cfg = require("../../src/Shared/Config/Sounds")
return SoundTable.build(cfg)
