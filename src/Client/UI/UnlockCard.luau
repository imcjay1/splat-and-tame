--!strict
-- The collectible card a Legendary, Mythic or Secret first catch ends on: the animal leaps away and comes back as its
-- card, spinning up out of that spot, landing with a ring of light, then flying into the Index. The face is
-- PetCard.block, so it is the very card (and the very living background, CardFx) the player finds in the Index.
-- Motion comes from UnlockCardSpec; Cinematics starts it and waits. A tap anywhere sends it on its way.

local RunService = game:GetService("RunService")

local Audio = require(script.Parent.Audio)
local BuyPanel = require(script.Parent.BuyPanel)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local Spec = require(script.Parent.UnlockCardSpec)
local TierArt = require(script.Parent.TierArt)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local UnlockCard = {}

export type Opts = {
	root: GuiObject, -- the design-px layer it is drawn on
	vw: number, vh: number, scale: number,
	from: Vector2, -- screen px it comes out of
	creatureId: string, rarity: string, rank: number, tier: string, name: string, odds: number?,
	palette: { number },
	target: () -> GuiObject?, -- the HUD button it flies into, asked for as it leaves
	onLeave: (() -> ())?, -- the HUD comes back here
	sound: boolean,
}
export type Handle = { wait: () -> (), stop: () -> () }

function UnlockCard.show(o: Opts): Handle
	-- required here, not above: PetCard pulls in the panel kit, which this module's owner loads before
	local PetCard = require(script.Parent.PetsUi.PetCard) :: any
	local reduced = Motion.isReduced()
	local plan = Spec.plan(o.rank, reduced)
	local row = (Theme7.rarity :: any)[o.rarity] or Theme7.rarity.Common
	local W, H = Spec.size(o.vw, o.vh)
	local middle = Vector2.new(o.vw / 2, o.vh * 0.47)
	local from = o.from / o.scale

	local layer = Ui.make("Frame", { Name = "UnlockCard", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Active = false }, o.root)
	local shade = Ui.make("TextButton", {
		Name = "Shade", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(Theme7.colours.scrim),
		BackgroundTransparency = 1, ZIndex = 1,
	}, layer)
	local mover = Ui.make("Frame", { Name = "Mover", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(W, H), ZIndex = 3, Active = false }, layer)
	local size = Ui.make("UIScale", { Name = "Size", Scale = 0.1 }, mover)
	-- light behind it: a glow, rays that open when it lands
	local halo = TierArt.image("glow_soft", mover, 1, row.glow, 1, 1)
	if halo then
		halo.Size = UDim2.fromOffset(H * 1.9, H * 1.9)
	end
	-- the card turns by its width alone; what is on it is laid out by scale, so it squashes with it
	local turner = Ui.make("Frame", { Name = "Turner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, mover)
	local front = Ui.make("Frame", { Name = "Front", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, turner)
	local block = PetCard.block(front, { config = Deps.Config }, { creatureId = o.creatureId, rarity = o.rarity, name = "", z = 2, big = true })
	if block.icon then
		block.icon.Position = UDim2.fromScale(0.5, 0.47)
		block.icon.Size = UDim2.fromScale(0.92, 0.92)
	end
	-- the back: the tier's deep colour, a paw and a rim
	local back = Ui.make("Frame", { Name = "Back", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, Active = false, Visible = false }, turner)
	Ui.corner(back, Theme7.component.card.radius)
	Ui.gradient(back, row.top, row.edge, 70)
	Ui.stroke(back, row.frame, Theme7.colours.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local inner = Ui.make("Frame", { Name = "Inner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.88), ZIndex = 2, Active = false }, back)
	Ui.corner(inner, 10)
	Ui.stroke(inner, 3, row.glow).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local paw = Ui.icon("pets", 64, nil, back)
	paw.AnchorPoint = Vector2.new(0.5, 0.5)
	paw.Position = UDim2.fromScale(0.5, 0.5)
	paw.Size = UDim2.fromScale(0.6, 0.45)
	paw.ZIndex = 3
	-- words: only while it faces front and stands still, so no text is ever squashed
	local words = Ui.make("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Active = false, Visible = false }, mover)
	Ui.text({ Name = "PetName", text = o.name, font = "hero", size = math.floor(H * 0.105), colour = Theme7.colours.white, fit = true, minSize = 12,
		Size = UDim2.new(1, -16, 0, math.floor(H * 0.16)), Position = UDim2.new(0, 8, 1, -math.floor(H * 0.2)), ZIndex = 6 }, words)
	local tag = Ui.chip({ Name = "Tier", text = string.upper(o.tier), variant = "rarity:" .. o.rarity, width = math.max(104, #o.tier * 14 + 30), height = 36, size = 18, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0), ZIndex = 8 }, words)
	local tagScale = Ui.make("UIScale", { Name = "Beat", Scale = 0 }, tag)
	local odds: any, oddsScale: any = nil, nil
	if o.odds and o.odds < math.huge then
		odds = Ui.chip({ Name = "Odds", text = Format.odds(o.odds), variant = "plate", colour = Theme7.accent.gold.top, width = math.max(110, #Format.odds(o.odds) * 9 + 28), height = 32,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 26), ZIndex = 8 }, words)
		oddsScale = Ui.make("UIScale", { Name = "Beat", Scale = 0 }, odds)
	end

	BuyPanel.setVisible(false) -- a stand's prices never sit under the card
	local t0 = os.clock()
	local skipAt: number? = nil
	local landed, leaving, gone = false, false, false
	local goal: Vector2? = nil
	local goalButton: GuiObject? = nil
	local ended = Instance.new("BindableEvent")
	local conn: RBXScriptConnection? = nil
	local rays: any = nil

	local function play(key: string, volume: number)
		if o.sound then
			pcall(Audio.play, key, volume)
		end
	end

	local function stop()
		if gone then
			return
		end
		gone = true
		if conn then
			conn:Disconnect()
		end
		if not leaving and o.onLeave then
			leaving = true
			pcall(o.onLeave)
		end
		BuyPanel.setVisible(true)
		Motion.cancelAll(layer)
		layer:Destroy()
		ended:Fire()
	end

	local function land()
		landed = true
		words.Visible = true
		play("impact", 0.55)
		play("newSpeciesStamp", 0.8)
		Motion.tween(tagScale, 0.28, "back", { Scale = 1 })
		if oddsScale then
			Motion.tween(oddsScale, 0.28, "back", { Scale = 1 }, 0.12)
		end
		if reduced then
			return
		end
		rays = Motion.rays(turner, row.glow)
		-- two rings of light run out from behind it
		for i = 1, 2 do
			local ring = TierArt.image("glow_ring", mover, 1, if i == 1 then 0xFFFFFF else row.glow, 1, 0.1)
			if ring then
				ring.Size = UDim2.fromOffset(H * 0.7, H * 0.7)
				local d = H * (1.7 + 0.6 * i)
				Motion.tween(ring, 0.45 + 0.15 * i, "exit", { Size = UDim2.fromOffset(d, d), ImageTransparency = 1 }, (i - 1) * 0.08)
			end
		end
		Motion.confetti(middle * o.scale, 14 + (o.rank - 5) * 10, o.palette, { spread = 1.1 })
		Motion.shine(block.face, { once = true })
	end

	local function leave()
		leaving = true
		words.Visible = false
		if rays then
			rays:cancel(false)
			rays = nil
		end
		if o.onLeave then
			pcall(o.onLeave)
		end
		play("orbitWhoosh", 0.6)
	end

	shade.Activated:Connect(function()
		if landed and not leaving and not skipAt then
			skipAt = os.clock()
		end
	end)

	local function step()
		if gone or not layer.Parent then
			stop()
			return
		end
		local t = os.clock() - t0
		if skipAt then
			t = plan.enter + plan.hold + (os.clock() - skipAt)
		end
		local p = Spec.sample(plan, t, reduced)
		if p.landed and not landed then
			land()
		end
		if p.leaving and not leaving then
			leave()
		end
		if leaving then
			-- The button is followed, not looked up once: the HUD is told to come back in this same frame, so its side
			-- column still counts as hidden and is sliding in (the card used to drop off the bottom: seen in Studio).
			local b = o.target()
			if b and b.Visible and b.AbsoluteSize.X > 0 then
				local spot = b.AbsolutePosition + b.AbsoluteSize / 2 - o.root.AbsolutePosition
				goal, goalButton = spot / o.scale, b
			elseif not goal then
				goal = Vector2.new(o.vw / 2, o.vh * 1.1) -- no button to fly to this early in the game
			end
		end
		local at: Vector2
		if p.leaving and goal and not reduced then
			at = Vector2.new(middle.X + (goal.X - middle.X) * (p.x - 1), middle.Y + (goal.Y - middle.Y) * (p.y - 1))
		else
			at = Vector2.new(from.X + (middle.X - from.X) * math.min(p.x, 1), from.Y + (middle.Y - from.Y) * math.min(p.y, 1))
		end
		mover.Position = UDim2.fromOffset(at.X, at.Y)
		mover.Rotation = p.tilt
		size.Scale = math.max(p.scale, 0.02)
		local c = math.cos(p.turn)
		turner.Size = UDim2.fromScale(math.max(math.abs(c), 0.04), 1)
		front.Visible, back.Visible = c >= 0, c < 0
		shade.BackgroundTransparency = 1 - 0.55 * p.dim
		if halo then
			halo.ImageTransparency = 1 - 0.75 * p.dim
		end
		if p.done then
			local b = goalButton
			if b and b.Parent then
				Motion.pop(b, { peak = 1.25 })
				play("coinPickup", 0.6)
			end
			stop()
		end
	end
	play("orbitWhoosh", 0.7)
	conn = RunService.RenderStepped:Connect(function()
		local ok, err = pcall(step)
		if not ok then
			warn("UnlockCard: " .. tostring(err))
			stop()
		end
	end)
	step()
	task.delay(plan.total + 3, stop) -- whatever happens, the screen comes back

	return {
		wait = function()
			if not gone then
				ended.Event:Wait()
			end
		end,
		stop = stop,
	}
end


return UnlockCard
