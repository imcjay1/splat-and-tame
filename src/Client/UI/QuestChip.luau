--!strict
-- HUD quest tracker under the objective plate. Phones show one pill ("Quests 2/9", gold "Claim reward" when something
-- is finished); tablets and desktop show a header and the three quests. Any tap opens the Quests panel, where claiming
-- happens. Hidden until the player has done the opening goals. Roblox runtime; the state, text and numbers are
-- QuestModel (Lune-tested).
-- Owner, 15 Dec: the cream card with outlined yellow and white text broke the book ("no outlined text on paper") and
-- looked cheap. It is now a navy HUD plate like the objective's: each row is the quest's 3D icon, its line in plain
-- white, the count in soft grey and a thin bar; a finished quest shows a small green Claim pill.

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local QuestAdapter = require(script.Parent.QuestAdapter)
local QuestModel = require(script.Parent.QuestModel)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local A = Theme7.accent

local QuestChip = {}

local els: any = {}
local rect: { x: number, y: number, w: number, h: number }? = nil
local phone = true
local scale = 1
local lastKey = ""
local tick = 0

local function clearRows()
	for _, r in els.rows or {} do
		r.holder:Destroy()
	end
	els.rows = {}
end

function QuestChip.build(parent: Instance, onTap: () -> ())
	local holder, face = Ui.plate({ Name = "QuestChip" }, parent)
	els.holder, els.face = holder, face
	holder.Visible = false
	els.title = Ui.text({
		Name = "Title", text = "", type = "heading", align = Enum.TextXAlignment.Left, ZIndex = 5, fit = true, minSize = 11,
		Size = UDim2.new(1, -54, 0, 22), Position = UDim2.fromOffset(14, 5),
	}, face)
	els.icon = Ui.icon("quests", 22, nil, face)
	els.icon.AnchorPoint = Vector2.new(1, 0)
	els.icon.Position = UDim2.new(1, -12, 0, 5)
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
	scale = info.scale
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

-- One quest row: 3D icon, the line (white, no outline, up to two lines), the count or a green Claim pill, a thin bar.
local function buildRow(row: QuestModel.Row, i: number, y: number): Frame
	local H = Layout.QUEST_ROW_H
	local rowHolder = Ui.make("Frame", { Name = "Row" .. i, BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, H), Position = UDim2.fromOffset(12, y), ZIndex = 5, Active = false }, els.face)
	local is = math.max(20, math.ceil(20 / scale))
	local icon = Ui.icon(row.icon, is, nil, rowHolder)
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 0, 0.5, -2)
	icon.ZIndex = 6
	if row.expired then
		(icon :: any).ImageTransparency = 0.5
	end
	local textX = is + 8
	local rightW = 52
	if row.done then
		-- the Claim state: a small green pill (the whole card is the tap target; it opens Quests to claim)
		local pill, pillFace = Ui.surface({ Name = "Claim", radius = Theme7.radius.pill, elevation = 1, fill = "green", stroke = Theme7.outline.thin, ZIndex = 6 }, rowHolder)
		pill.AnchorPoint = Vector2.new(1, 0.5)
		pill.Position = UDim2.new(1, 0, 0.5, -2)
		pill.Size = UDim2.fromOffset(rightW, H - 12)
		local label = Ui.text({ Name = "Label", text = Copy.quests.claim, font = "heavy", type = "micro", fit = true, minSize = 9, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), ZIndex = 7 }, pillFace)
		label.Active = false
	else
		local right = Ui.text({
			Name = "Right", text = QuestAdapter.progressText(row), type = "label", colour = A.grey.top, outline = false,
			align = Enum.TextXAlignment.Right, fit = true, minSize = 9, Size = UDim2.new(0, rightW, 0, 16), Position = UDim2.new(1, -rightW, 0.5, -10), ZIndex = 6,
		}, rowHolder)
		right.Active = false
	end
	-- QA ui7b N6 / ui7c M1: the line may wrap to two lines and shrinks to fit them, never trailing dots
	local text = Ui.text({
		Name = "Text", text = QuestAdapter.text(row), type = "label", colour = if row.expired then A.grey.top else Theme7.colours.white,
		outline = false, align = Enum.TextXAlignment.Left, wrapped = true, scaled = true,
		Size = UDim2.new(1, -(textX + rightW + 6), 0, H - 8), Position = UDim2.fromOffset(textX, 0), ZIndex = 6,
	}, rowHolder)
	text.TextTruncate = Enum.TextTruncate.None
	local cap = text:FindFirstChildOfClass("UITextSizeConstraint")
	if cap then
		cap.MinTextSize = 8
	end
	local bar = Ui.progress(rowHolder, { height = 4, variant = if row.done then "gold" else "good", ratio = if row.expired then 0 else row.ratio, stroke = 0, onPlate = true })
	bar.frame.Position = UDim2.new(0, textX, 1, -4)
	bar.frame.Size = UDim2.new(1, -(textX + rightW + 6), 0, 4)
	bar.frame.ZIndex = 6
	return rowHolder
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
	els.title.TextColor3 = Ui.rgb(if st == "claim" then A.gold.base else Theme7.colours.white)
	els.icon.Visible = true
	if not firstShow and st == "claim" then
		Motion.punch(els.holder, 0.08)
	end
	clearRows()
	if phone then
		els.title.Position = UDim2.fromOffset(14, math.floor((r.h - 22) / 2))
		els.icon.Position = UDim2.new(1, -12, 0.5, -11)
		return
	end
	els.title.Position = UDim2.fromOffset(14, 5)
	els.icon.Position = UDim2.new(1, -12, 0, 5)
	local y = Layout.QUEST_HEADER_H
	for i, row in view.rows do
		if i > 3 then
			break
		end
		table.insert(els.rows, { holder = buildRow(row, i, y) })
		y += Layout.QUEST_ROW_H + 4
	end
	tick += 1
end

return QuestChip
