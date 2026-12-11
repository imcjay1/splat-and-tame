--!strict
-- The Kaizen Games studio intro (Roblox runtime), ported from Sky Splat's "Kaizen Games loading screen v2".
-- A white stage; the logo builds block by block as the bar passes each mark (blocks snap in as white-hot silhouettes that
-- cool to colour, KAIZEN rises out of a mask, GAMES settles with its rules, the last block streaks in and a shine runs
-- across the logo); a full-width bar along the bottom; then the mark bursts apart and the white screen breaks into tiles
-- that flip away from the centre, revealing the title screen underneath.
-- Same pieces, look and timing as the original (the maths lives in KaizenModel). Removed: the camera parking, the menu
-- hand-off attributes, the teleport / hub / match modes, the telemetry and the Sky Splat wording and logo.
-- The original plays no sounds of its own, so none are played here.
--
--   KaizenIntro.play(playerGui, { reduced, stages, onReveal, onDone }) -> { cut }
--   stages(): the 0..1 completion of each stage in KaizenModel.stageNames (connecting, assets); the caller supplies the
--     real preload fraction, this module only owns game:IsLoaded().
--   onReveal fires when the break starts (the title screen should start its own entrance); onDone when the gui is gone.
--   cut() ends the intro quickly (a short fade) for skipCinematics or reduced motion arriving mid-intro.

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Model = require(script.Parent.KaizenModel)

local KaizenIntro = {}

export type Options = {
	reduced: boolean,
	stages: () -> { number },
	onReveal: () -> (),
	onDone: () -> (),
}
export type Handle = { cut: () -> () }

local F = Model.F
local P = Model.pieces :: { [string]: any }
local FX = Model.fx

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local WHITE = rgb(255, 255, 255)
local DEEP = rgb(11, 107, 58)
local BRIGHT = rgb(34, 197, 94)
local MINT = rgb(134, 239, 172)
local LIME = rgb(132, 204, 22)
local ZEST = rgb(163, 230, 53)
local MUTED = rgb(108, 132, 117)
local TRACK = rgb(228, 238, 231)
local PALE = rgb(220, 252, 231)
local MID = rgb(22, 163, 74)
local TINT: { [string]: Color3 } = { stem = MID, leg = BRIGHT, step1 = BRIGHT, step2 = MINT, step3 = LIME, spark = ZEST }

local okFont, NUNITO = pcall(function()
	return Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)
end)

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local o: any = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function round(o: Instance, r: number?)
	return make("UICorner", { CornerRadius = if r then UDim.new(0, r) else UDim.new(1, 0) }, o)
end

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out, 0, false, delay or 0), props)
	tw:Play()
	return tw
end

local function text(props: { [string]: any }, parent: Instance): any
	props.BackgroundTransparency = 1
	if okFont then
		props.FontFace = NUNITO
	else
		props.Font = Enum.Font.GothamBlack
	end
	return make("TextLabel", props, parent)
end

local function U(v: Vector2): UDim2
	return UDim2.fromOffset(v.X, v.Y)
end

function KaizenIntro.play(playerGui: Instance, opts: Options): Handle
	local rng = Random.new()
	local started = os.clock()
	local reduced = opts.reduced
	local cancelled = false
	local finished = false

	local gui: any = make("ScreenGui", {
		Name = "KaizenIntro", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, ScreenInsets = Enum.ScreenInsets.None,
	}, playerGui)

	local function viewport(): Vector2
		local s = gui.AbsoluteSize
		if s.X >= 10 and s.Y >= 10 then
			return s
		end
		local cam = workspace.CurrentCamera
		return if cam then cam.ViewportSize else Vector2.new(1280, 720)
	end

	-- BACKDROP -----------------------------------------------------------------------------------------------------------
	local bg = make("Frame", { Name = "White", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Active = true, ZIndex = 1 }, gui)
	local deco = make("Frame", { Name = "Deco", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, gui)
	local dots = make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = FX.dots, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(26, 26), ImageTransparency = 0.82, ZIndex = 2 }, deco)
	-- the dots fade out towards the middle so the logo sits on clean white
	local clear = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(1.15, 1.6), BackgroundTransparency = 1, Image = FX.glow, ImageColor3 = WHITE, ZIndex = 2 }, deco)
	local clear2 = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.8, 1.1), BackgroundTransparency = 1, Image = FX.glow, ImageColor3 = WHITE, ZIndex = 2 }, deco)
	local wash = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.45), BackgroundColor3 = PALE, BorderSizePixel = 0, ZIndex = 2 }, deco)
	make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.45) }) }, wash)

	-- the logo lives on a 1280 x 720 stage scaled to the screen
	local stage = make("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, ZIndex = 3 }, gui)
	local scale = make("UIScale", {}, stage)
	-- the bar runs the full width of the screen along the bottom; its text scales with the stage
	local dock = make("Frame", { Name = "Dock", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromOffset(1280, 80), BackgroundTransparency = 1, ZIndex = 6, Visible = not reduced }, gui)
	local dockScale = make("UIScale", {}, dock)
	local function fit(): Vector2
		local vp = viewport()
		local s = Model.fit(vp.X, vp.Y)
		scale.Scale = s
		dockScale.Scale = s
		stage.Size = UDim2.fromOffset(vp.X / s, vp.Y / s)
		dock.Size = UDim2.fromOffset(vp.X / s, 80)
		return vp
	end
	fit()

	-- soft green glow behind the mark
	local LOGO_POS = UDim2.new(0.5, 0, 0.5, -34)
	local glowBack = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 4, 0.5, -34 - 98), Size = UDim2.fromOffset(620, 620), BackgroundTransparency = 1, Image = FX.glow, ImageColor3 = BRIGHT, ImageTransparency = 1, ZIndex = 3 }, stage)

	-- rising motes in the background
	local motes: { any } = {}
	local moteColours = { BRIGHT, LIME, MINT }
	for _ = 1, 12 do
		local size = rng:NextNumber(6, 16)
		local f = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundColor3 = moteColours[rng:NextInteger(1, 3)],
			BackgroundTransparency = rng:NextNumber(0.8, 0.9), BorderSizePixel = 0, Rotation = rng:NextNumber(0, 90), ZIndex = 3,
		}, stage)
		round(f, math.floor(size * 0.3))
		local m = { f = f, x = rng:NextNumber(0.02, 0.98), y = rng:NextNumber(0, 1), speed = rng:NextNumber(0.01, 0.025), spin = rng:NextNumber(-14, 14), sway = rng:NextNumber(0, 6.28) }
		f.Position = UDim2.fromScale(m.x, m.y)
		table.insert(motes, m)
	end

	-- LOGO ---------------------------------------------------------------------------------------------------------------
	local logo = make("Frame", { Name = "Logo", AnchorPoint = Vector2.new(0.5, 0.5), Position = LOGO_POS, Size = UDim2.fromOffset(Model.LOGO_W, Model.LOGO_H), BackgroundTransparency = 1, ZIndex = 4 }, stage)
	local logoScale = make("UIScale", { Scale = 1 }, logo)
	local function home(p: any): Vector2
		return Vector2.new((p.x + p.w / 2) * F, (p.y + p.h / 2) * F)
	end
	local function img(p: any, z: number, parent: Instance?, at: Vector2?): any
		return make("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = U(at or home(p)), Size = UDim2.fromOffset(p.w * F, p.h * F), BackgroundTransparency = 1,
			Image = p.id, ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, ZIndex = z,
		}, parent or logo)
	end
	local shadow = img(P.shadow, 4)
	-- glows sit under the blocks, rings and sparks over them
	local glowLayer = make("Frame", { Name = "Glow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4 }, logo)
	for _, n in Model.blocks do
		local p = P[n]
		p.home = home(p)
		p.img = img(p, Model.blockZ[n])
		p.sc = make("UIScale", {}, p.img)
		local w = P[n .. "_w"]
		p.flash = img(w, Model.blockZ[n] + 1)
		p.flash.ImageColor3 = if n == "spark" then ZEST else rgb(96, 232, 150)
		p.fsc = make("UIScale", {}, p.flash)
	end
	local MARK_C = Vector2.new(2060 * F, 600 * F)
	-- KAIZEN rises out of a mask
	local CLIP = Vector2.new(214, 262)
	local clip = make("Frame", { Name = "Word", Position = U(CLIP), Size = UDim2.fromOffset(372, 86), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 5 }, logo)
	for _, n in Model.letters do
		local p = P[n]
		p.home = home(p)
		p.local_home = p.home - CLIP
		p.img = img(p, 5, clip, p.local_home + Vector2.new(0, 92))
		p.img.ImageTransparency = 0
	end
	local games = img(P.games, 5)
	local gamesScale = make("UIScale", { Scale = 1.25 }, games)
	local GY = 1859 * F
	local ruleL = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset((1646 - 80) * F, GY), Size = UDim2.fromOffset(0, 3), BackgroundColor3 = MINT, BorderSizePixel = 0, ZIndex = 5 }, logo)
	local ruleR = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset((2356 + 80) * F, GY), Size = UDim2.fromOffset(0, 3), BackgroundColor3 = MINT, BorderSizePixel = 0, ZIndex = 5 }, logo)
	round(ruleL)
	round(ruleR)
	local shine = img(P.shine, 9)
	local shineGrad = make("UIGradient", {
		Rotation = 18, Offset = Vector2.new(-1.2, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.47, 0.65), NumberSequenceKeypoint.new(0.5, 0.35),
			NumberSequenceKeypoint.new(0.53, 0.65), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1),
		}),
	}, shine)
	local fxLayer = make("Frame", { Name = "FX", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 10 }, logo)

	-- VFX ----------------------------------------------------------------------------------------------------------------
	local particles: { any } = {}
	local function spawnParticle(layer: Instance, pos: Vector2, vel: Vector2, color: Color3, size: number, life: number, gravity: number?, z: number?)
		local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = U(pos), Size = UDim2.fromOffset(size, size), BackgroundColor3 = color, BorderSizePixel = 0, Rotation = rng:NextNumber(0, 90), ZIndex = z or 10 }, layer)
		round(f, math.max(1, math.floor(size * 0.28)))
		table.insert(particles, { f = f, p = pos, v = vel, life = life, max = life, g = gravity or 0, vr = rng:NextNumber(-360, 360), size = size })
	end
	local function burst(at: Vector2, color: Color3, n: number, speed: number?, layer: Instance?)
		for i = 1, n do
			local a = rng:NextNumber(0, math.pi * 2)
			local s = rng:NextNumber(0.45, 1) * (speed or 260)
			local c = if i % 3 == 0 then WHITE else color
			spawnParticle(layer or fxLayer, at, Vector2.new(math.cos(a), math.sin(a)) * s, c, rng:NextNumber(4, 9), rng:NextNumber(0.45, 0.8), 380)
		end
	end
	local function ringFx(at: Vector2, size: number, color: Color3, t: number?, layer: Instance?)
		local r = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = U(at), Size = UDim2.fromOffset(size * 0.25, size * 0.25), BackgroundTransparency = 1, Image = FX.ring, ImageColor3 = color, ImageTransparency = 0.05, ZIndex = 9 }, layer or fxLayer)
		tween(r, t or 0.55, { Size = UDim2.fromOffset(size, size), ImageTransparency = 1 }, Enum.EasingStyle.Quart)
		task.delay((t or 0.55) + 0.05, function()
			r:Destroy()
		end)
	end
	local function glowPop(at: Vector2, size: number, color: Color3, peak: number?, layer: Instance?)
		local g = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = U(at), Size = UDim2.fromOffset(size * 0.5, size * 0.5), BackgroundTransparency = 1, Image = FX.glow, ImageColor3 = color, ImageTransparency = peak or 0.35, ZIndex = 4 }, layer or glowLayer)
		tween(g, 0.6, { Size = UDim2.fromOffset(size, size), ImageTransparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(0.65, function()
			g:Destroy()
		end)
	end
	local shakeAmp, shakeT = 0, 0
	local function shake(a: number)
		shakeAmp = math.max(shakeAmp, a)
		shakeT = 0
	end
	local shineBusy = false
	local function sweep(t: number?)
		if shineBusy then
			return
		end
		shineBusy = true
		shine.ImageTransparency = 0
		shineGrad.Offset = Vector2.new(-1.2, 0)
		tween(shineGrad, t or 0.9, { Offset = Vector2.new(1.2, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		task.delay((t or 0.9) + 0.05, function()
			shine.ImageTransparency = 1
			shineBusy = false
		end)
	end

	-- BUILD STEPS --------------------------------------------------------------------------------------------------------
	local shadowShown = false
	local function landBlock(name: string)
		local p = P[name]
		local h: Vector2 = p.home
		local dir = h - MARK_C
		dir = if dir.Magnitude > 1 then dir.Unit else Vector2.new(0, -1)
		local isSpark = name == "spark"
		local from = if isSpark then (h + Vector2.new(300, -170)) else (h + dir * 90 + Vector2.new(0, -30))
		local tIn = if isSpark then 0.38 else 0.24
		p.flash.Position = U(from)
		p.flash.Rotation = if isSpark then 220 else rng:NextNumber(-30, 30)
		p.flash.ImageTransparency = 0
		p.fsc.Scale = if isSpark then 0.6 else 0.3
		tween(p.flash, tIn, { Position = U(h), Rotation = 0 }, Enum.EasingStyle.Quint)
		tween(p.fsc, tIn, { Scale = 1.14 }, Enum.EasingStyle.Quint)
		if isSpark then
			-- a light streak along its path
			local mid = (from + h) / 2
			local d = h - from
			local st = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = U(mid), Size = UDim2.fromOffset(d.Magnitude * 1.2, 26), Rotation = math.deg(math.atan2(d.Y, d.X)), BackgroundTransparency = 1, Image = FX.streak, ImageColor3 = ZEST, ImageTransparency = 0.1, ZIndex = 7 }, fxLayer)
			tween(st, 0.45, { ImageTransparency = 1, Size = UDim2.fromOffset(d.Magnitude * 0.4, 6), Position = U(h - d * 0.15) }, Enum.EasingStyle.Quad)
			task.delay(0.5, function()
				st:Destroy()
			end)
		end
		task.delay(tIn * 0.9, function()
			if cancelled then
				return
			end
			-- white-hot silhouette cools into the coloured block
			p.img.ImageTransparency = 0
			p.sc.Scale = 1.14
			tween(p.sc, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			tween(p.fsc, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			tween(p.flash, 0.45, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
			local size = math.max(p.w, p.h) * F
			burst(h, TINT[name], if isSpark then 18 else 9, if isSpark then 340 else 240)
			ringFx(h, size * (if isSpark then 4.2 else 2.1), TINT[name], if isSpark then 0.7 else 0.5)
			glowPop(h, size * (if isSpark then 4 else 2.4), TINT[name], if isSpark then 0.2 else 0.4)
			shake(if isSpark then 6 else 3)
			if not shadowShown then
				shadowShown = true
				tween(shadow, 0.8, { ImageTransparency = 0.15 }, Enum.EasingStyle.Quad)
				tween(glowBack, 1, { ImageTransparency = 0.86 }, Enum.EasingStyle.Quad)
			end
			if isSpark then
				task.delay(0.12, function()
					if cancelled then
						return
					end
					ringFx(MARK_C, 900, BRIGHT, 0.8)
					glowPop(MARK_C, 760, BRIGHT, 0.55)
					sweep(0.85)
				end)
			end
		end)
	end
	local function revealWord()
		for i, n in Model.letters do
			local p = P[n]
			tween(p.img, 0.62, { Position = U(p.local_home) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, (i - 1) * 0.06)
		end
		-- a light runs along the baseline as the word rises
		local y = 338
		local st = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(200, y), Size = UDim2.fromOffset(260, 16), BackgroundTransparency = 1, Image = FX.streak, ImageColor3 = BRIGHT, ImageTransparency = 0.15, ZIndex = 7 }, fxLayer)
		tween(st, 0.75, { Position = UDim2.fromOffset(600, y) }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		tween(st, 0.3, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0.5)
		task.delay(0.85, function()
			st:Destroy()
		end)
	end
	local function revealGames()
		tween(games, 0.6, { ImageTransparency = 0 }, Enum.EasingStyle.Quad)
		tween(gamesScale, 0.7, { Scale = 1 }, Enum.EasingStyle.Quint)
		tween(ruleL, 0.6, { Size = UDim2.fromOffset(76, 3) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0.12)
		tween(ruleR, 0.6, { Size = UDim2.fromOffset(76, 3) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0.12)
	end
	local function runStep(name: string)
		if name == "word" then
			revealWord()
		elseif name == "games" then
			revealGames()
		else
			landBlock(name)
		end
	end

	-- the finished logo with no motion at all (reduced motion)
	local function showAll()
		for _, n in Model.blocks do
			P[n].img.ImageTransparency = 0
		end
		for _, n in Model.letters do
			P[n].img.Position = U(P[n].local_home)
		end
		games.ImageTransparency = 0
		gamesScale.Scale = 1
		ruleL.Size = UDim2.fromOffset(76, 3)
		ruleR.Size = UDim2.fromOffset(76, 3)
		shadow.ImageTransparency = 0.15
		glowBack.ImageTransparency = 0.86
	end

	------------------------------------------------------------------------------------------------------------------------
	-- ending: every way out goes through these
	------------------------------------------------------------------------------------------------------------------------
	local revealed = false
	local function reveal()
		if not revealed then
			revealed = true
			opts.onReveal()
		end
	end
	local function finish()
		if finished then
			return
		end
		finished = true
		if gui.Parent then
			gui:Destroy()
		end
		opts.onDone()
	end
	-- Moves everything into one CanvasGroup so the whole screen can fade. Only at the end, so the animated stage never
	-- pays for an offscreen buffer while it plays.
	local function fadeAway(seconds: number)
		local group: any = make("CanvasGroup", { Name = "Fade", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, nil)
		for _, c in gui:GetChildren() do
			c.Parent = group
		end
		group.Parent = gui
		reveal()
		tween(group, seconds, { GroupTransparency = 1 }, Enum.EasingStyle.Quad).Completed:Once(finish)
	end

	if reduced then
		-- reduced motion: the finished logo holds still, then a plain fade; no bar, no particles, no tiles
		showAll()
		task.spawn(function()
			task.wait(Model.REDUCED_HOLD)
			if not finished then
				fadeAway(Model.REDUCED_FADE)
			end
		end)
		return {
			cut = function()
				if finished or cancelled then
					return
				end
				cancelled = true
				fadeAway(Model.CUT_FADE)
			end,
		}
	end

	-- BAR (full width, bottom of the screen) -----------------------------------------------------------------------------
	local BAR_H = 6
	local track = make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, BAR_H), BackgroundColor3 = TRACK, BorderSizePixel = 0, ZIndex = 6 }, dock)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 7 }, track)
	make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, DEEP), ColorSequenceKeypoint.new(0.55, BRIGHT), ColorSequenceKeypoint.new(1, LIME) }) }, fill)
	local sheen = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 8 }, fill)
	local sheenGrad = make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1) }) }, sheen)
	local headGlow = make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(90, 90), BackgroundTransparency = 1, Image = FX.glow, ImageColor3 = LIME, ImageTransparency = 0.3, ZIndex = 7 }, dock)
	local headFlare = make("ImageLabel", { AnchorPoint = Vector2.new(0.85, 0.5), Size = UDim2.fromOffset(220, 18), BackgroundTransparency = 1, Image = FX.streak, ImageColor3 = rgb(236, 252, 203), ImageTransparency = 0.1, ZIndex = 9 }, dock)
	local head = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 10 }, dock)
	round(head, 3)
	make("UIStroke", { Color = LIME, Thickness = 2 }, head)
	local spinner = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(38, 46), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = BRIGHT, BorderSizePixel = 0, ZIndex = 7 }, dock)
	round(spinner, 2)
	local status = text({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(52, 46), Size = UDim2.fromOffset(600, 22), Text = Model.stageNames[1], TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 7 }, dock)
	local pct = text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -32, 0, 44), Size = UDim2.fromOffset(220, 32), Text = "0%", RichText = true, TextSize = 26, TextColor3 = DEEP, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 7 }, dock)
	local brand = text({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 46), Size = UDim2.fromOffset(300, 20), Text = Model.brandLabel, TextSize = 13, TextColor3 = MINT, ZIndex = 7 }, dock)
	-- the dock scales with the screen, so the small labels are sized up on a small one to stay readable
	local function dockText()
		local sizes = Model.dockTextSizes(dockScale.Scale)
		status.TextSize = sizes.status
		status.Size = UDim2.fromOffset(600, sizes.status + 8)
		brand.TextSize = sizes.brand
		brand.Size = UDim2.fromOffset(360, sizes.brand + 8)
		local sp = math.max(9, math.ceil(9 * sizes.status / 15))
		spinner.Size = UDim2.fromOffset(sp, sp)
	end
	dockText()
	dockScale:GetPropertyChangedSignal("Scale"):Connect(dockText)
	local dockFades = { status, pct, brand }
	for _, o in dockFades do
		o.TextTransparency = 1
		tween(o, 0.5, { TextTransparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.3)
	end
	-- Nunito's glyphs arrive after the first frames and a label draws only the letters already in ("NG" of STARTING), so
	-- the dock draws in Gotham until TextService reports Nunito loaded; labels under the backdrop rasterise every glyph first.
	local glowWarm: { any } = {}
	if okFont then
		for _, o in dockFades do
			o.Font = Enum.Font.GothamBold
		end
		for i, size in { 26, 15, 13, status.TextSize, brand.TextSize } do
			table.insert(glowWarm, text({
				Name = "GlyphWarm" .. i, Text = "ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789%", TextSize = size, TextColor3 = WHITE,
				Position = UDim2.fromOffset(4, 4 + (i - 1) * 30), Size = UDim2.fromOffset(760, 30), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 0,
			}, gui))
		end
		task.spawn(function()
			local ok = pcall(function()
				local gp = Instance.new("GetTextBoundsParams")
				gp.Text = "ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789%"
				gp.Font = NUNITO
				gp.Size = 26
				gp.Width = 4000
				TextService:GetTextBoundsAsync(gp)
			end)
			pcall(function()
				ContentProvider:PreloadAsync(glowWarm)
			end)
			if ok and gui.Parent then
				task.wait(0.1) -- one more frame for the glyphs under the backdrop
				for _, o in dockFades do
					o.FontFace = NUNITO
				end
			end
			task.wait(0.5)
			for _, w in glowWarm do
				if w.Parent then
					w:Destroy()
				end
			end
		end)
	end

	-- FRAME LOOP ---------------------------------------------------------------------------------------------------------
	local stageStart: { number? } = { started }
	local shown, built, lastBuild = 0, 0, 0
	local complete = false
	local lastShine = 0
	local sparkClock = 0
	local stageDone: { number } = { 0, 0 }
	local activeStage = 1
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		local t = now - started
		local vp = fit()
		local sd = opts.stages()
		stageDone[1] = if game:IsLoaded() then 1 else 0
		stageDone[2] = math.clamp(sd[2] or 0, 0, 1)
		activeStage = Model.activeStage(stageDone)
		stageStart[activeStage] = stageStart[activeStage] or now
		-- the bar: real progress, a gentle crawl inside the current stage so it never looks frozen, and a minimum pace
		local real = Model.crawlProgress(stageDone, activeStage, now - (stageStart[activeStage] :: number))
		shown = Model.easeShown(shown, Model.goal(real, t), dt)
		-- bar visuals
		local barW = vp.X / dockScale.Scale
		local hx = barW * shown
		fill.Size = UDim2.fromScale(shown, 1)
		sheenGrad.Offset = Vector2.new(((t * 0.45) % 1.8) - 0.9, 0)
		local hy = 80 - BAR_H / 2
		head.Position = UDim2.fromOffset(hx, hy)
		head.Rotation = t * 160
		headGlow.Position = UDim2.fromOffset(hx, hy)
		headGlow.ImageTransparency = 0.3 + math.sin(t * 6) * 0.08
		headFlare.Position = UDim2.fromOffset(hx, hy)
		spinner.Rotation = t * 220
		-- the number and the bar's fill / head are the same value, `shown`, every frame
		pct.Text = math.floor(shown * 100 + 0.0001) .. '<font size="15">%</font>'
		if not complete then
			status.Text = Model.stageNames[activeStage]
		end
		-- sparks shed from the bar's head
		sparkClock += dt
		if shown > 0.01 and shown < 1 and sparkClock > 0.045 then
			sparkClock = 0
			spawnParticle(dock, Vector2.new(hx, hy), Vector2.new(-rng:NextNumber(30, 110), -rng:NextNumber(30, 120)), if rng:NextInteger(0, 2) == 0 then WHITE else ZEST, rng:NextNumber(3, 6), rng:NextNumber(0.5, 0.9), 140, 9)
		end
		-- the logo builds as the bar passes each mark
		local due = Model.nextBuild(built, shown, now - lastBuild)
		if due then
			built = due
			lastBuild = now
			runStep(Model.build[built][2] :: string)
			if built == #Model.build then
				task.delay(Model.COMPLETE_DELAY, function()
					complete = true
				end)
				lastShine = now + 1
			end
		end
		-- idle life once built: breathing glow and a shine every few seconds
		logoScale.Scale = 1 + math.sin(t * 1.3) * 0.005
		if built >= 1 then
			glowBack.Size = UDim2.fromOffset(620 + math.sin(t * 1.7) * 26, 620 + math.sin(t * 1.7) * 26)
		end
		if complete and now - lastShine > 3 then
			lastShine = now
			sweep(1)
		end
		-- screen shake on impacts
		shakeT += dt
		local amp = shakeAmp * math.exp(-shakeT * 14)
		if amp < 0.05 then
			shakeAmp = 0
			amp = 0
		end
		logo.Position = LOGO_POS + UDim2.fromOffset(rng:NextNumber(-1, 1) * amp, rng:NextNumber(-1, 1) * amp)
		-- motes
		for _, m in motes do
			m.y -= m.speed * dt
			if m.y < -0.05 then
				m.y = 1.05
			end
			m.f.Position = UDim2.fromScale(m.x + math.sin(t * 0.6 + m.sway) * 0.006, m.y)
			m.f.Rotation += m.spin * dt
		end
		-- particles
		for i = #particles, 1, -1 do
			local q = particles[i]
			q.life -= dt
			if q.life <= 0 then
				q.f:Destroy()
				table.remove(particles, i)
			else
				q.v = q.v * (1 - math.min(1, dt * 2.2)) + Vector2.new(0, q.g * dt)
				q.p += q.v * dt
				local k = q.life / q.max
				q.f.Position = U(q.p)
				q.f.Rotation += q.vr * dt
				q.f.BackgroundTransparency = 1 - k
				local s = q.size * (0.4 + 0.6 * k)
				q.f.Size = UDim2.fromOffset(s, s)
			end
		end
	end)

	-- WAIT, THEN BREAK AWAY ----------------------------------------------------------------------------------------------
	task.spawn(function()
		while not cancelled do
			local t = os.clock() - started
			local held = RunService:IsStudio() and workspace:GetAttribute("DebugHoldLoading") == true
			if Model.ready(t, shown, complete, held) then
				break
			end
			task.wait(0.03)
		end
		if cancelled then
			return
		end
		-- if time ran out, finish the logo at once
		if built < #Model.build then
			for i = built + 1, #Model.build do
				runStep(Model.build[i][2] :: string)
			end
			built = #Model.build
			task.wait(Model.FINISH_WAIT)
		end
		if cancelled then
			return
		end
		complete = true
		shown = 1
		status.Text = Model.readyLabel
		status.TextColor3 = DEEP
		task.wait(Model.READY_WAIT)
		if cancelled then
			return
		end
		for _, w in glowWarm do
			if w.Parent then
				w:Destroy()
			end
		end
		-- anticipation: everything tucks in while a fast shine runs across
		shineBusy = false
		sweep(0.3)
		TweenService:Create(logoScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.93 }):Play()
		tween(glowBack, 0.2, { ImageTransparency = 0.6 }, Enum.EasingStyle.Quad)
		glowPop(MARK_C, 600, BRIGHT, 0.62)
		task.wait(Model.TUCK_WAIT)
		if cancelled then
			return
		end
		conn:Disconnect()
		for _, q in particles do
			q.f:Destroy()
		end
		particles = {}
		-- a fresh particle loop just for the break
		local breakConn = RunService.RenderStepped:Connect(function(dt: number)
			for i = #particles, 1, -1 do
				local q = particles[i]
				q.life -= dt
				if q.life <= 0 then
					q.f:Destroy()
					table.remove(particles, i)
				else
					q.v = q.v * (1 - math.min(1, dt * 1.6)) + Vector2.new(0, q.g * dt)
					q.p += q.v * dt
					q.f.Position = U(q.p)
					q.f.Rotation += q.vr * dt
					q.f.BackgroundTransparency = 1 - q.life / q.max
				end
			end
		end)
		logoScale.Scale = 1.05
		tween(logoScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Quad)
		ringFx(MARK_C, 1300, BRIGHT, 0.75)
		task.delay(0.07, function()
			ringFx(MARK_C, 1000, LIME, 0.7)
		end)
		glowPop(MARK_C, 1100, BRIGHT, 0.25)
		burst(MARK_C, BRIGHT, 26, 520)
		-- the mark bursts apart, each block spinning off with its glow
		for i, n in Model.breakOrder do
			local p = P[n]
			local dir: Vector2 = p.home - MARK_C
			dir = if dir.Magnitude > 1 then dir.Unit else Vector2.new(0, -1)
			local to = p.home + dir * rng:NextNumber(360, 520) + Vector2.new(0, -rng:NextNumber(20, 90))
			local d = (i - 1) * 0.025
			local dur = rng:NextNumber(0.8, 1)
			local rot = rng:NextNumber(110, 220) * (if rng:NextInteger(0, 1) == 0 then -1 else 1)
			for _, o in { p.img, p.flash } do
				tween(o, dur, { Position = U(to), Rotation = rot }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, d)
			end
			tween(p.sc, dur, { Scale = 1.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, d)
			tween(p.fsc, dur, { Scale = 1.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, d)
			tween(p.img, dur * 0.5, { ImageTransparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In, d + dur * 0.35)
		end
		-- the word drops back into its mask, GAMES and its rules fold away
		for i, n in Model.letters do
			local p = P[n]
			tween(p.img, 0.4, { Position = U(p.local_home + Vector2.new(0, 96)) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In, (i - 1) * 0.03)
		end
		tween(games, 0.3, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
		tween(gamesScale, 0.3, { Scale = 0.85 }, Enum.EasingStyle.Quad)
		tween(ruleL, 0.3, { Size = UDim2.fromOffset(0, 3) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		tween(ruleR, 0.3, { Size = UDim2.fromOffset(0, 3) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		tween(shadow, 0.3, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
		tween(glowBack, 0.6, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
		for _, m in motes do
			tween(m.f, 0.3, { BackgroundTransparency = 1 })
		end
		-- the bar flashes full and drops away
		tween(dock, 0.45, { Position = UDim2.new(0, 0, 1, 90) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In, 0.1)
		tween(headGlow, 0.2, { ImageTransparency = 1 })
		tween(headFlare, 0.2, { ImageTransparency = 1 })
		-- the white screen breaks into tiles that flip away from the centre outwards, revealing the title screen
		reveal()
		local vp = viewport()
		local grid = Model.tileGrid(vp.X, vp.Y)
		local centre = Vector2.new(grid.cx, grid.cy)
		local tiles = make("Frame", { Name = "Tiles", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, gui)
		for r = 0, grid.rows - 1 do
			for c = 0, grid.cols - 1 do
				local pos = Vector2.new(grid.ox + (c + 0.5) * grid.tile, grid.oy + (r + 0.5) * grid.tile)
				local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = U(pos), Size = UDim2.fromOffset(grid.tile + 2, grid.tile + 2), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 1 }, tiles)
				local cr = make("UICorner", { CornerRadius = UDim.new(0, 0) }, f)
				local sc = make("UIScale", {}, f)
				local d = Model.tileDelay((pos - centre).Magnitude, grid.maxD, rng:NextNumber(0, 1))
				tween(cr, 0.4, { CornerRadius = UDim.new(0, grid.tile * 0.3) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, d)
				tween(sc, 0.42, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In, d)
				tween(f, 0.42, { Rotation = rng:NextNumber(25, 60) * (if rng:NextInteger(0, 1) == 0 then -1 else 1), BackgroundColor3 = PALE }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, d)
			end
		end
		bg.BackgroundTransparency = 1
		bg.Active = false -- the title underneath takes input from here on
		for _, o in { dots, clear, clear2 } do
			tween(o, 0.25, { ImageTransparency = 1 })
		end
		tween(wash, 0.25, { BackgroundTransparency = 1 })
		task.wait(Model.TILE_WAIT)
		breakConn:Disconnect()
		finish()
	end)

	return {
		cut = function()
			if finished or cancelled or revealed then
				return
			end
			cancelled = true
			conn:Disconnect()
			fadeAway(Model.CUT_FADE)
		end,
	}
end

return KaizenIntro
