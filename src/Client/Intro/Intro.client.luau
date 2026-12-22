--!strict
-- The join cover (Rojo: StarterPlayer.StarterPlayerScripts.Client.Intro.Intro). Owner, 15 Dec: "Remove the old loading
-- screen". No studio intro, no title card, no play prompt: Roblox's own loading screen is removed, a plain sky
-- cover hides the half-loaded world, and once the player's data, character and plot are there (FadeModel.ready, never
-- more than 8 s) it fades straight into the game. IntroSignal still hands over to everything that waited on the
-- title (onboarding, music, the HUD entrance, Welcome back): active -> revealing (the fade starts) -> done.
-- 17 Dec: the Kaizen Games studio splash is back, short (SplashModel): it plays over the cover while loading, fades
-- (about 2.3 s at most, tap to skip after 0.5 s, static 1.5 s with reduced motion), and only then can the cover lift.
-- 22 Dec (Cameron, iPhone 13): the cover is a real loading screen again: the game's name and a bar, up until the art
-- round the player is in (NearArt) as well as the data, and gone by 8 s whatever is missing.
-- IntroSignal stays "active" throughout, so the HUD, onboarding and the arrival drop (FirstSession, which holds its
-- camera lease until "revealing") all wait behind the splash and the cover.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local ContentProvider = game:GetService("ContentProvider")
local UserInputService = game:GetService("UserInputService")
local FadeModel = require(script.Parent:WaitForChild("FadeModel"))
local SplashModel = require(script.Parent:WaitForChild("SplashModel"))
local IntroSignal = require(script.Parent:WaitForChild("IntroSignal"))
local NearArt = require(script.Parent:WaitForChild("NearArt"))

local player = Players.LocalPlayer
IntroSignal.set("active")

local gui = Instance.new("ScreenGui")
gui.Name = "SplatJoinCover"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 3000 -- over everything, the fire button (2000) too
local cover = Instance.new("Frame")
cover.Name = "Cover"
cover.BorderSizePixel = 0
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Color3.new(1, 1, 1)
cover.Active = true
local grad = Instance.new("UIGradient")
-- the game's sky: blue at the top into the pale horizon (Theme7 blue top and paper)
grad.Color = ColorSequence.new(Color3.fromRGB(0x62, 0xC0, 0xFF), Color3.fromRGB(0xFF, 0xF8, 0xEA))
grad.Rotation = 90
grad.Parent = cover
cover.Parent = gui
-- the name and the bar, sized from the screen's width so they fit a phone either way up
local INK = Color3.fromRGB(0x1B, 0x1B, 0x40)
local box = Instance.new("Frame")
box.Name = "Loading"
box.BackgroundTransparency = 1
box.AnchorPoint = Vector2.new(0.5, 0.5)
box.Position = UDim2.fromScale(0.5, 0.5)
box.Size = UDim2.fromScale(0.78, 0.4)
box.Parent = cover
local boxMax = Instance.new("UISizeConstraint")
boxMax.MaxSize = Vector2.new(560, 260)
boxMax.Parent = box
local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Size = UDim2.fromScale(1, 0.6)
title.Font = Enum.Font.LuckiestGuy
title.Text = "SPLAT & TAME"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextScaled = true
title.Parent = box
local titleLine = Instance.new("UIStroke")
titleLine.Color = INK
titleLine.Thickness = 5
titleLine.Parent = title
local track = Instance.new("Frame")
track.Name = "Track"
track.AnchorPoint = Vector2.new(0.5, 0)
track.Position = UDim2.fromScale(0.5, 0.72)
track.Size = UDim2.new(0.8, 0, 0, 22)
track.BackgroundColor3 = INK
track.BorderSizePixel = 0
track.Parent = box
local trackRound = Instance.new("UICorner")
trackRound.CornerRadius = UDim.new(1, 0)
trackRound.Parent = track
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Position = UDim2.fromOffset(4, 4)
fill.Size = UDim2.new(0, 14, 1, -8)
fill.BackgroundColor3 = Color3.fromRGB(0x4C, 0xD9, 0x4F)
fill.BorderSizePixel = 0
fill.Parent = track
local fillRound = trackRound:Clone()
fillRound.Parent = fill
gui.Parent = player:WaitForChild("PlayerGui")

local function reducedMotion(): boolean
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and v == true
end

local t0 = os.clock()
local reduced = reducedMotion()
local loadedAt: number? = nil
local skippedAt: number? = nil

-- The splash: white, the finished logo, above the sky cover. It never blocks loading (the loop below runs beside it).
local splashGui = Instance.new("ScreenGui")
splashGui.Name = "SplatStudioSplash"
splashGui.IgnoreGuiInset = true
splashGui.ResetOnSpawn = false
splashGui.DisplayOrder = 3001
splashGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local splashBg = Instance.new("Frame")
splashBg.Name = "White"
splashBg.BorderSizePixel = 0
splashBg.Size = UDim2.fromScale(1, 1)
splashBg.BackgroundColor3 = Color3.new(1, 1, 1)
splashBg.Active = true
splashBg.Parent = splashGui
local logo = Instance.new("Frame")
logo.Name = "Logo"
logo.BackgroundTransparency = 1
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.Parent = splashBg
local logoScale = Instance.new("UIScale")
logoScale.Scale = if reduced then 1 else 0.88
logoScale.Parent = logo
local pieceLabels: { ImageLabel } = {}
for i, p in SplashModel.pieces do
	local img = Instance.new("ImageLabel")
	img.Name = "Piece" .. i
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Image = p.id
	img.ZIndex = p.z
	img.ImageTransparency = if reduced then 0 else 1
	img.Parent = logo
	table.insert(pieceLabels, img)
end
local function layoutSplash()
	local cam = workspace.CurrentCamera
	local vp = splashGui.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then
		vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	end
	local L = SplashModel.layout(vp.X, vp.Y)
	logo.Size = UDim2.fromOffset(L.w, L.h)
	logo.Position = UDim2.fromOffset(L.x + L.w / 2, L.y + L.h / 2)
	for i, p in SplashModel.pieces do
		local r = SplashModel.pieceRect(p, L.scale)
		pieceLabels[i].Position = UDim2.fromOffset(r.x, r.y)
		pieceLabels[i].Size = UDim2.fromOffset(r.w, r.h)
	end
end
layoutSplash()
splashGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutSplash)
splashGui.Parent = player:WaitForChild("PlayerGui")
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync(pieceLabels)
	end)
end)
if not reduced then
	local pop = TweenInfo.new(SplashModel.POP, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(logoScale, pop, { Scale = 1 }):Play()
	for _, img in pieceLabels do
		TweenService:Create(img, TweenInfo.new(0.2), { ImageTransparency = 0 }):Play()
	end
end
-- tap, click, a key or a gamepad button skips, from 0.5 s in
local skipConn = UserInputService.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.Gamepad1)
		and SplashModel.canSkip(os.clock() - t0) and not skippedAt then
		skippedAt = os.clock() - t0
	end
end)

local dataReady = false
task.spawn(function()
	local ok = pcall(function()
		local ClientState = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientState")) :: any
		ClientState.waitForReady()
	end)
	dataReady = ok
end)

-- the art: the HUD's pictures at once, the world round the player as soon as they stand in it
local artTotal, artDone, artReady = 0, 0, false
local function preload(list: { any })
	artTotal += #list
	pcall(function()
		ContentProvider:PreloadAsync(list, function()
			artDone += 1
		end)
	end)
end
task.spawn(function()
	local iconsIn = false
	task.spawn(function()
		preload(NearArt.icons())
		iconsIn = true
	end)
	while not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) or player:GetAttribute("PlotIndex") == nil do
		task.wait(0.05)
	end
	task.wait(0.3) -- the parts round the pad stream in just after the character
	preload(NearArt.world())
	while not iconsIn do
		task.wait(0.05)
	end
	artReady = true
end)

-- splash first, then the cover: the reveal waits for both
local splashGone = false
task.spawn(function()
	while true do
		local now = os.clock() - t0
		if now >= SplashModel.fadeStart(loadedAt, skippedAt, reduced) then
			break
		end
		task.wait(0.05)
	end
	local secs = SplashModel.fadeSeconds(reduced)
	TweenService:Create(splashBg, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	for _, img in pieceLabels do
		TweenService:Create(img, TweenInfo.new(secs), { ImageTransparency = 1 }):Play()
	end
	splashBg.Active = false
	task.wait(secs)
	skipConn:Disconnect()
	splashGui:Destroy()
	splashGone = true
end)

local shownShare = 0
while true do
	local char = player.Character
	local signals: FadeModel.Signals = {
		dataReady = dataReady,
		character = char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil,
		plot = player:GetAttribute("PlotIndex") ~= nil,
		art = artReady,
		elapsed = os.clock() - t0,
	}
	-- never backwards (the list grows when the world's part of it is known)
	shownShare = math.max(shownShare, FadeModel.progress(signals, if artTotal > 0 then artDone / artTotal else 0))
	fill.Size = UDim2.new(shownShare, -8 * shownShare + 14 * (1 - shownShare), 1, -8)
	if FadeModel.ready(signals) then
		loadedAt = loadedAt or signals.elapsed
		if splashGone then
			break
		end
	end
	task.wait(0.05)
end

IntroSignal.set("revealing")
local secs = FadeModel.fadeSeconds(reducedMotion())
box:Destroy()
TweenService:Create(cover, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
task.delay(secs + 0.05, function()
	gui:Destroy()
	IntroSignal.set("done")
end)
