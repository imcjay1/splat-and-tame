--!strict
-- The join cover (Rojo: StarterPlayer.StarterPlayerScripts.Client.Intro.Intro). Owner, 15 Dec: "Remove the old loading
-- screen". No studio intro, no title card, no "Click to play": Roblox's own loading screen is removed, a plain sky
-- cover hides the half-loaded world, and once the player's data, character and plot are there (FadeModel.ready, never
-- more than 10 s) it fades straight into the game. IntroSignal still hands over to everything that waited on the
-- title (onboarding, music, the HUD entrance, Welcome back): active -> revealing (the fade starts) -> done.
-- 17 Dec: the Kaizen Games studio splash is back, short (SplashModel): it plays over the cover while loading, fades
-- (about 2.3 s at most, tap to skip after 0.5 s, static 1.5 s with reduced motion), and only then can the cover lift.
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

local player = Players.LocalPlayer
IntroSignal.set("active")

local gui = Instance.new("ScreenGui")
gui.Name = "SplatJoinCover"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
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
splashGui.DisplayOrder = 1001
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

while true do
	local char = player.Character
	local signals: FadeModel.Signals = {
		dataReady = dataReady,
		character = char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil,
		plot = player:GetAttribute("PlotIndex") ~= nil,
		elapsed = os.clock() - t0,
	}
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
TweenService:Create(cover, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
task.delay(secs + 0.05, function()
	gui:Destroy()
	IntroSignal.set("done")
end)
