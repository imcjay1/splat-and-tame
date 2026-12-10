--!strict
-- Loading screen and title intro entry (Rojo: StarterPlayer.StarterPlayerScripts.Client.Intro.Intro).
-- ReplicatedFirst is not mapped, so this runs as an ordinary client script, as early as the client allows.
-- The default Roblox loading screen is removed first; the intro then owns the screen until the player taps in.

local ReplicatedFirst = game:GetService("ReplicatedFirst")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

require(script.Parent:WaitForChild("IntroRun")).start()
