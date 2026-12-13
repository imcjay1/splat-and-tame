--!strict
-- Settings: one raised row per toggle. The whole row is the hit area. Reduce motion drives Motion and is saved through
-- SetSetting like the others.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Invite = require(script.Parent.Parent.Invite)
local InviteModel = require(script.Parent.Parent.InviteModel)

local C = Theme.colours :: any

-- Onboarding's client state (src/Client/Onboarding/OnboardingState), optional so Settings never breaks without it.
local OnboardingState: any = nil
do
	local client = script.Parent.Parent.Parent -- Settings -> Panels -> UI -> Client
	local ob = client:FindFirstChild("Onboarding")
	local mod = ob and ob:FindFirstChild("OnboardingState")
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			OnboardingState = m
		end
	end
end
local SKIP_TUTORIAL = "Skip tutorial"

local ICONS = { lowEffects = "lightning", reducedMotion = "clock", music = "note", sfx = "sparkle", skipCinematics = "arrowRight" }
local LABELS: { [string]: string } = {
	settingsLowEffects = Copy.panels.settingsLowEffects, settingsMusic = Copy.panels.settingsMusic,
	settingsSfx = Copy.panels.settingsSfx, settingsSkip = Copy.panels.settingsSkip,
}

local function labelFor(copyKey: string): string
	return LABELS[copyKey] or (Copy.panels :: any)[copyKey]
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

		-- Invite friends: Roblox's invite prompt; the server rewards both players when the friend joins
		local invCard = Kit.card(content, math.max(h, 92), nil, 0)
		table.insert(items, Kit.holder(invCard))
		local invIcon = Ui.icon("heart", 28, C.good, invCard)
		invIcon.AnchorPoint = Vector2.new(0, 0.5)
		invIcon.Position = UDim2.new(0, 14, 0.5, 0)
		invIcon.ZIndex = 5
		local btnW = math.min(150, math.floor(api.contentW * 0.4))
		local textW = api.contentW - 54 - btnW - 24
		Kit.fit(invCard, Copy.panels.inviteTitle, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(textW, 26), UDim2.fromOffset(54, 10)).ZIndex = 5
		local body = Kit.label(invCard, Copy.render(Copy.panels.inviteBody, { minutes = InviteModel.minutes(api.config.Economy.inviteDoubleSeconds) }), Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, true)
		body.Size = UDim2.fromOffset(textW, 40)
		body.Position = UDim2.fromOffset(54, 38)
		body.ZIndex = 5
		local invBtn = Kit.action(invCard, api, Copy.panels.inviteTitle, true, function()
			if not Invite.prompt(Copy.panels.inviteMessage) then
				api.toasts.show("InviteUnavailable")
			end
		end, { variant = "gold", width = btnW, height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), breathe = true })
		invBtn.ZIndex = 8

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
		-- pass 4: "Skip tutorial" while the onboarding flow runs (ends it on the server; grants and unlocks nothing)
		if OnboardingState and OnboardingState.isActive() then
			local skipRow = Kit.row(content, math.max(64, api.minTouch + 8), #rows + 1)
			local skipBtn = Kit.action(skipRow, api, SKIP_TUTORIAL, true, function()
				OnboardingState.skip()
				api.refresh()
			end, { variant = "neutral", width = math.min(260, api.contentW), height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
			table.insert(items, Kit.holder(skipBtn))
		end
		local version = game.PlaceVersion
		if version > 0 then
			local foot = Kit.row(content, 22, #rows + 2)
			Kit.label(foot, Copy.render(Copy.panels.settingsBuild, { version = Format.withCommas(version) }), Kit.type("micro"), C.faint, Enum.TextXAlignment.Center)
		end
		Kit.enter(items, api)
	end,
}
