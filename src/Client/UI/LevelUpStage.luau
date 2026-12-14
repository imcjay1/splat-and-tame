--!strict
-- The player's level-up as a staged celebration (polish pass 8, docs/ui_polish8.md A11 and "Level-up" 1 to 3).
-- Not a dialog: a violet slab with a big level badge breaking out of its top, the number in `mega` (the largest thing
-- on screen), "LEVEL UP" in `hero`, the rewards as reward tiles that pop in 60 ms apart, slow rays turning behind the
-- card, and one medium "Nice!" button. When it closes, the skill point token flies to the Skills tile on the HUD.
--
-- Roblox runtime. Sizes are LevelUpModel (Lune-tested); Notify owns the queue, the scrim and the close, and calls
-- LevelUpStage.build then stage.play().

local Players = game:GetService("Players")

local Blocks7 = require(script.Parent.Blocks7)
local LevelUpModel = require(script.Parent.LevelUpModel)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local LevelUpStage = {}

local T: any = Theme7
local rgb = Blocks7.rgb

export type Reward = { icon: string?, text: string }
export type Opts = {
	level: number, rows: { Reward }?, viewW: number, viewH: number, form: string,
	heroText: string, buttonText: string, onPrimary: () -> (),
}
export type Stage = { holder: Frame, face: CanvasGroup, play: () -> (), leave: () -> () }

-- The Skills tile on the HUD rail (HudSlots names each button after its slot id), for the token's flight home.
local function skillsTile(): GuiObject?
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = if pg then pg:FindFirstChild("SplatUI") else nil
	local tile = if hud then hud:FindFirstChild("skills", true) else nil
	return if tile and tile:IsA("GuiObject") and tile.Visible then tile else nil
end

function LevelUpStage.build(parent: Instance, o: Opts): Stage
	local form = o.form
	local rows: { Reward } = o.rows or {}
	local L = LevelUpModel.layout(T, o.viewW, o.viewH, form, #rows)
	local violet = T.ramp(T.role.skill)

	-- holder: the whole moment, centred. The card sits `out` px down so the badge can break out of its top.
	local holder: Frame = Ui.make("Frame", {
		Name = "LevelUp", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(L.w, L.h), ZIndex = 5,
	}, parent)

	-- rays behind everything: the burst in the moment's colour at 35 percent, turning slowly
	local rays: Frame = Ui.burst(holder)
	rays.Size = UDim2.fromOffset(L.rays, L.rays)
	rays.Position = UDim2.new(0.5, 0, 0, L.out + L.slab / 2)
	rays.ZIndex = 0
	for _, d in rays:GetDescendants() do
		if d:IsA("ImageLabel") then
			d.ImageColor3 = rgb(violet.top)
			d.ImageTransparency = 0.65
		elseif d:IsA("Frame") then
			d.BackgroundColor3 = rgb(violet.top)
			d.BackgroundTransparency = 0.65
		end
	end
	rays.Visible = false

	-- the face fades and scales as one (Motion.open / Motion.close work on it)
	local face: CanvasGroup = Ui.make("CanvasGroup", { Name = "Face", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, holder)
	local sink: TextButton = Ui.make("TextButton", { Name = "Sink", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, face)
	sink.Active = true

	local cardHolder, card = Blocks7.block(face, {
		ramp = "paper", radius = T.component.panel.radius, outline = T.component.panel.outline, edge = T.component.panel.edge, bevel = false,
		Size = UDim2.fromOffset(L.w, L.h - L.out), Position = UDim2.fromOffset(0, L.out), ZIndex = 2, Name = "Card",
	})
	local _ = cardHolder
	-- the top slab in the moment's colour: rounded at the top, square where it meets the paper, ink line under it
	local slab: Frame = Ui.make("Frame", { Name = "Slab", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, L.slab), ZIndex = 2, Active = false }, card)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, T.component.panel.radius - 2) }, slab)
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(violet.top), rgb(violet.bottom)) }, slab)
	local half = math.floor(L.slab / 2)
	Ui.make("Frame", { Name = "Square", BorderSizePixel = 0, BackgroundColor3 = rgb(violet.bottom), Position = UDim2.fromOffset(0, half), Size = UDim2.new(1, 0, 0, L.slab - half), ZIndex = 2, Active = false }, card)
	Ui.make("Frame", { Name = "Line", BorderSizePixel = 0, BackgroundColor3 = rgb(T.colours.ink), Position = UDim2.fromOffset(0, L.slab), Size = UDim2.new(1, 0, 0, 4), ZIndex = 3, Active = false }, card)

	-- the level badge: a violet block with a white inner ring, the number in mega
	local badgeHolder, badge = Blocks7.block(face, {
		top = violet.base, bottom = violet.edge, edgeColour = T.lerpHex(violet.edge, T.colours.ink, 0.4), radius = math.floor(L.badge * 0.22),
		outline = T.outline.panel, edge = T.edge.panel, Size = UDim2.fromOffset(L.badge, L.badge), AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0), ZIndex = 6, Name = "Badge",
	})
	local ring: Frame = Ui.make("Frame", { Name = "Ring", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), ZIndex = 6, Active = false }, badge)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, math.max(4, math.floor(L.badge * 0.22) - 6)) }, ring)
	Ui.make("UIStroke", { Thickness = T.outline.normal, Color = rgb(violet.top) }, ring)
	local number = Blocks7.text(badge, {
		Name = "Level", text = tostring(o.level), size = L.numberSize, token = "mega", form = form, colour = T.colours.white, onColour = true, fit = true,
		Size = UDim2.new(1, -20, 1, -16), Position = UDim2.fromOffset(10, 8), ZIndex = 7,
	})

	-- "LEVEL UP": hero, in the skill colour's on-paper tone, no stroke (text on paper never has one)
	local hero = Blocks7.text(card, {
		Name = "Hero", text = string.upper(o.heroText), token = "hero", form = form, colour = violet.onLight, fit = true,
		Size = UDim2.new(1, -2 * L.pad, 0, L.heroH), Position = UDim2.fromOffset(L.pad, L.heroY - L.out), ZIndex = 4,
	})

	-- reward tiles (A7): one per reward, same size, icon over a short caption
	local tiles: { GuiObject } = {}
	local tokenTile: GuiObject? = nil
	for i, r in rows do
		local x = L.tilesX + (i - 1) * (L.tileW + L.tileGap)
		local cell: Frame = Ui.make("Frame", { Name = "Reward" .. i, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, L.tilesY - L.out), Size = UDim2.fromOffset(L.tileW, L.tile + L.captionH), ZIndex = 4 }, card)
		local wash = T.lerpHex(T.colours.card, violet.top, 0.25)
		local th, tf = Blocks7.block(cell, {
			top = wash, bottom = wash, edgeColour = T.lerpHex(wash, violet.edge, 0.35), radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip + 1,
			Size = UDim2.fromOffset(L.tile, L.tile), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), ZIndex = 4, Name = "Tile",
		})
		local key = if r.icon == "star" or r.icon == nil then "skillpoint" else r.icon -- callers still name the old glyph for the point
		local ic = Blocks7.icon(key, L.tileIcon, tf)
		ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 5
		Blocks7.text(cell, {
			Name = "Caption", text = r.text, token = "label", form = form, colour = T.colours.inkSoft, wrap = true, fit = true, yAlign = Enum.TextYAlignment.Top,
			Size = UDim2.fromOffset(L.tileW, L.captionH - 4), Position = UDim2.fromOffset(0, L.tile + 4), ZIndex = 4,
		})
		if key == "skillpoint" and not tokenTile then
			tokenTile = th
		end
		table.insert(tiles, cell)
	end

	-- one primary button, medium width: "Nice!"
	local btnHolder = Blocks7.button(card, {
		variant = "primary", text = o.buttonText, form = form, Name = "Nice",
		Size = UDim2.fromOffset(L.btnW, L.btnH), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, L.btnY - L.out), ZIndex = 6,
		onClick = o.onPrimary,
	})

	local stage = {} :: any
	stage.holder, stage.face = holder, face

	-- The staging, once the card is on its way in: rays, the badge slams in and counts up, tiles pop 60 ms apart,
	-- confetti in the skill colours.
	function stage.play()
		if Motion.isReduced() then
			rays.Visible = true
			return
		end
		Motion.popIn(badgeHolder, { from = 0.3, delay = 0.08, spring = "bouncy" })
		Motion.popIn(hero, { from = 0.8, delay = 0.2 })
		for _, cell in tiles do
			cell.Visible = false
		end
		task.delay(Motion.dur.slow or 0.4, function()
			if not holder.Parent then
				return
			end
			rays.Visible = true
			Motion.popIn(rays, { from = 0.4 })
			Motion.loop(rays, 22, "linear", { Rotation = 360 }, false)
			if o.level > 1 then
				Motion.countTo(number, o.level - 1, o.level, 0.3, function(n: number): string
					return tostring(math.floor(n + 0.5))
				end)
			end
			Motion.punch(badgeHolder, 0.18)
			local at = badgeHolder.AbsolutePosition + badgeHolder.AbsoluteSize / 2
			Motion.confetti(at, if o.level % 5 == 0 then 60 else 30, { violet.base, violet.top, T.accent.gold.base, T.colours.white })
			for _, cell in tiles do
				cell.Visible = true
			end
			Motion.entrance(tiles, { step = 0.06, from = 0.5 })
		end)
		task.delay(1.1, function()
			if holder.Parent and btnHolder.Parent then
				Motion.breathe(btnHolder, { peak = 1.04, period = 1.6 })
			end
		end)
	end

	-- Rewards land: the skill point token flies from its tile to the Skills tile on the HUD, which takes a punch.
	-- (The HUD comes back as the card leaves; the tile's badge count rises with the state, as it always does.)
	function stage.leave()
		Motion.cancelAll(rays)
		rays.Visible = false -- the rays sit outside the face, so they go at once rather than outlast its fade
		local from, to = tokenTile, skillsTile()
		if from and to and from.Parent then
			Motion.flyFrom(from, to, "skillpoint", 1, {
				size = 36,
				onArrive = function()
					if to.Parent then
						Motion.punch(to, 0.2)
					end
				end,
			})
		end
	end

	return stage :: Stage
end

return LevelUpStage
