--!strict
-- Entry script for the pass-9 audio layer (one entry script per role folder): the moment sounds and the world beds.
-- UI.client applies Settings to SoundService (through UI.Audio) on join and on every change; music stays in UI.Music.
local Moments = require(script.Parent.Moments)
local WorldAudio = require(script.Parent.WorldAudio)

Moments.start()
WorldAudio.start()
