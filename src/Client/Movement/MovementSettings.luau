--!strict
-- Movement toggles shared by the touch tiles, the keys and the Settings panel (14 Dec). Saved as PlayerData v4
-- settings.alwaysSprint and settings.autoRun: MovementController restores them on join and sends changes through
-- SetSetting (SettingSync). Roblox runtime.
--
--   sprintToggle  the touch sprint button and the "Always sprint" setting row (one flag, so they always agree)
--   autoRun       the auto-run state, for the touch tile and the Settings row (the controller owns the state machine
--                 and follows a change made here)

local UserInputService = game:GetService("UserInputService")

local MovementCopy = require(script.Parent.MovementCopy)

local MovementSettings = {}

local flags: { [string]: boolean } = { sprintToggle = false, autoRun = false }
local listeners: { (string, boolean) -> () } = {}

function MovementSettings.get(key: string): boolean
	return flags[key] == true
end

function MovementSettings.set(key: string, on: boolean)
	if flags[key] == on then
		return
	end
	flags[key] = on
	for _, fn in listeners do
		pcall(fn, key, on)
	end
end

function MovementSettings.onChanged(fn: (string, boolean) -> ())
	table.insert(listeners, fn)
end

-- Rows the Settings panel draws after its own: key, the copy text and the Icons7 key.
function MovementSettings.rows(): { { key: string, label: string, icon: string } }
	return {
		{ key = "sprintToggle", label = MovementCopy.alwaysSprint, icon = "lightning" },
		{ key = "autoRun", label = if UserInputService.KeyboardEnabled then MovementCopy.autoRunSettingKey else MovementCopy.autoRunSetting, icon = "stat_speed" },
	}
end

return MovementSettings
