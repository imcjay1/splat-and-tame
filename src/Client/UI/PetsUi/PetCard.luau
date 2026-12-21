--!strict
-- One pet card in the Pets grid (and the mini card the Fuse tab and the ceremony reuse). Roblox runtime.
-- Reads like a trading card: rarity frame, Shiny or Gold badge, five star pips, the creature, its Power as the big
-- number, its own boost, level with the XP bar, and a copies meter that fills towards the next fuse. A dot pulses
-- when an upgrade or fuse is affordable. Tap selects (the detail card above the grid shows the actions).

local Theme = require(script.Parent.Parent.Theme)
local Motion = require(script.Parent.Parent.Motion)
local Kit = require(script.Parent.Parent.Panels.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetIcon = require(script.Parent.PetIcon)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsModel = require(script.Parent.PetsModel)

local PetCard = {}

local T7 = require(script.Parent.Parent.Theme7)
local Copy = require(script.Parent.Parent.Copy)
local TierArt = require(script.Parent.Parent.TierArt)
local CardFx = require(script.Parent.Parent.CardFx)

local C = Theme.colours :: any
local P = T7.colours
-- Gold as TEXT sits on paper since UI pass 7, so it is the gold that reads there; fills use the "gold" variant.
local GOLD = T7.accent.gold.onLight
local SHINY = 0x9AF0FF
PetCard.GOLD, PetCard.SHINY = GOLD, SHINY

local TRAIT_ICON = { Paint = "stat_paint", Coins = "stat_coins", Luck = "stat_luck", Speed = "stat_speed", Reach = "stat_range" }
PetCard.TRAIT_ICON = TRAIT_ICON

function PetCard.rarityColour(rarity: string): number
	local look = (Theme.rarity :: any)[rarity]
	if look then
		return if rarity == "Secret" then look.glow else look.base
	end
	return Theme.rarityText(rarity)
end

function PetCard.traitName(trait: string): string
	return (PetsCopy.traits :: any)[trait] or trait
end

-- Five pips; filled ones gold. Returns the row frame.
function PetCard.stars(parent: Instance, star: number, size: number, pos: UDim2, anchor: Vector2?, z: number?): Frame
	local row = Ui.make("Frame", {
		Name = "Stars", BackgroundTransparency = 1, Size = UDim2.fromOffset(size * 5 + 4, size), Position = pos,
		AnchorPoint = anchor or Vector2.zero, ZIndex = z or 6, Active = false,
	}, parent)
	for i = 1, 5 do
		local on = i <= star
		local ic = Ui.icon("star", size, if on then T7.accent.gold.base else P.paperEdge, row)
		ic.Position = UDim2.fromOffset((i - 1) * (size + 1), 0)
		ic.ZIndex = (z or 6) + 1
		if not on then
			if ic:IsA("ImageLabel") then
				ic.ImageTransparency = 0.7 -- an empty pip: the same star, ghosted
			end
		end
	end
	return row
end

-- Shiny or Gold badge chip.
function PetCard.badge(parent: Instance, look: string?, variantName: string?, z: number?, pos: UDim2?): GuiObject?
	if not look then
		return nil
	end
	local chip = Ui.chip({
		text = variantName or look, variant = if look == "Gold" then "gold" else SHINY, colour = P.ink, width = 58, height = 20,
		stroke = T7.outline.thin, icon = if look == "Gold" then "golden" else "shiny", iconSize = 12, iconTint = P.ink,
	}, parent)
	chip.ZIndex = z or 8
	if pos then
		chip.Position = pos
	end
	if Motion.effects().shine then
		Motion.shine(chip, { period = if look == "Gold" then 2.4 else 3.2 })
	end
	return chip
end

------------------------------------------------------------------------ the rarity block (UI pass 7)
-- One creature as a Paintbox block: the face is the rarity's gradient with the burst behind the creature, the ink
-- outline is as thick as the rarity says (Theme7.rarity[id].frame), the name is white and stroked at the foot, the
-- level is a paper chip on the top-left corner and an equipped pet has the tick on the top-right. An undiscovered
-- creature is a grey lock tile with "?". The block fills `parent` (a grid cell or a sized holder), so the Pets grid,
-- the Team well, the Fuse slots, the Index and the reveal card all draw the same thing.
export type BlockSpec = {
	creatureId: string,
	rarity: string,
	name: string,
	found: boolean?, -- false: the lock tile
	level: number?,
	equipped: boolean?,
	selected: boolean?,
	look: string?, -- "Shiny" | "Gold"
	variant: string?,
	corner: string?, -- text for a chip on the top-right instead of the tick (a count: "x3")
	isNew: boolean?,
	z: number?,
	tier: string?, -- luck tier: the whole face turns Gold, Rainbow or Cosmic
	big: boolean?, -- the unlock card: its background is built in full while the card is still growing
	lookIcon: boolean?, -- small blocks (the Team slots): the look as its icon only, no "Shiny" chip to truncate
}
export type Block = { face: GuiObject, block: GuiObject, icon: GuiObject? }

function PetCard.block(parent: Instance, api: any, spec: BlockSpec): Block
	local z = spec.z or 2
	local found = spec.found ~= false
	local look = (T7.rarity :: any)[spec.rarity] or T7.rarity.Common
	local radius = T7.component.card.radius
	local edge = T7.edge.card
	-- the block: edge colour, the one ink outline round face and edge
	local block = Ui.make("Frame", {
		Name = "Block", BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, 0), ZIndex = z, Active = false,
		BackgroundColor3 = Ui.rgb(if found then look.edge else T7.accent.grey.edge),
	}, parent)
	Ui.corner(block, radius)
	local outline = Ui.stroke(block, if found then look.frame else T7.outline.normal, P.ink)
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local face = Ui.make("Frame", {
		Name = "Face", BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -edge), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = z + 1,
		ClipsDescendants = true, Active = false,
	}, block)
	Ui.corner(face, radius)
	if not found then
		Ui.gradient(face, T7.accent.grey.top, T7.accent.grey.bottom, 90)
		local q = Ui.text({
			Name = "Unknown", text = Copy.ui7.unknown, type = "hero", colour = P.white, Size = UDim2.new(1, 0, 0.6, 0), Position = UDim2.fromScale(0, 0.08), ZIndex = z + 3,
		}, face)
		q.TextScaled = true
		local lock = Ui.icon("lock", 22, P.white, face)
		lock.AnchorPoint = Vector2.new(1, 1)
		lock.Position = UDim2.new(1, -4, 1, -4)
		lock.ZIndex = z + 4
		return { face = face, block = block, icon = nil }
	end
	local art = if spec.tier then TierArt.look[spec.tier] else nil
	if art then
		-- look12: the card is the tier. Gold metal, a moving rainbow, or a starry sky, with the rim to match.
		TierArt.gradient(face, art.face, 60, if art.moves and spec.tier == "Rainbow" then 6 else nil).Name = "FaceGradient"
		block.BackgroundColor3 = Ui.rgb(art.edge)
		outline.Color = Color3.new(1, 1, 1)
		outline.Thickness = math.max(outline.Thickness, 3)
		TierArt.gradient(outline, art.rim, 45, if art.moves then 3 else nil)
		TierArt.image("rays_12", face, 1.9, 0xFFFFFF, z + 1, 0.72)
		TierArt.image("glow_soft", face, 1.05, 0xFFFFFF, z + 1, if spec.tier == "Cosmic" then 0.55 else 0.35)
		if spec.tier == "Cosmic" then
			TierArt.stars(face, 9, z + 1)
		end
	else
		Ui.gradientFor(face, "rarity:" .. spec.rarity).Name = "FaceGradient" -- Mythic spins, Secret sweeps
		Ui.burst(face).ZIndex = z + 1
	end
	local icon = PetIcon.draw(face, api, spec.creatureId, {
		Size = UDim2.fromScale(0.74, 0.74), Position = UDim2.fromScale(0.5, 0.44), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z + 2,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, icon)
	if icon:IsA("ImageLabel") and (spec.look == "Gold" or spec.tier == "Gold") then
		icon.ImageColor3 = Color3.fromRGB(255, 226, 140)
	end
	if not art then
		CardFx.attach(face, icon, spec.rarity, z + 1, radius, spec.big) -- the rarity's living background (a luck tier has its own)
	end
	-- the name is always white with the ink stroke: it sits on colour whatever the rarity
	local name = Ui.text({
		Name = "Name", text = spec.name, font = "display", size = Kit.type("label"), colour = P.white, fit = true,
		Size = UDim2.new(1, -6, 0, 20), Position = UDim2.new(0, 3, 1, -22), ZIndex = z + 4,
	}, face)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	-- corner chips hang off the block's corners, so they belong to the block, not the clipped face
	if spec.level then
		local chip = Ui.chip({
			Name = "Level", text = Copy.render(Copy.ui7.levelShort, { n = spec.level }), variant = "paper", width = 46, height = 20,
			size = Kit.type("micro"), pad = 4, Position = UDim2.fromOffset(-6, -8), ZIndex = z + 6,
		}, block)
		chip.Name = "Level"
	end
	if spec.equipped then
		local tick = Ui.icon("check", 26, T7.accent.green.base, block)
		tick.Name = "Equipped"
		tick.AnchorPoint = Vector2.new(1, 0)
		tick.Position = UDim2.new(1, 8, 0, -10)
		tick.ZIndex = z + 7
	elseif spec.corner then
		local chip = Ui.chip({
			text = spec.corner, variant = "paper", width = 40, height = 20, size = Kit.type("micro"), pad = 4,
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -8), ZIndex = z + 6,
		}, block)
		chip.Name = "Corner"
	end
	if spec.look and spec.lookIcon then
		-- iPad 16 Dec: a 58 px "Shiny" chip in a 44 px Team slot read "S..." over the creature; the icon alone says it
		local li = Ui.icon(if spec.look == "Gold" then "golden" else "shiny", 16, nil, block)
		li.Name = "LookIcon"
		li.AnchorPoint = Vector2.new(1, 0)
		li.Position = UDim2.new(1, -3, 0, 3)
		li.ZIndex = z + 6
		li:SetAttribute("Look", true)
	elseif spec.look then
		local lb = PetCard.badge(face, spec.look, spec.variant, z + 5, UDim2.new(0.5, -29, 0, 4))
		if lb then
			lb:SetAttribute("Look", true)
		end
	end
	if spec.isNew then
		Ui.tag(block, Copy.panels.indexNew, "blue").ZIndex = z + 8
	end
	if spec.selected then
		-- the selection ring: blue, outside the ink outline
		local ring = Ui.make("Frame", { Name = "Selected", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 12, 1, 12), ZIndex = z, Active = false }, block)
		Ui.corner(ring, radius + 6)
		Ui.stroke(ring, T7.outline.thick, T7.accent.blue.base).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	return { face = face, block = block, icon = icon }
end

export type CardOpts = {
	width: number,
	height: number,
	order: number,
	selected: boolean,
	ready: boolean, -- an upgrade or fuse the player can afford now
	meterHave: number?,
	meterNeed: number?,
	onTap: (() -> ())?,
	audio: any?,
	resting: boolean?,
	restingText: string?,
}

-- A pet in the Pets grid: the rarity block, tappable. The numbers (power, boost, XP, copies) live on the detail card,
-- not here; a fuse meter is drawn only where the Fuse tab asks for one.
function PetCard.build(parent: Instance, api: any, card: PetsModel.Card, o: CardOpts): GuiObject
	local holder = Ui.make("Frame", { Name = "Pet_" .. card.uid, BackgroundTransparency = 1, LayoutOrder = o.order }, parent)
	local b = PetCard.block(holder, api, {
		creatureId = card.creatureId, rarity = card.rarity, name = card.name, level = card.level, equipped = card.equipped,
		selected = o.selected, look = card.look, variant = card.variant, tier = card.tier, z = 2,
	})
	if o.meterNeed and o.meterNeed > 0 then
		local have, need = o.meterHave or 0, o.meterNeed
		local meter = Ui.progress(b.face, { height = 12, variant = if have >= need then "gold" else "pink", ratio = math.clamp(have / need, 0, 1), stroke = T7.outline.thin })
		meter.frame.AnchorPoint = Vector2.new(0, 1)
		meter.frame.Position = UDim2.new(0, 6, 1, -24)
		meter.frame.Size = UDim2.new(1, -12, 0, 12)
		meter.frame.ZIndex = 8
		local mt = Kit.fit(meter.frame, if have >= need then PetsCopy.card.copiesReady else PetsCopy.render(PetsCopy.card.copies, { have = have, need = need }), Kit.type("micro") - 2, P.ink,
			Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
		mt.ZIndex = 9
	end
	if o.resting and o.restingText then
		local tag = Ui.chip({ text = o.restingText, variant = "teal", width = math.min(o.width - 12, 86), height = 20, size = Kit.type("micro"), pad = 4 }, b.block)
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(0.5, 0.5)
		tag.ZIndex = 9
	end
	if o.ready then
		local dot = Ui.make("Frame", {
			Name = "ReadyDot", Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 4, 1, 0),
			BackgroundColor3 = Ui.rgb(T7.accent.red.base), ZIndex = 9,
		}, b.block)
		Ui.pill(dot)
		Ui.stroke(dot, T7.outline.thin, P.ink)
		if Motion.effects().loops then
			Motion.badge(dot)
		end
	end
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, holder)
	Motion.press(hit, { face = holder })
	hit.Activated:Connect(function()
		if o.audio then
			o.audio.play("uiClick", 0.5)
		end
		if o.onTap then
			o.onTap()
		end
	end)
	return holder
end

------------------------------------------------------------------------ the one-page grid tile
-- A pet tile for the one-page Pets panel (PageLayout.tile places everything INSIDE the tile, so no badge reaches a
-- neighbour 12 pt away): the rarity block (its gradient and outline say the rarity), the level chip top-left, the
-- equipped tick top-right, the creature, the Shiny or Gold mark and the five stars on one row, the name at the foot,
-- and a FUSE or LEVEL UP pill when that can be done now (ReadyModel.kind).
export type TileOpts = {
	width: number, height: number, order: number, selected: boolean, action: string?, resting: boolean?, restingText: string?,
	onTap: (() -> ())?, audio: any?,
	newTag: string?, -- pass 9: "NEW" on a pet hatched this session and not looked at yet (in the level chip's place)
	checked: boolean?, -- pass 10 select mode: this pet is picked (a blue wash and a check)
	favourite: boolean?, -- pass 10: a favourite (kept safe from Release): a small lock on the creature's lower left
	onHold: (() -> ())?, -- pass 10: a long press (0.45 s) on a touch screen enters select mode; the tap after it is dropped
}
function PetCard.tile(parent: Instance, api: any, card: PetsModel.Card, o: TileOpts): GuiObject
	local PageLayout = require(script.Parent.PageLayout)
	local L = PageLayout.tile(o.width, o.height, T7.edge.card)
	local holder = Ui.make("Frame", { Name = "Pet_" .. card.uid, BackgroundTransparency = 1, LayoutOrder = o.order, Size = UDim2.fromOffset(o.width, o.height) }, parent)
	local b = PetCard.block(holder, api, { creatureId = card.creatureId, rarity = card.rarity, name = "", look = card.look, variant = card.variant, tier = card.tier, selected = false, z = 2 })
	if o.selected then
		-- the selection is the tile's own outline in blue (QA ui8: the ring outside reached the next tile)
		local st = b.block:FindFirstChildOfClass("UIStroke")
		if st then
			local tg = st:FindFirstChildOfClass("UIGradient")
			if tg then
				tg:Destroy()
			end
			st.Color = Ui.rgb(T7.accent.blue.base)
			st.Thickness = math.max(st.Thickness, T7.outline.thick)
		end
	end
	local function at(rr: any): (UDim2, UDim2)
		return UDim2.fromOffset(rr.x, rr.y), UDim2.fromOffset(rr.w, rr.h)
	end
	-- the creature where the tile's layout says (PetCard.block centred it on the whole face)
	if b.icon then
		local pos, size = at(L.art)
		b.icon.AnchorPoint = Vector2.zero
		b.icon.Position = pos
		b.icon.Size = size
	end
	-- the look badge PetCard.block put at the top: the tile shows the look as a mark beside the stars instead
	for _, c in b.face:GetChildren() do
		if c:GetAttribute("Look") then
			c:Destroy()
		end
	end
	local z = 8
	local lvlPos, lvlSize = at(L.level)
	local lvl = Ui.chip({ Name = "Level", text = if o.newTag then o.newTag else Copy.render(Copy.ui7.levelShort, { n = card.level }),
		variant = if o.newTag then "pink" else "paper", width = L.level.w, height = L.level.h,
		size = Kit.type("micro"), pad = 4, Position = lvlPos, ZIndex = z }, b.block)
	lvl.Name = if o.newTag then "New" else "Level"
	if o.newTag and Motion.effects().loops then
		Motion.badge(lvl)
	end
	local _ = lvlSize
	if card.equipped then
		local tick = Ui.icon("check", L.tick.w, nil, b.block)
		tick.Name = "Equipped"
		tick.Position = UDim2.fromOffset(L.tick.x, L.tick.y)
		tick.ZIndex = z
	end
	if card.look then
		local mark = Ui.icon(if card.look == "Gold" then "golden" else "shiny", L.look.w, nil, b.block)
		mark.Name = "Look"
		mark.Position = UDim2.fromOffset(L.look.x, L.look.y)
		mark.ZIndex = z
	end
	PetCard.stars(b.block, card.star, L.star, UDim2.fromOffset(L.stars.x, L.stars.y), nil, z)
	-- look12: the foot says what the pet earns (coin and rate), the thing a player compares; its name is on the detail
	-- card. Without an income rule (a fuse picker in a test) the name stays.
	local namePos, nameSize = at(L.name)
	if card.income > 0 then
		local foot = Ui.make("Frame", { Name = "Income", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(P.ink), BackgroundTransparency = 0.25,
			Size = nameSize, Position = namePos, ZIndex = z }, b.block)
		Ui.pill(foot)
		local coin = Ui.coin(L.name.h + 4, foot)
		coin.AnchorPoint = Vector2.new(0, 0.5)
		coin.Position = UDim2.new(0, -3, 0.5, 0)
		coin.ZIndex = z + 1
		local rate = Ui.text({ Name = "Rate", text = PetsModel.rate(card.income), font = "hero", size = Kit.type("label"), colour = P.white, fit = true, minSize = 10,
			Size = UDim2.new(1, -(L.name.h + 6), 1, 0), Position = UDim2.fromOffset(L.name.h + 3, 0), ZIndex = z + 1 }, foot)
		rate.TextTruncate = Enum.TextTruncate.None
	else
		local name = Ui.text({ Name = "Name", text = card.name, font = "display", size = Kit.type("label"), colour = P.white, fit = true, minSize = 10,
			Size = nameSize, Position = namePos, ZIndex = z }, b.block)
		name.TextTruncate = Enum.TextTruncate.AtEnd
	end
	if o.action then
		-- pass 11: a words pill, not an unexplained icon: FUSE (gold) wins over LEVEL UP (green)
		local isFuse = o.action == "fuse"
		local pill = Ui.chip({ Name = "Action", text = if isFuse then PetsCopy.ready.fuse else PetsCopy.ready.level, variant = if isFuse then "gold" else "green",
			width = L.pill.w, height = L.pill.h, size = Kit.type("micro"), pad = 4, Position = UDim2.fromOffset(L.pill.x, L.pill.y), ZIndex = z + 1 }, b.block)
		pill:SetAttribute("Ready", o.action)
	end
	if o.resting and o.restingText then
		local tag = Ui.chip({ text = o.restingText, variant = "teal", width = math.min(o.width - 12, 86), height = 20, size = Kit.type("micro"), pad = 4 }, b.block)
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(0.5, 0.5)
		tag.ZIndex = z + 3
	end
	if o.favourite then
		local fav = Ui.icon("lock", L.badge.w, nil, b.block)
		fav.Name = "Favourite"
		fav.Position = UDim2.fromOffset(L.badge.x, L.badge.y)
		fav.ZIndex = z + 1
	end
	if o.checked then
		local wash = Ui.make("Frame", { Name = "Checked", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(T7.accent.blue.base), BackgroundTransparency = 0.5,
			Size = UDim2.fromScale(1, 1), ZIndex = z + 4 }, b.block)
		Ui.corner(wash, T7.component.card.radius)
		local size = math.floor(math.min(o.width, o.height) * 0.45)
		local mark = Ui.icon("check", size, nil, wash)
		mark.Name = "Check"
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Position = UDim2.fromScale(0.5, 0.5)
		mark.ZIndex = z + 5
	end
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 14 }, holder)
	Motion.press(hit, { face = holder })
	-- long press: a touch held 0.45 s fires onHold and swallows the tap that follows the release
	local pressId, held = 0, false
	if o.onHold then
		hit.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				pressId += 1
				local mine = pressId
				held = false
				task.delay(0.45, function()
					if pressId == mine and hit.Parent then
						held = true
						if o.audio then
							o.audio.play("uiClick", 0.5)
						end
						if o.onHold then
							o.onHold()
						end
					end
				end)
			end
		end)
		hit.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				pressId += 1 -- a release before 0.45 s cancels the hold
			end
		end)
	end
	hit.Activated:Connect(function()
		if held then
			held = false
			return
		end
		if o.audio then
			o.audio.play("uiClick", 0.5)
		end
		if o.onTap then
			o.onTap()
		end
	end)
	return holder
end

return PetCard
