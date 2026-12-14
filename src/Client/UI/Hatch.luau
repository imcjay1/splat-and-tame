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
--
-- ctx.mode: "one" | "three" | "all" (Epic and better get the reveal, the rest are counted) | "auto" | "nest"
-- (R9 Paint Nest: the same presentation one step bigger). The centre is owned through Present.hold("hatch"), so
-- cards and toasts wait. Tap (or A / Space / Enter) skips to the reveal, a second tap moves on.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local Blocks7 = require(script.Parent.Blocks7)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Cursor = require(script.Parent.Cursor)
local Deps = require(script.Parent.Deps)
local HatchCopy = require(script.Parent.HatchCopy)
local HatchModel = require(script.Parent.HatchModel)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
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

export type Hooks = {
	slots: () -> { any }, -- the pod shop's EggShopState slots
	coins: () -> number,
	openShop: (() -> ())?, -- back to the pod shelf when Auto open stops
	toast: ((text: string, tone: string) -> ())?,
}
export type Ctx = { mode: string?, eggId: string?, art: string?, nest: boolean? }

local hooks: Hooks? = nil
local queue: { { results: { any }, ctx: Ctx, auto: boolean? } } = {}
local running = false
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

local function drawCracks(parent: Instance, size: number, z: number): { Frame }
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
			seg.BackgroundColor3 = Ui.rgb(T.colours.ink)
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
local function creatureArt(parent: Instance, creatureId: string, size: number, z: number): GuiObject
	local def = Config.CreatureById[creatureId]
	local g = Silhouette.draw(parent, Config.Icons, def, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z, lit = true })
	if g then
		return g
	end
	local PetIcon = require(PetsUi.PetIcon)
	return PetIcon.draw(parent, { config = Config }, creatureId, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z })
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
}

local function sizes(form: string): HatchModel.Sizes
	return {
		heading = T.type("heading", form), label = T.type("label", form), chip = T.pick(T.component.chip.height, form),
		button = T.pick(T.component.button.height.medium, form), touch = Ui.minTouch(),
	}
end

-- Builds the reveal card under a pod: name, the rarity chip (with Shiny or Gold), power and the pen line.
local function revealCard(stage: Frame, live: Live, form: string)
	local col, r = live.col, live.slot.result
	local def = Config.CreatureById[r.creatureId]
	local row = rowOf(r.rarity)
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
	TierWord.build(face, { Name = "Rarity", Size = rs, Position = rp, ZIndex = 22, size = T.type("label", form), text = string.upper(word), rarity = r.rarity })
	local pp, ps = local_(col.power)
	local power = powerOf(r.uid)
	Blocks7.text(face, { text = if power then HatchCopy.render(HatchCopy.power, { power = power }) else "", token = "label", form = form, colour = T.colours.inkSoft,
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
	if not power then
		task.delay(0.4, function()
			local p2 = powerOf(r.uid)
			local lbl = face:FindFirstChild("Power")
			if p2 and lbl and lbl:IsA("TextLabel") then
				lbl.Text = HatchCopy.render(HatchCopy.power, { power = p2 })
			end
		end)
	end
end

local function burst(stage: Frame, root: Frame, live: Live)
	local p, r = live.slot.plan, live.slot.result
	local row = rowOf(r.rarity)
	local podAbs = live.holder.AbsolutePosition + live.holder.AbsoluteSize / 2
	live.pod.Visible = false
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
	-- the creature where the pod was
	local art = creatureArt(live.holder, r.creatureId, math.floor(live.col.pod.w * 0.92), 6)
	live.art = art
	if not Motion.isReduced() then
		Motion.popIn(art, { from = 0.3 })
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
	local opts: HatchModel.Opts = { fast = isAuto and fastOn, reduced = Motion.isReduced(), nest = ctx.nest == true or ctx.mode == "nest" }
	local slots, totalT = HatchModel.group(results, rankOf, opts)
	local S = HatchModel.stage(viewW, viewH, #slots, sizes(form), isAuto, HatchModel.fastAvailable(openedEver()), summary ~= nil)
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 1)
	stage.ZIndex = 2
	stage.Parent = root
	local podKey = ctx.art or ShopModel.eggArt(ctx.eggId, Blocks7.Icons7)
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
		glow.BackgroundColor3 = Ui.rgb(rowOf(sl.result.rarity).glow)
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
		local cracks = drawCracks(pod, col.pod.w, 5)
		table.insert(lives, { slot = sl, col = col, holder = holder, pod = pod, glow = glow, cracks = cracks, fired = {}, burstDone = false, revealDone = false, raysOn = false })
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
	local function tap()
		if t < maxBurst - 0.05 then
			skipped = true
			t = maxBurst -- straight to the reveal; the cues in between are dropped, not stacked
		else
			ended = true
		end
	end
	local conns: { RBXScriptConnection } = {}
	local hit = root:FindFirstChild("Hit") :: TextButton?
	if hit then
		table.insert(conns, hit.Activated:Connect(tap))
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
		end
	end))
	local started = os.clock()
	local done = false
	table.insert(conns, RunService.Heartbeat:Connect(function(dt: number)
		if done then
			return
		end
		t += dt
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
				-- the extra beat: the pod holds still and glows, rays turn behind it
				if p.extra and lt >= p.pauseStart then
					local g = math.clamp((lt - p.pauseStart) / math.max(0.01, p.pauseEnd - p.pauseStart), 0, 1)
					l.glow.BackgroundTransparency = 1 - 0.55 * g
					local sc = Motion.scaleOf(l.pod)
					sc.Scale = 1 + 0.08 * g
					if p.rays and not l.raysOn then
						l.raysOn = true
						Motion.rays(l.holder, rowOf(l.slot.result.rarity).glow)
					end
				end
			elseif not l.burstDone then
				l.burstDone = true
				l.glow.BackgroundTransparency = 1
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
	stage:Destroy()
	return watched, skipped
end

------------------------------------------------------------------------ requests
local function bestRarity(results: { any }): string
	local b = HatchModel.best(results, rankOf)
	return if b then b.rarity else "Common"
end

local function present(root: Frame, results: { any }, ctx: Ctx)
	local mode = ctx.mode or (if #results > 1 then "three" else "one")
	local watched, skipped = 0, false
	if mode == "all" and #results > 0 then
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
		present(root, { res.data }, { mode = "auto", eggId = ctx.eggId, art = ctx.art })
		if a.on then
			HatchModel.autoAfter(a, { res.data }, rankOf)
		end
		if a.on then
			task.wait(0.15) -- the server's EggShopState after the buy lands before the next pick
		end
	end
	auto = nil
	local reason = a.reason or "Player"
	send("AutoOpenStopped", ClientEvents.autoOpenStopped(a.hatches, reason))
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
	g.Enabled = true
	Motion.tween(scrim, 0.2, "standard", { BackgroundTransparency = 0.35 })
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
	end
	root:Destroy()
	g.Enabled = false
	BlasterLink.unlock(LOCK)
	Cursor.release(LOCK)
	Present.release(LOCK)
	running = false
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
	enqueue({ results = list, ctx = ctx or {} })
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
