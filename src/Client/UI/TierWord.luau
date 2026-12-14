--!strict
-- The tier word ("COMMON" ... "SECRET") in the Paintbox look (pass 7, docs/ui_brand.md 2 and 6). Roblox runtime;
-- colours from TierStyle (pure, tested) on Theme7.rarity.
--   chip  (default) the word on a block in the tier gradient with the ink outline: the reveal card and other cards
--   bare  the reveal's big centre word: no plate, the tier gradient in the glyphs and the ink stroke for its size

local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local TierStyle = require(script.Parent.TierStyle)
local Ui = require(script.Parent.UiKit)

local TierWord = {}

export type Word = { holder: Frame, plate: Frame, label: TextLabel, rim: UIStroke, bare: boolean }

local function colourSeq(stops: { { number } }): ColorSequence
	local pts: { ColorSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(pts, ColorSequenceKeypoint.new(s[1], Ui.rgb(s[2])))
	end
	return ColorSequence.new(pts)
end

local function rowFor(rarityId: string): any
	return (Theme7.rarity :: any)[rarityId] or (Theme7.rarity :: any).Common
end

local function ensureStroke(label: TextLabel, thickness: number)
	local stroke: UIStroke = label:FindFirstChildOfClass("UIStroke") or Ui.stroke(label, thickness, Theme7.colours.ink)
	stroke.Thickness = thickness
	stroke.Color = Ui.rgb(Theme7.colours.ink)
	stroke.Enabled = thickness > 0
end

-- Tier gradient in the glyphs plus the ink stroke on any label (the bare word). Mythic spins and Secret sweeps; both
-- stay still in reduced motion because Motion.loop skips them. Safe to call again with another rarity.
function TierWord.styleLabel(label: TextLabel, rarityId: string, size: number?)
	local row = rowFor(rarityId)
	local old = label:FindFirstChild("TierGradient")
	if old then
		Motion.cancelAll(old)
		old:Destroy()
	end
	label.TextColor3 = Color3.new(1, 1, 1)
	local aurora = row.animated == "aurora"
	local g = Ui.make("UIGradient", {
		Name = "TierGradient", Color = colourSeq(TierStyle.wordStops(row, Theme7.recipes)),
		Rotation = if aurora or row.animated == "mythic" then 0 else 90,
		Offset = if aurora then Vector2.new(-1, 0) else Vector2.zero,
	}, label)
	if row.animated == "mythic" then
		Motion.loop(g, Theme7.recipes.mythic.spinSeconds, "linear", { Rotation = 360 }, false)
	elseif aurora then
		Motion.loop(g, Theme7.recipes.aurora.sweepSeconds, "sine", { Offset = Vector2.new(1, 0) }, true)
	end
	ensureStroke(label, TierStyle.strokeFor7(size or label.TextSize))
end

-- props: Name, Size (holder), Position, AnchorPoint, ZIndex, LayoutOrder, size (glyph px), text, rarity, bare.
function TierWord.build(parent: Instance, props: { [string]: any }): Word
	local size: number = props.size or 26
	local holder = Ui.make("Frame", {
		Name = props.Name or "TierWord", BackgroundTransparency = 1, BorderSizePixel = 0, Active = false,
		Size = props.Size or UDim2.new(1, 0, 0, size + 14), Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero, ZIndex = props.ZIndex or 1, LayoutOrder = props.LayoutOrder or 0,
	}, parent)
	local bare = props.bare == true
	local plate = Ui.make("Frame", {
		Name = "Plate", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = if bare then 1 else 0,
		BorderSizePixel = 0, ZIndex = holder.ZIndex, Active = false,
	}, holder)
	Ui.corner(plate, Theme7.radius.chip)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, if bare then 0 else 14), PaddingRight = UDim.new(0, if bare then 0 else 14) }, plate)
	local rim = Ui.stroke(plate, if bare then 0 else Theme7.outline.normal, Theme7.colours.ink)
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Enabled = not bare
	local label = Ui.text({
		Name = "Label", text = props.text or "", size = size, font = "hero", Size = UDim2.fromScale(0, 1), ZIndex = holder.ZIndex + 1,
	}, plate)
	label.AutomaticSize = Enum.AutomaticSize.X
	local w: Word = { holder = holder, plate = plate, label = label, rim = rim, bare = bare }
	TierWord.set(w, props.rarity or "Common", props.text)
	return w
end

-- Re-skin for another rarity (and optionally new text).
function TierWord.set(w: Word, rarityId: string, text: string?)
	local row = rowFor(rarityId)
	if text then
		w.label.Text = text
	end
	local grad = w.plate:FindFirstChild("PlateGradient")
	if grad then
		grad:Destroy()
	end
	if w.bare then
		TierWord.styleLabel(w.label, rarityId, w.label.TextSize)
		return
	end
	-- the chip: tier gradient face, ink outline, ink or white-stroked label
	local chip = TierStyle.chip(row)
	local g = Ui.gradient(w.plate, chip.top, chip.bottom, 90)
	g.Name = "PlateGradient"
	w.rim.Color = Ui.rgb(Theme7.colours.ink)
	w.rim.Transparency = 0
	local old = w.label:FindFirstChild("TierGradient")
	if old then
		Motion.cancelAll(old)
		old:Destroy()
	end
	w.label.TextColor3 = Ui.rgb(chip.label)
	ensureStroke(w.label, if chip.stroked then TierStyle.strokeFor7(w.label.TextSize) else 0)
end

return TierWord
