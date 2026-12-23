--!strict
-- The Kaizen Games loading screen (the idea, the shape and the timing: SplashModel). A real 3D letter in a ViewportFrame,
-- the name, and a hairline with the true loading under it. It stands whole on the first frame, before a single picture has
-- loaded, and knows nothing of the game it is in.
--   local loader = StudioLoader.new(playerGui, reducedMotion)
--   loader.set(0.4)          -- how far loading is, 0 to 1; it eases there and never goes back
--   loader.replay()          -- from the top: something (an advert) stood in front of the first showing
--   loader.finish(0.4, fn)   -- the bar fills, the letter leaves, the backdrop fades over 0.4 s; fn runs as the fade starts

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local M = require(script.Parent:WaitForChild("SplashModel"))

local StudioLoader = {}

export type Loader = { gui: ScreenGui, set: (number) -> (), replay: () -> (), finish: (number, (() -> ())?) -> (), pose: (number, number) -> () }

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class) :: any
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

local function out(t: number, at: number, len: number): number -- quint out
	local x = math.clamp((t - at) / len, 0, 1)
	return 1 - (1 - x) ^ 5
end

local BOLD = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local MEDIUM = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)
local SIZE = 10 -- studs: the letter's height in its own little world
local NAME = "KAIZEN GAMES"
local DISCS = 34 -- rings of the glow
local BRAND = 6 -- letters of the name in full white; the rest is quieter

type Blade = { part: BasePart, p: M.Piece, mirror: BasePart? }

function StudioLoader.new(parent: Instance, reduced: boolean): Loader
	local C = M.COLOURS
	local gui = make("ScreenGui", { Name = "StudioLoader", IgnoreGuiInset = true, ResetOnSpawn = false,
		DisplayOrder = 3000, -- over everything a game draws, its crosshair and buttons too
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	local back = make("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = true }, gui)
	make("UIGradient", { Color = ColorSequence.new(rgb(C.back), rgb(C.backLow)), Rotation = 90 }, back)

	-- a warm glow behind the letter: many faint discs, so it falls away without a picture and without a hard edge
	local glow = make("Frame", { Name = "Glow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5) }, back)
	local discs: { Frame } = {}
	for i = 1, DISCS do
		local d = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(i / DISCS, i / DISCS),
			BackgroundColor3 = rgb(C.glow), BackgroundTransparency = 1, BorderSizePixel = 0 }, glow)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, d)
		discs[i] = d
	end

	local box = make("Frame", { Name = "Lockup", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, back)
	local view = make("ViewportFrame", { Name = "Mark", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), ZIndex = 2,
		Ambient = Color3.fromRGB(150, 146, 158), LightColor = Color3.fromRGB(255, 250, 242), LightDirection = Vector3.new(-0.5, -0.9, -0.8) }, box)
	local cam = make("Camera", { FieldOfView = 26 }, view)
	view.CurrentCamera = cam
	local stand = make("Model", { Name = "K" }, view)
	local blades: { Blade } = {}
	local pitch = SIZE / M.BLADES
	local function blade(p: M.Piece, mirror: boolean): BasePart
		local colour = rgb(C.blade)
		if p.arm and p.up then
			colour = rgb(C.hot):Lerp(rgb(C.amber), math.clamp((p.y - 0.5) * 2, 0, 1))
		end
		return make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.SmoothPlastic,
			TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth, Color = colour,
			Size = Vector3.new(p.w * SIZE, pitch * M.FILL, M.DEPTH * SIZE), Transparency = 1, Name = if mirror then "Mirror" else "Blade" }, stand)
	end
	for _, p in M.pieces() do
		-- the foot of the letter stands on something: its lowest blades show again below, fading
		table.insert(blades, { part = blade(p, false), p = p, mirror = if p.row <= 5 then blade(p, true) else nil })
	end

	local word = make("Frame", { Name = "Word", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3 }, box)
	local wordList = make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, word)
	local letters: { TextLabel } = {}
	for i = 1, #NAME do
		local bold = i <= BRAND
		table.insert(letters, make("TextLabel", { Name = "L" .. i, LayoutOrder = i, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0), FontFace = if bold then BOLD else MEDIUM, Text = string.sub(NAME, i, i),
			TextColor3 = rgb(if bold then C.word else C.quiet), TextTransparency = 1 }, word))
	end
	local track = make("Frame", { Name = "Track", AnchorPoint = Vector2.new(0.5, 0), BorderSizePixel = 0, BackgroundColor3 = rgb(C.line), BackgroundTransparency = 1, ZIndex = 3 }, box)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
	local fill = make("Frame", { Name = "Fill", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.fromScale(0, 1), ZIndex = 4 }, track)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
	make("UIGradient", { Color = ColorSequence.new(rgb(C.hot), rgb(C.amber)) }, fill)
	local number = make("TextLabel", { Name = "Number", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), FontFace = MEDIUM, Text = "0",
		TextColor3 = rgb(C.quiet), TextTransparency = 1, ZIndex = 3 }, box)

	local L = M.layout(1280, 720)
	local function layout()
		local v = gui.AbsoluteSize
		if v.X < 10 or v.Y < 10 then
			local c = Workspace.CurrentCamera
			v = if c then c.ViewportSize else Vector2.new(1280, 720)
		end
		L = M.layout(v.X, v.Y)
		box.Size = UDim2.fromOffset(math.floor(v.X), L.h)
		view.Size, view.Position = UDim2.fromOffset(math.floor(L.mark * 1.5), L.mark), UDim2.new(0.5, 0, 0, L.markY)
		glow.Size = UDim2.fromOffset(L.mark * 1.9, L.mark * 1.9)
		glow.Position = UDim2.new(0.5, 0, 0.5, math.floor(L.mark / 2 - L.h / 2))
		word.Size, word.Position = UDim2.new(1, 0, 0, L.word), UDim2.new(0.5, 0, 0, L.wordY)
		for i, l in letters do
			l.TextSize = L.word
			if string.sub(NAME, i, i) == " " then
				l.Text = ""
				l.AutomaticSize = Enum.AutomaticSize.None
				l.Size = UDim2.new(0, math.floor(L.word * 0.25), 1, 0)
			end
		end
		track.Size, track.Position = UDim2.fromOffset(L.bar, 3), UDim2.new(0.5, 0, 0, L.barY)
		number.Size, number.Position, number.TextSize = UDim2.fromOffset(120, L.num + 4), UDim2.new(0.5, 0, 0, L.numY), L.num
	end
	layout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	local want, shown = 0, 0
	-- everything is a function of the time, so a dropped frame never leaves a piece behind. gone: 0 to 1 as it leaves
	local function pose(t: number, gone: number)
		local yaw = M.yaw(t)
		local mid = M.WIDTH / 2
		local whole = CFrame.Angles(0, yaw, 0)
		for _, b in blades do
			local p = b.p
			local turn, seen = M.blade(p.row, t, gone)
			local cf = whole * CFrame.Angles(0, turn, 0) * CFrame.new((p.x - mid) * SIZE, 0, 0)
			b.part.CFrame = CFrame.new(0, p.y * SIZE, 0) * cf
			b.part.Transparency = 1 - seen
			if b.mirror then
				b.mirror.CFrame = CFrame.new(0, -p.y * SIZE - 0.12, 0) * cf
				b.mirror.Transparency = 1 - seen * 0.17 * (1 - (p.row - 1) / 5)
			end
		end
		-- the camera drifts in while you wait and goes through the letter at the end
		local dist = 27 - 1.6 * math.clamp(t / 8, 0, 1) - 9 * gone * gone
		cam.CFrame = CFrame.lookAt(Vector3.new(0, SIZE * 0.5 + 3.4, dist), Vector3.new(0, SIZE * 0.42, 0))
		local s = M.sweep(t)
		local lx = -0.5 + 1.6 * math.clamp((t - M.SWEEP.at) / M.SWEEP.len, 0, 1) * (if s > 0 then 1 else 0)
		view.LightDirection = Vector3.new(lx, -0.9, -0.8 - 0.5 * s)
		view.LightColor = Color3.fromRGB(255, 250, 242):Lerp(Color3.new(1, 1, 1), s)
		local g = out(t, 0.1, 1.8) * (1 - gone) * (0.92 + 0.08 * math.sin(t * 1.3))
		for _, d in discs do
			d.BackgroundTransparency = 1 - 0.0052 * g
		end
		for i, l in letters do
			local k = out(t, M.WORD.at + (i - 1) * M.WORD.step, M.WORD.len)
			l.TextTransparency = 1 - k * (1 - gone)
		end
		wordList.Padding = UDim.new(0, L.track * (1 + 0.8 * (1 - out(t, M.WORD.at, 1.3)) + 1.2 * gone)) -- the name draws together, and opens as it goes
		local b = out(t, M.SUB.at, M.SUB.len) * (1 - gone)
		track.BackgroundTransparency, fill.BackgroundTransparency, number.TextTransparency = 1 - b, 1 - b, 1 - b
		fill.Size = UDim2.fromScale(shown, 1)
		number.Text = tostring(math.floor(shown * 100 + 0.5))
	end

	local t0 = os.clock()
	local leaveAt: number? = nil
	local function step(dt: number)
		shown += (want - shown) * (1 - math.exp(-7 * dt))
		if want >= 1 and shown > 0.985 then
			shown = 1
		end
		pose(if reduced then 2.6 else os.clock() - t0, if leaveAt then math.clamp((os.clock() - leaveAt) / M.OUT, 0, 1) else 0)
	end
	step(0)
	gui.Parent = parent
	local conn = RunService.RenderStepped:Connect(step)

	local finishing = false
	return {
		gui = gui,
		pose = function(t: number, gone: number) -- tools only: hold one moment
			conn:Disconnect()
			pose(t, gone)
		end,
		set = function(p: number)
			want = math.max(want, math.clamp(p, 0, 1))
		end,
		replay = function()
			t0 = os.clock()
		end,
		finish = function(fade: number, onFade: (() -> ())?)
			if finishing then
				return
			end
			finishing = true
			want = 1
			shown = math.max(shown, 0.9)
			task.wait(0.35) -- the bar is seen to fill
			leaveAt = os.clock()
			task.wait(if reduced then 0.05 else M.OUT)
			if onFade then
				onFade()
			end
			local f0 = os.clock()
			while os.clock() - f0 < fade do
				local x = (os.clock() - f0) / fade
				back.BackgroundTransparency = x * x * (3 - 2 * x)
				RunService.RenderStepped:Wait()
			end
			conn:Disconnect()
			gui:Destroy()
		end,
	}
end

return StudioLoader
