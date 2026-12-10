--!strict
-- Settings: one raised row per toggle. The whole row is the hit area. Reduce motion drives Motion and is saved through
-- SetSetting like the others.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Shim = require(script.Parent.UiShim)
local Motion = Shim.Motion
local Ui: any = Shim.Ui

local C = Theme.colours :: any

local ICONS = { lowEffects = "lightning", reducedMotion = "minus", music = "music", sfx = "sparkle", skipCinematics = "arrowRight" }
local LABELS: { [string]: string } = {
	settingsLowEffects = Copy.panels.settingsLowEffects, settingsMusic = Copy.panels.settingsMusic,
	settingsSfx = Copy.panels.settingsSfx, settingsSkip = Copy.panels.settingsSkip,
}

local function labelFor(copyKey: string): string
	return LABELS[copyKey] or Shim.copy(copyKey, "Reduce motion")
end

return {
	title = Copy.panels.settingsTitle,
	accent = "neutral",
	icon = "settings",
	watch = { "settings" },
	render = function(content: Instance, api: any, _args: any)
		local rows = PanelModels.settingsRows(api.state().settings)
		local h = PanelModels.settingsRowHeight(api.minTouch)
		local items: { GuiObject } = {}
		for i, def in rows do
			local card = Kit.card(content, h, nil, i)
			table.insert(items, Kit.holder(card))
			local ic = Ui.icon(ICONS[def.key] or "star", 28, C.muted, card)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 14, 0.5, 0)
			ic.ZIndex = 5
			local label = Kit.fit(card, labelFor(def.copy), Kit.type("bodyL"), C.white, Enum.TextXAlignment.Left, UDim2.new(1, -(PanelModels.TOGGLE.w + 14 + 60), 1, 0), UDim2.fromOffset(54, 0))
			label.ZIndex = 5
			local tog = Ui.toggle(card, { on = def.on, onChange = function() end })
			tog.frame.AnchorPoint = Vector2.new(1, 0.5)
			tog.frame.Position = UDim2.new(1, -14, 0.5, 0)
			tog.frame.ZIndex = 6
			local on = def.on
			-- the hit area is the whole row: an invisible button above the toggle takes the tap
			local hit = Ui.make("TextButton", { Name = "RowHit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, card)
			hit.Activated:Connect(function()
				on = not on
				tog.set(on, true)
				api.audio.play("uiClick", 0.6)
				api.net.send("SetSetting", def.key, on)
				api.clientState.setLocal("settings." .. def.key, on)
				api.audio.applySettings(api.state().settings)
				if def.key == "reducedMotion" then
					Motion.setReduced(on)
				elseif def.key == "lowEffects" then
					Motion.setLowEffects(on)
				end
			end)
		end
		local version = game.PlaceVersion
		if version > 0 then
			local foot = Kit.row(content, 22, #rows + 1)
			Kit.label(foot, Copy.render(Shim.copy("settingsBuild", "Build {version}"), { version = Format.withCommas(version) }), Kit.type("micro"), Shim.colour("faint", 0x8A84B8), Enum.TextXAlignment.Center)
		end
		Kit.enter(items, api)
	end,
}
