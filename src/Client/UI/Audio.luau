--!strict
-- UI and cinematic sounds. Since pass 9 this is a thin wrapper over Client/Audio/SoundService (one pool, one set of
-- limits, four groups: Music, SFX, UI, Ambient); the API below is unchanged for every existing caller. Keys and
-- their mix live in Shared/Config/Sounds.luau.
--
--   Audio.play(key, volume?, minGap?)  one-shot, with the key's variation, combo climb, trim, cooldown and cap
--   Audio.loop(key, volume?, fadeIn?)  looping bed with fades; returns a handle (never nil)
--   Audio.duckMusic(seconds, depth?)   push the music down, then restore it smoothly
--   Audio.musicDuck()                  current music multiplier (Music reads it every frame)

local SoundService = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("SoundService"))

local Audio = {}

export type Loop = SoundService.Loop

-- Settings: the music and sfx switches plus the pass 9 volume levels (SoundService.applySettings).
function Audio.applySettings(settings: { [string]: any })
	SoundService.applySettings(settings)
end

-- The music group, for the Music module (obeys the music setting and volume).
function Audio.musicGroup(): SoundGroup
	return SoundService.group("Music")
end

-- Multiplier for the music volume: 1 normally, about 0.6 while ducked.
function Audio.musicDuck(): number
	return SoundService.duckLevel()
end

-- Holds the music down for `seconds` (depth defaults to Config.Sounds.mix.duckDepth); it eases back afterwards.
function Audio.duckMusic(seconds: number, depth: number?)
	SoundService.duck(seconds, depth)
end

-- Ends a run of a combo-climbing key (a counter that finished) so the next play starts low again.
function Audio.comboReset(key: string)
	SoundService.comboReset(key)
end

-- minGap: optional minimum seconds between plays of this key (the pen income tick uses 2). A nil volume plays at
-- 1 times the key's trim, as before pass 9.
function Audio.play(key: string, volume: number?, minGap: number?): Sound?
	return SoundService.play(key, { volume = volume or 1, minGap = minGap })
end

-- A looping bed (rain, the flock sparkle): see SoundService.loop.
function Audio.loop(key: string, volume: number?, fadeIn: number?): Loop
	return SoundService.loop(key, volume, fadeIn)
end

return Audio
