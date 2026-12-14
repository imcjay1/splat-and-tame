--!strict
-- PlayerData v4 (14 Dec movement): settings.alwaysSprint and settings.autoRun are saved, migrate keeps every old save,
-- SetSetting accepts the two keys (booleans only), the client sees them, and SettingSync paces the saves. settings.autoRun
-- means "the player uses auto-run" (a highlighted tile); a join never starts a run (coordinator, 14 Dec).
local t = require("./lib/t")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes")
local SettingSync = require("../src/Client/Movement/SettingSync")
local Env = require("./lib/econ_env")

local NOW = 1765700000

-- A realistic v3 save: everything a pass 4 player has, with non-default settings.
local function v3Save(): any
	local d = PlayerData.default(NOW - 86400) :: any
	d.version = 3
	d.coins = 4321.5
	d.rebirths = 2
	d.highestStage = 9
	d.stages.Meadow_09 = true
	d.level = 7
	d.xp = 12.5
	d.settings = { lowEffects = true, music = false, sfx = true, skipCinematics = true, reducedMotion = false }
	d.tree.ranks.HeavyPaint = 2
	table.insert(d.pen, { uid = "c_1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 1, islandId = "Meadow", stageOrder = 1, petXp = 30, petLevel = 3, star = 1 })
	return d
end

t.test("v4: version bumped, defaults off for new players", function()
	t.ok(PlayerData.VERSION >= 4) -- pass 9 audio made it v5 (volume levels); the movement toggles are unchanged
	local d = PlayerData.default(NOW)
	t.eq(d.version, PlayerData.VERSION)
	t.eq(d.settings.alwaysSprint, false)
	t.eq(d.settings.autoRun, false)
end)

t.test("v3 -> v4 keeps the old save and adds the two toggles, off", function()
	local before = v3Save()
	local m = PlayerData.migrate(v3Save(), NOW) :: any
	t.eq(m.version, PlayerData.VERSION)
	t.eq(m.coins, before.coins); t.eq(m.rebirths, 2); t.eq(m.highestStage, 9); t.ok(m.stages.Meadow_09)
	t.eq(m.level, 7); t.eq(m.xp, 12.5); t.eq(m.tree.ranks.HeavyPaint, 2)
	t.eq(#m.pen, 1); t.eq(m.pen[1].petLevel, 3); t.eq(m.pen[1].star, 1)
	for k, v in before.settings do
		t.eq(m.settings[k], v, "settings." .. k .. " kept")
	end
	t.eq(m.settings.alwaysSprint, false)
	t.eq(m.settings.autoRun, false)
end)

t.test("v4 saves round-trip; junk toggle values are reset; older chains reach v4", function()
	local once = PlayerData.migrate(v3Save(), NOW) :: any
	once.settings.alwaysSprint = true
	once.settings.autoRun = true
	local twice = PlayerData.migrate(once, NOW + 60) :: any
	t.eq(twice.version, PlayerData.VERSION)
	t.eq(twice.settings.alwaysSprint, true)
	t.eq(twice.settings.autoRun, true)
	local junk = v3Save()
	junk.settings.alwaysSprint = "yes"
	t.eq((PlayerData.migrate(junk, NOW) :: any).settings.alwaysSprint, false)
	local noSettings = v3Save()
	noSettings.settings = nil
	local m = PlayerData.migrate(noSettings, NOW) :: any
	t.eq(m.settings.autoRun, false); t.eq(m.settings.music, true)
	local v1 = PlayerData.migrate({ version = 1, coins = 5 }, NOW) :: any
	t.eq(v1.version, PlayerData.VERSION); t.eq(v1.coins, 5); t.eq(v1.settings.alwaysSprint, false)
	t.ok(not pcall(PlayerData.migrate, { version = PlayerData.VERSION + 1 }, NOW), "a newer save still errors")
end)

t.test("the client sees both toggles (toClientState)", function()
	local d = PlayerData.migrate(v3Save(), NOW) :: any
	d.settings.alwaysSprint = true
	local cs = PlayerData.toClientState(d, 0, 10, {}) :: any
	t.eq(cs.settings.alwaysSprint, true)
	t.eq(cs.settings.autoRun, false)
end)

t.test("SetSetting: the server saves alwaysSprint and autoRun as booleans only", function()
	local E = Env.E
	local s = Env.newSession()
	E.setSetting(s, "alwaysSprint", true)
	E.setSetting(s, "autoRun", true)
	t.eq(s.data.settings.alwaysSprint, true)
	t.eq(s.data.settings.autoRun, true)
	E.setSetting(s, "autoRun", "no" :: any)
	t.eq(s.data.settings.autoRun, true, "a non-boolean is ignored")
	E.setSetting(s, "autoRun", false)
	t.eq(s.data.settings.autoRun, false)
	E.setSetting(s, "sprintToggle", true) -- the client's internal flag name is not a save key
	t.eq((s.data.settings :: any).sprintToggle, nil)
	local r = Remotes.SetSetting :: any
	t.eq(r.args[2].type, "boolean")
	t.ok(string.find(r.notes, "alwaysSprint", 1, true) and string.find(r.notes, "autoRun", 1, true), "remote notes list the keys")
end)

t.test("SettingSync: sends only changes, one key per interval, and the last value gets through", function()
	local st = SettingSync.new({ alwaysSprint = false, autoRun = true })
	t.eq(SettingSync.next(st, { alwaysSprint = false, autoRun = true }, 0, 0.6), nil, "restored values are not re-sent")
	local k, v = SettingSync.next(st, { alwaysSprint = true, autoRun = false }, 1, 0.6)
	t.eq(k, "alwaysSprint"); t.eq(v, true)
	t.eq(SettingSync.next(st, { alwaysSprint = true, autoRun = false }, 1.3, 0.6), nil, "too soon")
	k, v = SettingSync.next(st, { alwaysSprint = true, autoRun = false }, 1.7, 0.6)
	t.eq(k, "autoRun"); t.eq(v, false)
	-- flicking a tile every frame for 10 s stays inside SetSetting's limit
	local sent, on = 0, false
	for i = 1, 600 do
		on = not on
		if SettingSync.next(st, { alwaysSprint = on, autoRun = false }, 10 + i / 60, 0.6) then
			sent += 1
		end
	end
	t.ok(sent <= 10 * (Remotes.SetSetting.limit :: any).perSecond, "sent " .. sent)
	k = SettingSync.next(st, { alwaysSprint = true, autoRun = false }, 100, 0.6)
	t.ok(k == "alwaysSprint" or st.saved.alwaysSprint == true, "the final value is saved")
end)

t.test("join restore: Always sprint comes back, a saved auto-run only highlights and never runs", function()
	local f = SettingSync.restore({ alwaysSprint = true, autoRun = true, music = false })
	t.eq(f.sprintToggle, true)
	t.eq(f.autoRunUsed, true, "the tile stays highlighted")
	t.eq(f.autoRun, false, "a join never starts a run")
	local none = SettingSync.restore(nil)
	t.eq(none.sprintToggle, false); t.eq(none.autoRunUsed, false); t.eq(none.autoRun, false)
	local junk = SettingSync.restore({ alwaysSprint = "yes", autoRun = 1 })
	t.eq(junk.sprintToggle, false); t.eq(junk.autoRunUsed, false)
	-- what gets saved: the use flag, never the running state
	local saved = SettingSync.saveable({ sprintToggle = false, autoRunUsed = true, autoRun = false })
	t.eq(saved.autoRun, true)
	t.eq(SettingSync.saveable({ sprintToggle = true, autoRunUsed = false, autoRun = true }).autoRun, false, "running alone is not saved")
	t.eq(saved.alwaysSprint, false)
	-- a round trip keeps the use flag and still restores no run
	local back = SettingSync.restore(saved)
	t.eq(back.autoRunUsed, true); t.eq(back.autoRun, false)
end)

return t.finish()
