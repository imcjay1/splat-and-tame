--!strict
-- Settings: one raised row per toggle. The whole row is the hit area. Reduce motion drives Motion and is saved through
-- SetSetting like the others.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit7 = require(script.Parent.Parent.Kit7)
local Layout = require(script.Parent.Parent.Layout)
local ClientEvents = require(script.Parent.Parent.ClientEvents)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)
local Invite = require(script.Parent.Parent.Invite)
local InviteModel = require(script.Parent.Parent.InviteModel)
local BoostRows = require(script.Parent.BoostRows)

local T = Theme7
local P = Copy.ui7panels :: any
local INK, INK_SOFT, INK_FAINT = T.colours.ink, T.colours.inkSoft, T.colours.inkFaint

-- A toggle as a block (brand book 5: green on, grey off), with its state written on it so it never relies on
-- colour alone. Returns set(on, animate).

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

-- 22 Dec: the automatic Low effects for slow phones (src/Client/World/DeviceTuning), optional the same way.
local DeviceTuning: any = nil
do
	local world = script.Parent.Parent.Parent:FindFirstChild("World")
	local mod = world and world:FindFirstChild("DeviceTuning")
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			DeviceTuning = m
		end
	end
end

-- Pass 9 audio: the volume rows' model and layout, and the step rule (src/Client/Audio), optional the same way.
local VolumeRows: any = nil
local SoundLogic: any = nil
do
	local client = script.Parent.Parent.Parent
	local au = client:FindFirstChild("Audio")
	local vr = au and au:FindFirstChild("VolumeRows")
	local sl = au and au:FindFirstChild("SoundLogic")
	if vr and sl then
		local ok1, m1 = pcall(require, vr)
		local ok2, m2 = pcall(require, sl)
		if ok1 and ok2 then
			VolumeRows, SoundLogic = m1, m2
		end
	end
end

-- ui7 3D icons (Icons7.setting in the manifest).
local ICONS = { lowEffects = "lightning", reducedMotion = "clock", music = "music", sfx = "sound", skipCinematics = "skip", rewardsFull = "medal", autoFire = "lightning" }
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
		-- pass 9: the Friends Together line rides on the invite body (BoostRows.inviteLine); fit shrinks it into the card
		Blocks7.text(invCard, { text = Copy.render(Copy.panels.inviteBody, { minutes = InviteModel.minutes(api.config.Economy.inviteDoubleSeconds) }) .. " " .. BoostRows.inviteLine(api), token = "label",
			form = api.form, colour = INK_SOFT, align = Enum.TextXAlignment.Left, yAlign = Enum.TextYAlignment.Top, wrap = true, fit = true,
			Size = UDim2.fromOffset(textW, 40), Position = UDim2.fromOffset(58, 38), ZIndex = 5 })
		local invBtn = Kit.action(invCard, api, Copy.panels.inviteTitle, true, function()
			if not Invite.prompt(Copy.panels.inviteMessage) then
				api.toasts.show("InviteUnavailable")
			end
		end, { variant = "green", width = btnW, height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0) }) -- the screen's primary; gold is money (N14). No breathe: its glow leaked past the button (polish 8, Settings 3)
		invBtn.ZIndex = 8

		-- pass 9 (docs/retention9.md R4, R8): the codes box and the Kaizen Games group card (Panels/BoostRows)
		BoostRows.render(content, api, items)

		-- Pass 9 (accessibility): UI size. One card with a three-way control; Small, Normal and Large scale the whole
		-- type scale and every touch target together (Layout.setUiSize, applied by UI.client when the setting
		-- changes). Saved as settings.uiSmall / uiLarge through SetSetting.
		do
			local sizeCard = Kit.card(content, math.max(h, 76), nil, 0)
			table.insert(items, Kit.holder(sizeCard))
			local _, stile = Ui.surface({ Name = "IconTile", Position = UDim2.new(0, 12, 0.5, -22), Size = UDim2.fromOffset(44, 44), fill = "well", radius = T.radius.button, elevation = 0, stroke = T.outline.thin, ZIndex = 4 }, sizeCard)
			local sic = Ui.icon("settings", 32, nil, stile)
			sic.AnchorPoint = Vector2.new(0.5, 0.5)
			sic.Position = UDim2.fromScale(0.5, 0.5)
			sic.ZIndex = 5
			local segW = math.min(330, math.floor((api.contentW - 68) * 0.62))
			Blocks7.text(sizeCard, { text = Copy.panels.settingsUiSize, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -(68 + segW + 24), 1, 0), Position = UDim2.fromOffset(68, 0), ZIndex = 5, fit = true })
			local segH = math.max(40, api.minTouch - T.edge.chip)
			Ui.segmented(sizeCard, {
				Name = "UiSize", width = segW, height = segH, selected = Layout.uiSizeOf(api.state().settings),
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 6,
				options = {
					{ id = "small", label = Copy.panels.settingsUiSmall }, { id = "normal", label = Copy.panels.settingsUiNormal }, { id = "large", label = Copy.panels.settingsUiLarge },
				},
				onChange = function(id: string)
					api.audio.play("uiClick", 0.6)
					-- two flags, one choice: the server clears the other when one is turned on
					api.net.send("SetSetting", "uiSmall", id == "small")
					api.net.send("SetSetting", "uiLarge", id == "large")
					api.clientState.setLocal("settings.uiSmall", id == "small")
					api.clientState.setLocal("settings.uiLarge", id == "large")
					api.net.send("ClientEvent", "UiSizeChanged", ClientEvents.uiSizeChanged(id))
				end,
			})
		end

		-- Polish 8 (Settings 1, 2; A10): a grid of tiles, two across on tablet and PC, each with a 44 px icon tile,
		-- the setting's name and a real switch. No "Off" buttons and no grey faces: off is the switch's left side.
		-- One tile per saved setting, then the movement toggles (Always sprint, Auto-run; saved by Movement) when that folder exists.
		type TileDef = { key: string, icon: string, label: string, on: boolean, apply: (boolean) -> () }
		local tiles: { TileDef } = {}
		for _, def in rows do
			table.insert(tiles, { key = def.key, icon = ICONS[def.key] or "settings", label = labelFor(def.copy), on = def.on, apply = function(on: boolean)
				api.net.send("SetSetting", def.key, on)
				api.clientState.setLocal("settings." .. def.key, on)
				api.audio.applySettings(api.state().settings)
				if def.key == "reducedMotion" then
					Motion.setReduced(on)
				elseif def.key == "lowEffects" then
					Motion.setLowEffects(on)
					if DeviceTuning then
						DeviceTuning.userChose() -- the player's own choice beats the automatic one
					end
				end
			end })
		end
		if MovementSettings then
			for _, mrow in MovementSettings.rows() do
				table.insert(tiles, { key = mrow.key, icon = mrow.icon, label = mrow.label, on = MovementSettings.get(mrow.key), apply = function(on: boolean)
					MovementSettings.set(mrow.key, on) -- Movement saves it (PlayerData v4 settings)
				end })
			end
		end
		local rects, gridH = Kit7.settingsGrid(api.contentW - 8, #tiles, api.form)
		local grid = Kit.row(content, gridH + T.edge.card + 2, 1)
		grid.Name = "Tiles"
		for i, def in tiles do
			local r = rects[i]
			local holder, card = Ui.surface({
				Name = "Setting_" .. def.key, Position = UDim2.fromOffset(r.x + 2, r.y), Size = UDim2.fromOffset(r.w, r.h - T.edge.card),
				fill = "card", radius = T.radius.card, elevation = 2, edge = T.edge.card, stroke = T.outline.normal, gloss = false, ZIndex = 3,
			}, grid)
			table.insert(items, holder)
			local _, tile = Ui.surface({ Name = "IconTile", Position = UDim2.new(0, 12, 0.5, -22), Size = UDim2.fromOffset(44, 44), fill = "well", radius = T.radius.button, elevation = 0, stroke = T.outline.thin, ZIndex = 4 }, card)
			local ic = Ui.icon(def.icon, 32, nil, tile)
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.ZIndex = 5
			Blocks7.text(card, { text = def.label, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -(68 + 64 + 24), 1, 0), Position = UDim2.fromOffset(68, 0), ZIndex = 5, fit = true })
			local on = def.on
			local function changed(now: boolean)
				on = now
				api.audio.play("uiToggle", 0.6) -- pass 9: switches have their own click
				def.apply(on)
			end
			local tog = Ui.toggle(card, { on = on, onChange = changed })
			tog.frame.AnchorPoint = Vector2.new(1, 0.5)
			tog.frame.Position = UDim2.new(1, -14, 0.5, 0)
			tog.frame.ZIndex = 21
			-- the whole tile is the hit area: a tap anywhere on it flips the switch
			local hit = Ui.make("TextButton", { Name = "RowHit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, card)
			hit.Activated:Connect(function()
				tog.set(not on, true)
				changed(not on)
			end)
		end
		-- Pass 9 audio: one full-width tile per mix group (Music, Effects, Menu sounds, World sounds) with a stepper:
		-- "-", a four-block meter, "+". Saved with SetVolume (PlayerData pass 9, additive); the switches above stay the mutes.
		local soundsCfg = api.config.Sounds
		if VolumeRows and SoundLogic and soundsCfg then
			local vrows = VolumeRows.rows(api.state().settings, soundsCfg)
			local vrects, vH = Kit7.settingsGrid(api.contentW - 8, #vrows, "phone") -- one column: the stepper needs the width
			local vgrid = Kit.row(content, vH + T.edge.card + 2, 2)
			vgrid.Name = "Volumes"
			for i, vr in vrows do
				local r = vrects[i]
				local faceH = r.h - T.edge.card
				local holder, card = Ui.surface({
					Name = "Volume_" .. vr.group, Position = UDim2.fromOffset(r.x + 2, r.y), Size = UDim2.fromOffset(r.w, faceH),
					fill = "card", radius = T.radius.card, elevation = 2, edge = T.edge.card, stroke = T.outline.normal, gloss = false, ZIndex = 3,
				}, vgrid)
				table.insert(items, holder)
				local L = VolumeRows.layout(r.w, faceH, api.minTouch)
				if not L.compact then
					local _, tile = Ui.surface({ Name = "IconTile", Position = UDim2.fromOffset(L.icon.x, L.icon.y), Size = UDim2.fromOffset(L.icon.w, L.icon.h), fill = "well", radius = T.radius.button, elevation = 0, stroke = T.outline.thin, ZIndex = 4 }, card)
					local ic = Ui.icon(vr.icon, 32, nil, tile)
					ic.AnchorPoint = Vector2.new(0.5, 0.5)
					ic.Position = UDim2.fromScale(0.5, 0.5)
					ic.ZIndex = 5
				end
				Blocks7.text(card, { text = (Copy.panels :: any)[vr.copy] or vr.group, token = "heading", form = api.form, colour = INK, align = Enum.TextXAlignment.Left,
					Size = UDim2.fromOffset(L.label.w, L.label.h), Position = UDim2.fromOffset(L.label.x, L.label.y), ZIndex = 5, fit = true })
				-- the meter: lit blocks are the level, unlit blocks stay as outlines, so it never relies on colour alone
				local _, well = Ui.surface({ Name = "Meter", Position = UDim2.fromOffset(L.meter.x, L.meter.y), Size = UDim2.fromOffset(L.meter.w, L.meter.h), fill = "well", radius = 8, elevation = 0, stroke = T.outline.normal, ZIndex = 4 }, card)
				for si, sr in L.segments do
					local lit = si <= vr.filled
					local block = Ui.make("Frame", { Name = "Block" .. si, Position = UDim2.fromOffset(sr.x, sr.y), Size = UDim2.fromOffset(sr.w, sr.h),
						BackgroundColor3 = Ui.rgb(if lit then T.accent.green.base else T.colours.paperWell), BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 5 }, well)
					Ui.make("UICorner", { CornerRadius = UDim.new(0, 4) }, block)
					Ui.make("UIStroke", { Color = Ui.rgb(INK), Thickness = if lit then 0 else 1, Transparency = if lit then 1 else 0.5 }, block)
				end
				local function step(dir: number)
					local nextLevel = SoundLogic.stepVolume(soundsCfg.volumeSteps, vr.level, dir)
					if nextLevel == vr.level then
						api.audio.play("denied", 0.5)
						return
					end
					api.net.send("SetVolume", vr.key, nextLevel)
					api.net.send("ClientEvent", "VolumeChanged", string.format("%.2f|%s", nextLevel, vr.group))
					api.clientState.setLocal("settings." .. vr.key, nextLevel)
					api.audio.applySettings(api.state().settings)
				end
				local minus = Kit.action(card, api, Copy.panels.volumeDown, true, function()
					step(-1)
				end, { variant = "neutral", width = L.minus.w, height = L.minus.h, size = Kit.type("heading"), Position = UDim2.fromOffset(L.minus.x, L.minus.y) })
				minus.ZIndex = 8
				local plus = Kit.action(card, api, Copy.panels.volumeUp, true, function()
					step(1)
				end, { variant = "neutral", width = L.plus.w, height = L.plus.h, size = Kit.type("heading"), Position = UDim2.fromOffset(L.plus.x, L.plus.y) })
				plus.ZIndex = 8
			end
		end
		-- pass 4: "Skip tutorial" while the onboarding flow runs (ends it on the server; grants and unlocks nothing)
		if OnboardingState and OnboardingState.isActive() then
			local skipRow = Kit.row(content, math.max(64, api.minTouch + 8), #rows + 1)
			local skipBtn = Kit.action(skipRow, api, Copy.panels.settingsSkipTutorial, true, function()
				OnboardingState.skip()
				api.refresh()
			end, { variant = "neutral", width = math.min(260, api.contentW), height = api.minTouch, size = Kit.type("label"), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
			table.insert(items, Kit.holder(skipBtn))
		end
		local version = game.PlaceVersion
		if version > 0 then
			local foot = Kit.row(content, 22, #rows + 2)
			Blocks7.text(foot, { text = Copy.render(Copy.panels.settingsBuild, { version = Format.withCommas(version) }), token = "micro", form = api.form, colour = INK_FAINT })
		end
		Kit.enter(items, api)
	end,
}
