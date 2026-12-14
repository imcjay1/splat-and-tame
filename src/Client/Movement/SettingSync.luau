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

return SettingSync
