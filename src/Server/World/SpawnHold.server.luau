--!strict
-- spawn11: owns character spawning (Logic/SpawnHold has the rules). A script of its own, not part of WorldService: the
-- next line must run before the first player's character is made, and spawning must keep working if another role's
-- start-up is slow or fails. DataService.setRespawn gives each player their pad (RespawnLocation); this waits for it.
local Players = game:GetService("Players")
Players.CharacterAutoLoads = false

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ok, SpawnHold = pcall(function(): any
	return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("SpawnHold")) :: any
end)
if not ok then
	Players.CharacterAutoLoads = true -- never leave the server unable to make characters
	error("SpawnHold: " .. tostring(SpawnHold))
end

local TICK = 0.1
local MAX_MOVES = 10
local LIFT = Vector3.new(0, 4, 0)

type Entry = { downSince: number, spawned: boolean, loadAt: number?, placed: boolean, moves: number }
local entries: { [Player]: Entry } = {}

local function step(player: Player, e: Entry)
	local now = os.clock()
	local char = player.Character
	local root = char and char.Parent ~= nil and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local has = root ~= nil and root ~= false
	local dead = hum ~= nil and hum.Health <= 0
	if has and not dead then
		e.spawned = true
		e.downSince = now
		e.loadAt = nil
	end
	local pad = player.RespawnLocation
	local distance: number? = nil
	if pad and root and root:IsA("BasePart") then
		local d = root.Position - pad.Position
		distance = Vector3.new(d.X, 0, d.Z).Magnitude
	end
	local act = SpawnHold.decide({
		padReady = pad ~= nil, hasCharacter = has, dead = dead, spawnedBefore = e.spawned, waited = now - e.downSince,
		loadingFor = if e.loadAt then now - e.loadAt else nil, placed = e.placed, padDistance = distance,
	}, Players.RespawnTime)
	if act == "load" then
		e.loadAt = now
		task.spawn(function()
			local done, err = pcall(function()
				local async, loader = pcall(function(): any
					return (player :: any).LoadCharacterAsync
				end)
				if async and loader then
					loader(player)
				else
					(player :: any):LoadCharacter() -- an engine without the Async name
				end
			end)
			if not done and player.Parent then
				warn("SpawnHold: could not make a character for " .. player.Name .. ": " .. tostring(err))
				task.wait(1)
				e.loadAt = nil -- ask again
			end
		end)
	elseif act == "move" then
		-- looked at again next tick (a character still being set up can be put back), but never a tug of war
		e.moves += 1
		e.placed = e.moves >= MAX_MOVES
		if char and pad then
			char:PivotTo(pad.CFrame + LIFT)
		end
	elseif act == "placed" then
		e.placed = true
	end
end

local function add(player: Player)
	if entries[player] then
		return
	end
	local e: Entry = { downSince = os.clock(), spawned = false, loadAt = nil, placed = false, moves = 0 }
	entries[player] = e
	-- the pad is usually set a moment after the join: do not wait for the next tick
	player:GetPropertyChangedSignal("RespawnLocation"):Connect(function()
		if entries[player] == e then
			step(player, e)
		end
	end)
	step(player, e)
end

Players.PlayerAdded:Connect(add)
Players.PlayerRemoving:Connect(function(player: Player)
	entries[player] = nil
end)
for _, p in Players:GetPlayers() do
	add(p)
end

while true do
	task.wait(TICK)
	for player, e in entries do
		local good, err = pcall(step, player, e)
		if not good then
			warn("SpawnHold: " .. tostring(err))
		end
	end
end
