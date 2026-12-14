--!strict
-- Pass 9 audio: the four volume levels are saved in settings (default full). Additive, so no version bump (pass 9
-- rule): every older save gains them on load with nothing else touched, junk is cleaned on load, SetVolume saves
-- quarters only, and the client sees them.
local t = require("./lib/t")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes")
local Events = require("../src/Shared/Contracts/Events")
local Analytics = require("../src/Shared/Contracts/Analytics")
local Env = require("./lib/econ_env")
local cfg = require("../src/Shared/Config/Sounds") :: any

local NOW = 1765700000

local function v4Save(): any
	local d = PlayerData.default(NOW - 86400) :: any
	d.version = 4
	d.coins = 987.5
	d.rebirths = 1
	d.settings = { lowEffects = true, music = false, sfx = true, skipCinematics = false, reducedMotion = true, alwaysSprint = true, autoRun = false }
	return d
end

t.test("defaults at full, no version bump, and the keys match Config.Sounds", function()
	t.eq(PlayerData.VERSION, 4, "additive fields need no bump (pass 9 rule)")
	local d = PlayerData.default(NOW) :: any
	for _, k in PlayerData.VOLUME_KEYS do
		t.eq(d.settings[k], 1, k)
	end
	for _, g in cfg.groups do
		t.ok(table.find(PlayerData.VOLUME_KEYS, cfg.volumeSetting[g]) ~= nil, g .. " has a saved level")
	end
end)

t.test("a save without the levels gains them at full and keeps everything else", function()
	local before = v4Save()
	local m = PlayerData.migrate(v4Save(), NOW) :: any
	t.eq(m.version, PlayerData.VERSION)
	t.eq(m.coins, 987.5); t.eq(m.rebirths, 1)
	for k, v in before.settings do
		t.eq(m.settings[k], v, "settings." .. k .. " kept")
	end
	for _, k in PlayerData.VOLUME_KEYS do
		t.eq(m.settings[k], 1, k)
	end
	local v1 = PlayerData.migrate({ version = 1, coins = 5 }, NOW) :: any
	t.eq(v1.version, PlayerData.VERSION); t.eq(v1.settings.volMusic, 1)
end)

t.test("saved levels round-trip; junk is cleaned on load", function()
	local d = PlayerData.migrate(v4Save(), NOW) :: any
	d.settings.volMusic = 0.25
	d.settings.volSfx = 0
	d.settings.volUi = "loud"
	d.settings.volAmbient = 0.6
	local m = PlayerData.migrate(d, NOW + 60) :: any
	t.eq(m.settings.volMusic, 0.25); t.eq(m.settings.volSfx, 0)
	t.eq(m.settings.volUi, 1, "a string is reset to full")
	t.eq(m.settings.volAmbient, 0.5, "snapped to a quarter")
	t.eq(PlayerData.cleanVolume(-3), 0); t.eq(PlayerData.cleanVolume(9), 1); t.eq(PlayerData.cleanVolume(0 / 0), 1)
	local cs = PlayerData.toClientState(m, 0, 10, {}) :: any
	t.eq(cs.settings.volMusic, 0.25, "the client sees the levels")
end)

t.test("SetVolume: four keys, numbers only, snapped; the remote is declared", function()
	local E = Env.E
	local s = Env.newSession()
	E.setVolume(s, "volMusic", 0.5)
	t.eq(s.data.settings.volMusic, 0.5)
	E.setVolume(s, "volSfx", 0.33)
	t.eq(s.data.settings.volSfx, 0.25)
	E.setVolume(s, "volUi", "x" :: any)
	t.eq(s.data.settings.volUi, 1, "a non-number is ignored")
	E.setVolume(s, "coins", 0)
	t.eq((s.data :: any).settings.coins, nil, "only volume keys")
	E.setVolume(s, "music", 0)
	t.eq(s.data.settings.music, true, "SetVolume never touches the switches")
	local r = Remotes.SetVolume :: any
	t.eq(r.dir, "C2S"); t.eq(r.args[1].type, "string"); t.eq(r.args[2].type, "number")
	for _, k in PlayerData.VOLUME_KEYS do
		t.ok(string.find(r.notes, k, 1, true) ~= nil, k .. " in the notes")
	end
	t.eq((Events.Names :: any).PlaySound, "PlaySound")
end)

t.test("analytics: a volume step is a client-reported event the server accepts", function()
	local v, f = Analytics.parseClientValue("VolumeChanged", string.format("%.2f|%s", 0.75, "Ambient"))
	t.eq(v, 0.75)
	t.eq(f and f[1], "Ambient")
	t.eq((Analytics.parseClientValue("VolumeChanged", "x|Music")), nil)
end)

return t.finish()
