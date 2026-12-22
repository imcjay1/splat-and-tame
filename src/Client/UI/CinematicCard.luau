--!strict
-- What the unlock moment shows on screen, as one composed piece: a paint splat, the tier word, a paper ribbon that opens
-- from its middle, the pet's name popping in letter by letter, a NEW stamp, then odds and income as plates. Paintbox
-- look (Theme7), Motion for every movement, nothing empty and nothing overlapping (CinematicLayout).
--   sticker  small, rides above the animal's head; the tier word is a tag on the ribbon's top edge
--   stage    full screen; the tier word is the hero face on its own splat, the ribbon has tails
-- Built for one reveal and destroyed after it. Cinematics calls the beats; nothing here keeps time. Roblox runtime.

local ContentProvider = game:GetService("ContentProvider")
local TextService = game:GetService("TextService")

local Assets = require(script.Parent.Assets) :: any
local CardFxSpec = require(script.Parent.CardFxSpec)
local CinematicLayout = require(script.Parent.CinematicLayout)
local Copy = require(script.Parent.Copy) :: any
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local TierArt = require(script.Parent.TierArt)
local TierWord = require(script.Parent.TierWord)
local Ui: any = require(script.Parent.UiKit)

local CinematicCard = {}

export type Spec = {
	stage: boolean,
	rarity: string, -- rarity id
	tier: string, -- its display name
	name: string,
	isNew: boolean,
	guaranteed: boolean,
	odds: number?, -- one in n, or nil for no odds plate
	income: string?, -- "+2.5/s"
	note: string?, -- instead of the income: pen full, an Alpha
	finish: string?,
	luck: string?, -- "Gold" | "Rainbow" | "Cosmic": the word is that tier, in its own colours
}
export type Card = {
	width: number, height: number, -- of the sticker, design px
	word: () -> (), ribbon: () -> (), name: () -> (), stamp: () -> (), odds: () -> (), income: () -> (), shine: () -> (),
	out: () -> (),
	place: (x: number, y: number) -> (), -- sticker: its top left
	layout: (l: CinematicLayout.Stage) -> (), -- stage
	span: () -> { top: number, bottom: number }?, -- screen px, while it is up
	destroy: () -> (),
}

-- Paint art is asked for once, early, so the first splat of the session is not a blank square.
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync({ Assets.splat.id })
	end)
end)

local function rarityRow(id: string): any
	return (Theme7.rarity :: any)[id] or Theme7.rarity.Common
end

-- A UIScale of our own, so a beat can start an element at nothing without touching Motion's.
local function scaler(inst: Instance, from: number): UIScale
	return Ui.make("UIScale", { Name = "Beat", Scale = from }, inst)
end

local function splat(parent: Instance, w: number, h: number, hex: number, z: number, cell: number): (GuiObject, UIScale)
	local inst: any
	if Assets.isReal(Assets.splat.id) then
		local c = Assets.cell(Assets.splat, (cell - 1) % Assets.splat.count + 1)
		inst = Ui.make("ImageLabel", {
			Name = "Splat", BackgroundTransparency = 1, Image = Assets.splat.id, ImageRectOffset = Vector2.new(c[1], c[2]),
			ImageRectSize = Vector2.new(c[3], c[4]), ImageColor3 = Ui.rgb(hex), ScaleType = Enum.ScaleType.Stretch,
		}, parent)
	else
		inst = Ui.frame({ Name = "Splat", BackgroundColor3 = Ui.rgb(hex) }, parent)
		Ui.pill(inst)
		h *= 0.6
	end
	inst.AnchorPoint = Vector2.new(0.5, 0.5)
	inst.Position = UDim2.fromScale(0.5, 0.5)
	inst.Size = UDim2.fromOffset(w, h)
	inst.ZIndex = z
	inst.Active = false
	return inst, scaler(inst, 0)
end

-- Width of a text in design px. A label's TextBounds are not ready in the frame it is made (seen in Studio: LEGENDARY
-- with its letters on top of each other), so TextService measures each text once at 100 px and the answer is kept.
local widthAt100: { [string]: number } = {}
local function measure(_parent: Instance, text: string, size: number, font: string, _scale: number): number
	local key = font .. ":" .. text
	local w = widthAt100[key]
	if not w then
		local ok, bounds = pcall(function()
			local params = Instance.new("GetTextBoundsParams")
			params.Text = text
			params.Font = Ui.fontFace(font)
			params.Size = 100
			params.Width = 10000
			return TextService:GetTextBoundsAsync(params)
		end)
		if not ok or bounds.X < 1 then
			return #text * size * 0.58
		end
		w = bounds.X
		widthAt100[key] = w
	end
	return w * size / 100
end

type Letter = { label: TextLabel, scale: UIScale }

-- One word as separate letters, so each can pop. dress styles a label once it exists.
local function letters(parent: Instance, text: string, size: number, font: string, maxW: number, scale: number, z: number, dress: (TextLabel, number) -> ()): ({ Letter }, number)
	local chars = string.split(if font == "hero" then string.upper(text) else text, "")
	local widths: { number } = {}
	for i, ch in chars do
		widths[i] = if ch == " " then size * 0.3 else measure(parent, ch, size, font, scale) + (if font == "hero" then size * 0.04 else 0)
	end
	local at, total, k = CinematicLayout.letters(widths, maxW)
	local px = math.floor(size * k)
	local out: { Letter } = {}
	for i, ch in chars do
		if ch ~= " " then
			local l: TextLabel = Ui.text({
				Name = "Letter" .. i, text = ch, size = px, font = font, outline = false, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, at[i], 0.5, 0), Size = UDim2.fromOffset(px * 1.6, px * 1.5), ZIndex = z,
			}, parent)
			dress(l, px)
			table.insert(out, { label = l, scale = scaler(l, 0) })
		end
	end
	return out, total
end

-- Letters one after another: from big to size (a slam) or from nothing (a pop). Reduced motion: they are simply there.
local function popLetters(list: { Letter }, gap: number, from: number)
	for i, l in list do
		local wait = (i - 1) * gap
		if Motion.isReduced() then
			l.scale.Scale = 1
		elseif from > 1 then
			task.delay(wait, function()
				if l.label.Parent then
					l.scale.Scale = from
					Motion.tween(l.scale, 0.15, "backIn", { Scale = 1 })
				end
			end)
		else
			Motion.tween(l.scale, 0.24, "back", { Scale = 1 }, wait)
		end
	end
end

type Ribbon = { holder: Frame, clip: Frame, face: Frame, names: Frame, tails: { Frame }, w: number, h: number }

local function buildRibbon(parent: Instance, w: number, h: number, row: any, tails: boolean, z: number): Ribbon
	local edge = Theme7.edge.card
	local ink = Theme7.outline.normal
	local holder = Ui.make("Frame", { Name = "Ribbon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, h + edge), ZIndex = z, Active = false }, parent)
	local ends: { Frame } = {}
	if tails then
		for _, side in { -1, 1 } do
			local t = Ui.frame({
				Name = "Tail", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(46, h * 0.72), Position = UDim2.new(0.5, 0, 0.5, h * 0.16),
				BackgroundColor3 = Ui.rgb(row.bottom), ZIndex = 1, Rotation = side * -4, Active = false, Visible = false,
			}, holder)
			Ui.corner(t, 6)
			Ui.stroke(t, ink, Theme7.colours.ink)
			table.insert(ends, t)
		end
	end
	-- the window the ribbon is seen through opens from the middle; the paper itself never changes size
	local clip = Ui.make("Frame", {
		Name = "Window", BackgroundTransparency = 1, ClipsDescendants = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 0, 1, ink * 2 + 2), ZIndex = 2, Active = false,
	}, holder)
	local block = Ui.frame({
		Name = "Block", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h + edge),
		BackgroundColor3 = Ui.rgb(row.edge), ZIndex = 1, Active = false,
	}, clip)
	Ui.corner(block, Theme7.radius.button)
	Ui.stroke(block, ink, Theme7.colours.ink)
	local face = Ui.frame({ Name = "Face", Size = UDim2.new(1, 0, 1, -edge), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2, Active = false }, block)
	Ui.corner(face, Theme7.radius.button)
	Ui.gradient(face, Theme7.colours.card, Theme7.colours.paper, 90)
	-- a stripe of the tier's own paint along the top of the paper
	local stripe = Ui.frame({ Name = "Stripe", Size = UDim2.new(1, -16, 0, 4), Position = UDim2.fromOffset(8, 4), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3, Active = false }, face)
	Ui.pill(stripe)
	Ui.gradient(stripe, row.top, row.bottom, 0)
	local names = Ui.make("Frame", { Name = "Name", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -edge), Position = UDim2.fromOffset(0, 2), ZIndex = 4, Active = false }, holder)
	return { holder = holder, clip = clip, face = face, names = names, tails = ends, w = w, h = h }
end

local function openRibbon(r: Ribbon)
	local full = UDim2.new(1, Theme7.outline.normal * 2 + 2, 1, Theme7.outline.normal * 2 + 2)
	if Motion.isReduced() then
		r.clip.Size = full
	else
		Motion.tween(r.clip, 0.26, "back", { Size = full })
	end
	for i, t in r.tails do
		local side = if i == 1 then -1 else 1
		t.Visible = true
		Motion.tween(t, 0.3, "back", { Position = UDim2.new(0.5, side * (r.w / 2 + 12), 0.5, r.h * 0.16) }, 0.08)
	end
end

type Plate = { holder: GuiObject, scale: UIScale, label: TextLabel, w: number }

local function plate(parent: Instance, text: string, icon: string?, colour: number, h: number, scale: number): Plate
	local size = if h >= 32 then 17 else 15
	local iconW = if icon then size + 7 else 0
	local w = math.ceil(measure(parent, text, size, "display", scale)) + iconW + 24
	local holder, face = Ui.surface({
		Name = "Plate", Size = UDim2.fromOffset(w, h), AnchorPoint = Vector2.new(0.5, 0.5), fill = "plate", radius = Theme7.radius.chip, elevation = 1, gloss = false,
	}, parent)
	if icon then
		local ic = Ui.icon(icon, size + 4, colour, face)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 10, 0.5, 0)
		ic.ZIndex = 5
	end
	local label = Ui.text({
		Name = "Label", text = text, size = size, font = "display", colour = colour, outline = false, Size = UDim2.new(1, -20 - iconW, 1, 0),
		Position = UDim2.fromOffset(10 + iconW, 0), fit = true, ZIndex = 5,
	}, face)
	return { holder = holder, scale = scaler(holder, 0), label = label, w = w }
end

-- The light that travels round a rare card's edge (CardFx), on the ribbon too, so the two belong together.
local function ribbonRim(face: Frame, rarity: string, luck: string?)
	local look = CardFxSpec.look(rarity)
	local rim: any = if luck then TierArt.look[luck].rim else look.rim
	if not rim then
		return
	end
	local f = Ui.make("Frame", { Name = "Rim", BackgroundTransparency = 1, Active = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -5, 1, -5), ZIndex = 5 }, face)
	Ui.corner(f, math.max(Theme7.radius.button - 2, 2))
	local st = Ui.stroke(f, 3, 0xFFFFFF)
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	TierArt.gradient(st, rim, 0, if luck then 3 else look.rimSeconds)
end

local function popScale(s: UIScale, delay: number?)
	if Motion.isReduced() then
		s.Scale = 1
	else
		Motion.tween(s, 0.26, "back", { Scale = 1 }, delay)
	end
end

-- parent: the design-px root. scale: the UIScale on it. maxW: design px across.
function CinematicCard.open(parent: Instance, spec: Spec, scale: number, maxW: number, l: CinematicLayout.Stage): Card
	local row = rarityRow(spec.rarity)
	if spec.luck then
		row = TierArt.row(spec.luck, row)
	end
	local root = Ui.make("Frame", { Name = "Moment", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Active = false }, parent)
	local stage = spec.stage

	------------------------------------------------------------------ plates (measured first: a sticker grows to hold them)
	local chipH = if stage then CinematicLayout.CHIP_H else 28
	local plates = Ui.make("Frame", { Name = "Plates", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, chipH), ZIndex = 6, Active = false }, root)
	local list: { Plate } = {}
	local oddsPlate: Plate? = nil
	local incomePlate: Plate? = nil
	if spec.finish then
		table.insert(list, plate(plates, spec.finish, "sparkle", row.onDark, chipH, scale))
	end
	local finishPlate = list[1]
	if spec.odds then
		local p = plate(plates, Format.odds(spec.odds), nil, Theme7.accent.gold.top, chipH, scale)
		oddsPlate = p
		table.insert(list, p)
	end
	if spec.note then
		incomePlate = plate(plates, spec.note, nil, Theme7.accent.orange.top, chipH, scale)
	elseif spec.income then
		incomePlate = plate(plates, spec.income, "coin", 0xFFFFFF, chipH, scale)
	end
	if incomePlate then
		table.insert(list, incomePlate)
	end
	local platesW = 0
	for i, p in list do
		platesW += p.w + (if i > 1 then 8 else 0)
	end
	local x = -platesW / 2
	for _, p in list do
		p.holder.Position = UDim2.new(0.5, x + p.w / 2, 0.5, 0)
		x += p.w + 8
	end
	local room = if stage then l.chips.w else maxW - 24
	Ui.make("UIScale", { Name = "Fit", Scale = math.min(1, room / math.max(platesW, 1)) }, plates)

	------------------------------------------------------------------ ribbon and name
	local nameSize = if stage then l.nameSize else 24
	local ribbonW: number, ribbonH: number
	if stage then
		ribbonW, ribbonH = l.ribbon.w, l.ribbon.h
	else
		ribbonH = 40
		local want = measure(root, spec.name, nameSize, "display", scale) + 40
		ribbonW = math.clamp(want, 132, math.min(260, maxW - 32))
	end
	local ribbon = buildRibbon(root, ribbonW, ribbonH, row, stage, 4)
	if stage then
		ribbonRim(ribbon.face, spec.rarity, spec.luck)
	end
	local nameLetters = letters(ribbon.names, spec.name, nameSize, "display", ribbonW - 28, scale, 4, function(label)
		label.TextColor3 = Ui.rgb(Theme7.colours.ink)
	end)

	------------------------------------------------------------------ tier word
	local wordBox = Ui.make("Frame", { Name = "Word", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), ZIndex = if stage then 3 else 6, Active = false }, root)
	local wordLetters: { Letter } = {}
	local splats: { UIScale } = {}
	local wordScale: UIScale? = nil
	local rowScale: UIScale? = nil
	if stage then
		local line = Ui.make("Frame", { Name = "Letters", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 4, Active = false }, wordBox)
		rowScale = scaler(line, if spec.rarity == "Secret" then 1 else 0)
		local wordW: number
		-- the splat is the tier's dark tone, so the bright word reads on it whatever the sky is doing behind
		local boxW = l.word.w
		local letterNo = 0
		wordLetters, wordW = letters(line, spec.tier, l.wordSize, "hero", boxW * 0.9, scale, 4, function(label, px)
			TierWord.styleLabel(label, spec.rarity, px)
			if spec.luck then
				letterNo += 1
				TierArt.letter(label, spec.luck, letterNo)
			end
		end)
		local h = l.wordSize * 2.1
		local _, s1 = splat(wordBox, math.min(wordW * 1.32, boxW), h, row.edge, 1, 1)
		table.insert(splats, s1)
		if row.animated then
			local second, s2 = splat(wordBox, wordW * 0.7, h * 0.8, if spec.rarity == "Secret" then 0x2A8F8A else 0x6A25B0, 0, 3)
			second.Position = UDim2.new(0.5, wordW * 0.32, 0.5, h * 0.12)
			table.insert(splats, s2)
		end
		wordScale = scaler(wordBox, 1)
	else
		local inst, s1 = splat(root, ribbonW * 1.24, 128, row.base, 1, math.random(1, 4))
		inst.Name = "Back"
		if spec.rarity == "Secret" then
			(inst :: any)[if inst:IsA("ImageLabel") then "ImageColor3" else "BackgroundColor3"] = Ui.rgb(0x5B45C8)
		end
		table.insert(splats, s1)
		TierWord.build(wordBox, { Name = "Tag", size = 16, text = string.upper(spec.tier), rarity = spec.rarity, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(180, 26), ZIndex = 6 })
		wordScale = scaler(wordBox, 0)
	end

	------------------------------------------------------------------ stamps
	local stamps: { UIScale } = {}
	local function stampOn(text: string, w: number, side: number, turn: number)
		local h = if stage then 32 else 24
		local holder, face = Ui.surface({
			Name = "Stamp", Size = UDim2.fromOffset(w, h), AnchorPoint = Vector2.new(0.5, 0.5), fill = "gold", radius = Theme7.radius.chip, elevation = 1,
			Position = UDim2.new(if side > 0 then 1 else 0, -side * (w * (if stage then 0.32 else 0.12)), 0, -2), ZIndex = 8,
		}, ribbon.holder)
		holder.Rotation = turn
		Ui.text({ Name = "Label", text = text, font = "hero", size = if stage then 20 else 15, colour = Theme7.colours.ink, outline = false, Size = UDim2.new(1, -8, 1, -2), Position = UDim2.fromOffset(4, 2), fit = true, ZIndex = 5 }, face)
		local s = scaler(holder, 0)
		table.insert(stamps, s)
	end
	if spec.isNew then
		stampOn(Copy.cinematic.newEntry, if stage then 70 else 48, 1, 9)
	end
	if spec.guaranteed then
		stampOn(Copy.cinematic.guaranteed, if stage then 148 else 104, -1, -7)
	end

	------------------------------------------------------------------ the sticker's own box
	local TAG, GAP = 22, 6 -- the tag's own height, less the few px it sits over the ribbon's edge
	local boxW = math.max(ribbonW + 24, math.min(platesW, room))
	local boxH = TAG + ribbonH + Theme7.edge.card + GAP + chipH + 4
	local boxScale: UIScale? = nil
	if not stage then
		root.AnchorPoint = Vector2.new(0.5, 1) -- grows from, and shrinks into, the animal below it
		root.Size = UDim2.fromOffset(boxW, boxH)
		boxScale = scaler(root, 1)
		local mid = TAG + (ribbonH + Theme7.edge.card) / 2
		ribbon.holder.Position = UDim2.new(0.5, 0, 0, mid)
		-- clear of the name below it, and to the left when a NEW stamp has the right corner (short names: seen in Studio)
		wordBox.Position = UDim2.new(0.5, if spec.isNew then -20 else 0, 0, TAG - 9)
		plates.Position = UDim2.new(0.5, 0, 0, boxH - chipH / 2 - 4)
		local back = root:FindFirstChild("Back") :: GuiObject
		back.Position = UDim2.new(0.5, 0, 0, mid)
	end

	local opened, gone = false, false
	local card = {} :: any
	card.width, card.height = boxW, boxH

	function card.ribbon()
		opened = true
		if not stage then
			popScale(splats[1])
		end
		openRibbon(ribbon)
	end
	function card.name()
		popLetters(nameLetters, math.min(0.03, 0.3 / math.max(#nameLetters, 1)), 0)
	end
	function card.word()
		if stage then
			opened = true
			for i, s in splats do
				popScale(s, (i - 1) * 0.06)
			end
			if spec.rarity == "Secret" then
				popLetters(wordLetters, 0.075, 2.6)
			else
				-- one block of a word, slammed down whole
				for _, w in wordLetters do
					w.scale.Scale = 1
				end
				local slam = rowScale :: UIScale
				if Motion.isReduced() then
					slam.Scale = 1
				else
					slam.Scale = 2.3
					Motion.tween(slam, 0.17, "backIn", { Scale = 1 })
					task.delay(0.17, function()
						if not gone then
							Motion.shake(wordBox, { amplitude = 5, flash = false })
						end
					end)
				end
			end
		elseif wordScale then
			wordBox.Rotation = -8
			Motion.tween(wordBox, 0.3, "back", { Rotation = -3 })
			popScale(wordScale)
		end
	end
	function card.stamp()
		for i, s in stamps do
			if Motion.isReduced() then
				s.Scale = 1
			else
				s.Scale = 2
				Motion.tween(s, 0.16, "backIn", { Scale = 1 }, (i - 1) * 0.12)
			end
		end
		if #stamps > 0 then
			task.delay(0.16, function()
				if not gone then
					Motion.punch(ribbon.holder, 0.05)
				end
			end)
		end
	end
	function card.odds()
		if finishPlate and finishPlate ~= oddsPlate and spec.finish then
			popScale(finishPlate.scale)
		end
		if oddsPlate and spec.odds then
			popScale(oddsPlate.scale, 0.06)
			Motion.countTo(oddsPlate.label, 1, spec.odds, if stage then 0.6 else 0.35, Format.odds)
		end
	end
	function card.income()
		if incomePlate then
			popScale(incomePlate.scale)
		end
		-- everything is up: a wave runs through the tier word now and then while it hangs there
		if stage and not Motion.isReduced() and not Motion.isLowEffects() then
			task.spawn(function()
				while not gone and root.Parent do
					for i, l in wordLetters do
						task.delay((i - 1) * 0.05, function()
							if not gone and l.label.Parent then
								l.scale.Scale = 1.16
								Motion.tween(l.scale, 0.3, "back", { Scale = 1 })
							end
						end)
					end
					task.wait(1.25)
				end
			end)
		end
	end
	function card.shine()
		Motion.shine(ribbon.face, { once = true })
	end
	function card.out()
		if gone then
			return
		end
		gone = true
		if boxScale then
			Motion.tween(boxScale, 0.18, "backIn", { Scale = 0 })
			return
		end
		-- folds away in the order it came: word, plates and stamps, then the ribbon closes over the name
		if wordScale then
			Motion.tween(wordScale, 0.2, "backIn", { Scale = 0 })
		end
		for _, p in list do
			Motion.tween(p.scale, 0.14, "exit", { Scale = 0 })
		end
		for _, s in stamps do
			Motion.tween(s, 0.12, "exit", { Scale = 0 })
		end
		for _, n in nameLetters do
			Motion.tween(n.scale, 0.12, "exit", { Scale = 0 }, 0.04)
		end
		for _, t in ribbon.tails do
			Motion.tween(t, 0.14, "exit", { Position = UDim2.new(0.5, 0, 0.5, ribbon.h * 0.16) }, 0.06)
			task.delay(0.19, function()
				t.Visible = false -- behind the paper by now, and the paper is about to close
			end)
		end
		Motion.tween(ribbon.clip, 0.18, "exit", { Size = UDim2.new(0, 0, 1, 8) }, 0.1)
	end
	function card.place(px: number, py: number)
		root.Position = UDim2.fromOffset(px + boxW / 2, py + boxH)
	end
	function card.layout(n: CinematicLayout.Stage)
		if not stage then
			return -- a sticker is one piece and moves with place
		end
		wordBox.Position = UDim2.fromOffset(n.word.x + n.word.w / 2, n.word.y + n.word.h / 2)
		ribbon.holder.Position = UDim2.fromOffset(n.ribbon.x + n.ribbon.w / 2, n.ribbon.y + (n.ribbon.h + Theme7.edge.card) / 2)
		plates.Position = UDim2.fromOffset(n.chips.x + n.chips.w / 2, n.chips.y + n.chips.h / 2)
	end
	function card.span(): { top: number, bottom: number }?
		if not opened or gone then
			return nil
		end
		local r = ribbon.holder
		return { top = r.AbsolutePosition.Y - 24, bottom = r.AbsolutePosition.Y + r.AbsoluteSize.Y + 48 }
	end
	function card.destroy()
		gone = true
		Motion.cancelAll(root)
		root:Destroy()
	end
	return card
end

return CinematicCard
