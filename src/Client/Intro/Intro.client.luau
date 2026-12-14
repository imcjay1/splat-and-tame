--!strict
-- The join cover (Rojo: StarterPlayer.StarterPlayerScripts.Client.Intro.Intro). Owner, 15 Dec: "Remove the old loading
-- screen". No studio intro, no title card, no "Click to play": Roblox's own loading screen is removed, a plain sky
-- cover hides the half-loaded world, and once the player's data, character and plot are there (FadeModel.ready, never
-- more than 10 s) it fades straight into the game. IntroSignal still hands over to everything that waited on the
-- title (onboarding, music, the HUD entrance, Welcome back): active -> revealing (the fade starts) -> done.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local FadeModel = require(script.Parent:WaitForChild("FadeModel"))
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

local dataReady = false
task.spawn(function()
	local ok = pcall(function()
		local ClientState = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientState")) :: any
		ClientState.waitForReady()
	end)
	dataReady = ok
end)

local function reducedMotion(): boolean
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and v == true
end

local t0 = os.clock()
while true do
	local char = player.Character
	local signals: FadeModel.Signals = {
		dataReady = dataReady,
		character = char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil,
		plot = player:GetAttribute("PlotIndex") ~= nil,
		elapsed = os.clock() - t0,
	}
	if FadeModel.ready(signals) then
		break
	end
	task.wait(0.1)
end

IntroSignal.set("revealing")
local secs = FadeModel.fadeSeconds(reducedMotion())
TweenService:Create(cover, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
task.delay(secs + 0.05, function()
	gui:Destroy()
	IntroSignal.set("done")
end)
