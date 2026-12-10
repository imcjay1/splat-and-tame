--!strict
local Copy = require(script.Parent.Parent.Copy)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

local ROWS = {
	{ key = "lowEffects", label = Copy.panels.settingsLowEffects },
	{ key = "music", label = Copy.panels.settingsMusic },
	{ key = "sfx", label = Copy.panels.settingsSfx },
	{ key = "skipCinematics", label = Copy.panels.settingsSkip },
}

return {
	title = Copy.panels.settingsTitle,
	watch = { "settings" },
	render = function(content: Instance, api: any, _args: any)
		local settings = api.state().settings or {}
		for i, def in ROWS do
			local on = settings[def.key] == true
			local card = Kit.card(content, math.max(64, api.minTouch + 8), nil, i)
			local label = Kit.label(card, def.label, 22, C.white)
			label.Size = UDim2.new(0.6, 0, 1, 0)
			label.Position = UDim2.fromOffset(14, 0)
			local b = Kit.action(card, api, if on then Copy.panels.settingsOn else Copy.panels.settingsOff, true, function()
				local nextValue = not on
				api.net.send("SetSetting", def.key, nextValue)
				api.clientState.setLocal("settings." .. def.key, nextValue)
				api.audio.applySettings(api.state().settings)
			end, if on then C.good else 0x7A7FA8)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -10, 0.5, 0)
			b.Size = UDim2.fromOffset(110, api.minTouch)
		end
	end,
}
