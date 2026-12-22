--!strict
-- look12: how a luck tier looks in 2D, in one place, so the popup above the animal, the inventory tile and the detail
-- card are plainly the same Gold, Rainbow or Cosmic. Gradients only; moving parts go through Motion.

local Assets = require(script.Parent.Assets)
local Motion = require(script.Parent.Motion)
local Ui: any = require(script.Parent.UiKit)

local TierArt = {}

export type Look = { face: { number }, rim: { number }, text: { number }, glow: number, edge: number, moves: boolean }
TierArt.look = {
	Gold = { face = { 0xFFF3A6, 0xFFC928, 0xF08A00 }, rim = { 0xFFFBE0, 0xFFD23A, 0xB86E00 }, text = { 0xFFFDE0, 0xFFC21A }, glow = 0xFFC83D, edge = 0x9A5A00, moves = false },
	Rainbow = { face = { 0xFF5C6E, 0xFFB23D, 0xFFE84D, 0x4DE07A, 0x4DB8FF, 0xA06BFF, 0xFF5FD2 }, rim = { 0xFF4D6A, 0xFFD23A, 0x4DE07A, 0x4DB8FF, 0xC45CFF, 0xFF4D6A },
		text = { 0xFF8A8A, 0xFFE27A, 0x8CF5A8, 0x8FD4FF, 0xE0A3FF }, glow = 0xFF7BDD, edge = 0x7A2BA8, moves = true },
	Cosmic = { face = { 0x7A4DFF, 0x3A1690, 0x12083A }, rim = { 0xE9DDFF, 0x59D8FF, 0x8B5CF6, 0xFF7CF2, 0xE9DDFF }, text = { 0xFFFFFF, 0xB79BFF }, glow = 0x8B5CF6, edge = 0x0D0630, moves = true },
} :: { [string]: Look }

-- The tiers in the order they are climbed.
TierArt.order = { "Gold", "Rainbow", "Cosmic" }

function TierArt.sequence(list: { number }): ColorSequence
	local pts = {}
	for i, h in list do
		table.insert(pts, ColorSequenceKeypoint.new(if #list > 1 then (i - 1) / (#list - 1) else 0, Ui.rgb(h)))
	end
	if #pts == 1 then
		table.insert(pts, ColorSequenceKeypoint.new(1, Ui.rgb(list[1])))
	end
	return ColorSequence.new(pts)
end

-- A Theme7.rarity row in a luck tier's colours, for a reveal that is about the luck (Cinematics): ribbon, paint splat,
-- plinth and glow. `base` keeps whatever the tier does not say.
function TierArt.row(tier: string, base: any): any
	local look = TierArt.look[tier]
	if not look then
		return base
	end
	local row = table.clone(base)
	local f = look.face
	row.top, row.base, row.bottom = f[1], f[math.ceil(#f / 2)], f[#f]
	row.edge, row.glow = look.edge, look.glow
	return row
end

-- One letter of a word in the tier's colours. Rainbow: every letter its own colour, so it reads as a rainbow at once.
function TierArt.letter(label: TextLabel, tier: string, i: number)
	local look = TierArt.look[tier]
	if not look then
		return
	end
	label.TextColor3 = Color3.new(1, 1, 1)
	local old = label:FindFirstChildOfClass("UIGradient")
	if old then
		old:Destroy()
	end
	if tier == "Rainbow" then
		local c = look.face[(i - 1) % #look.face + 1]
		TierArt.gradient(label, { look.text[(i - 1) % #look.text + 1], c }, 90)
	else
		TierArt.gradient(label, look.text, 90)
	end
end

function TierArt.gradient(parent: Instance, list: { number }, rotation: number, spinSeconds: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = TierArt.sequence(list)
	g.Rotation = rotation
	g.Parent = parent
	if spinSeconds and not Motion.isReduced() and not Motion.isLowEffects() then
		Motion.loop(g, spinSeconds, "linear", { Rotation = rotation + 360 })
	end
	return g
end

-- One of the art sheets (rays_12, glow_soft, glow_ring, sparkle_4pt) as a centred, tinted image; nil until it is real.
function TierArt.image(key: string, parent: Instance, size: number, tint: number, z: number, transparency: number?): ImageLabel?
	local e = Assets.get(key)
	if not e or not Assets.isReal(e.id) then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = key
	img.BackgroundTransparency = 1
	img.Active = false
	img.Image = e.id
	img.ImageColor3 = Ui.rgb(tint)
	img.ImageTransparency = transparency or 0
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(size, size)
	img.ZIndex = z
	img.Parent = parent
	return img
end

-- Small twinkling stars over a Cosmic face.
function TierArt.stars(parent: GuiObject, n: number, z: number)
	for k = 1, n do
		-- a fixed scatter: the same card always has the same sky
		local x, y = (k * 0.618) % 1, (k * 0.381 + 0.13) % 1
		local s = TierArt.image("sparkle_4pt", parent, 0.08 + 0.05 * (k % 3), if k % 3 == 0 then 0xFFFFFF else 0xCDBBFF, z, 0.15)
		if s then
			s.Position = UDim2.fromScale(0.08 + x * 0.84, 0.08 + y * 0.84)
			if not Motion.isReduced() and not Motion.isLowEffects() then
				Motion.loop(s, 0.6 + 0.13 * (k % 5), "sine", { ImageTransparency = 0.85 }, true)
			end
		end
	end
end

return TierArt
