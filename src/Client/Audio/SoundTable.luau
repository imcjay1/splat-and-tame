--!strict
-- Pure: builds the pre-pass-9 view of the sound data (UI/Sounds: ids, fallback, profiles, volumes, mix, cues,
-- groups) from Config.Sounds, so every older caller and test keeps its shape while Config.Sounds stays the one
-- source. No requires: UI/Sounds passes the config in (Roblox), tests do the same (Lune).

local SoundTable = {}

function SoundTable.build(cfg: any): any
	local ids: { [string]: string } = {}
	local fallback: { [string]: string } = {}
	local profiles: { [string]: any } = {}
	for key, e in cfg.keys do
		ids[key] = e.id
		if e.fallback then
			fallback[key] = e.fallback
		end
		-- the AudioMix.Profile names, plus trim, maxActive and duck as UI/Audio read them
		local p = {
			pitch = e.pitch, pitchJitter = e.pitchVar, volumeJitter = e.volVar,
			comboStep = e.comboStep, comboMax = e.comboMax, comboWindow = e.comboWindow,
			trim = e.trim, maxActive = e.maxActive, duck = e.duck,
		}
		if next(p) ~= nil then
			profiles[key] = p
		end
	end
	return {
		ids = ids,
		fallback = fallback,
		profiles = profiles,
		volumes = cfg.volumes,
		mix = cfg.mix,
		cues = cfg.cues,
		groups = { music = "music", sfx = "sfx" },
	}
end

return SoundTable
