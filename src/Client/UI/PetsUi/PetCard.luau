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

local C = Theme.colours :: any
local GOLD = 0xFFD86A
local SHINY = 0x9AF0FF
PetCard.GOLD, PetCard.SHINY = GOLD, SHINY

local TRAIT_ICON = { Paint = "paint", Coins = "coin_outline", Luck = "luck", Speed = "lightning", Reach = "blaster" }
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
		local ic = Ui.icon("star", size, if on then GOLD else C.sunkDeep, row)
		ic.Position = UDim2.fromOffset((i - 1) * (size + 1), 0)
		ic.ZIndex = (z or 6) + 1
		if not on then
			(ic :: any).ImageTransparency = 0.35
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
		text = variantName or look, variant = if look == "Gold" then "gold" else SHINY, colour = C.inkText, width = 58, height = 20,
		stroke = Theme.stroke.thin, icon = "sparkle", iconSize = 12,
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

function PetCard.build(parent: Instance, api: any, card: PetsModel.Card, o: CardOpts): GuiObject
	local w, h = o.width, o.height
	local holder = Ui.make("Frame", { Name = "Pet_" .. card.uid, BackgroundTransparency = 1, LayoutOrder = o.order }, parent)
	local rc = PetCard.rarityColour(card.rarity)
	local face = Ui.frame({ Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(if card.equipped then C.cardTop else C.panelLight) }, holder)
	Ui.corner(face, Theme.radius.large)
	-- rarity wash from the bottom: the frame says the tier before the text does
	local wash = Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Ui.rgb(if card.equipped then C.cardTop else C.panelLight), Ui.rgb(Theme.darken(rc, 0.35))),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0), NumberSequenceKeypoint.new(1, 0.1) }),
	}, face)
	wash.Name = "RarityWash"
	local strokeCol = if o.selected then C.white elseif card.look == "Gold" then GOLD elseif card.look == "Shiny" then SHINY else rc
	local stroke = Ui.stroke(face, if o.selected or card.equipped then Theme.stroke.thick else Theme.stroke.normal, strokeCol)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local pad = 6
	-- top row: badge left, equipped tick right
	PetCard.badge(face, card.look, card.variant, 8, UDim2.fromOffset(pad, pad))
	if card.equipped then
		local chip = Ui.chip({ text = "", icon = "check", variant = "gold", width = 24, height = 24, iconSize = 16, iconTint = C.inkText, stroke = Theme.stroke.thin }, face)
		chip.AnchorPoint = Vector2.new(1, 0)
		chip.Position = UDim2.new(1, -pad, 0, pad)
		chip.ZIndex = 8
	end

	-- creature
	local icon = math.floor(math.min(w * 0.56, h * 0.34))
	local img = PetIcon.draw(face, api, card.creatureId, {
		Size = UDim2.fromOffset(icon, icon), Position = UDim2.new(0.5, 0, 0, pad + 10), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 4,
	})
	if img and img:IsA("ImageLabel") and card.look == "Gold" then
		img.ImageColor3 = Color3.fromRGB(255, 226, 140)
	end
	local y = pad + 10 + icon - 4
	PetCard.stars(face, card.star, 11, UDim2.new(0.5, 0, 0, y), Vector2.new(0.5, 0), 6)
	y += 13
	Kit.fit(face, card.name, Kit.type("label"), C.white, Enum.TextXAlignment.Center, UDim2.new(1, -8, 0, 16), UDim2.fromOffset(4, y)).ZIndex = 6
	y += 16
	-- power: the one big number
	local prow = Ui.make("Frame", { Name = "Power", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, y), ZIndex = 6, Active = false }, face)
	local bolt = Ui.icon("lightning", 16, GOLD, prow)
	bolt.AnchorPoint = Vector2.new(1, 0.5)
	bolt.Position = UDim2.new(0.5, -18, 0.5, 0)
	bolt.ZIndex = 7
	local pl = Kit.fit(prow, PetsModel.short(card.power), Kit.type("heading"), GOLD, Enum.TextXAlignment.Left, UDim2.new(0.5, 16, 1, 0), UDim2.new(0.5, -16, 0, 0))
	pl.Name = "PowerLabel"
	pl.ZIndex = 7
	y += 22
	-- own boost (and "all stats" from 1 star)
	local boostText = PetsCopy.render(PetsCopy.card.boost, { percent = PetsModel.percent(card.ownBoost), trait = PetCard.traitName(card.trait) })
	local brow = Ui.make("Frame", { Name = "Boost", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, y), ZIndex = 6, Active = false }, face)
	local tic = Ui.icon(TRAIT_ICON[card.trait] or "star", 14, Theme.grad.good.top, brow)
	tic.AnchorPoint = Vector2.new(0, 0.5)
	tic.Position = UDim2.new(0, 2, 0.5, 0)
	tic.ZIndex = 7
	Kit.fit(brow, boostText, Kit.type("micro"), Theme.grad.good.top, Enum.TextXAlignment.Left, UDim2.new(1, -20, 1, 0), UDim2.fromOffset(19, 0)).ZIndex = 7

	-- bottom: level + XP bar, then the copies meter
	local lvText = if card.atCap then PetsCopy.render(PetsCopy.card.levelMax, { level = card.level })
		else PetsCopy.render(PetsCopy.card.level, { level = card.level, cap = card.levelCap })
	Kit.fit(face, lvText, Kit.type("micro"), if card.xpReady then Theme.grad.good.top else C.muted, Enum.TextXAlignment.Left,
		UDim2.new(1, -16, 0, 14), UDim2.new(0, 8, 1, -44)).ZIndex = 6
	local xp = Ui.progress(face, { height = 7, variant = if card.atCap then "gold" elseif card.xpReady then "good" else "buttonAlt", ratio = card.xpRatio, stroke = 0 })
	xp.frame.AnchorPoint = Vector2.new(0, 1)
	xp.frame.Position = UDim2.new(0, 8, 1, -24)
	xp.frame.Size = UDim2.new(1, -16, 0, 7)
	xp.frame.ZIndex = 6
	if o.meterNeed and o.meterNeed > 0 then
		local have, need = o.meterHave or 0, o.meterNeed
		local meter = Ui.progress(face, { height = 12, variant = if have >= need then "gold" else "pink", ratio = math.clamp(have / need, 0, 1), stroke = 0 })
		meter.frame.AnchorPoint = Vector2.new(0, 1)
		meter.frame.Position = UDim2.new(0, 8, 1, -7)
		meter.frame.Size = UDim2.new(1, -16, 0, 12)
		meter.frame.ZIndex = 6
		local mt = Kit.fit(meter.frame, if have >= need then PetsCopy.card.copiesReady else PetsCopy.render(PetsCopy.card.copies, { have = have, need = need }), Kit.type("micro") - 2, C.white,
			Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
		mt.ZIndex = 9
	else
		Kit.fit(face, PetsCopy.render(PetsCopy.card.copiesMax, { have = card.copies }), Kit.type("micro") - 2, C.muted, Enum.TextXAlignment.Center,
			UDim2.new(1, -16, 0, 12), UDim2.new(0, 8, 1, -19)).ZIndex = 6
	end

	if o.resting and o.restingText then
		local tag = Ui.chip({ text = o.restingText, variant = "buttonAlt", width = math.min(w - 12, 86), height = 20, stroke = Theme.stroke.thin }, face)
		tag.AnchorPoint = Vector2.new(0.5, 0)
		tag.Position = UDim2.new(0.5, 0, 0, pad + 10 + icon - 22)
		tag.ZIndex = 9
	end
	if o.ready then
		local dot = Ui.make("Frame", {
			Name = "ReadyDot", Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, if card.equipped then 30 else 4),
			BackgroundColor3 = Ui.rgb(Theme.grad.good.top), ZIndex = 9,
		}, face)
		Ui.pill(dot)
		Ui.stroke(dot, Theme.stroke.thin, C.white)
		if Motion.effects().loops then
			Motion.badge(dot)
		end
	end
	if o.selected then
		Motion.breathe(holder, { peak = 1.03, period = 1.6, glow = rc })
	end

	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, face)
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

return PetCard
