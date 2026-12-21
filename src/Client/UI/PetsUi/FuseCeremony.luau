--!strict
-- The fuse ceremony (design section 3): the spent copies fly in from the edges and slam into the pet, the pet
-- shakes harder as they land, a flash, then the reveal: the card pops back bigger with its new stars or its Shiny or
-- Gold look, Power counts up from the old number, rays and confetti, one line ("3 stars", "Shiny!", "Gold!").
-- The FusePet call runs while the copies fly, so the reveal never waits on a slow reply longer than it must; a
-- refusal unwinds the cards. Screen-space in the panel overlay, plus the vfx4 world effect when that library is in
-- the build (FxHook). One ceremony at a time. Roblox runtime.

local Motion = require(script.Parent.Parent.Motion)
local Kit = require(script.Parent.Parent.Panels.Kit)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetsCopy = require(script.Parent.PetsCopy)
local PetsModel = require(script.Parent.PetsModel)
local PetCard = require(script.Parent.PetCard)
local FxHook = require(script.Parent.FxHook)
local PetsNet = require(script.Parent.PetsNet)

local FuseCeremony = {}

local T7 = require(script.Parent.Parent.Theme7)
local P = T7.colours
-- UI pass 7 (Paintbox): the ceremony plays on a paper stage laid over the panel body, not on a dark dim. The pet
-- and its copies are the shared rarity blocks (PetCard.block), and the words are ink on paper. ACTION_COLOUR is the
-- bright accent for rays and confetti; ACTION_INK is the same hue dark enough to be the headline on paper.
local ACTION_COLOUR = { Star = T7.accent.gold.base, Shiny = T7.accent.blue.top, Gold = T7.accent.orange.base }
local ACTION_INK = { Star = T7.accent.gold.onLight, Shiny = T7.accent.blue.onLight, Gold = T7.accent.orange.onLight }
local MIN_FLY = 0.75 -- seconds of fly-in before the flash, even when the reply is instant
local running = false

function FuseCeremony.isRunning(): boolean
	return running
end

-- One copy flying in: a small rarity block.
local function tile(parent: Instance, api: any, card: PetsModel.Card, size: number, z: number): Frame
	local f = Ui.make("Frame", { Name = "Copy", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z }, parent)
	PetCard.block(f, api, { creatureId = card.creatureId, rarity = card.rarity, name = "", tier = card.tier, z = z })
	return f
end

-- Runs the whole thing. `card` is the pet before; `after` is FuseModel's predicted result (star, look, power) used
-- until the server's reply lands. onDone(ok) after the reveal is dismissed or the refusal has unwound.
function FuseCeremony.play(api: any, card: PetsModel.Card, action: string, substitute: boolean, copies: number, after: any, onDone: (boolean) -> ())
	if running then
		return
	end
	running = true
	local overlay: Frame = api.overlay()
	api.clearOverlay()
	api.pauseRender(12)
	local size = overlay.AbsoluteSize
	local scale = math.max(Ui.scale(), 0.01)
	local W, H = size.X / scale, size.Y / scale
	local cx, cy = W / 2, H * 0.46
	local accent = ACTION_COLOUR[action] or ACTION_COLOUR.Star
	local rc = PetCard.rarityColour(card.rarity)

	local dim = Ui.make("TextButton", { Name = "FuseDim", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.rgb(P.paper), BackgroundTransparency = 1, ZIndex = 40 }, overlay)
	Ui.corner(dim, T7.component.card.radius)
	Motion.tween(dim, 0.2, "standard", { BackgroundTransparency = 0.04 })

	-- the pet in the middle
	local hero = Ui.make("Frame", { Name = "Hero", BackgroundTransparency = 1, Size = UDim2.fromOffset(132, 132), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy), ZIndex = 44 }, overlay)
	local heroBlock = PetCard.block(hero, api, { creatureId = card.creatureId, rarity = card.rarity, name = "", look = card.look, variant = card.variant, tier = card.tier, z = 44 })
	local heroImg: GuiObject = heroBlock.icon or hero
	Motion.popIn(hero, { from = 0.7 })
	api.audio.play("riser", 0.55)
	FxHook.play("fuse", { rarity = card.rarity, action = action })

	-- the copies: up to 8 tiles stand for however many are spent
	local shown = math.clamp(copies, 2, 8)
	local tiles: { Frame } = {}
	local radius = math.min(W, H) * 0.42
	for i = 1, shown do
		local a = (i - 1) / shown * math.pi * 2 - math.pi / 2
		local t = tile(overlay, api, card, 56, 42)
		t.Position = UDim2.fromOffset(cx + math.cos(a) * radius, cy + math.sin(a) * radius)
		Motion.popIn(t, { from = 0.4, delay = (i - 1) * 0.03 })
		table.insert(tiles, t)
	end
	local landed = 0
	for i, t in tiles do
		Motion.tween(t, 0.42, "backIn", { Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(24, 24) }, 0.18 + (i - 1) * 0.05):onDone(function()
			landed += 1
			t.Visible = false
			Motion.shake(hero, { amplitude = 2 + landed * 1.2, flash = false })
			api.audio.play("splatPop", 0.25 + landed * 0.03)
		end)
	end

	-- the server call, in parallel with the fly-in
	local started = os.clock()
	local res: any = nil
	task.spawn(function()
		res = PetsNet.fuse(api, card.uid, action, substitute)
	end)

	local closed = false
	local function finish(ok: boolean)
		if closed then
			return
		end
		closed = true
		Motion.tween(dim, 0.2, "exit", { BackgroundTransparency = 1 })
		for _, child in overlay:GetChildren() do
			if child ~= dim and child:IsA("GuiObject") then
				Motion.tween(child, 0.18, "exit", { Size = UDim2.fromOffset(0, 0) })
			end
		end
		task.delay(0.24, function()
			api.clearOverlay()
			running = false
			api.resumeRender()
			onDone(ok)
		end)
	end

	task.spawn(function()
		while res == nil or os.clock() - started < MIN_FLY do
			task.wait(0.03)
			if not overlay.Parent then
				running = false
				return
			end
		end
		if not res.ok then
			Motion.shake(hero, { amplitude = 8, flash = true })
			task.wait(0.35)
			finish(false)
			return
		end
		-- flash
		local data = res.data or {}
		local newStar = if type(data.star) == "number" then data.star else after.star
		local newPower = if type(data.power) == "number" then data.power else after.power
		local look = after.look
		if data.variant == "Shiny" then
			look = "Shiny"
		elseif type(data.variant) == "string" and data.variant ~= "None" then
			look = "Gold"
		end
		Motion.flash(P.white, 0.85, 0.45)
		api.audio.play("flashStinger", 0.7)
		-- reveal
		task.wait(0.12)
		-- the new look: its badge appears on the block (the outline stays ink, as everywhere)
		if look and look ~= card.look then
			PetCard.badge(heroBlock.face, look, look, 49, UDim2.new(0.5, -29, 0, 4))
		end
		if heroImg:IsA("ImageLabel") and look == "Gold" then
			(heroImg :: ImageLabel).ImageColor3 = Color3.fromRGB(255, 226, 140)
		end
		hero.Size = UDim2.fromOffset(170, 170)
		Motion.popIn(hero, { from = 0.5 })
		if Motion.effects().loops then
			Motion.rays(hero, accent)
		end
		api.audio.play(if action == "Star" then "bannerRare" else "impact", 0.7)
		local heroCentre = Kit.centre(hero)
		Motion.confetti(heroCentre, if action == "Gold" then 60 elseif action == "Shiny" then 46 else 30,
			{ accent, P.white, rc }, { spread = 220 })
		local line = if action == "Shiny" then PetsCopy.fuse.revealShiny elseif action == "Gold" then PetsCopy.fuse.revealGold
			else PetsCopy.render(PetsCopy.fuse.revealStar, { star = newStar })
		local title = Kit.fit(overlay, line, Kit.type("hero"), ACTION_INK[action] or ACTION_INK.Star, Enum.TextXAlignment.Center, UDim2.fromOffset(W - 40, 54),
			UDim2.fromOffset(cx, cy - 150), Vector2.new(0.5, 0.5))
		title.ZIndex = 48
		Motion.popIn(title, { from = 0.3 })
		local name = Kit.fit(overlay, card.name, Kit.type("heading"), P.ink, Enum.TextXAlignment.Center, UDim2.fromOffset(W - 40, 28),
			UDim2.fromOffset(cx, cy + 102), Vector2.new(0.5, 0.5))
		name.ZIndex = 48
		local stars = PetCard.stars(overlay, newStar, 22, UDim2.fromOffset(cx, cy + 126), Vector2.new(0.5, 0), 48)
		Motion.entrance(stars:GetChildren() :: any, { step = 0.06 })
		local power = Kit.fit(overlay, PetsModel.short(card.power), Kit.type("title"), PetCard.GOLD, Enum.TextXAlignment.Center, UDim2.fromOffset(W - 40, 36),
			UDim2.fromOffset(cx, cy + 172), Vector2.new(0.5, 0.5))
		power.ZIndex = 48
		Motion.countTo(power, card.power, newPower, 0.9, function(n: number): string
			return PetsModel.short(n)
		end)
		local btn = Kit.action(overlay, api, PetsCopy.fuse.continue, true, function()
			finish(true)
		end, { variant = "green", width = 180, height = math.max(api.minTouch, 48), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx, math.min(H - 40, cy + 224)), ZIndex = 50 })
		Motion.popIn(btn.Parent or btn, { delay = 0.5 })
		dim.Activated:Connect(function()
			if running then
				finish(true)
			end
		end)
		task.delay(4.5, function()
			if running and overlay.Parent then
				finish(true)
			end
		end)
	end)
end

return FuseCeremony
