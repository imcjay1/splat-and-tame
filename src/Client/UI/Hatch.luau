--!strict
-- The egg hatch (pass 9): the pod drops in with a bounce, wobbles harder and harder, cracks in stages and bursts;
-- the reveal is tinted by rarity (beam, confetti, flash, shake, sound). Legendary and better, and Shiny or Gold,
-- get an extra beat first (rays and a slow-motion pause), a new species a NEW! stamp. Then the pet's name, rarity,
-- power and "Added to your pen". Roblox runtime; every number comes from HatchModel (pure, Lune-tested).
--
--   Hatch.init(hooks)                        UI.client wires the shop, the coins and the toasts in
--   Hatch.play(results, ctx)                 results are the server's TameResults, known before anything moves
--   Hatch.startAuto(eggId, art)              Auto open: keeps opening while affordable; stops on Legendary+ or new
--   Hatch.isAuto(), Hatch.sessionHatches()
--   Hatch.playExclusive(info)                a store pod: an animal that is not in Config.Creatures (see below)
--   Hatch.slots()                            what the pod shop sells this player now (the pods on the hub shelf)
--
-- premium12: the pod is the real 3D egg (HatchEgg, its own model and its own way to burst). The 2D pod is still here for
-- Low effects and for a pod whose model is not in the place. Same plan, same clock, same rules either way.
--
-- ctx.mode: "one" | "three" | "all" (Epic and better get the reveal, the rest are counted) | "auto" | "nest"
-- (R9 Paint Nest: the same presentation one step bigger). The centre is owned through Present.hold("hatch"), so
-- cards and toasts wait. Tap (or A / Space / Enter) skips to the reveal, a second tap moves on.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local AltarCopy = require(script.Parent.AltarCopy)
local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local CreatureIcon = require(script.Parent.CreatureIcon)
local ClientState = require(script.Parent.ClientState)
local Cursor = require(script.Parent.Cursor)
local Deps = require(script.Parent.Deps)
local HatchCopy = require(script.Parent.HatchCopy)
local HatchEgg = require(script.Parent.HatchEgg)
local HatchModel = require(script.Parent.HatchModel)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Format = require(script.Parent.Format)
local ShopModel = require(script.Parent.ShopModel)
local Silhouette = require(script.Parent.Silhouette)
local Sounds = require(script.Parent.Sounds)
local Theme7 = require(script.Parent.Theme7)
local TierWord = require(script.Parent.TierWord)
local Ui = require(script.Parent.UiKit)
local PetsUi = script.Parent.PetsUi
local NewPets = require(PetsUi.NewPets)

local Hatch = {}

local T = Theme7
local Config = Deps.Config
local LOCK = "hatch"
local SCRIM = 0.14 -- how much of the world shows behind the egg
local COVERED = { "SplatUI", "SplatPanels", "SplatPrompt", "SplatBuyPanel", "SplatPortalPanel", "SplatCoinsTop" } -- put away while an egg is on screen

export type Hooks = {
	slots: () -> { any }, -- the pod shop's EggShopState slots
	coins: () -> number,
	openShop: (() -> ())?, -- back to the pod shelf when Auto open stops
	toast: ((text: string, tone: string) -> ())?,
}
-- buy / onStop (16 Dec altar Auto): the caller's own buy step (results, or nil and a stop reason) and a callback
-- with the reason when the run ends; without them Auto open buys from the pod shop as before.
export type Ctx = { mode: string?, eggId: string?, art: string?, nest: boolean?, buy: (() -> ({ any }?, string?))?, onStop: ((string) -> ())? }

local hooks: Hooks? = nil
local queue: { { results: { any }, ctx: Ctx, auto: boolean? } } = {}
local running = false
-- pass 11 pet popups: the best pet of the last hand-opened batch, and who wants it once the hatch screen closes
local landedBest: any = nil
local landedFn: ((any) -> ())? = nil
local hatchesThisSession = 0
local fastOn = false
local auto: HatchModel.Auto? = nil
local autoIntroShown = false
local autoIntroPending = false
local gui: ScreenGui? = nil

-- Pods opened ever (saved, PlayerData.hatch.opened), or this session's count before the state has it.
local function openedEver(): number
	local st = ClientState.get()
	local saved = if st and type(st.hatch) == "table" then st.hatch.opened or 0 else 0
	return math.max(saved, hatchesThisSession)
end

-- A one-time intro: shown once ever (saved through HatchSeen), and once per session if the state is not in yet.
local function introDue(key: string): boolean
	local st = ClientState.get()
	local seen = st and type(st.hatch) == "table" and type(st.hatch.intros) == "table" and st.hatch.intros[key] == true
	return not seen
end

local function introShown(key: string)
	pcall(function()
		Deps.Net.send("HatchSeen", "intro", key)
	end)
end

local function rankOf(rarity: string): number
	local r = Config.RarityById[rarity]
	return if r then r.rank else 1
end

local function rowOf(rarity: string): any
	return (T.rarity :: any)[rarity] or T.rarity.Common
end

-- An exclusive (Hatch.playExclusive) brings its own name, colour and model: it has no row in Config.Creatures.
export type Exclusive = {
	name: string, -- as it reads on the card
	template: string, -- ReplicatedStorage.CreatureModels.<template>
	label: string?, -- the word in the rarity chip (default "Exclusive")
	colour: number?, -- 0xRRGGBB: the light in the canvas, the beam, the card's edge (default gold)
	line: string?, -- the line under it, e.g. what it earns
	eggId: string?, -- default "MasterpiecePod"
	gold: boolean?, -- its Gold version: the extra sparkle pass
}
local function mix(a: number, b: number, k: number): number
	local out = 0
	for _, shift in { 16, 8, 0 } do
		local x, y = bit32.extract(a, shift, 8), bit32.extract(b, shift, 8)
		out += bit32.lshift(math.floor(x + (y - x) * k + 0.5), shift)
	end
	return out
end
local function lookOf(r: any): any
	local x: Exclusive? = r.exclusive
	if not x then
		return rowOf(r.rarity)
	end
	local c = x.colour or T.rarity.Legendary.base
	return { base = c, top = mix(c, 0xFFFFFF, 0.45), bottom = mix(c, 0x000000, 0.2), edge = mix(c, 0x1A1430, 0.45), glow = mix(c, 0xFFFFFF, 0.3), frame = T.rarity.Legendary.frame }
end
-- The creature row a result draws from: Config's, or one made of the exclusive's own words.
local function defOf(r: any): any
	local x: Exclusive? = r.exclusive
	return if x then { id = x.template, modelKey = x.template, displayName = x.name } else Config.CreatureById[r.creatureId]
end

local function playCue(key: string, fallback: string, volume: number)
	local id = (Sounds.ids :: any)[key]
	local hasOwn = (type(id) == "string" and id ~= "") or (Sounds.fallback :: any)[key] ~= nil
	Audio.play(if hasOwn then key else fallback, volume)
end

local function send(name: string, value: string)
	pcall(function()
		Deps.Net.send("ClientEvent", name, value)
	end)
end

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "SplatHatch"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 30 -- over panels (20) and toasts (25), under SplatFx (40) where the confetti and flash draw
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Enabled = false
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end

------------------------------------------------------------------------ pieces
-- Crack stages on the pod, in the pod's 0..1 square: a zigzag, then a branch, then a second line.
local CRACKS: { { { number } } } = {
	{ { 0.18, 0.46, 0.34, 0.4 }, { 0.34, 0.4, 0.48, 0.5 }, { 0.48, 0.5, 0.62, 0.42 }, { 0.62, 0.42, 0.8, 0.5 } },
	{ { 0.48, 0.5, 0.44, 0.64 }, { 0.44, 0.64, 0.52, 0.74 } },
	{ { 0.62, 0.42, 0.6, 0.3 }, { 0.6, 0.3, 0.7, 0.22 }, { 0.34, 0.4, 0.3, 0.28 } },
}

local function drawCracks(parent: Instance, size: number, z: number, colour: number?): { Frame }
	local stages: { Frame } = {}
	for i, segs in CRACKS do
		local layer = Instance.new("Frame")
		layer.Name = "Crack" .. i
		layer.BackgroundTransparency = 1
		layer.Size = UDim2.fromScale(1, 1)
		layer.ZIndex = z
		layer.Visible = false
		layer.Parent = parent
		for _, s in segs do
			local x1, y1, x2, y2 = s[1] * size, s[2] * size, s[3] * size, s[4] * size
			local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
			local seg = Instance.new("Frame")
			seg.BorderSizePixel = 0
			seg.BackgroundColor3 = Ui.rgb(colour or T.colours.ink)
			seg.AnchorPoint = Vector2.new(0.5, 0.5)
			seg.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
			seg.Size = UDim2.fromOffset(len + 2, math.max(3, math.floor(size * 0.025)))
			seg.Rotation = math.deg(math.atan2(y2 - y1, x2 - x1))
			seg.ZIndex = z
			seg.Parent = layer
		end
		stages[i] = layer
	end
	return stages
end

-- The creature: its icon, else its model in a viewport, else the rarity disc with initials (PetIcon).
local function creatureArt(parent: Instance, creatureId: string, size: number, z: number, own: any?): GuiObject
	local def = own or Config.CreatureById[creatureId]
	local g = Silhouette.draw(parent, Config.Icons, def, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z, lit = true })
	if g then
		return g
	end
	local PetIcon = require(PetsUi.PetIcon)
	return PetIcon.draw(parent, { config = Config }, creatureId, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z })
end

-- 16 Dec: the creature's own model, lit, in a ViewportFrame that the hatch clock spins. nil when the model is not in
-- ReplicatedStorage.CreatureModels (then the icon is used).
type Spin = { cam: Camera, centre: Vector3, dist: number, height: number }
local function modelView(parent: Instance, creatureId: string, size: number, z: number, own: any?): (ViewportFrame?, Spin?)
	if Motion.isLowEffects() then
		return nil, nil
	end
	local def = own or Config.CreatureById[creatureId]
	local key = def and (def.modelKey or def.id)
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local src = if folder and type(key) == "string" then folder:FindFirstChild(key) else nil
	if not (src and src:IsA("Model")) then
		return nil, nil
	end
	local model = src:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Model"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromOffset(size, size)
	vp.Position = UDim2.fromScale(0.5, 0.5)
	vp.AnchorPoint = Vector2.new(0.5, 0.5)
	vp.ZIndex = z
	vp.Ambient = Color3.fromRGB(170, 170, 170)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	model.Parent = vp
	local ok, cf, ext = pcall(function()
		return model:GetBoundingBox()
	end)
	if not ok then
		vp:Destroy()
		return nil, nil
	end
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local radius = math.max(ext.X, ext.Y, ext.Z) * 0.5
	local dist = radius / math.tan(math.rad(15)) * 1.2
	local spin: Spin = { cam = cam, centre = cf.Position, dist = dist, height = dist * 0.25 }
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, spin.height, -dist), cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent
	return vp, spin
end

-- The pet's power as the Pets page shows it, from the pen entry once the state has it.
local function powerOf(uid: string): string?
	local ok, text = pcall(function(): string?
		local state = ClientState.get()
		if not state then
			return nil
		end
		for _, e in state.pen or {} do
			if e.uid == uid then
				local PetsDeps = require(PetsUi.PetsDeps)
				local PetsModel = require(PetsUi.PetsModel)
				local card = PetsModel.card(e, state, PetsDeps.get(state))
				return if card then PetsModel.short(card.power) else nil
			end
		end
		return nil
	end)
	return if ok then text else nil
end

local function rect(f: GuiObject, r: HatchModel.Rect)
	f.Position = UDim2.fromOffset(r.x, r.y)
	f.Size = UDim2.fromOffset(r.w, r.h)
end

------------------------------------------------------------------------ one screen of pods
type Live = {
	slot: HatchModel.Slot, col: HatchModel.Column, holder: Frame, pod: CanvasGroup, glow: Frame, cracks: { Frame },
	art: GuiObject?, fired: { [number]: boolean }, burstDone: boolean, revealDone: boolean, raysOn: boolean,
	spin: Spin?, buildOn: boolean, darkOn: boolean, egg: HatchEgg.Egg?,
	shapes: { Shape }, word: Frame?, rung: number, -- 23 Dec: the opening act
}
type Shape = { holder: Frame, scale: UIScale }

-- The animals this pod can give, as the pod's own drop list says (rarest last), up to eight; the ones that did come out are
-- among them. Nothing here knows or shows which it will be.
local function couldBe(ctx: Ctx, results: { any }): { string }
	local ids: { string } = {}
	local seen: { [string]: boolean } = {}
	local function add(id: any)
		if type(id) == "string" and not seen[id] and Config.CreatureById[id] ~= nil then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	for _, r in results do
		add(r.creatureId)
	end
	local islandId: string? = nil
	for _, r in results do
		local d = Config.CreatureById[r.creatureId]
		islandId = islandId or (d and d.island)
	end
	for _, st in Config.Stages do
		if ctx.eggId ~= nil and st.eggId == ctx.eggId then
			for i = #(st.species or {}), 1, -1 do
				if #ids < 8 then
					add(st.species[i])
				end
			end
		end
	end
	local step = 0
	for _, d in Config.Creatures do
		if #ids >= 8 then
			break
		end
		if d.island == islandId then
			step += 1
			if step % 3 == 1 then
				add(d.id)
			end
		end
	end
	table.sort(ids, function(a, b)
		local ra, rb = rankOf(Config.CreatureById[a].rarity), rankOf(Config.CreatureById[b].rarity)
		return if ra ~= rb then ra < rb else a < b
	end)
	return ids
end

local function shape(parent: Instance, id: string, podW: number): Shape
	local size = math.floor(podW)
	local h = Instance.new("Frame")
	h.Name = "Could_" .. id
	h.BackgroundTransparency = 1
	h.AnchorPoint = Vector2.new(0.5, 0.5)
	h.Size = UDim2.fromOffset(size, size)
	h.Visible = false
	h.Parent = parent
	local disc = Instance.new("Frame")
	disc.Name = "Halo"
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.Size = UDim2.fromScale(0.9, 0.9)
	disc.BorderSizePixel = 0
	disc.BackgroundColor3 = Ui.rgb(rowOf(Config.CreatureById[id].rarity).base)
	disc.Parent = h
	Ui.pill(disc)
	Ui.stroke(disc, math.max(3, math.floor(size * 0.04)), T.colours.ink)
	local icon = CreatureIcon.iconFor(Config.Icons, id, false)
	if icon then
		local im = Instance.new("ImageLabel")
		im.BackgroundTransparency = 1
		im.Image = icon.image
		im.ImageColor3 = Ui.rgb(T.colours.ink)
		im.ScaleType = Enum.ScaleType.Fit
		im.AnchorPoint = Vector2.new(0.5, 0.5)
		im.Position = UDim2.fromScale(0.5, 0.5)
		im.Size = UDim2.fromScale(0.78, 0.78)
		im.Parent = h
		if not im.IsLoaded then
			-- its picture is still on the way: a question mark says the same thing meanwhile
			local q = Blocks7.text(h, { text = "?", token = "heading", form = Ui.form(), colour = T.colours.white, onColour = true, Size = UDim2.fromScale(0.7, 0.7),
				Position = UDim2.fromScale(0.15, 0.15), ZIndex = 8, fit = true, Name = "Who" })
			im:GetPropertyChangedSignal("IsLoaded"):Once(function()
				q:Destroy()
			end)
		end
	end
	local sc = Instance.new("UIScale")
	sc.Scale = 0
	sc.Parent = h
	return { holder = h, scale = sc }
end

-- One frame of the opening act on one pod: the shapes, then the climb (the glow, a kick and the rarity's word).
local function openingAct(stage: Frame, l: Live, lt: number, form: string)
	local p = l.slot.plan
	for i, s in l.shapes do
		local x, y, k, seen = HatchModel.orbit(p, i, #l.shapes, lt)
		s.holder.Visible = seen > 0.02
		if seen > 0.02 then
			s.holder.Position = UDim2.fromScale(0.5 + x, 0.5 + y)
			s.scale.Scale = k * seen
			local front = if y > -0.02 then 7 else 2
			s.holder.ZIndex = front
			for _, d in s.holder:GetDescendants() do
				if d:IsA("GuiObject") then
					d.ZIndex = if d:IsA("ImageLabel") then front + 1 else front
				end
			end
		end
	end
	local rung = HatchModel.rungAt(p, lt)
	if not rung or lt >= p.burst then
		return
	end
	if rung.rank ~= l.rung then
		l.rung = rung.rank
		local r = Config.Rarities[rung.rank]
		local row = rowOf(r.id)
		l.glow.BackgroundColor3 = Ui.rgb(row.glow)
		l.glow.BackgroundTransparency = 0.45
		Motion.tween(l.glow, 0.3, "decel", { BackgroundTransparency = 0.72 })
		Motion.punch(l.holder, 0.05 + 0.015 * rung.rank)
		if l.word then
			l.word:Destroy()
		end
		-- the word sits where the pet's card will be, so the eye is already there for the reveal
		local col = l.col
		local h = math.floor(T.type("heading", form) * 1.5)
		local w = Instance.new("Frame")
		w.Name = "Rung"
		w.BackgroundTransparency = 1
		w.AnchorPoint = Vector2.new(0.5, 0.5)
		w.Position = UDim2.fromOffset(col.card.x + col.card.w / 2, col.card.y + col.card.h - h)
		w.Size = UDim2.fromOffset(col.card.w, h)
		w.ZIndex = 21
		w.Parent = stage
		TierWord.build(w, { Name = "Rarity", Size = UDim2.fromScale(1, 1), ZIndex = 21, size = h, text = string.upper(r.displayName), rarity = r.id })
		Motion.pop(w, { peak = 1.25 })
		l.word = w
	end
end

local function sizes(form: string): HatchModel.Sizes
	return {
		heading = T.type("heading", form), label = T.type("label", form), chip = T.pick(T.component.chip.height, form),
		button = T.pick(T.component.button.height.medium, form), touch = Ui.minTouch(),
	}
end

-- Builds the reveal card under a pod: name, the rarity chip (with Shiny or Gold), power and the pen line.
local function revealCard(stage: Frame, live: Live, form: string)
	local col, r = live.col, live.slot.result
	local def = defOf(r)
	local own: Exclusive? = r.exclusive
	local row = lookOf(r)
	local holder, face = Blocks7.block(stage, { ramp = "paper", radius = T.radius.card, outline = row.frame or T.outline.normal, edge = T.edge.card, bevel = false,
		Size = UDim2.fromOffset(col.card.w, col.card.h), Position = UDim2.fromOffset(col.card.x, col.card.y), ZIndex = 20, Name = "Reveal" })
	local stroke = holder:FindFirstChildWhichIsA("UIStroke", true)
	if stroke then
		stroke.Color = Ui.rgb(row.edge)
	end
	local function local_(rr: HatchModel.Rect): (UDim2, UDim2)
		return UDim2.fromOffset(rr.x - col.card.x, rr.y - col.card.y), UDim2.fromOffset(rr.w, rr.h)
	end
	local np, ns = local_(col.name)
	Blocks7.text(face, { text = if def then def.displayName else r.creatureId, token = "heading", form = form, Size = ns, Position = np, ZIndex = 22, fit = true })
	local finish = if r.finish and r.finish ~= "None" then Config.FinishById[r.finish] else nil
	local rarityName = (Config.RarityById[r.rarity] or { displayName = r.rarity }).displayName
	local word = if finish and finish.displayName ~= "" then finish.displayName .. " " .. rarityName else rarityName
	local rp, rs = local_(col.rarity)
	if own then
		Blocks7.text(face, { text = string.upper(own.label or HatchCopy.exclusive), token = "heading", form = form, colour = mix(row.edge, 0x000000, 0.1), Size = rs, Position = rp, ZIndex = 22, fit = true, Name = "Rarity" })
	else
		TierWord.build(face, { Name = "Rarity", Size = rs, Position = rp, ZIndex = 22, size = T.type("label", form), text = string.upper(word), rarity = r.rarity })
	end
	local pp, ps = local_(col.power)
	local power = if own then nil else powerOf(r.uid)
	-- 16 Dec: the coin rate beside the power, so a pull's worth reads at once
	local rate = if type(r.incomePerSecond) == "number" and r.incomePerSecond > 0 then HatchCopy.render(AltarCopy.coinsPerSec, { rate = Format.rate(r.incomePerSecond) }) else nil
	local function powerLine(pw: string?): string
		if own then
			return own.line or ""
		end
		local a = if pw then HatchCopy.render(HatchCopy.power, { power = pw }) else ""
		return if rate then (if a ~= "" then a .. "   " .. rate else rate) else a
	end
	Blocks7.text(face, { text = powerLine(power), token = "label", form = form, colour = T.colours.inkSoft,
		Size = ps, Position = pp, ZIndex = 22, fit = true, Name = "Power" })
	local qp, qs = local_(col.pen)
	Blocks7.text(face, { text = if r.penFull then HatchCopy.penFull else HatchCopy.addedToPen, token = "label", form = form,
		colour = if r.penFull then T.accent.orange.onLight else T.accent.green.onLight, Size = qs, Position = qp, ZIndex = 22, fit = true, Name = "Pen" })
	if Motion.isReduced() then
		holder.Visible = true
	else
		Motion.popIn(holder, { from = 0.6 })
	end
	-- the power comes from the pen entry; fill it in when the state catches up
	if not power and not own then
		task.delay(0.4, function()
			local p2 = powerOf(r.uid)
			local lbl = face:FindFirstChild("Power")
			if p2 and lbl and lbl:IsA("TextLabel") then
				lbl.Text = powerLine(p2)
			end
		end)
	end
end

local function burst(stage: Frame, root: Frame, live: Live)
	local p, r = live.slot.plan, live.slot.result
	local row = lookOf(r)
	local own = if r.exclusive then defOf(r) else nil
	local podAbs = live.holder.AbsolutePosition + live.holder.AbsoluteSize / 2
	live.pod.Visible = false
	local build = live.holder:FindFirstChild("BuildBeam")
	if build then
		build:Destroy()
	end
	-- the beam: a column of the rarity colour rising from the pod
	local beam = Instance.new("Frame")
	beam.Name = "Beam"
	beam.BorderSizePixel = 0
	beam.BackgroundColor3 = Ui.rgb(row.glow)
	beam.AnchorPoint = Vector2.new(0.5, 1)
	beam.Position = UDim2.new(0.5, 0, 0.5, 0)
	beam.Size = UDim2.new(0.55, 0, 0, live.col.pod.y + live.col.pod.h / 2 + 40)
	beam.ZIndex = 2
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 0.25) })
	grad.Parent = beam
	beam.Parent = live.holder
	Motion.tween(beam, 0.9 + p.step * 0.1, "decel", { BackgroundTransparency = 1 })
	Motion.flash(row.glow, p.flash, 0.35)
	if p.shake > 0 then
		Motion.shake(stage, { amplitude = p.shake })
	end
	local count = p.confetti
	if Motion.isLowEffects() then
		count = math.floor(count / 2)
	end
	if count > 0 and not Motion.isReduced() then
		Motion.confetti(Vector2.new(podAbs.X, podAbs.Y), count, { row.top, row.base, row.glow, T.colours.white })
	end
	if p.step >= 5 then
		Audio.duckMusic(2.5)
	end
	-- 16 Dec tiers: Epic and better punch the camera, Legendary and better drop the rarity banner across the screen,
	-- a Shiny or Gold gets a second, sparkling pass
	if p.fx.punch > 0 and not Motion.isReduced() then
		Motion.punch(stage, p.fx.punch)
	end
	if p.fx.banner then
		local rarityName = (Config.RarityById[r.rarity] or { displayName = r.rarity }).displayName
		local bandH = math.max(44, T.type("heading", Ui.form()) * 2)
		local band = Instance.new("Frame")
		band.Name = "Banner"
		band.BorderSizePixel = 0
		band.BackgroundColor3 = Ui.rgb(T.colours.ink)
		band.BackgroundTransparency = 0.25
		band.Size = UDim2.new(1, 0, 0, bandH)
		-- the pet's card is above the pod now (pass 11 pet popups), so the tier band sweeps under the pod
		band.Position = UDim2.fromOffset(0, live.col.pod.y + live.col.pod.h + 8)
		band.ZIndex = 26
		band.Parent = stage
		if r.exclusive then
			Blocks7.text(band, { text = string.upper(r.exclusive.label or HatchCopy.exclusive), token = "heading", form = Ui.form(), colour = row.top, onColour = true, Size = UDim2.fromScale(1, 1), ZIndex = 27, fit = true, Name = "Rarity" })
		else
			TierWord.build(band, { Name = "Rarity", Size = UDim2.fromScale(1, 1), ZIndex = 27, size = math.floor(bandH * 0.62), text = string.upper(rarityName), rarity = r.rarity })
		end
		if not Motion.isReduced() then
			Motion.slideIn(band, "left")
		end
	end
	if p.sparkle and not Motion.isReduced() then
		task.delay(0.35, function()
			if live.holder.Parent then
				local at = live.holder.AbsolutePosition + live.holder.AbsoluteSize / 2
				Motion.confetti(Vector2.new(at.X, at.Y), if Motion.isLowEffects() then 10 else 22, { T.colours.white, T.rarity.Legendary.glow, row.glow })
			end
		end)
	end
	-- the creature where the pod was: its own model spinning when it is loaded, else its icon
	local size = math.floor(live.col.pod.w * 0.92)
	local vp, spin = modelView(live.holder, r.creatureId, size, 6, own)
	local art: GuiObject = if vp then vp else creatureArt(live.holder, r.creatureId, size, 6, own)
	live.art = art
	live.spin = spin
	if not Motion.isReduced() then
		-- out of the painting: it starts small inside the frame and comes forward
		Motion.popIn(art, { from = if r.exclusive then 0.12 else 0.3 })
	end
	if p.variant then
		local look = if r.finish == Config.RarityTables.shinyFinishId then "shiny" else "golden"
		local mark = Ui.icon(look, math.max(28, math.floor(live.col.pod.w * 0.22)), nil, live.holder)
		mark.AnchorPoint = Vector2.new(1, 0)
		mark.Position = UDim2.fromScale(1, 0)
		mark.ZIndex = 8
		Motion.pop(mark, { delay = 0.15 })
	end
	if p.newSpecies then
		local tag = Blocks7.tag(live.holder, HatchCopy.newStamp, "pink", { Position = UDim2.new(0, -4, 0, 4), ZIndex = 9 })
		tag.Rotation = -12
		Motion.pop(tag, { delay = 0.2, peak = 1.3 })
	end
	local _ = root
end

-- Plays one screen (up to three pods). Returns how long it was watched and whether the player skipped.
local function playScreen(root: Frame, results: { any }, ctx: Ctx, summary: { HatchModel.Count }?, total: number?): (number, boolean)
	local info = Ui.info
	local form = Ui.form()
	local viewW = if info then info.viewW else root.AbsoluteSize.X
	local viewH = if info then info.viewH else root.AbsoluteSize.Y
	local isAuto = auto ~= nil
	local opts: HatchModel.Opts = { fast = isAuto and fastOn, reduced = Motion.isReduced(), nest = ctx.nest == true or ctx.mode == "nest",
		-- the opening act is for a pod somebody opened by hand: never on Auto, never where motion is reduced
		suspense = not isAuto and not Motion.isReduced() and #results > 0 and results[1].exclusive == nil }
	local skipNow: () -> () = function() end
	local slots, totalT = HatchModel.group(results, rankOf, opts)
	local S = HatchModel.stage(viewW, viewH, #slots, sizes(form), isAuto, HatchModel.fastAvailable(openedEver()), summary ~= nil)
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 1)
	stage.ZIndex = 2
	stage.Parent = root
	local podKey = ctx.art or ShopModel.eggArt(ctx.eggId, Blocks7.Icons7)
	local inside = if opts.suspense then couldBe(ctx, results) else {}
	local lives: { Live } = {}
	for i, sl in slots do
		local col = S.columns[i]
		local holder = Instance.new("Frame")
		holder.Name = "Pod" .. i
		holder.BackgroundTransparency = 1
		rect(holder, col.pod)
		holder.ZIndex = 3
		holder.Parent = stage
		local glow = Instance.new("Frame")
		glow.Name = "Glow"
		glow.BorderSizePixel = 0
		glow.BackgroundColor3 = Ui.rgb(lookOf(sl.result).glow)
		glow.BackgroundTransparency = 1
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.55)
		glow.Size = UDim2.fromScale(1.1, 1.1)
		glow.ZIndex = 3
		Ui.pill(glow)
		glow.Parent = holder
		local pod = Instance.new("CanvasGroup")
		pod.Name = "Pod"
		pod.BackgroundTransparency = 1
		pod.Size = UDim2.fromScale(1, 1)
		pod.AnchorPoint = Vector2.new(0.5, 0.5)
		pod.Position = UDim2.fromScale(0.5, -1.5) -- above the screen until its drop starts
		pod.ZIndex = 4
		pod.Parent = holder
		local img = Blocks7.icon(podKey, col.pod.w, pod)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.ZIndex = 4
		-- Rare and better: the cracks glow in the rarity colour
		local cracks = drawCracks(pod, col.pod.w, 5, if sl.plan.fx.glowCracks then lookOf(sl.result).glow else nil)
		-- the real egg; without one the 2D pod above plays, exactly as it always has
		local made, got = pcall(HatchEgg.new, holder, ctx.eggId, col.pod.w, lookOf(sl.result).glow, { reduced = opts.reduced == true, step = sl.plan.step })
		if not made then
			warn("Hatch: 3D egg: " .. tostring(got))
		end
		local egg: HatchEgg.Egg? = if made then got else nil
		pod.Visible = egg == nil
		-- who could be inside: dark shapes in rarity-coloured halos, circling the pod
		local shapes: { Shape } = {}
		for j, id in inside do
			if j > (if #slots == 1 then 8 else 5) then
				break
			end
			shapes[j] = shape(holder, id, col.pod.w)
		end
		table.insert(lives, { shapes = shapes, word = nil, rung = 0, slot = sl, col = col, holder = holder, pod = pod, glow = glow, cracks = cracks, fired = {}, burstDone = false, revealDone = false, raysOn = false, buildOn = false, darkOn = false, egg = egg })
	end
	-- the bottom bar: the hint, and Stop / Faster while Auto open runs
	-- the first Auto open of the session says what it does on the hint line (its one-time intro)
	local intro = isAuto and autoIntroPending
	autoIntroPending = false
	local hint = Blocks7.text(stage, { text = if intro then HatchCopy.autoIntro else HatchCopy.tapToSkip, token = "label", form = form, colour = T.colours.white,
		onColour = true, fit = true, wrap = intro, Size = UDim2.fromOffset(S.hint.w, if intro then S.bar.h else S.hint.h),
		Position = UDim2.fromOffset(S.hint.x, if intro then S.bar.y else S.hint.y), ZIndex = 30, Name = "Hint" })
	if S.stop then
		Blocks7.button(stage, { variant = "danger", text = HatchCopy.stop, form = form, token = "label", Size = UDim2.fromOffset(S.stop.w, S.stop.h),
			Position = UDim2.fromOffset(S.stop.x, S.stop.y), ZIndex = 40, Name = "Stop", audio = Audio, onClick = function()
				if auto then
					auto.on = false
					auto.reason = "Player"
				end
			end })
	end
	if S.fast then
		local fr = S.fast
		local function drawFast()
			local old = stage:FindFirstChild("Faster")
			if old then
				old:Destroy()
			end
			Blocks7.button(stage, { variant = if fastOn then "secondary" else "quiet", text = if fastOn then HatchCopy.fasterOn else HatchCopy.faster, icon = "lightning",
				form = form, token = "label", Size = UDim2.fromOffset(fr.w, fr.h), Position = UDim2.fromOffset(fr.x, fr.y), ZIndex = 40, Name = "Faster", audio = Audio,
				onClick = function()
					fastOn = not fastOn
					drawFast()
				end })
		end
		drawFast()
	end
	-- 16 Dec: a Skip button after SKIP_AFTER (the screen still taps through from the start); on Auto the bottom bar
	-- already has Stop and Faster, and holding anywhere fast-forwards instead
	local skipBtn: Frame? = nil
	if not isAuto then
		local bw = math.min(160, math.floor(S.bar.w / 4))
		local sb = Blocks7.button(stage, { variant = "quiet", text = AltarCopy.skip, form = form, token = "label", Size = UDim2.fromOffset(bw, S.bar.h),
			Position = UDim2.fromOffset(S.bar.x + S.bar.w - bw, S.bar.y), ZIndex = 40, Name = "Skip", audio = Audio, onClick = function()
				skipNow()
			end })
		sb.Visible = false
		skipBtn = sb
	end
	if summary and S.summary then
		local parts: { string } = {}
		for _, c in summary do
			table.insert(parts, HatchCopy.render(HatchCopy.countItem, { n = c.n, rarity = (Config.RarityById[c.rarity] or { displayName = c.rarity }).displayName }))
		end
		local text = if #slots > 0 then HatchCopy.render(HatchCopy.alsoGot, { list = table.concat(parts, ", ") })
			else HatchCopy.render(HatchCopy.opened, { n = total or 0 }) .. ": " .. table.concat(parts, ", ")
		Blocks7.text(stage, { text = text, token = "label", form = form, colour = T.colours.white, onColour = true, fit = true,
			Size = UDim2.fromOffset(S.summary.w, S.summary.h), Position = UDim2.fromOffset(S.summary.x, S.summary.y), ZIndex = 30, Name = "Summary" })
	end

	-- the clock: one Heartbeat driver for every pod on screen
	local t = 0
	local skipped = false
	local ended = false
	local maxBurst = 0
	for _, l in lives do
		maxBurst = math.max(maxBurst, l.slot.offset + l.slot.plan.burst)
	end
	local endAt = math.max(totalT, if #lives == 0 then 1.4 else 0)
	local holding = false
	local pressAt = 0
	local function tap()
		if t < maxBurst - 0.05 then
			skipped = true
			t = maxBurst -- straight to the reveal; the cues in between are dropped, not stacked
		else
			ended = true
		end
	end
	skipNow = tap
	local conns: { RBXScriptConnection } = {}
	local hit = root:FindFirstChild("Hit") :: TextButton?
	if hit then
		table.insert(conns, hit.Activated:Connect(function()
			-- on Auto a long press was a fast-forward, not a tap
			if isAuto and os.clock() - pressAt > 0.3 then
				return
			end
			tap()
		end))
		table.insert(conns, hit.MouseButton1Down:Connect(function()
			pressAt = os.clock()
			holding = isAuto
		end))
		table.insert(conns, hit.MouseButton1Up:Connect(function()
			holding = false
		end))
	end
	table.insert(conns, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.Space or k == Enum.KeyCode.Return then
			tap()
		elseif (k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.Backspace) and auto then
			auto.on = false
			auto.reason = "Player"
		elseif k == Enum.KeyCode.ButtonR2 or k == Enum.KeyCode.LeftShift then
			holding = isAuto
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input: InputObject)
		local k = input.KeyCode
		if k == Enum.KeyCode.ButtonR2 or k == Enum.KeyCode.LeftShift or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = false
		end
	end))
	local scrim = root:FindFirstChild("Hit") :: GuiObject?
	local darkNow = 0
	local started = os.clock()
	local done = false
	table.insert(conns, RunService.Heartbeat:Connect(function(dt: number)
		if done then
			return
		end
		-- the clock: slow motion through a Legendary build-up, 3x while held on Auto
		local speed = if holding then HatchModel.HOLD_SPEED else 1
		local wantDark = 0
		for _, l in lives do
			local lt = t - l.slot.offset
			local fx = l.slot.plan.fx
			if lt >= l.slot.plan.pauseStart and lt < l.slot.plan.pauseEnd then
				speed = math.min(speed, fx.slowmo)
				wantDark = math.max(wantDark, fx.darken)
			end
			-- the reveal's model turns slowly
			if l.spin then
				local sp = l.spin
				local a = (t - l.slot.offset - l.slot.plan.burst) * 1.4
				sp.cam.CFrame = CFrame.lookAt(sp.centre + Vector3.new(math.sin(a) * sp.dist, sp.height, -math.cos(a) * sp.dist), sp.centre)
			end
		end
		-- Epic and better: the screen darkens through the build-up and lifts at the burst
		if scrim and wantDark ~= darkNow then
			darkNow = wantDark
			Motion.tween(scrim, if wantDark > 0 then 0.35 else 0.25, "standard", { BackgroundTransparency = math.max(0, SCRIM - wantDark * 0.4) })
		end
		if skipBtn and not skipBtn.Visible and t >= HatchModel.SKIP_AFTER and t < maxBurst then
			skipBtn.Visible = true
			Motion.popIn(skipBtn, { from = 0.7 })
		end
		t += dt * speed
		for _, l in lives do
			local p, lt = l.slot.plan, t - l.slot.offset
			-- sound cues: each once, and only when it is due now (a skip drops the ones it jumped over)
			for i, c in p.cues do
				if not l.fired[i] and lt >= c.t then
					l.fired[i] = true
					if lt - c.t < 0.25 then
						playCue(c.key, c.fallback, c.volume)
					end
				end
			end
			if lt < 0 then
				continue
			end
			if l.egg then
				local fine, why = pcall(l.egg.step, p, lt)
				if not fine then -- a broken picture must never hold up a pet: back to the 2D pod
					warn("Hatch: 3D egg: " .. tostring(why))
					l.egg.destroy()
					l.egg = nil
					l.pod.Visible = not l.burstDone
				end
			end
			if #p.climb > 0 then
				openingAct(stage, l, lt, form)
			end
			if lt < p.burst then
				-- the drop: from above with a bounce on landing
				local k = math.clamp(lt / math.max(0.01, p.drop), 0, 1)
				local y = if k < 1 then -1.5 + 2 * (1 - (1 - k) ^ 3) else 0.5
				local bounce = if lt >= p.drop and lt < p.drop + 0.12 then math.sin((lt - p.drop) / 0.12 * math.pi) * 0.06 else 0
				l.pod.Position = UDim2.fromScale(0.5, y - bounce)
				l.pod.Rotation = HatchModel.wobbleAt(p, lt)
				local n = HatchModel.cracksAt(p, lt)
				for i, layer in l.cracks do
					layer.Visible = i <= n
				end
				-- Rare and better: a light beam rises out of the pod through the build-up
				if p.fx.beam and lt >= p.pauseStart and not l.buildOn then
					l.buildOn = true
					local bm = Instance.new("Frame")
					bm.Name = "BuildBeam"
					bm.BorderSizePixel = 0
					bm.BackgroundColor3 = Ui.rgb(lookOf(l.slot.result).glow)
					bm.BackgroundTransparency = 0.4
					bm.AnchorPoint = Vector2.new(0.5, 1)
					bm.Position = UDim2.fromScale(0.5, 0.55)
					bm.Size = UDim2.new(0.12, 0, 0, l.col.pod.y + l.col.pod.h)
					bm.ZIndex = 2
					local bg = Instance.new("UIGradient")
					bg.Rotation = 90
					bg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
					bg.Parent = bm
					bm.Parent = l.holder
					Motion.tween(bm, math.max(0.15, p.pauseEnd - p.pauseStart), "decel", { Size = UDim2.new(0.4, 0, 0, l.col.pod.y + l.col.pod.h) })
				end
				-- the build-up: the pod holds still and glows (rays turn behind it from Epic)
				if (p.extra or p.fx.buildUp > 0) and lt >= p.pauseStart then
					local g = math.clamp((lt - p.pauseStart) / math.max(0.01, p.pauseEnd - p.pauseStart), 0, 1)
					l.glow.BackgroundTransparency = 1 - 0.55 * g
					local sc = Motion.scaleOf(l.pod)
					sc.Scale = 1 + 0.08 * g
					if p.fx.rise > 0 and not opts.reduced then
						l.pod.Position = UDim2.fromScale(0.5, 0.5 - p.fx.rise * g)
						if l.egg then
							l.egg.frame.Position = l.pod.Position
						end
					end
					-- Epic spins beams behind the pod; Legendary and better turn gold rays (and Shiny or Gold their own)
					if (p.rays or (p.fx.spin and not opts.reduced)) and not l.raysOn then
						l.raysOn = true
						Motion.rays(l.holder, if p.fx.gold then T.rarity.Legendary.glow else lookOf(l.slot.result).glow)
					end
				end
			elseif not l.burstDone then
				l.burstDone = true
				l.glow.BackgroundTransparency = 1
				if l.word then
					l.word:Destroy()
					l.word = nil
				end
				burst(stage, root, l)
			end
			if l.burstDone and not l.revealDone and lt >= p.burst + 0.05 then
				l.revealDone = true
				revealCard(stage, l, form)
			end
		end
		if t >= maxBurst and not intro then
			hint.Text = HatchCopy.tapToContinue
		end
		if ended or t >= endAt then
			done = true
		end
	end))
	while not done do
		task.wait()
	end
	for _, c in conns do
		c:Disconnect()
	end
	-- leave quickly; the next screen (or the world) comes straight in
	local watched = os.clock() - started
	for _, l in lives do
		if l.egg then
			l.egg.destroy()
		end
	end
	stage:Destroy()
	return watched, skipped
end

------------------------------------------------------------------------ requests
local function bestRarity(results: { any }): string
	local b = HatchModel.best(results, rankOf)
	return if b then b.rarity else "Common"
end

-- 16 Dec altar Open 3 / Open Max: every result pops in as a quick grid of tiles (lowest first, best last), then the
-- best pull gets the full one-pod moment. Driven by task.wait and Motion (no frame handler of its own).
local function gridScreen(root: Frame, results: { any }, _ctx: Ctx): (number, boolean)
	local info = Ui.info
	local form = Ui.form()
	local viewW = if info then info.viewW else root.AbsoluteSize.X
	local viewH = if info then info.viewH else root.AbsoluteSize.Y
	local sz = sizes(form)
	local barH = math.max(sz.button, sz.touch)
	local G = HatchModel.grid(results, rankOf, viewW, viewH, barH)
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 1)
	stage.ZIndex = 2
	stage.Parent = root
	local margin = math.max(16, math.floor(viewW * 0.04))
	local barY = viewH - math.max(16, math.floor(viewH * 0.04)) - barH
	local hint = Blocks7.text(stage, { text = HatchCopy.tapToSkip, token = "label", form = form, colour = T.colours.white, onColour = true, fit = true,
		Size = UDim2.fromOffset(viewW - margin * 2, sz.label), Position = UDim2.fromOffset(margin, barY + (barH - sz.label) / 2), ZIndex = 30, Name = "Hint" })
	local skipped, tapped = false, false
	local started = os.clock()
	local hit = root:FindFirstChild("Hit") :: TextButton?
	local conn = if hit then hit.Activated:Connect(function()
		tapped = true
	end) else nil
	local quick = Motion.isReduced()
	for i, res in G.order do
		local c = G.cells[i]
		local look = rowOf(res.rarity)
		local holder, face = Blocks7.block(stage, { ramp = "paper", radius = T.radius.card, outline = look.frame or T.outline.normal, edge = T.edge.card, bevel = false,
			Size = UDim2.fromOffset(c.w, c.h), Position = UDim2.fromOffset(c.x, c.y), ZIndex = 10, Name = "Tile" .. i })
		local stroke = holder:FindFirstChildWhichIsA("UIStroke", true)
		if stroke then
			stroke.Color = Ui.rgb(look.edge)
		end
		creatureArt(face, res.creatureId, math.floor(c.w * 0.78), 12)
		TierWord.build(face, { Name = "Rarity", Size = UDim2.new(1, -8, 0, sz.label), Position = UDim2.new(0, 4, 1, -sz.label - 4), ZIndex = 13,
			size = math.max(12, math.floor(sz.label * 0.9)), text = string.upper((Config.RarityById[res.rarity] or { displayName = res.rarity }).displayName), rarity = res.rarity })
		if res.isNewToIndex then
			local tag = Blocks7.tag(holder, HatchCopy.newStamp, "pink", { Position = UDim2.new(0, -4, 0, -4), ZIndex = 14 })
			tag.Rotation = -12
		end
		if not quick and not tapped then
			Motion.popIn(holder, { from = 0.4 })
			local rank = rankOf(res.rarity)
			playCue(if rank >= 3 then "flashStinger" else "splatPop", "splatPop", if i == #G.order then 0.8 else 0.5)
			if rank >= 3 then
				local at = holder.AbsolutePosition + holder.AbsoluteSize / 2
				Motion.confetti(Vector2.new(at.X, at.Y), if Motion.isLowEffects() then 4 else 10, { look.top, look.base, look.glow })
			end
			task.wait(G.step)
		end
	end
	if tapped then
		skipped = true
	end
	tapped = false
	hint.Text = HatchCopy.tapToContinue
	local untilT = os.clock() + (if auto then 0.8 else 2.5)
	while not tapped and os.clock() < untilT do
		task.wait()
	end
	if conn then
		conn:Disconnect()
	end
	stage:Destroy()
	return os.clock() - started, skipped
end

local function present(root: Frame, results: { any }, ctx: Ctx)
	local mode = ctx.mode or (if #results > 1 then "three" else "one")
	local watched, skipped = 0, false
	if mode == "grid" and #results > 0 then
		local w, sk = gridScreen(root, results, ctx)
		watched += w
		skipped = skipped or sk
		local best = HatchModel.best(results, rankOf)
		if best and HatchModel.bigMoment(best, rankOf) then
			local w2, sk2 = playScreen(root, { best }, ctx, nil, nil)
			watched += w2
			skipped = skipped or sk2
		end
	elseif mode == "all" and #results > 0 then
		local split = HatchModel.split(results, rankOf)
		local groups = HatchModel.batches(split.shown, 3)
		if #groups == 0 then
			local w, s = playScreen(root, {}, ctx, split.counted, split.total)
			watched += w
			skipped = skipped or s
		end
		for i, g in groups do
			local w, s = playScreen(root, g, ctx, if i == #groups and #split.counted > 0 then split.counted else nil, split.total)
			watched += w
			skipped = skipped or s
		end
	else
		for _, g in HatchModel.batches(results, 3) do
			local w, s = playScreen(root, g, ctx, nil, nil)
			watched += w
			skipped = skipped or s
		end
	end
	if ctx.mode == "exclusive" then
		return -- the store counts, records and pens its own
	end
	hatchesThisSession += #results
	local uids: { string } = {}
	for _, r in results do
		if not r.penFull then
			table.insert(uids, r.uid)
		end
	end
	NewPets.mark(uids)
	-- one event per presentation; Auto open reports its run once when it stops instead
	if mode ~= "auto" then
		local best = bestRarity(results)
		send("HatchShown", ClientEvents.hatchShown(watched, best, mode, #results))
		if skipped then
			send("HatchSkipped", ClientEvents.hatchSkipped(watched, best, mode))
		end
	end
end

local AUTO_REASON = { NotEnoughCoins = "Coins", OutOfStock = "Stock", PenFull = "PenFull" } :: { [string]: string }

local function autoLoop(root: Frame, ctx: Ctx)
	local h = hooks
	if not h or not ctx.eggId then
		return
	end
	local a = HatchModel.autoNew()
	auto = a
	while a.on do
		local got: { any }
		if ctx.buy then
			local list, why = ctx.buy()
			if not list or #list == 0 then
				a.on, a.reason = false, why or "Error"
				break
			end
			got = list
		else
			local slot, why = HatchModel.nextSlot(h.slots(), ctx.eggId :: string, h.coins())
			if not slot then
				a.on, a.reason = false, why or "Stock"
				break
			end
			local res = Deps.Net.invoke("BuyEgg", slot)
			if not res or not res.ok then
				a.on, a.reason = false, (if res then AUTO_REASON[res.code] else nil) or "Error"
				break
			end
			got = { res.data }
		end
		present(root, got, { mode = "auto", eggId = ctx.eggId, art = ctx.art })
		if a.on then
			HatchModel.autoAfter(a, got, rankOf)
		end
		if a.on then
			task.wait(0.15) -- the server's EggShopState after the buy lands before the next pick
		end
	end
	auto = nil
	local reason = a.reason or "Player"
	send("AutoOpenStopped", ClientEvents.autoOpenStopped(a.hatches, reason))
	if ctx.onStop then
		-- the altar panel is still open under the hatch: it says why itself and stays ready
		pcall(ctx.onStop, reason)
		return
	end
	if h.toast then
		h.toast(HatchCopy.autoStopped[reason] or HatchCopy.autoStopped.Player, if reason == "Rare" or reason == "NewSpecies" then "good" else "info")
	end
	if h.openShop and reason ~= "Rare" and reason ~= "NewSpecies" then
		h.openShop()
	end
end

local function runner()
	local g = ensureGui()
	Present.hold(LOCK)
	Cursor.hold(LOCK)
	BlasterLink.lock(LOCK)
	local info = Ui.info
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = if info then UDim2.fromOffset(info.viewW, info.viewH) else UDim2.fromScale(1, 1)
	local sc = Instance.new("UIScale")
	sc.Scale = if info then info.scale else 1
	sc.Parent = root
	local scrim = Instance.new("TextButton")
	scrim.Name = "Hit"
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BorderSizePixel = 0
	scrim.BackgroundColor3 = Ui.rgb(T.colours.scrim)
	scrim.BackgroundTransparency = 1
	scrim.Size = UDim2.new(4, 0, 4, 0)
	scrim.Position = UDim2.fromScale(0.5, 0.5)
	scrim.AnchorPoint = Vector2.new(0.5, 0.5)
	scrim.ZIndex = 1
	scrim.Parent = root
	root.Parent = g
	-- 23 Dec: the shop panel, the HUD and the prompts used to stay up, dimmed, behind the egg. The egg has the screen to
	-- itself now, and what was there comes back as it was.
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local put: { ScreenGui } = {}
	for _, name in COVERED do
		local s = pg and pg:FindFirstChild(name)
		if s and s:IsA("ScreenGui") and s.Enabled then
			s.Enabled = false
			table.insert(put, s)
		end
	end
	g.Enabled = true
	Motion.tween(scrim, 0.25, "standard", { BackgroundTransparency = SCRIM })
	while #queue > 0 do
		local req = table.remove(queue, 1) :: any
		local ok, err = pcall(function()
			if req.auto then
				autoLoop(root, req.ctx)
			else
				present(root, req.results, req.ctx)
			end
		end)
		if not ok then
			warn("Hatch: " .. tostring(err))
			auto = nil
			for _, c in root:GetChildren() do
				if c.Name == "Stage" then
					c:Destroy()
				end
			end
		end
		if req.done then
			task.spawn(req.done)
		end
	end
	root:Destroy()
	g.Enabled = false
	for _, s in put do
		s.Enabled = true
	end
	BlasterLink.unlock(LOCK)
	Cursor.release(LOCK)
	Present.release(LOCK)
	running = false
	-- the new pet gets its popup above the animal itself (PetPopup "hatch"), now the screen is clear
	local best = landedBest
	landedBest = nil
	if best and landedFn then
		task.spawn(landedFn :: any, best)
	end
end

local function enqueue(entry: any)
	table.insert(queue, entry)
	if not running then
		running = true -- before the spawn, so a second call in the same frame cannot start a second runner
		task.spawn(runner)
	end
end

------------------------------------------------------------------------ public
function Hatch.init(h: Hooks)
	hooks = h
end

-- results: TameResults the server already rolled (one, or the BuyEggs list). Nothing here changes them.
function Hatch.play(results: any, ctx: Ctx?)
	local list: { any } = {}
	if type(results) == "table" and type(results.uid) == "string" then
		list = { results }
	elseif type(results) == "table" then
		for _, r in results do
			if type(r) == "table" and type(r.uid) == "string" and Config.RarityById[r.rarity] then
				table.insert(list, r)
			end
		end
	end
	if #list == 0 then
		return
	end
	for _, r in list do
		if landedBest == nil or rankOf(r.rarity) > rankOf(landedBest.rarity) then
			landedBest = r
		end
	end
	enqueue({ results = list, ctx = ctx or {} })
end

-- The store's pod. Call it once the server has said which animal it is; it queues like any hatch, holds the centre and
-- can be skipped. onDone runs when its screen has closed. The timing is a Legendary's, whatever the animal: the length of
-- the hatch gives nothing away, and neither does the picture on the canvas.
function Hatch.playExclusive(info: Exclusive, onDone: (() -> ())?)
	local result = { uid = "exclusive:" .. info.template, creatureId = info.template, rarity = "Legendary", finish = if info.gold then "Gold" else "None", isNewToIndex = true, exclusive = info }
	enqueue({ results = { result }, ctx = { mode = "exclusive", eggId = info.eggId or "MasterpiecePod", art = "shop_egg" }, done = onDone })
end

-- What the pod shop sells this player now: the EggShopState slots. World/Eggs/EggShow dresses the hub shelf from it.
function Hatch.slots(): { any }
	return if hooks then hooks.slots() else {}
end

-- fn(result) runs once per hatch screen with the best hand-opened pet, after the screen closes (not for Auto open).
function Hatch.onLanded(fn: (any) -> ())
	landedFn = fn
end

function Hatch.startAuto(eggId: string, art: string?)
	if auto ~= nil then
		return
	end
	if not autoIntroShown and introDue("autoOpen") then
		autoIntroShown = true
		autoIntroPending = true -- the first-time intro, once ever (saved), on the first auto screen's hint line
		introShown("autoOpen")
	end
	enqueue({ results = {}, ctx = { mode = "auto", eggId = eggId, art = art }, auto = true })
end

-- 16 Dec altar Auto: the same Auto open screens, buying through ctx.buy; ctx.onStop(reason) when it ends.
function Hatch.startAutoWith(ctx: Ctx)
	if auto ~= nil or ctx.buy == nil then
		return
	end
	if not autoIntroShown and introDue("autoOpen") then
		autoIntroShown = true
		autoIntroPending = true
		introShown("autoOpen")
	end
	local c = table.clone(ctx)
	c.mode = "auto"
	enqueue({ results = {}, ctx = c, auto = true })
end

function Hatch.stopAuto()
	if auto then
		auto.on = false
		auto.reason = "Player"
	end
end

function Hatch.isAuto(): boolean
	return auto ~= nil
end

function Hatch.isPlaying(): boolean
	return running
end

function Hatch.sessionHatches(): number
	return hatchesThisSession
end

return Hatch
