--!strict
-- Settings: one raised row per toggle. The whole row is the hit area. Reduce motion drives Motion and is saved through
-- SetSetting like the others.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Invite = require(script.Parent.Parent.Invite)
local InviteModel = require(script.Parent.Parent.InviteModel)

local T = Theme7
local P = Copy.ui7panels :: any
local INK, INK_SOFT, INK_FAINT = T.colours.ink, T.colours.inkSoft, T.colours.inkFaint

-- A toggle as a block (brand book 5: green on, grey off), with its state written on it so it never relies on
-- colour alone. Returns set(on, animate).
local function switch(parent: Instance, on: boolean, form: string): (boolean, boolean?) -> ()
	local h = T.pick(T.component.button.height.small, form)
	local w = math.floor(h * 2.1)
	local host = Instance.new("Frame")
	host.Name = "Switch"
	host.BackgroundTransparency = 1
	host.AnchorPoint = Vector2.new(1, 0.5)
	host.Position = UDim2.new(1, -14, 0.5, 0)
	host.Size = UDim2.fromOffset(w, h)
	host.ZIndex = 6
	host.Parent = parent
	local function draw(state: boolean, animate: boolean?)
		host:ClearAllChildren()
		local holder, face = Blocks7.block(host, { ramp = if state then "green" else "grey", radius = T.radius.button, outline = T.outline.normal,
			edge = if state then T.edge.chip + 1 else T.edge.chip, Size = UDim2.fromScale(1, 1), ZIndex = 6 })
		Blocks7.text(face, { text = if state then P.settingsOn else P.settingsOff, token = "button", form = form, colour = T.colours.white, onColour = true, ZIndex = 7 })
		if animate then
			Motion.punch(holder, 0.08)
		end
	end
	draw(on, false)
	return draw
end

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

-- Movement's session toggles (src/Client/Movement/MovementSettings, 14 Dec), optional the same way.
local MovementSettings: any = nil
do
	local client = script.Parent.Parent.Parent
	local mv = client:FindFirstChild("Movement")
	local mod = mv and mv:FindFirstChild("MovementSettings")
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			MovementSettings = m
		end
	end
end

-- ui7 3D icons (Icons7.setting in the manifest).
local ICONS = { lowEffects = "lightning", reducedMotion = "clock", music = "music", sfx = "sound", skipCinematics = "skip" }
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
	feature = "settings",
	icon = "settings",
	watch = { "settings" },
	render = function(content: Instance, api: any, _args: any)
		local rows = PanelModels.settingsRows(api.state().settings)
		local h = PanelModels.settingsRowHeight(api.minTouch)
		local items: { GuiObject } = {}

		-- Invite friends: Roblox's invite prompt; the server rewards both players when the friend joins
		local invCard = Kit.card(content, math.max(h, 92), nil, 0)
		table.insert(items, Kit.holder(invCard))
		local invIcon = Blocks7.icon("pets", 36, invCard)
		invIcon.AnchorPoint = Vector2.new(0, 0.5)
		invIcon.Position = UDim2.new(0, 14, 0.5, 0)
		invIcon.ZIndex = 5
		local btnW = math.min(150, math.floor(api.contentW * 0.4))
		local textW = api.contentW - 54 - btnW - 24
		Blocks7.text(invCard, { text = Copy.panels.inviteTitle, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(textW, 26), Position = UDim2.fromOffset(58, 10), ZIndex = 5, fit = true })
		Blocks7.text(invCard, { text = Copy.render(Copy.panels.inviteBody, { minutes = InviteModel.minutes(api.config.Economy.inviteDoubleSeconds) }), token = "label",
			form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top, wrap = true,
			Size = UDim2.fromOffset(textW, 40), Position = UDim2.fromOffset(58, 38), ZIndex = 5 })
		local invBtn = Kit.action(invCard, api, Copy.panels.inviteTitle, true, function()
			if not Invite.prompt(Copy.panels.inviteMessage) then
				api.toasts.show("InviteUnavailable")
			end
		end, { variant = "green", width = btnW, height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), breathe = true }) -- the screen's primary; gold is money (N14)
		invBtn.ZIndex = 8

		-- one toggle row; onToggle(on) runs after the switch flips
		local function toggleRow(order: number, iconKey: string, label: string, startOn: boolean, onToggle: (boolean) -> ())
			local card = Kit.card(content, h, nil, order)
			table.insert(items, Kit.holder(card))
			local ic = Ui.icon(iconKey, 28, INK_SOFT, card)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 14, 0.5, 0)
			ic.ZIndex = 5
			Blocks7.text(card, { text = label, token = "bodyL", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -(PanelModels.TOGGLE.w + 14 + 80), 1, 0), Position = UDim2.fromOffset(54, 0), ZIndex = 5, fit = true })
			local setSwitch = switch(card, startOn, api.form)
			local on = startOn
			-- the hit area is the whole row: an invisible button above the toggle takes the tap
			local hit = Ui.make("TextButton", { Name = "RowHit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, card)
			hit.Activated:Connect(function()
				on = not on
				setSwitch(on, true)
				api.audio.play("uiClick", 0.6)
				onToggle(on)
			end)
		end

		for i, def in rows do
			toggleRow(i, ICONS[def.key] or "star", labelFor(def.copy), def.on, function(on: boolean)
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
		-- movement rows (session only until the save carries them): Always sprint
		local extra = 0
		if MovementSettings then
			for _, mrow in MovementSettings.rows() do
				extra += 1
				toggleRow(#rows + extra, mrow.icon, mrow.label, MovementSettings.get(mrow.key), function(on: boolean)
					MovementSettings.set(mrow.key, on)
				end)
			end
		end
		-- pass 4: "Skip tutorial" while the onboarding flow runs (ends it on the server; grants and unlocks nothing)
		if OnboardingState and OnboardingState.isActive() then
			local skipRow = Kit.row(content, math.max(64, api.minTouch + 8), #rows + extra + 1)
			local skipBtn = Kit.action(skipRow, api, Copy.panels.settingsSkipTutorial, true, function()
				OnboardingState.skip()
				api.refresh()
			end, { variant = "neutral", width = math.min(260, api.contentW), height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
			table.insert(items, Kit.holder(skipBtn))
		end
		local version = game.PlaceVersion
		if version > 0 then
			local foot = Kit.row(content, 22, #rows + extra + 2)
			Blocks7.text(foot, { text = Copy.render(Copy.panels.settingsBuild, { version = Format.withCommas(version) }), token = "micro", form = api.form, colour = INK_FAINT })
		end
		Kit.enter(items, api)
	end,
}
