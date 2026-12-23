--!strict
-- The join screen (Rojo: StarterPlayer.StarterPlayerScripts.Client.Intro.Intro). One screen, the Kaizen Games loader
-- (Cameron, 22 Dec: "no need to play both"): it stands from the first client frame until the player's data, character
-- and plot and the art round them are in (FadeModel.ready, NearArt), 8 s at most, then fades straight into the game.
-- While it is up the game behind it is silent and still (Hush), and it stays up behind a Roblox pre-roll advert until
-- Player.Presence says the player is here (IntroSignal.present, docs/live23.md).
-- No title card and no play prompt. The screen itself is StudioLoader, the same in every Kaizen game; this file is
-- Splat and Tame's part: what to wait for.
-- IntroSignal hands over to everything that waits (onboarding, music, the HUD entrance, Welcome back, the arrival
-- drop's camera): active -> revealing (the fade starts) -> done.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local FadeModel = require(script.Parent:WaitForChild("FadeModel"))
local SplashModel = require(script.Parent:WaitForChild("SplashModel"))
local StudioLoader = require(script.Parent:WaitForChild("StudioLoader"))
local IntroSignal = require(script.Parent:WaitForChild("IntroSignal"))
local NearArt = require(script.Parent:WaitForChild("NearArt"))
local Hush = require(script.Parent:WaitForChild("Hush"))

local player = Players.LocalPlayer
IntroSignal.set("active")
Hush.start()

local function reducedMotion(): boolean
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and v == true
end

local t0 = os.clock()
local reduced = reducedMotion()
local loader = StudioLoader.new(player:WaitForChild("PlayerGui"), reduced)
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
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

-- `since`: when the player could first see this screen. A pre-roll advert plays in front of it, so when that ends the
-- animation starts again for them, and none of the advert counts towards the longest wait.
local since = t0
local wasAway = false
local away, tick = 0, t0
while true do
	local here = IntroSignal.present()
	local now = os.clock()
	if not here then
		away += now - tick
	end
	tick = now
	if not here then
		wasAway = os.clock() - t0 > 1
		since = os.clock()
	elseif wasAway then
		wasAway = false
		loader.replay()
	end
	local char = player.Character
	local signals: FadeModel.Signals = {
		dataReady = dataReady,
		character = char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil,
		plot = player:GetAttribute("PlotIndex") ~= nil,
		art = artReady,
		elapsed = os.clock() - t0,
		present = here,
		away = away,
	}
	loader.set(FadeModel.progress(signals, if artTotal > 0 then artDone / artTotal else 0))
	if SplashModel.canLift(FadeModel.ready(signals), os.clock() - since, reduced) then
		break
	end
	task.wait(0.05)
end

loader.finish(FadeModel.fadeSeconds(reduced), function()
	Hush.lift(0.8)
	IntroSignal.set("revealing")
end)
IntroSignal.set("done")
