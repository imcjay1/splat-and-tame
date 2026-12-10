--!strict
-- The tier word ("COMMON" ... "SECRET") on a dark backing plate, with an ink stroke and a bright gradient fill.
-- Colours come from TierStyle (pure, contrast-tested). Roblox runtime.

local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local TierStyle = require(script.Parent.TierStyle)
local Ui = require(script.Parent.UiKit)

local TierWord = {}

export type Word = { holder: Frame, plate: Frame, label: TextLabel, rim: UIStroke }

local function colourSeq(stops: { { number } }): ColorSequence
	local pts: { ColorSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(pts, ColorSequenceKeypoint.new(s[1], Ui.rgb(s[2])))
	end
	return ColorSequence.new(pts)
end

-- Gradient fill plus ink stroke on any label. Mythic spins and Secret sweeps (both stay still in reduced motion,
-- because Motion.loop skips them). Safe to call again with another rarity.
function TierWord.styleLabel(label: TextLabel, rarityId: string, size: number?)
	local row = (Theme.rarity :: any)[rarityId] or (Theme.rarity :: any).Common
	local old = label:FindFirstChild("TierGradient")
	if old then
		Motion.cancelAll(old)
		old:Destroy()
	end
	label.TextColor3 = Color3.new(1, 1, 1)
	local aurora = row.animated == "aurora"
	local g = Ui.make("UIGradient", {
		Name = "TierGradient", Color = colourSeq(TierStyle.textStops(row)),
		Rotation = if aurora or row.animated == "mythic" then 0 else 90,
		Offset = if aurora then Vector2.new(-1, 0) else Vector2.zero,
	}, label)
	if row.animated == "mythic" then
		Motion.loop(g, Theme.recipes.mythic.spinSeconds, "linear", { Rotation = 360 }, false)
	elseif aurora then
		Motion.loop(g, Theme.recipes.aurora.sweepSeconds, "sine", { Offset = Vector2.new(1, 0) }, true)
	end
	local stroke: UIStroke = label:FindFirstChildOfClass("UIStroke") or Ui.stroke(label, 3, Theme.colours.ink)
	stroke.Thickness = TierStyle.strokeFor(size or label.TextSize)
	stroke.Color = Ui.rgb(Theme.colours.ink)
end

-- props: Name, Size (holder), Position, AnchorPoint, ZIndex, LayoutOrder, size (glyph px), text, rarity.
function TierWord.build(parent: Instance, props: { [string]: any }): Word
	local size: number = props.size or 26
	local holder = Ui.make("Frame", {
		Name = props.Name or "TierWord", BackgroundTransparency = 1, BorderSizePixel = 0, Active = false,
		Size = props.Size or UDim2.new(1, 0, 0, size + 12), Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero, ZIndex = props.ZIndex or 1, LayoutOrder = props.LayoutOrder or 0,
	}, parent)
	local plate = Ui.make("Frame", {
		Name = "Plate", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = holder.ZIndex, Active = false,
	}, holder)
	Ui.pill(plate)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }, plate)
	local rim = Ui.stroke(plate, 2, Theme.colours.ink)
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local label = Ui.text({
		Name = "Label", text = props.text or "", size = size, Size = UDim2.fromScale(0, 1), ZIndex = holder.ZIndex + 1,
	}, plate)
	label.AutomaticSize = Enum.AutomaticSize.X
	local w: Word = { holder = holder, plate = plate, label = label, rim = rim }
	TierWord.set(w, props.rarity or "Common", props.text)
	return w
end

-- Re-skin for another rarity (and optionally new text).
function TierWord.set(w: Word, rarityId: string, text: string?)
	local row = (Theme.rarity :: any)[rarityId] or (Theme.rarity :: any).Common
	local plate = TierStyle.plate(row)
	local grad = w.plate:FindFirstChild("PlateGradient")
	if grad then
		grad:Destroy()
	end
	local g = Ui.gradient(w.plate, plate.top, plate.bottom, 90)
	g.Name = "PlateGradient"
	w.rim.Color = Ui.rgb(plate.rim)
	w.rim.Transparency = 0.15
	if text then
		w.label.Text = text
	end
	TierWord.styleLabel(w.label, rarityId, w.label.TextSize)
end

return TierWord
