--!strict
-- Walk speed from Config.Movement, the summed Speed pet buff and sprint (14 Dec). Pets hands buffs to DataService
-- (setPetBuffs); World reads them back with getPetBuffs and writes Humanoid.WalkSpeed, so there is one writer. Polled
-- four times a second (the island bridges are a run: BridgeLogic), on every respawn, and at once when the player starts
-- or stops sprinting (Movement.onChanged). Roblox runtime; the maths is MovementLogic.resolve.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local DataBridge = require(script.Parent.DataBridge)
local WalkSpeedLogic = require(script.Parent.WalkSpeedLogic)
local MovementLogic = require(script.Parent.MovementLogic)
local Movement = require(script.Parent.Movement)
local BridgeLogic = require(script.Parent.BridgeLogic)

local WalkSpeed = {}

local started = false
local POLL = 0.25 -- a bridge's run starts within a few steps (it was 1 s before ring12)
local bridges = BridgeLogic.list(Config.Islands)

local function apply(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or DataBridge.get(player) == nil then
		return
	end
	local buffs = DataBridge.getPetBuffs(player)
	local at = hum.RootPart and hum.RootPart.Position
	local onBridge = at ~= nil and BridgeLogic.on(bridges, at.X, at.Y, at.Z)
	local target = MovementLogic.resolve(Config.Movement, buffs.Speed, Config.Pets.caps.Speed, Movement.isSprinting(player), onBridge)
	if WalkSpeedLogic.needsUpdate(hum.WalkSpeed, target) then
		hum.WalkSpeed = target
	end
end

function WalkSpeed.start()
	if started then
		return
	end
	started = true
	Movement.onChanged(function(player: Player)
		apply(player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(apply, player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	task.spawn(function()
		while true do
			task.wait(POLL)
			for _, p in Players:GetPlayers() do
				local ok, err = pcall(apply, p)
				if not ok then
					warn("World: walk speed failed: " .. tostring(err))
				end
			end
		end
	end)
end

return WalkSpeed
