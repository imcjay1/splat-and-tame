--!strict
-- HUD quest chip under the goal card. Phones show one pill ("Quests 2/9", gold "Claim reward" when something is
-- finished); tablets and desktop show a header and the three quests with a thin bar each. Any tap opens the Quests
-- panel, where claiming happens. Hidden until the player has done the opening goals. Roblox runtime; the state,
-- text and numbers are QuestModel (Lune-tested).

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local QuestAdapter = require(script.Parent.QuestAdapter)
local QuestModel = require(script.Parent.QuestModel)
local Theme = require(script.Parent.Theme)
local Ui: any = require(script.Parent.UiKit)

local C = Theme.colours :: any

local QuestChip = {}

local els: any = {}
local rect: { x: number, y: number, w: number, h: number }? = nil
local phone = true
local lastKey = ""
local tick = 0

local function clearRows()
	for _, r in els.rows or {} do
		r.holder:Destroy()
	end
	els.rows = {}
end

function QuestChip.build(parent: Instance, onTap: () -> ())
	local holder, face = Ui.surface({ Name = "QuestChip", radius = Theme.radius.large, elevation = 1, fill = "surface", stroke = Theme.stroke.normal }, parent)
	els.holder, els.face = holder, face
	holder.Visible = false
	els.title = Ui.text({
		Name = "Title", text = "", type = "heading", align = Enum.TextXAlignment.Left, ZIndex = 5, fit = true, minSize = 11,
		Size = UDim2.new(1, -54, 0, 24), Position = UDim2.fromOffset(14, 6),
	}, face)
	els.icon = Ui.icon("quests", 22, nil, face)
	els.icon.AnchorPoint = Vector2.new(1, 0)
	els.icon.Position = UDim2.new(1, -12, 0, 7)
	els.icon.ZIndex = 5
	els.rows = {}
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, face)
	hit.Activated:Connect(onTap)
	Motion.press(hit, { face = holder })
	ClientState.onChanged("quests", QuestChip.refresh)
	ClientState.onChanged("stats", QuestChip.refresh)
	task.spawn(function()
		-- the countdown and the midnight rotation need a re-read now and then even when no patch arrives
		while true do
			task.wait(30)
			QuestChip.refresh()
		end
	end)
end

-- Place the chip in its block rect (design px); an empty rect hides it.
function QuestChip.applyLayout(info: any, r: { x: number, y: number, w: number, h: number }?)
	if not els.holder then
		return
	end
	rect = if r and r.h > 0 then r else nil
	phone = info.form == "phone"
	-- QA ui7b N20: the quest icon is at least 20 pt on screen (it measured 18)
	local is = math.max(22, math.ceil(21 / info.scale))
	els.icon.Size = UDim2.fromOffset(is, is)
	if rect then
		els.holder.Size = UDim2.fromOffset(rect.w, rect.h)
		els.holder.Position = UDim2.fromOffset(0, 0)
		els.holder.AnchorPoint = Vector2.zero
	end
	lastKey = ""
	QuestChip.refresh()
end

function QuestChip.refresh()
	if not els.holder then
		return
	end
	local view = QuestAdapter.view()
	local st = QuestAdapter.chipState(view)
	local r = rect
	if st == "hidden" or not r then
		els.holder.Visible = false
		return
	end
	els.holder.Visible = true
	local label: string
	if st == "claim" then
		label = Copy.quests.chipClaim
	elseif st == "alldone" then
		label = Copy.quests.chipAllDone .. "  " .. QuestAdapter.countdownText(view)
	else
		label = QuestModel.chipLabel(Copy.quests.chip, view)
	end
	-- rebuild rows only when something visible changed
	local parts = { st, label, tostring(r.w), tostring(r.h) }
	for _, row in view.rows do
		table.insert(parts, row.id .. ":" .. row.progress .. ":" .. tostring(row.done) .. ":" .. tostring(row.expired))
	end
	local key = table.concat(parts, "|")
	if key == lastKey then
		return
	end
	local firstShow = lastKey == ""
	lastKey = key
	els.title.Text = label
	els.title.TextColor3 = Ui.rgb(if st == "claim" then C.coin else C.white)
	els.icon.Visible = true
	if not firstShow and st == "claim" then
		Motion.punch(els.holder, 0.08)
	end
	clearRows()
	if phone then
		els.title.Position = UDim2.fromOffset(14, math.floor((r.h - 24) / 2))
		els.icon.Position = UDim2.new(1, -12, 0.5, -11)
		return
	end
	els.title.Position = UDim2.fromOffset(14, 6)
	els.icon.Position = UDim2.new(1, -12, 0, 7)
	local y = Layout.QUEST_HEADER_H
	for i, row in view.rows do
		if i > 3 then
			break
		end
		local rowHolder = Ui.make("Frame", { Name = "Row" .. i, BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, Layout.QUEST_ROW_H), Position = UDim2.fromOffset(12, y), ZIndex = 5, Active = false }, els.face)
		local right = if row.done then Copy.quests.claim else QuestAdapter.progressText(row)
		local rightLabel = Ui.text({
			text = right, type = "label", colour = if row.done then C.coin else C.muted, align = Enum.TextXAlignment.Right, fit = true, minSize = 10,
			Size = UDim2.new(0, 64, 0, 16), Position = UDim2.new(1, -64, 0, 0), ZIndex = 6,
		}, rowHolder)
		rightLabel.Name = "Right"
		-- QA ui7b N6: "Catch a new species..." was cut at one line. The row text may wrap to two lines and shrinks to fit
		-- them (TextScaled under a size cap), never trailing dots.
		local text = Ui.text({
			text = QuestAdapter.text(row), type = "label", colour = if row.done then C.coin elseif row.expired then C.muted else C.white, align = Enum.TextXAlignment.Left,
			wrapped = true, scaled = true, Size = UDim2.new(1, -70, 0, Layout.QUEST_ROW_H - 9), Position = UDim2.fromOffset(0, -1), ZIndex = 6,
		}, rowHolder)
		text.Name = "Text"
		text.TextTruncate = Enum.TextTruncate.None
		-- QA ui7c M1: the readable floor kept two lines too tall for the row, so the second was clipped; two lines
		-- of a smaller size beat a clipped one
		local cap = text:FindFirstChildOfClass("UITextSizeConstraint")
		if cap then
			cap.MinTextSize = 8
		end
		local bar = Ui.progress(rowHolder, { height = 6, variant = if row.done then "gold" else "good", ratio = if row.expired then 0 else row.ratio, stroke = 0 })
		bar.frame.Position = UDim2.new(0, 0, 1, -7)
		bar.frame.ZIndex = 6
		table.insert(els.rows, { holder = rowHolder })
		y += Layout.QUEST_ROW_H + 4
	end
	tick += 1
end

return QuestChip
