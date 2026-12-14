--!strict
-- Pure: saving the movement toggles (PlayerData v4 settings.alwaysSprint and settings.autoRun) through SetSetting.
-- No requires, no Roblox globals (tests/move_save.spec.luau). The client sends what the player sees: one changed key
-- at a time, at most every `interval` seconds, so flicking a tile cannot trip SetSetting's limit (2/s, burst 4) that
-- the other settings share. The last value always gets through on a later call.

local SettingSync = {}

export type State = { saved: { [string]: boolean }, lastAt: number }

-- `saved`: the values the server holds (from the join snapshot).
function SettingSync.new(saved: { [string]: boolean }): State
	return { saved = table.clone(saved), lastAt = -math.huge }
end

-- The key and value to send now, or nil. Keys are tried in sorted order so the result is deterministic.
function SettingSync.next(st: State, current: { [string]: boolean }, now: number, interval: number): (string?, boolean?)
	if now - st.lastAt < interval then
		return nil, nil
	end
	local keys = {}
	for k in current do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		local v = current[k] == true
		if st.saved[k] ~= v then
			st.saved[k] = v
			st.lastAt = now
			return k, v
		end
	end
	return nil, nil
end

-- The session flags a join restores from the saved settings. Auto-run is remembered only as "the player uses it"
-- (autoRunUsed: the tile is highlighted and the Settings row is on); running itself is never restored, so nobody
-- spawns running off a ledge or onto the tutorial bridge. It starts with a tap or R each session.
function SettingSync.restore(saved: any): { sprintToggle: boolean, autoRunUsed: boolean, autoRun: boolean }
	local s = if type(saved) == "table" then saved else {}
	return { sprintToggle = s.alwaysSprint == true, autoRunUsed = s.autoRun == true, autoRun = false }
end

-- The saved settings for the session flags (settings.autoRun is the "uses auto-run" flag, not the running state).
function SettingSync.saveable(flags: { [string]: boolean }): { [string]: boolean }
	return { alwaysSprint = flags.sprintToggle == true, autoRun = flags.autoRunUsed == true }
end

return SettingSync
