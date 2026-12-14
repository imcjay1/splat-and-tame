--!strict
-- The Achievements panel (pass 9; Roblox runtime). Tabs group the categories; a summary card shows the totals and
-- the next close achievement; every achievement is a row card (docs/ui_polish8.md A5): tier-coloured icon tile,
-- name, what to do, a compact bar with its count, and the reward, which is the Claim button once it is ready.
-- Rules are Shared/Logic/Achievements, layout is AchievementsModel, words are SocialCopy. The server pays.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Blocks7 = require(UI:WaitForChild("Blocks7"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))
local Kit = require(UI:WaitForChild("Panels"):WaitForChild("Kit"))

local Logic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Achievements"))
local Model = require(script.Parent.AchievementsModel)
local Copy = require(script.Parent.SocialCopy)

local T: any = Theme7
local A: any = Deps.Config.Achievements
local P = Copy.panel

local AchievementsPanel = {}

local byId: { [string]: any } = {}
for _, def in A.list do
	byId[def.id] = def
end
local titleById: { [string]: any } = {}
for _, t in A.titles do
	titleById[t.id] = t
end

-- The player's achievements right now, from the client's copy of their save.
function AchievementsPanel.statuses(state: any): { any }
	local claimed = if type(state.achievements) == "table" and type(state.achievements.claimed) == "table" then state.achievements.claimed else {}
	return Logic.all(A.list, Logic.metrics(state, nil), claimed)
end

function AchievementsPanel.ready(state: any): number
	return Model.ready(AchievementsPanel.statuses(state), {})
end

local function nextGateCoins(state: any): number
	local ok, coins = pcall(Deps.Progress.nextGateCoins, Deps.Config.Stages, state.highestStage or 1, Deps.Config.Economy)
	return if ok and type(coins) == "number" then coins else 0
end

-- tier colours: bronze, silver, gold. The tile is the colour washed onto paper with a 2 px line (A5).
local function tierColour(tier: string): number
	if tier == "Gold" then
		return T.accent.gold.base
	elseif tier == "Silver" then
		return T.accent.grey.top
	end
	return T.accent.orange.base
end

local function place(inst: GuiObject, r: Model.Rect)
	inst.Position = UDim2.fromOffset(r.x, r.y)
	inst.Size = UDim2.fromOffset(r.w, r.h)
end

local function bar(parent: Instance, r: Model.Rect, ratio: number, variant: string)
	local b = Ui.progress(parent, { ratio = ratio, variant = variant, height = r.h, stripes = false, stroke = T.outline.thin })
	place(b.frame, r)
	b.frame.ZIndex = 6
	return b
end

local function claim(api: any, status: any, button: GuiObject)
	local res = api.net.invoke("ClaimAchievement", status.id)
	if type(res) ~= "table" or not res.ok then
		api.audio.play("denied", 0.5)
		Motion.shake(button, { flash = false })
		api.toasts.showText("ach:error", Copy.errors[if type(res) == "table" then res.code else "Busy"] or Copy.errors.Invalid, "bad", 2.5)
		return
	end
	api.audio.play("upgradeBuy", 0.7)
	local target = api.coinsTarget()
	if target and button.Parent then
		Motion.flyTo(Kit.centre(button), target, "coin", 8, {})
	end
	local data = res.data or {}
	local title = if type(data.title) == "string" then titleById[data.title] else nil
	if title then
		api.toasts.showText("ach:title", Copy.render(Copy.toasts.titleUnlocked, { title = title.name }), "good", 4)
	end
	-- the state patch re-renders the list (watch = achievements)
end

local function card(content: Instance, api: any, status: any, order: number, gate: number, form: string)
	local def = byId[status.id]
	local words = Copy.achievements[status.id] or { name = status.id, line = "" }
	local w: number = api.contentW
	local r = Model.card(w, form)
	local done = status.state == "claimed"
	local face = Kit.card(content, r.h, "card", order)
	-- icon tile in the tier's colour
	local wash = T.lerpHex(T.colours.card, tierColour(status.tier), if done then 0.15 else 0.4)
	local tileHolder, tile = Blocks7.block(face, {
		top = wash, bottom = wash, edgeColour = T.lerpHex(wash, T.colours.ink, 0.25), radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip + 1,
		Size = UDim2.fromOffset(r.tile.w, r.tile.h), Position = UDim2.fromOffset(r.tile.x, r.tile.y), ZIndex = 5, Name = "Tile", bevel = false,
	})
	local _ = tileHolder
	local cat = Copy.categories[def.category]
	local icon = Blocks7.icon(if done then "check" else (if cat then cat.icon else "medal"), math.floor(r.tile.w * 0.75), tile)
	icon.AnchorPoint, icon.Position, icon.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 6

	local title = if def.title then titleById[def.title] else nil
	local titleW = if title then r.title.w - r.chip.w - 8 else r.title.w
	Blocks7.text(face, {
		Name = "Name", text = words.name, token = "heading", form = form, colour = if done then T.colours.inkFaint else T.colours.ink, align = Enum.TextXAlignment.Left, fit = true,
		Size = UDim2.fromOffset(titleW, r.title.h), Position = UDim2.fromOffset(r.title.x, r.title.y), ZIndex = 6,
	})
	if title then
		-- the title it unlocks: an ink plate with the title in its rarity's on-dark tone (no stroke on a plate)
		local rar = T.rarity[title.rarity] or T.rarity.Common
		local plate: Frame = Ui.make("Frame", { Name = "TitleChip", BorderSizePixel = 0, BackgroundColor3 = Blocks7.rgb(T.colours.plate), ZIndex = 6, Active = false }, face)
		place(plate, r.chip)
		Ui.make("UICorner", { CornerRadius = UDim.new(0, T.radius.chip) }, plate)
		Blocks7.text(plate, { text = title.name, token = "label", form = form, colour = rar.onDark, fit = true, Size = UDim2.new(1, -12, 1, -2), Position = UDim2.fromOffset(6, 1), ZIndex = 7 })
	end
	Blocks7.text(face, {
		Name = "Line", text = words.line, token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, fit = true,
		Size = UDim2.fromOffset(r.line.w, r.line.h), Position = UDim2.fromOffset(r.line.x, r.line.y), ZIndex = 6,
	})
	bar(face, r.bar, status.ratio, if status.state == "progress" then "blue" else "green")
	Blocks7.text(face, {
		Name = "Count", text = Model.countText(status.value, status.target, Format.coins), token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, fit = true,
		Size = UDim2.fromOffset(r.count.w, r.count.h), Position = UDim2.fromOffset(r.count.x, r.count.y), ZIndex = 6,
	})

	-- the action: Claim with its coins, the reward to come, or Done
	local reward = Logic.reward(A.rewards, status.tier, gate)
	local size, pos = UDim2.fromOffset(r.action.w, r.action.h), UDim2.fromOffset(r.action.x, r.action.y)
	if status.state == "ready" then
		local holder: Frame
		holder = Blocks7.button(face, {
			variant = "primary", text = P.claim .. " " .. Format.coins(reward.coins), coin = true, form = form, token = "label",
			Size = size, Position = pos, ZIndex = 7, audio = api.audio, Name = "Claim",
			onClick = function()
				task.spawn(claim, api, status, holder)
			end,
		})
		return face, holder
	elseif done then
		Blocks7.owned(face, P.done, { Size = UDim2.fromOffset(r.action.w, r.action.h - 8), Position = UDim2.fromOffset(r.action.x, r.action.y + 4), ZIndex = 6, form = form })
	else
		local chip = Blocks7.chip(face, { text = Format.coins(reward.coins), icon = "coin", ramp = "paper", form = form, ZIndex = 6, Name = "Reward",
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(r.action.x + r.action.w, r.action.y + r.action.h / 2) })
		local _c = chip
	end
	return face, nil
end

AchievementsPanel.module = {
	title = P.title,
	accent = "gold",
	feature = "goals",
	icon = "medal",
	icon7 = "medal",
	rail = true,
	coinPlate = false, -- the header carries the Titles button
	watch = { "achievements", "stats", "rebirths", "highestStage", "level" },
	tabs = function(_api: any): { any }
		local out = {}
		for i, tab in Copy.tabs do
			out[i] = { label = tab.label, icon = tab.icon }
		end
		return out
	end,
	render = function(content: Instance, api: any, _args: any)
		local form: string = api.form or "desktop"
		local state = api.state()
		local statuses = AchievementsPanel.statuses(state)
		local tab = Copy.tabs[api.tab or 1] or Copy.tabs[1]
		local rows = Model.rows(Logic, statuses, tab.categories)
		local totals = Logic.totals(statuses)
		local gate = nextGateCoins(state)
		local items: { GuiObject } = {}

		-- header: Titles, a quiet action that opens the player's own card (where titles are worn)
		local slot: Instance? = api.headerRight
		if slot and slot.Parent and not slot:FindFirstChild("TitlesButton") then
			local shellH: number = if type(api.shell) == "table" and type(api.shell.header) == "number" then api.shell.header else 60
			local holder = Blocks7.button(slot, {
				variant = "quiet", text = P.titles, icon = "crown", form = form, token = "label", Name = "TitlesButton",
				Size = UDim2.fromOffset(if form == "phone" then 104 else 124, math.min(shellH - 12, T.pick(T.component.button.height.medium, form))), ZIndex = 5, audio = api.audio,
				onClick = function()
					api.open("profile", { userId = game:GetService("Players").LocalPlayer.UserId, source = "awards" })
				end,
			})
			content.Destroying:Once(function()
				holder:Destroy()
			end)
		end

		-- summary: totals and the next close achievement
		local s = Model.summary(api.contentW, form)
		local sum = Kit.card(content, s.h, "card", 1)
		Blocks7.text(sum, {
			Name = "Totals", text = Copy.render(P.claimed, { n = totals.claimed, total = totals.total }), token = "heading", form = form, align = Enum.TextXAlignment.Left, fit = true,
			Size = UDim2.fromOffset(s.totals.w, s.totals.h), Position = UDim2.fromOffset(s.totals.x, s.totals.y), ZIndex = 6,
		})
		bar(sum, s.bar, if totals.total > 0 then totals.claimed / totals.total else 0, "gold")
		local near = Logic.nextClose(statuses)
		local nearWords = if near then Copy.achievements[near.id] else nil
		local well = Blocks7.well(sum, { Name = "Next", Size = UDim2.fromOffset(s.next.w, s.next.h), Position = UDim2.fromOffset(s.next.x, s.next.y), ZIndex = 5, radius = T.radius.button })
		Blocks7.text(well, {
			text = if near and nearWords then P.next .. ": " .. nearWords.name else P.nextNone, token = "label", form = form, align = Enum.TextXAlignment.Left, fit = true,
			Size = UDim2.new(1, -16, 0.5, -2), Position = UDim2.fromOffset(8, 2), ZIndex = 6,
		})
		if near and nearWords then
			Blocks7.text(well, {
				text = nearWords.line .. "  " .. Model.countText(near.value, near.target, Format.coins), token = "label", form = form, colour = T.colours.inkSoft, align = Enum.TextXAlignment.Left, fit = true,
				Size = UDim2.new(1, -16, 0.5, -2), Position = UDim2.new(0, 8, 0.5, 0), ZIndex = 6,
			})
		end
		table.insert(items, Kit.holder(sum))

		local firstClaim: GuiObject? = nil
		for i, status in rows do
			local face, claimHolder = card(content, api, status, 1 + i, gate, form)
			if claimHolder and not firstClaim then
				firstClaim = claimHolder
			end
			if i <= 7 then
				table.insert(items, Kit.holder(face))
			end
		end
		if #rows == 0 then
			local row = Kit.row(content, 48, 2)
			Blocks7.text(row, { text = P.empty, token = "label", form = form, colour = T.colours.inkSoft })
		end
		-- one primary breathes: the first reward waiting
		if firstClaim then
			Motion.breathe(firstClaim, { peak = 1.04, period = 1.6 })
		end
		Kit.enter(items, api)
	end,
}

return AchievementsPanel
