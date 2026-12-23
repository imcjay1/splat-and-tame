--!strict
-- Quiet and still while the loading screen is up (Cameron, 23 Dec: "loads of sounds and stuff going on in the background
-- whilst loading"), and while a Roblox pre-roll advert plays in front of it. The game's own sounds are SoundService's
-- (Client/Audio asks IntroSignal itself); this covers every other Sound in the world, footsteps and animal clips
-- included, and holds the character still. Hush.lift(fade) gives it all back. Roblox runtime; Intro.client only.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RbxSound = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Hush = {}

local HOLD = "LoaderHold"
local group: SoundGroup? = nil
local conns: { RBXScriptConnection } = {}

local function take(d: Instance)
	if group and d:IsA("Sound") and d.SoundGroup == nil then
		d.SoundGroup = group
	end
end

function Hush.start()
	if group then
		return
	end
	local g = Instance.new("SoundGroup")
	g.Name = "Loading"
	g.Volume = 0
	g.Parent = RbxSound
	group = g
	for _, root in { Workspace :: Instance, RbxSound, Players.LocalPlayer } do
		for _, d in root:GetDescendants() do
			take(d)
		end
		table.insert(conns, root.DescendantAdded:Connect(take))
	end
	-- no walking off, jumping or firing behind the screen
	ContextActionService:BindActionAtPriority(HOLD, function()
		return Enum.ContextActionResult.Sink
	end, false, 10000, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward, Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump, Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2)
end

function Hush.lift(fade: number)
	ContextActionService:UnbindAction(HOLD)
	for _, c in conns do
		c:Disconnect()
	end
	table.clear(conns)
	if group then
		-- the group stays, at full, with the sounds it took in: taking them out again would cut them off
		TweenService:Create(group, TweenInfo.new(fade), { Volume = 1 }):Play()
	end
end

return Hush
