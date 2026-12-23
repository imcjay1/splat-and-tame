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
local formNow = "desktop"
local lastKey = ""
local tick = 0
local onWidth: ((number) -> ())? = nil -- Hud widens the quest block (a clipping CanvasGroup) to match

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

-- `fn(w)` runs whenever the tracker settles on a width (design px), so the block around it can match.
function QuestChip.setOnWidth(fn: (number) -> ())
	onWidth = fn
end

-- Middle-anchored: the hover lift and the claim punch scale the card, and from a corner pivot all of that growth went right
-- and down, past the edge of the block that clips it (Cameron, 23 Dec: the Claim button was cut off).
local function seat(w: number, h: number)
	els.holder.AnchorPoint = Vector2.new(0.5, 0.5)
	els.holder.Position = UDim2.fromOffset(w / 2, h / 2)
	els.holder.Size = UDim2.fromOffset(w, h)
end

-- Place the chip in its block rect (design px); an empty rect hides it.
function QuestChip.applyLayout(info: any, r: { x: number, y: number, w: number, h: number }?)
	if not els.holder then
		return
	end
	rect = if r and r.h > 0 then r else nil
	els.info = info
	phone = info.form == "phone"
	scale = info.scale
	formNow = info.form
	-- QA ui7b N20: the quest icon is at least 20 pt on screen (it measured 18)
	local is = math.max(22, math.ceil(21 / info.scale))
	els.icon.Size = UDim2.fromOffset(is, is)
	if rect then
		seat(rect.w, rect.h)
	end
	lastKey = ""
	QuestChip.refresh()
end

-- One quest row (ui8 A9): the quest's 3D icon, its line in white `label` with no stroke, the count right-aligned in a
-- light value colour, and a 12 px compact bar under the line. A claimable row shows a small gold Claim button (ink
-- label) in place of its count, and nothing else changes colour.
local function buildRow(row: QuestModel.Row, i: number, y: number): Frame
	local H = Layout.QUEST_ROW_H
	local rowHolder = Ui.make("Frame", { Name = "Row" .. i, BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, H), Position = UDim2.fromOffset(12, y), ZIndex = 5, Active = false }, els.face)
	local is = math.max(24, math.ceil(24 / scale))
	local icon = Ui.icon(row.icon, is, nil, rowHolder)
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 0, 0.5, 0)
	icon.ZIndex = 6
	if row.expired then
		(icon :: any).ImageTransparency = 0.5
	end
	local textX = is + 8
	local rightW = Layout.questCounterW(Theme7.type("label", formNow, scale))
	local lineH = H - 12 - 4 -- the line above, the 12 px bar below
	local labelSize = Theme7.type("label", formNow, scale)
	if row.done then
		local pill, pillFace = Ui.surface({ Name = "Claim", radius = Theme7.radius.chip, elevation = 1, fill = "gold", stroke = Theme7.outline.thin, ZIndex = 6 }, rowHolder)
		pill.AnchorPoint = Vector2.new(1, 0.5)
		pill.Position = UDim2.new(1, 0, 0.5, 0)
		pill.Size = UDim2.fromOffset(rightW, math.min(H - 6, math.ceil(28 / scale)))
		local label = Ui.text({ Name = "Label", text = Copy.quests.claim, font = "heavy", size = labelSize, ink = true, fit = true, minSize = 10, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), ZIndex = 7 }, pillFace)
		label.Active = false
	else
		local right = Ui.text({
			Name = "Right", text = QuestAdapter.progressText(row), font = "hero", size = labelSize, colour = A.gold.top, outline = false,
			align = Enum.TextXAlignment.Right, fit = true, minSize = 10, Size = UDim2.new(0, rightW, 0, lineH), Position = UDim2.new(1, -rightW, 0, 0), ZIndex = 6,
		}, rowHolder)
		right.Active = false
	end
	-- QA ui7b N6 / ui7c M1: the line shrinks to fit (two lines at most), never trailing dots
	local text = Ui.text({
		Name = "Text", text = QuestAdapter.text(row), size = labelSize, font = "bodyBold", colour = if row.expired then A.grey.top else Theme7.colours.white,
		outline = false, align = Enum.TextXAlignment.Left, wrapped = true, scaled = true,
		Size = UDim2.new(1, -(textX + rightW + 6), 0, lineH), Position = UDim2.fromOffset(textX, 0), ZIndex = 6,
	}, rowHolder)
	text.TextTruncate = Enum.TextTruncate.None
	local cap = text:FindFirstChildOfClass("UITextSizeConstraint")
	if cap then
		cap.MinTextSize = 10
	end
	local bar = Ui.progress(rowHolder, { height = 12, variant = if row.done then "gold" else "good", ratio = if row.expired then 0 else row.ratio, stroke = Theme7.outline.thin, onPlate = true })
	bar.frame.Position = UDim2.new(0, textX, 1, -14)
	bar.frame.Size = UDim2.new(1, -(textX + (if row.done then rightW + 6 else 0)), 0, 12)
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
	-- live1: width fits the longest line plus the fixed count column, capped (Layout.questWidthFor)
	local okW, need = pcall(function(): number
		local TextService = game:GetService("TextService")
		local labelSize = Theme7.type("label", formNow, scale)
		local widest = 0
		for i, row in view.rows do
			if i > 3 then
				break
			end
			local v = TextService:GetTextSize(QuestAdapter.text(row), labelSize, Enum.Font.GothamBold, Vector2.new(4000, 200))
			widest = math.max(widest, v.X)
		end
		local is = math.max(24, math.ceil(24 / scale))
		return 24 + is + 8 + widest + 6 + Layout.questCounterW(labelSize)
	end)
	if okW and rect then
		local w = if els.info then Layout.questWidthFor(els.info, rect.x, rect.w, need) else rect.w
		seat(w, rect.h)
		-- boardq2: the holder sits in a CanvasGroup block that clips to its own size; grow the block with it
		if onWidth then
			onWidth(w)
		end
	end
	tick += 1
end

return QuestChip
