--!strict
-- Movement on the server (14 Dec): who is sprinting (the SetSprint remote) and a lenient speed sanity check that only
-- logs. WalkSpeed (next to this) stays the one writer of Humanoid.WalkSpeed; it reads isSprinting and re-applies on
-- every change through onChanged. Roblox runtime; the maths is MovementLogic.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local Skyways = require(Shared:WaitForChild("Logic"):WaitForChild("Skyways"))

local DataBridge = require(script.Parent.DataBridge)
local MovementLogic = require(script.Parent.MovementLogic)

local Movement = {}

local started = false
local sprinting: { [Player]: boolean } = {}
local listeners: { (Player) -> () } = {}

type Track = {
	sanity: MovementLogic.Sanity,
	char: Model?,
	pos: Vector3?,
	at: number,
	tainted: boolean, -- left the ground (jump, bounce pad, fall) or was moved by the server since the last sample
	conns: { RBXScriptConnection },
}
local tracks: { [Player]: Track } = {}

-- Humanoid states that move the character in ways walking does not (and make a sample meaningless).
local AIR_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.Flying] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

function Movement.isSprinting(player: Player): boolean
	return sprinting[player] == true
end

-- WalkSpeed subscribes so a sprint change shows at once, not at its next poll.
function Movement.onChanged(fn: (Player) -> ())
	table.insert(listeners, fn)
end

local function changed(player: Player)
	for _, fn in listeners do
		local ok, err = pcall(fn, player)
		if not ok then
			warn("World: movement listener failed: " .. tostring(err))
		end
	end
end

local function forgetTrack(player: Player)
	local tr = tracks[player]
	if tr then
		for _, c in tr.conns do
			c:Disconnect()
		end
		tracks[player] = nil
	end
end

-- Glider sets GlideStart for the length of a glide and clears it at the landing (Glider.Attributes).
local function gliding(player: Player): boolean
	return player:GetAttribute("GlideStart") ~= nil
end

local function sample(player: Player, now: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or not root or not root:IsA("BasePart") or DataBridge.get(player) == nil then
		return
	end
	local tr = tracks[player]
	if not tr or tr.char ~= char then
		forgetTrack(player)
		tr = { sanity = if tr then tr.sanity else MovementLogic.newSanity(), char = char, pos = nil, at = now, tainted = true, conns = {} }
		tracks[player] = tr
		local t = tr :: Track
		table.insert(t.conns, hum.StateChanged:Connect(function(_, new)
			if AIR_STATES[new] then
				t.tainted = true
			end
		end))
	end
	local pos = root.Position
	local skip = tr.tainted or tr.pos == nil or root.Anchored or hum.Health <= 0 or hum.Sit
		or hum.FloorMaterial == Enum.Material.Air or gliding(player)
		or Skyways.onRoad(pos.X, pos.Y, pos.Z) ~= nil -- the moving lanes carry a player at 80 studs a second
	local prev = tr.pos or pos
	local buffs = DataBridge.getPetBuffs(player)
	local allowed = MovementLogic.resolve(Config.Movement, buffs.Speed, Config.Pets.caps.Speed, true)
	local verdict, speed = MovementLogic.sanityStep(tr.sanity, {
		dx = pos.X - prev.X, dy = pos.Y - prev.Y, dz = pos.Z - prev.Z, dt = now - tr.at, allowed = allowed, skip = skip,
	}, now, Config.Movement)
	if verdict == "Log" then
		-- log only: no kick, no rubber-band (a fast sample is usually lag or a push)
		warn(string.format("World: speed check: %s (%d) moved %.1f studs/s, allowed %.1f (WalkSpeed %.1f)",
			player.Name, player.UserId, speed, allowed, hum.WalkSpeed))
	end
	tr.pos = pos
	tr.at = now
	tr.tainted = false
end

function Movement.start()
	if started then
		return
	end
	started = true
	Net.onEvent("SetSprint", function(player: Player, on: boolean)
		if (sprinting[player] == true) == on then
			return
		end
		sprinting[player] = if on then true else nil
		changed(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		sprinting[player] = nil
		forgetTrack(player)
	end)
	task.spawn(function()
		local every = Config.Movement.sanity.intervalSeconds
		while true do
			task.wait(every)
			local now = os.clock()
			for _, p in Players:GetPlayers() do
				local ok, err = pcall(sample, p, now)
				if not ok then
					warn("World: speed check failed: " .. tostring(err))
				end
			end
		end
	end)
end

return Movement
