--!strict
-- The Kaizen Games loading screen (rules and sizes: SplashModel). Near black, one mark drawn line by line, the name,
-- and a hairline that fills with the real loading. Drawn with frames and a font that ships with Roblox, so it is whole
-- on the first frame, before a single picture has loaded. It knows nothing of the game it is in.
--   local loader = StudioLoader.new(playerGui, reducedMotion)
--   loader.set(0.4)          -- how far loading is, 0 to 1; it eases there and never goes back
--   loader.finish(0.4, fn)   -- the bar fills, the mark leaves, the backdrop fades over 0.4 s; fn runs as the fade starts

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local M = require(script.Parent:WaitForChild("SplashModel"))

local StudioLoader = {}

export type Loader = { gui: ScreenGui, set: (number) -> (), finish: (number, (() -> ())?) -> () }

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

function StudioLoader.new(parent: Instance, reduced: boolean): Loader
	local C = M.COLOURS
	local gui = make("ScreenGui", { Name = "StudioLoader", IgnoreGuiInset = true, ResetOnSpawn = false,
		DisplayOrder = 3000, -- over everything a game draws, its crosshair and buttons too
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	local back = make("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = true }, gui)
	make("UIGradient", { Color = ColorSequence.new(rgb(C.back), rgb(C.backLow)), Rotation = 90 }, back)
	local box = make("Frame", { Name = "Lockup", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.49) }, back)
	local push = make("UIScale", {}, box)
	local mark = make("Frame", { Name = "Mark", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0) }, box)
	local function bar(name: string, colour: number): Frame
		return make("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, BackgroundColor3 = rgb(colour) }, mark)
	end
	local stem, lower, upper = bar("Stem", C.mark), bar("Lower", C.mark), bar("Upper", C.accent)
	lower.ZIndex = 2

	local function row(name: string, word: string, font: Font, colour: number): (Frame, UIListLayout, { TextLabel })
		local f = make("Frame", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0) }, box)
		local list = make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, f)
		local letters = {}
		for i = 1, #word do
			table.insert(letters, make("TextLabel", { Name = "L" .. i, LayoutOrder = i, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 1, 0), FontFace = font, Text = string.sub(word, i, i), TextColor3 = rgb(colour), TextTransparency = 1 }, f))
		end
		return f, list, letters
	end
	local word, wordList, wordLetters = row("Word", "KAIZEN", BOLD, C.mark)
	local sub, subList, subLetters = row("Sub", "GAMES", MEDIUM, C.quiet)
	local track = make("Frame", { Name = "Track", AnchorPoint = Vector2.new(0.5, 0), BorderSizePixel = 0, BackgroundColor3 = rgb(C.line), BackgroundTransparency = 1 }, box)
	local fill = make("Frame", { Name = "Fill", BorderSizePixel = 0, BackgroundColor3 = rgb(C.mark), BackgroundTransparency = 1, Size = UDim2.fromScale(0, 1) }, track)

	local L = M.layout(1280, 720)
	local function layout()
		local v = gui.AbsoluteSize
		if v.X < 10 or v.Y < 10 then
			local cam = Workspace.CurrentCamera
			v = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		end
		L = M.layout(v.X, v.Y)
		box.Size = UDim2.fromOffset(math.floor(v.X), L.h)
		mark.Size = UDim2.fromOffset(L.mark * M.WIDTH, L.mark)
		mark.Position = UDim2.new(0.5, 0, 0, L.markY)
		word.Size, word.Position = UDim2.new(1, 0, 0, L.word), UDim2.new(0.5, 0, 0, L.wordY)
		sub.Size, sub.Position = UDim2.new(1, 0, 0, L.sub), UDim2.new(0.5, 0, 0, L.subY)
		for _, l in wordLetters do
			l.TextSize = L.word
		end
		for _, l in subLetters do
			l.TextSize = L.sub
		end
		subList.Padding = UDim.new(0, math.floor(L.sub * 0.75))
		track.Size, track.Position = UDim2.fromOffset(L.bar, 2), UDim2.new(0.5, 0, 0, L.barY)
	end
	layout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

	local function place(f: Frame, b: M.Bar)
		f.Position = UDim2.fromOffset(b.cx * L.mark, b.cy * L.mark)
		f.Size = UDim2.fromOffset(b.w * L.mark, b.h * L.mark)
		f.Rotation = b.rot
	end

	local t0 = os.clock()
	local want, shown = 0, 0
	local leaveAt: number? = nil
	-- everything is a function of the time, so a dropped frame never leaves a piece behind
	local function step(dt: number)
		local t = if reduced then 99 else os.clock() - t0
		local gone = if leaveAt then math.clamp((os.clock() - leaveAt) / M.OUT, 0, 1) else 0
		place(stem, M.stem(out(t, M.STEM.at, M.STEM.len)))
		place(lower, M.arm(out(t, M.LOWER.at, M.LOWER.len), false))
		place(upper, M.arm(out(t, M.UPPER.at, M.UPPER.len), true))
		stem.BackgroundTransparency, lower.BackgroundTransparency, upper.BackgroundTransparency = gone, gone, gone
		for i, l in wordLetters do
			l.TextTransparency = 1 - out(t, M.WORD.at + (i - 1) * M.WORD.step, M.WORD.len) * (1 - gone)
		end
		-- the name draws together as it appears
		wordList.Padding = UDim.new(0, L.track * (1 + 0.6 * (1 - out(t, M.WORD.at, 1.1))))
		local s = out(t, M.SUB.at, M.SUB.len) * (1 - gone)
		for _, l in subLetters do
			l.TextTransparency = 1 - s
		end
		track.BackgroundTransparency, fill.BackgroundTransparency = 1 - s, 1 - s
		shown += (want - shown) * (1 - math.exp(-7 * dt))
		fill.Size = UDim2.fromScale(shown, 1)
		push.Scale = if reduced then 1 else 1 + (M.PUSH - 1) * math.clamp((os.clock() - t0) / 8, 0, 1)
	end
	step(0)
	gui.Parent = parent
	local conn = RunService.RenderStepped:Connect(step)

	local finishing = false
	return {
		gui = gui,
		set = function(p: number)
			want = math.max(want, math.clamp(p, 0, 1))
		end,
		finish = function(fade: number, onFade: (() -> ())?)
			if finishing then
				return
			end
			finishing = true
			want = 1
			shown = math.max(shown, 0.9)
			task.wait(0.15) -- the bar is seen to fill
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
