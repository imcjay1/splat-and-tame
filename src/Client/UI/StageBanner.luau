--!strict
-- The gate moment and the stage banner (pass 7, docs/ui_brand.md section 8, mock ui7_mock_stage_*).
-- Opening a gate is ONE Present item, "gate:<stageId>" at urgent: an island-coloured card whose beats swap inside the
-- same frame (Motion.swap): the stage beat (GATE OPEN, the stage name, reward tiles), up to two unlock beats handed in
-- by StageBanner.addBeat while the card is up (UnlockCards does this for the features the gate opened), and a
-- summary when there were more. Taps in the first 0.6 s of a beat are ignored; every beat moves on by itself.
-- First entry pays the stage's coins: if the gate card is still up, the coins fly to the coin plate as its stage beat
-- leaves; if it has gone, they fly on their own; a stage first entered with no gate (travel, the hub bridge) gets the
-- whole moment with a NEW STAGE kicker. Walking into an old stage shows a small low-priority banner.
-- Own ScreenGui (DisplayOrder 27, with the other celebrations). Sequencing is GateMoment (Lune-tested).

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local Announce = require(script.Parent.UnlockAnnounce)
local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local TutorialHold = require(script.Parent.TutorialHold)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local GateMoment = require(script.Parent.GateMoment)
local HudFrame = require(script.Parent.HudFrame)
local Layout = require(script.Parent.Layout)
local Present = require(script.Parent.Present)
local Motion = require(script.Parent.Motion)
local Curves = require(script.Parent.MotionCurves)
local RewardAdapter = require(script.Parent.RewardAdapter)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local StageBanner = {}

local Config = Deps.Config
local C7 = Theme7.colours
local CFG = Theme7.flow.gateMoment
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local busyProbe: (() -> boolean)? = nil
local lastShownId = ""
local lastShownAt = -10
local firstAt: { [string]: number } = {}
local gateAt: { [string]: number } = {} -- stageId -> os.clock() its gate moment was queued
local coinTarget: (() -> GuiObject?)? = nil
local coinBurst: ((count: number) -> ())? = nil

export type BeatSpec = {
	kind: string?, featureId: string, accent: string?, icon: string?, title: string, body: string?,
	showMe: (() -> ())?, onDone: (() -> ())?,
}

-- The moment on screen (or about to be): its stage, the beats handed in, and its hooks.
type Live = {
	stageId: string, unlocks: { BeatSpec }, coinsPaid: boolean, coins: number, refreshTiles: (() -> ())?,
	payCoins: (() -> ())?, closing: boolean, rebuild: (() -> ())?,
}
local live: Live? = nil

------------------------------------------------------------------------ the unlocks a gate raised (QA ui7 B2)
-- StageBanner hears FeatureUnlocked itself, so the gate card gets its beats whatever the timing of the other
-- listeners (UnlockCards, Locks). Unlocks from just before the gate opened, and during the next COLLECT_AFTER, belong
-- to it. A captured feature's separate unlock card is cancelled, its Locks "unlocked" toast is dropped (covers), and
-- the beat sends UnlockSeen when it ends (the card that would have sent it never shows).
local recent: { { featureId: string, at: number } } = {}
local covered: { [string]: number } = {}
local collectUntil = 0
local pendingSeed: { string } = {} -- captured before the gate card was on screen: added as it opens
local Net: any = Deps.Net

-- Fallback icons, all real ui7 keys (Onboarding's PaintLayout.featureLooks is read first).
local FEATURE_ICON: { [string]: string } = {
	Quests = "quests", Pets = "pets", StatTree = "skills", Index = "index", TravelMap = "map", DailyGift = "daily",
	OfflineEarnings = "clock", EggShop = "egg", Rebirth = "rebirth", StandPaint = "stat_paint", StandFireRate = "stat_firerate",
	StandRange = "stat_range", StandPen = "pen", StandPetRange = "stat_range", StandPetPower = "stat_petpower", PetUpgrade = "stat_petpower", Fusion = "star", MakeShiny = "star",
	MakeGold = "star", RushQuests = "clock", WeeklyQuests = "quests",
}
-- Features a gate beat has shown this session: onboarding's own card for the same feature is then skipped
-- (QA ui7b N5: "Quests unlocked" and "Pets unlocked" were announced twice).
local shownEver: { [string]: boolean } = {}

-- Title, body, colour, icon and "Show me" for a feature: onboarding's unlock card copy when it has one, else the
-- feature's name. Required lazily (Onboarding is another brief's folder and loads after UI).
local function beatFor(featureId: string): BeatSpec
	local client = script.Parent.Parent
	local ob = client:FindFirstChild("Onboarding")
	local title: string = featureId
	local body: string? = nil
	local accent: string = "blue"
	local icon: string = FEATURE_ICON[featureId] or "star"
	local showMe: (() -> ())? = nil
	if ob then
		local ok, res = pcall(function(): any
			local Model = require(ob:WaitForChild("OnboardingModel", 2) :: any) :: any
			local OCopy = require(ob:WaitForChild("OnboardingCopy", 2) :: any) :: any
			local Paint = require(ob:WaitForChild("PaintLayout", 2) :: any) :: any
			return { card = Model.beatCopy(OCopy, featureId), look = Paint.featureLooks[featureId] }
		end)
		if ok and res then
			if res.card then
				title, body = res.card.title, res.card.body
			end
			if res.look then
				accent = res.look.accent or accent
				icon = res.look.icon or icon
				if res.look.hud then
					showMe = function()
						local okU, UC = pcall(function(): any
							return require(ob:WaitForChild("UnlockCards", 2) :: any)
						end)
						if okU and UC and UC.point then
							UC.point(featureId)
						end
					end
				end
			end
		end
	end
	if title == featureId then
		local ret = client:FindFirstChild("Retention")
		local rc = ret and ret:FindFirstChild("RetentionCopy")
		if rc then
			local ok, RC = pcall(require, rc)
			if ok and type(RC) == "table" and (RC :: any).features then
				title = (RC :: any).features[featureId] or title
			end
		end
	end
	-- pass 11 (FeatureGate): the beat is wordless like every reveal: the feature's icon and its four words, no body
	local okFg, FGC = pcall(require, script.Parent.FeatureGateClient)
	if okFg and type(FGC) == "table" then
		local rv = (FGC :: any).FeatureGate.reveal(featureId)
		if rv then
			title, body, icon = rv.words, nil, rv.icon
		end
	end
	return {
		kind = "unlock", featureId = featureId, accent = accent, icon = icon, title = title, body = body, showMe = showMe,
		onDone = function()
			Net.send("UnlockSeen", featureId)
		end,
	}
end

-- A gate card carries this unlock: it is the unlock's one announcement for the session (QA ui7d M2), so no card,
-- intro card or toast says it again.
local function cover(featureId: string, at: number)
	covered[featureId] = at
	Announce.strong(featureId, "beat")
end

local function capture(featureId: string)
	cover(featureId, os.clock())
	Present.cancel("unlock_" .. featureId) -- the separate card this beat replaces
	StageBanner.addBeat(beatFor(featureId))
end

-- Has a gate beat shown this feature this session? Onboarding skips its own card for it.
function StageBanner.shown(featureId: string): boolean
	return shownEver[featureId] == true
end

-- Locks asks before it toasts "<feature> unlocked": a gate card that showed (or shows) it already said it.
function StageBanner.covers(featureId: string): boolean
	local at = covered[featureId]
	return at ~= nil and os.clock() - at < 30
end

function StageBanner.setBusyProbe(fn: () -> boolean)
	busyProbe = fn
end

-- Where reward coins land (Hud.coinsTarget) and the fallback burst (Hud.coinBurst). UI.client sets these; StageBanner
-- cannot require Hud (Hud -> StageStrip -> ... would loop).
function StageBanner.setCoinHooks(target: () -> GuiObject?, burst: (count: number) -> ())
	coinTarget, coinBurst = target, burst
end

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui, root
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatStage", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 27, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

local function viewport(): (number, number, Layout.Info)
	local g, r = ensure()
	local a = g.AbsoluteSize
	local info = Layout.compute(a.X, a.Y, UserInputService.TouchEnabled, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	return info.viewW, info.viewH, info
end

local function islandOf(stage: any): any
	return Config.IslandById[stage.island]
end

local function islandCount(islandId: string): number
	local n = 0
	for _, st in Config.Stages do
		if st.island == islandId then
			n += 1
		end
	end
	return n
end

-- A white card tile in the stage beat's reward row: icon, a big line, a small caption.
-- Polish pass 8 (Gate item 3): every tile's icon is the same size (52 PC, 44 phone, A7); a number is in the value face
-- (hero) and a name in heading; the caption is `label`. Columns are GateMoment.tileColumns, and both lines fit their
-- column (never "Paint..." on a phone, QA ui7d M5).
local function tile(parent: Instance, order: number, w: number, h: number, iconKey: string, big: string, small: string, smallColour: number?, iconSize: number?, isValue: boolean?): any
	local holder, face = Ui.surface({
		Name = "Tile" .. order, Size = UDim2.fromOffset(w, h), radius = Theme7.radius.card, elevation = 1, fill = "card",
		stroke = Theme7.outline.normal, LayoutOrder = order, ZIndex = 8,
	}, parent)
	holder.LayoutOrder = order
	local icon = iconSize or math.floor(h * 0.7)
	local cols = GateMoment.tileColumns(w, icon)
	local ic = Ui.icon(iconKey, icon, nil, face)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, cols.iconX, 0.5, 0)
	ic.ZIndex = 9
	local tx = cols.textX
	local bigLabel = Ui.text({ Name = "Big", text = big, type = "heading", font = if isValue then "hero" else nil, ink = true, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(0, cols.textW, 0.55, 0), Position = UDim2.new(0, tx, 0.06, 0), fit = true, minSize = GateMoment.TILE.minText, ZIndex = 9 }, face)
	bigLabel.TextTruncate = Enum.TextTruncate.None
	local cap = Ui.text({ Name = "Small", text = small, type = "label", ink = "soft", align = Enum.TextXAlignment.Left,
		Size = UDim2.new(0, cols.textW, 0.34, 0), Position = UDim2.new(0, tx, 0.58, 0), fit = true, minSize = 10, ZIndex = 9 }, face)
	cap.TextTruncate = Enum.TextTruncate.None
	if smallColour then
		cap.TextColor3 = Ui.rgb(smallColour)
	end
	return holder
end

-- The world blur behind the gate card (A11). Its own BlurEffect, so it never fights the panels' blur; none with Low
-- effects on (MotionCurves.blurSize gives 0 then).
local function setBlur(on: boolean, form: string)
	local e = Lighting:FindFirstChild("SplatGateBlur")
	if not on then
		if e and e:IsA("BlurEffect") then
			Motion.tween(e, Motion.dur.fast, "exit", { Size = 0 })
		end
		return
	end
	local size = Curves.blurSize(form, Motion.isLowEffects())
	if size <= 0 then
		return
	end
	if not (e and e:IsA("BlurEffect")) then
		local n = Instance.new("BlurEffect")
		n.Name = "SplatGateBlur"
		n.Size = 0
		n.Parent = Lighting
		e = n
	end
	Motion.tween(e :: BlurEffect, Motion.dur.base, "decel", { Size = size })
end

-- ONE card, its beats swapping inside it. `first` = the stage's first entry (coins paid now), `gate` = a gate opened.
local function runMoment(stage: any, opts: { gate: boolean, coinsPaid: boolean }, done: () -> ())
	local g, r = ensure()
	local vw, vh, info = viewport()
	local form = info.form
	local island = islandOf(stage)
	local islandId = if island then island.id else "Meadow"
	local isl = Theme7.island[islandId] or Theme7.island.Meadow
	local coins = RewardAdapter.firstEntryCoins(stage.id)
	local me: Live = { stageId = stage.id, unlocks = {}, coinsPaid = opts.coinsPaid, coins = coins, closing = false, rebuild = nil }
	live = me
	local seed = pendingSeed
	pendingSeed = {}
	if opts.gate then
		local seen: { [string]: boolean } = {}
		for _, id in seed do
			if not seen[id] then
				seen[id] = true
				cover(id, os.clock())
				Present.cancel("unlock_" .. id)
				table.insert(me.unlocks, beatFor(id))
			end
		end
		-- the window runs on from when the card shows if it had to wait its turn
		collectUntil = math.max(collectUntil, os.clock() + 0.4)
	end

	-- the stage (polish pass 8, A11): the scrim at 45 percent that also takes the taps, and the world blurred behind it
	-- where effects allow, so the gate's own sign cannot be read through the card (Gate item 1).
	-- QA ui7d showed no scrim. It was in this same ScreenGui (DisplayOrder 27, IgnoreGuiInset on) under the card, so
	-- neither the order nor the inset hid it; but it hung off the UIScaled Root and only reached its colour through a
	-- tween. Now it sits on the ScreenGui itself, under Root (ZIndex 0), full screen whatever the scale, and its
	-- final transparency is written outright once the fade's time is up.
	local old = g:FindFirstChild("GateDim")
	if old then
		old:Destroy()
	end
	local dimTarget = 1 - GateMoment.STAGE.scrim
	local dim = Ui.make("TextButton", {
		Name = "GateDim", Text = "", AutoButtonColor = false, BackgroundColor3 = Ui.rgb(C7.scrim), BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), ZIndex = 0, BorderSizePixel = 0,
	}, g)
	Motion.tween(dim, Motion.dur.base, "decel", { BackgroundTransparency = dimTarget })
	task.delay(Motion.dur.base + 0.05, function()
		if dim.Parent and live == me and not me.closing then
			dim.BackgroundTransparency = dimTarget
		end
	end)
	setBlur(true, form)

	local lay = GateMoment.stageLayout(form, vw)
	local cardW = lay.cardW
	local cardH = lay.cardH
	local safeTop = HudFrame.safeTop(g.AbsoluteSize, 0, info.scale)
	local centreY = math.max(safeTop + cardH / 2 + 12, vh * 0.46)
	local holder, face = Ui.surface({
		Name = "GateMoment", Size = UDim2.fromOffset(cardW, cardH), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, centreY), radius = Theme7.radius.panel, elevation = 3, fill = "island:" .. islandId,
		stroke = Theme7.outline.panel, ZIndex = 5,
	}, r)
	-- soft rays turning inside the card face (the mock's light stripes), clipped to the rounded face
	if not Motion.isLowEffects() then
		local clip = Ui.make("CanvasGroup", { Name = "RayClip", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), GroupTransparency = GateMoment.STAGE.innerRays, ZIndex = 3 }, face)
		Ui.corner(clip, Theme7.radius.panel)
		local inner = Ui.burst(clip)
		inner.Size = UDim2.fromScale(1.6, 1.6)
		inner.ZIndex = 3
		Motion.loop(inner, GateMoment.STAGE.innerRaySeconds, "linear", { Rotation = 360 }, false)
	end
	local rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(cardW * 1.4, cardW * 1.4), ZIndex = 1, Active = false }, holder)
	local rays: any = nil
	-- the stage number badge, breaking out of the top-left corner
	local badge = math.floor(cardH * 0.42)
	local bHolder, bFace = Ui.surface({ Name = "StageBadge", Size = UDim2.fromOffset(badge, badge), radius = Theme7.radius.card, elevation = 2, fill = "gold", stroke = Theme7.outline.thick, ZIndex = 12 }, holder)
	bHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	bHolder.Position = UDim2.fromOffset(badge * 0.28, badge * 0.14)
	bHolder.Rotation = -6
	local num = Ui.text({ Name = "Num", text = tostring(stage.index), font = "hero", size = math.floor(badge * 0.62), colour = C7.white, Size = UDim2.fromScale(1, 1), fit = true, ZIndex = 13 }, bFace)
	num.Name = "Num"
	-- beats live in one CanvasGroup so Motion.swap moves them as a unit
	local beatHost = Ui.make("CanvasGroup", { Name = "Beat", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6 }, face)
	-- pips and the hint line under the card
	local under = Ui.make("Frame", { Name = "Under", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, centreY + cardH / 2 + 10), Size = UDim2.fromOffset(cardW, 52), ZIndex = 6 }, r)
	local pips = Ui.make("Frame", { Name = "Pips", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), ZIndex = 6 }, under)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center }, pips)
	local hint = Ui.text({ Name = "Hint", text = "", type = "label", colour = C7.white, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 22), fit = true, ZIndex = 6 }, under)

	local beats: { GateMoment.Beat } = { { kind = "stage" } }
	local index = 1
	local beatStart = os.clock()
	local token = 0
	local finished = false

	local function payCoins()
		if not me.coinsPaid or me.coins <= 0 then
			return
		end
		me.coinsPaid = false -- only once
		local t = coinTarget and coinTarget()
		local fromTile = beatHost:FindFirstChild("Tiles") and (beatHost :: any).Tiles:FindFirstChild("Tile1")
		if t and fromTile then
			Motion.flyFrom(fromTile, t, "coin", 12, { size = 34 })
		elseif coinBurst then
			coinBurst(12)
		end
		Audio.play("coinBurst", 0.8)
	end
	me.payCoins = payCoins

	local function paintPips()
		for _, c in pips:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i = 1, #beats do
			local on = i == index
			local p = Ui.make("Frame", { Name = "Pip" .. i, Size = UDim2.fromOffset(if on then 40 else 16, 16), BackgroundColor3 = Ui.rgb(if on then Theme7.accent.gold.base else C7.white), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 6 }, pips)
			Ui.pill(p)
			Ui.stroke(p, Theme7.outline.normal, C7.ink, 0)
		end
		local nxt = GateMoment.nextTitle(beats, index, Copy.ui7Hud.alsoUnlocked)
		hint.Text = if nxt then Copy.render(Copy.ui7Hud.tapNext, { next = nxt }) else Copy.ui7Hud.tapContinue
	end

	local renderBeat: (beat: GateMoment.Beat) -> ()
	local function stageBeat()
		local pad = lay.pad
		local tag = Ui.chip({ text = if opts.gate then Copy.ui7Hud.gateOpen elseif stage.index == 1 then Copy.ui7Hud.newIsland else Copy.ui7Hud.newStage, variant = "gold", height = lay.tag.h, width = lay.tagW }, beatHost)
		tag.AnchorPoint = Vector2.new(0.5, 0)
		tag.Position = UDim2.new(0.5, 0, 0, lay.tag.y)
		tag.ZIndex = 8
		-- QA ui7 B4: the title starts right of the stage badge and shrinks to its box (never "MUSHROOM...")
		local left = math.floor(badge * 0.8) + 8
		local titleH = lay.title.h
		local title = Ui.text({ Name = "StageName", text = string.upper(stage.displayName), type = "mega", colour = C7.white,
			Size = UDim2.new(1, -left - pad, 0, titleH), Position = UDim2.fromOffset(left, lay.title.y), fit = true, minSize = 12, ZIndex = 8 }, beatHost)
		Ui.setFitMax(title, math.floor(titleH * 0.92))
		title.TextTruncate = Enum.TextTruncate.None
		-- Gate item 2: the sub-line is bodyL, white with the ink stroke, 12 px under the title
		Ui.text({ Name = "Sub", text = Copy.render(Copy.ui7Hud.stageOf, { island = if island then island.displayName else "", n = stage.index, total = islandCount(islandId) }),
			type = "bodyL", colour = C7.white, Size = UDim2.new(1, -2 * pad, 0, lay.sub.h), Position = UDim2.new(0.5, 0, 0, lay.sub.y), AnchorPoint = Vector2.new(0.5, 0), fit = true, ZIndex = 8 }, beatHost)
		local row = Ui.make("Frame", { Name = "Tiles", BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, lay.tiles.y), Size = UDim2.new(1, -2 * pad, 0, lay.tiles.h), ZIndex = 7 }, beatHost)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local function fill()
			for _, c in row:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			local list = GateMoment.tiles(me.coins, me.unlocks, 3, if me.coins > 0 then nil else RewardAdapter.rewardLines(stage.id))
			local w = GateMoment.tileWidth(cardW, pad, #list)
			local ic = lay.tileIcon
			for i, tl in list do
				local h = row.Size.Y.Offset
				if tl.kind == "coins" then
					tile(row, i, w, h, "coin", "+" .. Format.coins(me.coins), if opts.coinsPaid or not opts.gate then Copy.ui7Hud.gateReward else Copy.ui7Hud.entryReward, nil, ic, true)
				elseif tl.kind == "line" then
					tile(row, i, w, h, "star", tl.text or "", Copy.ui7Hud.gateReward, nil, ic)
				elseif tl.kind == "unlock" and tl.unlock then
					local u = tl.unlock :: any
					tile(row, i, w, h, u.icon or u.iconKey or "unlock", u.title, Copy.ui7Hud.unlocked, Theme7.ramp(u.accent or "blue").onLight, ic)
				else
					tile(row, i, w, h, "star", Copy.render(Copy.ui7Hud.more, { n = tl.more }), Copy.ui7Hud.moreSub, nil, ic)
				end
			end
		end
		fill()
		me.refreshTiles = fill
	end

	local function unlockBeat(u: any)
		me.refreshTiles = nil
		if u.featureId then
			shownEver[u.featureId] = true
		end
		Ui.setVariant(face, u.accent or "blue", 0.25)
		-- the feature's 3D icon large on the kit burst, filling the left of the face (QA ui7b N5: two-thirds was empty)
		local artW = math.floor(math.min(cardW * 0.38, cardH - 24))
		local art = Ui.make("Frame", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromOffset(artW, artW), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), ZIndex = 7 }, beatHost)
		local burst = Ui.burst(art)
		burst.ZIndex = 7
		Motion.loop(burst, 14, "linear", { Rotation = 360 }, false)
		local ic = Ui.icon(u.icon or u.iconKey or "star", math.floor(artW * 0.86), nil, art)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 8
		Motion.pop(ic, { peak = 1.2 })
		local tx = artW + 32
		-- three rows that never overlap (QA ui7c M2): the eyebrow, the title (fitted to its row, never cut: QA ui7c M1
		-- "AWAY EARNIN..."), the line. The title row is as tall as the hero face so its glyphs stay inside it.
		local colW = cardW - tx - 16
		local kickH = Theme7.type("micro", Ui.form(), Ui.scale()) + 6
		local heroPx = Theme7.type("hero", Ui.form(), Ui.scale())
		local titleH = heroPx + 10
		local y0 = 16
		Ui.text({ Name = "Kicker", text = Copy.ui7Hud.unlocked, type = "micro", colour = C7.white, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(colW, kickH), Position = UDim2.fromOffset(tx, y0), fit = true, ZIndex = 8 }, beatHost)
		local titleY = y0 + kickH + 4
		local title = Ui.text({ Name = "Title", text = u.title, type = "hero", colour = C7.white, align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(colW, titleH), Position = UDim2.fromOffset(tx, titleY), fit = true, minSize = 12, ZIndex = 8 }, beatHost)
		title.TextTruncate = Enum.TextTruncate.None
		if u.body then
			local bodyY = titleY + titleH + 6
			Ui.text({ Name = "Body", text = u.body, type = "bodyL", colour = C7.white, align = Enum.TextXAlignment.Left, wrapped = true, Size = UDim2.fromOffset(colW, math.max(40, cardH - bodyY - 16 - 48 - 10)), Position = UDim2.fromOffset(tx, bodyY), ZIndex = 8 }, beatHost)
		end
		local bw = math.floor((cardW - tx - 16 - 8) / 2)
		local by = cardH - 16 - 48
		local function leave(showMe: boolean)
			if not GateMoment.canTap(CFG, beatStart, os.clock()) then
				return
			end
			if showMe then
				u._showMe = true
			end
			StageBanner._advance()
		end
		if u.showMe then
			Ui.button({ Name = "ShowMe", label = Copy.ui7Hud.showMe, variant = "green", width = bw, height = 48, Position = UDim2.fromOffset(tx, by), ZIndex = 9, onClick = function() leave(true) end }, beatHost)
			Ui.button({ Name = "GotIt", label = Copy.ui7Hud.gotIt, variant = "paper", width = bw, height = 48, Position = UDim2.fromOffset(tx + bw + 8, by), ZIndex = 9, onClick = function() leave(false) end }, beatHost)
		else
			Ui.button({ Name = "GotIt", label = Copy.ui7Hud.gotIt, variant = "green", width = bw * 2, height = 48, Position = UDim2.fromOffset(tx, by), ZIndex = 9, onClick = function() leave(false) end }, beatHost)
		end
	end

	local function summaryBeat(rest: { BeatSpec })
		me.refreshTiles = nil
		Ui.setVariant(face, "teal", 0.25)
		Ui.text({ Name = "Title", text = Copy.ui7Hud.alsoUnlocked, type = "hero", colour = C7.white, Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(20, 16), fit = true, ZIndex = 8 }, beatHost)
		local list = Ui.make("Frame", { Name = "List", BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 74), Size = UDim2.new(1, -40, 1, -90), ZIndex = 7 }, beatHost)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
		local each = math.floor((cardW - 40 - 8 * (math.min(#rest, 4) - 1)) / math.max(1, math.min(#rest, 4)))
		for i, u in rest do
			if i > 4 then
				break
			end
			tile(list, i, math.min(each, 220), 64, u.icon or "unlock", u.title, Copy.ui7Hud.unlocked, Theme7.ramp(u.accent or "blue").onLight)
		end
	end

	renderBeat = function(beat: GateMoment.Beat)
		-- the stage number belongs to the stage beat only; on an unlock beat it covered the title (QA ui7b N5)
		bHolder.Visible = beat.kind == "stage"
		if beat.kind == "stage" then
			stageBeat()
		elseif beat.kind == "unlock" and beat.unlock then
			unlockBeat(beat.unlock)
		elseif beat.kind == "summary" then
			summaryBeat((beat.rest or {}) :: any)
		end
	end

	local function close()
		if finished then
			return
		end
		finished = true
		me.closing = true
		payCoins()
		if rays then
			rays:cancel(false)
		end
		setBlur(false, form)
		Motion.tween(dim, Motion.dur.fast, "exit", { BackgroundTransparency = 1 })
		Motion.tween(under, Motion.dur.fast, "exit", { Position = UDim2.new(0.5, 0, 0, centreY + cardH / 2 + 22) })
		local function gone()
			Motion.cancelAll(holder)
			holder:Destroy()
			under:Destroy()
			dim:Destroy()
			if live == me then
				live = nil
			end
			-- every handed-in beat's onDone runs exactly once; "Show me" points once the card is gone
			for _, u in me.unlocks do
				local any_: any = u
				if any_._showMe and u.showMe then
					task.spawn(u.showMe)
				end
				if u.onDone then
					task.spawn(u.onDone)
				end
			end
			done()
		end
		Motion.tween(holder, Motion.dur.fast, "backIn", { Position = UDim2.new(0.5, 0, 0, centreY + 12), Size = UDim2.fromOffset(cardW * 0.92, cardH * 0.92) }):onDone(gone)
		task.delay(0.6, function()
			if holder.Parent then
				gone()
			end
		end)
	end

	-- rebuild the beat list from what has been handed in (beats arrive while the stage beat is up)
	local function rebuild()
		beats = GateMoment.beats(CFG, me.unlocks :: any)
		paintPips()
	end

	local function goTo(i: number)
		token += 1
		local mine = token
		if i > #beats then
			close()
			return
		end
		local leavingStage = beats[index] and beats[index].kind == "stage" and i > index
		if leavingStage then
			payCoins()
		end
		-- the dots and the "Next" line move only when the beat is actually on the card (QA pass 9 m7), and a swap
		-- that never gets to draw (cancelled under it) draws the beat directly
		local drawn = false
		local function draw()
			if drawn or mine ~= token or finished then
				return
			end
			drawn = true
			for _, c in beatHost:GetChildren() do
				if c:IsA("GuiObject") then
					Motion.cancelAll(c)
					c:Destroy()
				end
			end
			index = i
			beatStart = os.clock()
			local ok, err = pcall(renderBeat, beats[i])
			if not ok then
				warn("StageBanner beat: " .. tostring(err))
			end
			paintPips()
		end
		Motion.swap(beatHost, 1, draw)
		task.delay(0.6, function()
			if not drawn and mine == token and not finished then
				Motion.cancelAll(beatHost)
				beatHost.Position = UDim2.fromScale(0, 0);
				(beatHost :: any).GroupTransparency = 0
				draw()
			end
		end)
		task.delay(GateMoment.autoSeconds(CFG, beats[i]) + 0.1, function()
			if mine == token and not finished then
				goTo(i + 1)
			end
		end)
	end

	StageBanner._advance = function()
		if not finished and live == me then
			goTo(index + 1)
		end
	end
	dim.Activated:Connect(function()
		if GateMoment.canTap(CFG, beatStart, os.clock()) and beats[index] and beats[index].kind ~= "unlock" then
			StageBanner._advance()
		end
	end)
	me.refreshTiles = nil

	-- first beat: no swap, the card pops in
	renderBeat(beats[1])
	paintPips()
	me.rebuild = rebuild
	rebuild() -- unlocks seeded before the card opened already count as beats
	Motion.popIn(holder, { spring = "bouncy" })
	Motion.pop(bHolder, { delay = 0.15, peak = 1.3 })
	Audio.play("stageBanner", 0.9)
	task.delay(0.4, function()
		if not finished then
			rays = Motion.rays(rayHost, isl.top)
		end
	end)
	Motion.confetti(Vector2.new(g.AbsoluteSize.X / 2, g.AbsoluteSize.Y * 0.46), 40, { isl.primary, isl.secondary, Theme7.accent.gold.base, C7.white })
	token += 1
	local first = token
	local openedAt = os.clock()
	local function leaveStage()
		if first ~= token or finished then
			return
		end
		-- still collecting this gate's unlocks: hold the stage beat until the window closes (never past COLLECT_MAX)
		local wait = GateMoment.stageHold(openedAt, os.clock(), collectUntil)
		if wait > 0 then
			task.delay(wait, leaveStage)
			return
		end
		goTo(2)
	end
	task.delay(GateMoment.autoSeconds(CFG, beats[1]), leaveStage)
end
StageBanner._advance = function() end

-- Brief 5's UnlockCards hands an unlock in while a gate moment is up: it becomes one more beat in the same card.
-- spec: { kind, featureId, accent, icon, title, body, showMe, onDone }. Returns false when no gate moment can take it
-- (the caller then shows its own card).
function StageBanner.addBeat(spec: BeatSpec): boolean
	local me = live
	if not me or me.closing or type(spec) ~= "table" or type(spec.title) ~= "string" then
		return false
	end
	for _, u in me.unlocks do
		if u.featureId == spec.featureId then
			-- the same unlock twice (StageBanner captured it, then UnlockCards handed it in): one beat, both callbacks
			local mine, theirs = u.onDone, spec.onDone
			if theirs and theirs ~= mine then
				u.onDone = function()
					if mine then
						mine()
					end
					theirs()
				end
			end
			if spec.showMe and not u.showMe then
				u.showMe = spec.showMe
			end
			return true
		end
	end
	table.insert(me.unlocks, spec)
	if me.refreshTiles then
		me.refreshTiles()
	end
	local rb = me.rebuild
	if rb then
		rb()
	end
	return true
end

-- True while a gate moment is showing and still takes beats.
function StageBanner.acceptsBeats(): boolean
	return live ~= nil and not (live :: Live).closing
end

-- Was a gate moment queued for this stage in the last `seconds`?
function StageBanner.recentGate(stageId: string, seconds: number?): boolean
	local at = gateAt[stageId]
	return at ~= nil and os.clock() - at < (seconds or 120)
end

-- Did any gate open in the last `seconds`? Its card already showed the reward tiles (a new pet slot), so the
-- separate toast for the same reward is dropped (QA ui7c M4).
function StageBanner.anyRecentGate(seconds: number): boolean
	local now = os.clock()
	for _, at in gateAt do
		if now - at < seconds then
			return true
		end
	end
	return false
end

-- Pass 11 summary11: the gate moment as tiles on the one unlock summary panel: the stage (its island picture and its
-- number, the top tile) and its first-entry coins. The features the gate opened arrive as their own reveal tiles and
-- land on the same panel. The gate card below (runMoment) is the fallback when no summary is installed.
local ISLAND_ICONS = { island_meadow = true, island_candy = true, island_crystal = true, island_storm = true, island_hub = true }
function StageBanner.summaryTiles(stage: any): { any }
	local island = islandOf(stage)
	local key = "island_" .. string.lower(if island then tostring(island.id) else "meadow")
	local icon = if ISLAND_ICONS[key] then key else "gate"
	local tiles: { any } = { { key = "stage:" .. tostring(stage.id), kind = "stage", icon = icon, count = stage.index, countPrefix = "", value = stage.order or stage.index } }
	-- island11: a new island (bought at its portal) is the top tile of the summary, in the island's own colour
	if stage.index == 1 and (stage.order or 1) > 1 and island then
		local pal = island.palette
		tiles[1] = { key = "island:" .. tostring(island.id), kind = "island", icon = icon, value = stage.order, accent = if pal then pal[1] else nil }
	end
	local okC, coins = pcall(RewardAdapter.firstEntryCoins, stage.id)
	if okC and type(coins) == "number" and coins > 0 then
		table.insert(tiles, { key = "coins", kind = "coins", icon = "coin", count = coins })
	end
	return tiles
end

local function enqueueMoment(stage: any, gate: boolean, coinsPaid: boolean)
	gateAt[stage.id] = os.clock()
	Present.enqueue({
		id = "gate:" .. tostring(stage.id),
		priority = Present.priority.urgent,
		summary = StageBanner.summaryTiles(stage),
		maxSeconds = GateMoment.worstCase(CFG, 8) + 3,
		show = function(done: () -> ())
			runMoment(stage, { gate = gate, coinsPaid = coinsPaid }, done)
		end,
		hide = function()
			local me = live
			if me then
				live = nil
				local g, r = ensure()
				local dimNow = g:FindFirstChild("GateDim")
				if dimNow then
					dimNow:Destroy()
				end
				for _, c in r:GetChildren() do
					if c:IsA("GuiObject") then
						Motion.cancelAll(c)
						c:Destroy()
					end
				end
				for _, u in me.unlocks do
					if u.onDone then
						task.spawn(u.onDone)
					end
				end
			end
		end,
	})
end

-- A gate opened (the UnlockStage reply, or the server's StageUnlocked notify: whichever comes first; the second is
-- ignored). The stage's coins are paid on first entry, so the coin tile says ON ENTRY unless the entry comes while
-- the card is still up.
function StageBanner.gateOpened(stageId: string)
	local stage = Deps.stages.byId[stageId]
	if not stage or StageBanner.recentGate(stageId, 20) then
		return
	end
	local now = os.clock()
	collectUntil = now + GateMoment.COLLECT_AFTER
	enqueueMoment(stage, true, false)
	-- unlocks that landed just before the gate's own notify belong to it too
	local seed = {}
	for _, r in recent do
		if now - r.at <= GateMoment.COLLECT_BEFORE then
			table.insert(seed, r.featureId)
		end
	end
	pendingSeed = seed
end

-- A small "entering" banner for an old stage. It is NOT a Present item: Present hides every HUD block except the
-- coin plate while it owns the centre (live2, Cameron: all UI vanished at each door and bridge). It is a passive plate
-- drawn below the coin plate, so the HUD stays up, and it is skipped while a real centre moment is on screen.
local smallHolder: Frame? = nil
local function smallBanner(stage: any)
	if Present.isBusy() or TutorialHold.active() then -- pass 11 QA1: no top-centre text during the tutorial
		return
	end
	if smallHolder then
		smallHolder:Destroy()
		smallHolder = nil
	end
	local g, r = ensure()
	local vw, _, info = viewport()
	local island = islandOf(stage)
	local w = math.min(vw - 24, 210)
	local safeTop = HudFrame.safeTop(g.AbsoluteSize, 0, info.scale)
	-- Under the coin plate by its real position (the coin icon is the plate's tallest part), never over it.
	local top = safeTop + 8
	local icon = coinTarget and coinTarget()
	if icon and icon.Parent and icon.AbsoluteSize.Y > 0 then
		top = math.max(top, (icon.AbsolutePosition.Y + icon.AbsoluteSize.Y - g.AbsolutePosition.Y) / info.scale + 8)
	end
	local holder, face = Ui.plate({ Name = "StageBanner", Size = UDim2.fromOffset(w, 38), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, top), ZIndex = 5 }, r)
	smallHolder = holder
	local _, bFace = Ui.surface({ Name = "Num", Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(5, 5), radius = Theme7.radius.chip, elevation = 1, fill = "island:" .. (if island then island.id else "Meadow"), stroke = Theme7.outline.normal, ZIndex = 7 }, face)
	Ui.text({ text = tostring(stage.index), font = "hero", size = 18, colour = C7.white, Size = UDim2.fromScale(1, 1), fit = true, ZIndex = 8 }, bFace)
	Ui.text({ text = stage.displayName, type = "label", colour = C7.white, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -42, 0, 17), Position = UDim2.fromOffset(38, 3), fit = true, ZIndex = 8 }, face)
	Ui.text({ text = Copy.render(Copy.ui7Hud.stageOf, { island = if island then island.displayName else "", n = stage.index, total = islandCount(stage.island) }), type = "micro", colour = Theme7.accent.gold.top, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -42, 0, 13), Position = UDim2.fromOffset(38, 21), fit = true, ZIndex = 8 }, face)
	Motion.slideIn(holder, "up", { distance = 16 })
	Audio.play("uiOpen", 0.5)
	task.delay(2.5, function()
		if not holder.Parent then
			return
		end
		Motion.tween(holder, 0.18, "exit", if holder:IsA("CanvasGroup") then { GroupTransparency = 1 } else { Position = UDim2.new(0.5, 0, 0, top - 40) }):onDone(function()
			holder:Destroy()
		end)
		task.delay(0.5, function()
			if holder.Parent then
				holder:Destroy()
			end
		end)
	end)
end

-- Server Notify "StageFirstEntry" { stageId }: the stage's first-entry coins have been paid.
function StageBanner.firstEntry(stageId: string)
	local stage = Deps.stages.byId[stageId]
	if not stage then
		return
	end
	firstAt[stageId] = os.clock()
	lastShownId, lastShownAt = stageId, os.clock()
	local me = live
	if me and me.stageId == stageId then
		-- the gate card is still up: its coin tile now pays, and the coins fly as the stage beat leaves
		me.coinsPaid = true
		if me.refreshTiles then
			me.refreshTiles()
		elseif me.payCoins then
			me.payCoins()
		end
		return
	end
	if StageBanner.recentGate(stageId) then
		-- the gate card has been and gone: the coins fly on their own
		if coinBurst then
			coinBurst(12)
		end
		Audio.play("coinBurst", 0.7)
		return
	end
	-- QA4 (Studio, 21 Dec: crossing the bridge into Burrow Green showed nothing): during the tutorial the moment below
	-- is held for the one unlock summary, so the crossing pays out NOW in the world: the coins fly to the counter with
	-- the burst sound (wordless, not centre-screen). The stage tile still goes into the summary when the tutorial ends.
	if TutorialHold.active() then
		if coinBurst then
			coinBurst(12)
		end
		Audio.play("coinBurst", 0.7)
	end
	-- no gate was opened for it (travel, the hub bridge): the whole moment, coins paid
	enqueueMoment(stage, false, true)
end

-- CurrentStage changed: the small banner, unless the gate or first-entry moment covers it.
local function entered(stageId: string)
	local stage = Deps.stages.byId[stageId]
	if not stage then
		return
	end
	if stageId == lastShownId and os.clock() - lastShownAt < 8 then
		return
	end
	task.delay(0.6, function() -- the first-entry notify and the attribute arrive within a beat of each other
		if firstAt[stageId] and os.clock() - firstAt[stageId] < 4 then
			return
		end
		if StageBanner.recentGate(stageId, 30) then
			return
		end
		if player:GetAttribute(Deps.World.PlayerAttributes.CurrentStage) ~= stageId then
			return
		end
		lastShownId, lastShownAt = stageId, os.clock()
		smallBanner(stage)
	end)
end

function StageBanner.init()
	Net.onEvent("FeatureUnlocked", function(featureId: any)
		if type(featureId) ~= "string" then
			return
		end
		local now = os.clock()
		table.insert(recent, { featureId = featureId, at = now })
		while #recent > 0 and now - recent[1].at > 5 do
			table.remove(recent, 1)
		end
		-- inside a gate's collection window (or while its card is up): one more beat in that card
		if now <= collectUntil or StageBanner.acceptsBeats() then
			if live then
				capture(featureId)
			else
				table.insert(pendingSeed, featureId) -- the card is queued but not on screen yet
				cover(featureId, now)
				Present.cancel("unlock_" .. featureId)
			end
		end
	end)
	local attr = Deps.World.PlayerAttributes.CurrentStage
	player:GetAttributeChangedSignal(attr):Connect(function()
		local v = player:GetAttribute(attr)
		if type(v) == "string" and v ~= "Home" then
			entered(v)
		end
	end)
end

local _ = ClientState
return StageBanner
