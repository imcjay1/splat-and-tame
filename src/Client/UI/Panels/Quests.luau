--!strict
-- Quests: the day's three quests as cards (what to do, progress bar, reward, a Claim button once finished), the
-- day's claim count, and an all-done card with a live countdown to the 00:00 UTC rotation. Claiming is one server
-- call; the card refreshes from the patched state. Text and numbers are QuestModel (Lune-tested). Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local QuestAdapter = require(script.Parent.Parent.QuestAdapter)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
local CARD_H = 100
local claiming: { [string]: boolean } = {} -- a double tap must not send two claims

local function claimRow(api: any, row: any, button: GuiObject)
	if claiming[row.id] then
		return
	end
	claiming[row.id] = true
	local from = Kit.centre(button)
	local res = api.net.invoke("ClaimQuest", row.id)
	claiming[row.id] = nil
	if not res.ok then
		api.toasts.show((Copy.questCodeToKey :: any)[res.code] or "Busy")
		return
	end
	api.audio.play("bannerRare", 0.5)
	local target = api.coinsTarget()
	if target then
		Motion.flyTo(from, target, "coin", 10, {})
	else
		api.coinBurst(10)
	end
	Motion.confetti(from, 18, { C.coin, 0xFFE680, Kit.grad("good").top, 0xFFFFFF }, {})
end

local function buildCard(content: Instance, api: any, row: any, order: number): any
	local card = Kit.card(content, CARD_H, if row.done then "gold" else "card", order, Theme.stroke.normal)
	local ink = row.done
	local dim = row.expired
	local textColour = if ink then C.ink elseif dim then C.muted else C.white
	local claimW = math.clamp(math.floor(api.contentW * 0.26), api.minTouch + 10, 124)
	local textW = api.contentW - 64 - claimW - 24
	local ic = Kit.icon(card, row.icon, 40, if ink then C.ink else Kit.grad("good").top)
	ic.Position = UDim2.fromOffset(14, 12)
	ic.ZIndex = 6
	local label = Ui.text({
		text = QuestAdapter.text(row), size = Kit.type("bodyL"), colour = textColour, align = Enum.TextXAlignment.Left, wrapped = true,
		Size = UDim2.fromOffset(textW, 40), Position = UDim2.fromOffset(64, 8), outline = not ink, strokeThickness = Theme.textStroke(Kit.type("bodyL")), ZIndex = 6,
	}, card)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local reward = Kit.fit(card, QuestAdapter.rewardText(row), Kit.type("label"), if ink then C.ink elseif dim then C.muted else C.coin, Enum.TextXAlignment.Left, UDim2.fromOffset(textW, 18), UDim2.fromOffset(64, 50))
	reward.ZIndex = 6
	local bar = Kit.bar(card, if dim then 0 else row.ratio, if row.done then "good" else "buttonAlt", 12)
	bar.frame.Position = UDim2.fromOffset(64, CARD_H - 26)
	bar.frame.Size = UDim2.fromOffset(textW, 12)
	bar.frame.ZIndex = 6
	if row.done then
		local btn: any
		btn = Kit.action(card, api, Copy.quests.claim, true, function()
			claimRow(api, row, btn)
		end, {
			variant = "good", width = claimW, height = math.max(api.minTouch, 56), AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0), breathe = true, size = Kit.type("heading"), ZIndex = 7,
		})
	else
		Kit.fit(card, QuestAdapter.progressText(row), Kit.type("heading"), C.muted, Enum.TextXAlignment.Center, UDim2.fromOffset(claimW, 26), UDim2.new(1, -(claimW + 12), 0.5, 0), Vector2.new(0, 0.5)).ZIndex = 6
	end
	return card
end

local function buildAllDone(content: Instance, api: any, view: any, order: number)
	local card = Kit.card(content, 150, "good", order, Theme.stroke.normal)
	local ck = Kit.icon(card, "check", 52, 0xFFFFFF)
	ck.AnchorPoint = Vector2.new(0.5, 0)
	ck.Position = UDim2.new(0.5, 0, 0, 12)
	ck.ZIndex = 6
	Kit.fit(card, Copy.quests.allDoneTitle, Kit.type("heading"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 68)).ZIndex = 6
	local sub = Kit.fit(card, QuestAdapter.countdownText(view), Kit.type("bodyL"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 102))
	sub.ZIndex = 6
	-- the countdown ticks once a second; at midnight the panel re-reads state and shows the new set
	task.spawn(function()
		while sub.Parent do
			local v = QuestAdapter.view()
			sub.Text = QuestAdapter.countdownText(v)
			if v.secondsLeft >= 86399 then
				api.refresh()
				return
			end
			task.wait(1)
		end
	end)
	return card
end

return {
	title = Copy.quests.title,
	accent = "good",
	icon = "star",
	watch = { "quests", "stats" },
	render = function(content: Instance, api: any, _args: any)
		local view = QuestAdapter.view()
		local items: { GuiObject } = {}
		Kit.section(content, Copy.quests.today, 1, Copy.render(Copy.quests.claimedChip, { done = view.claimedToday, cap = view.cap }))
		if not view.known then
			local card = Kit.card(content, 80, nil, 2)
			Kit.fit(card, Copy.quests.loading, Kit.type("bodyL"), C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 27)).ZIndex = 5
			return
		end
		local order = 2
		for _, row in view.rows do
			table.insert(items, Kit.holder(buildCard(content, api, row, order)))
			order += 1
		end
		if view.allDone then
			table.insert(items, Kit.holder(buildAllDone(content, api, view, order)))
			order += 1
		elseif view.held == 0 then
			local card = Kit.card(content, 80, nil, order)
			Kit.fit(card, Copy.quests.empty, Kit.type("bodyL"), C.muted, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 27)).ZIndex = 5
			order += 1
		end
		local note = Kit.row(content, 44, order)
		local noteLabel = Kit.label(note, Copy.quests.rotates, Kit.type("label"), C.faint, Enum.TextXAlignment.Center, true)
		noteLabel.ZIndex = 5
		Kit.enter(items, api)
		local _ = Format
	end,
}
