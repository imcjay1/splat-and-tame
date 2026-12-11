--!strict
-- Walk speed from the summed Speed pet buff. Pets hands buffs to DataService (setPetBuffs); World
-- reads them back with getPetBuffs and writes Humanoid.WalkSpeed, so there is one writer. Polled
-- once a second (buffs change on equip and level-up, rarely) and on every respawn. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local DataBridge = require(script.Parent.DataBridge)
local WalkSpeedLogic = require(script.Parent.WalkSpeedLogic)

local WalkSpeed = {}

local started = false
local POLL = 1

local function apply(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or DataBridge.get(player) == nil then
		return
	end
	local buffs = DataBridge.getPetBuffs(player)
	local target = WalkSpeedLogic.speed(WalkSpeedLogic.BASE, buffs.Speed, Config.Pets.caps.Speed)
	if WalkSpeedLogic.needsUpdate(hum.WalkSpeed, target) then
		hum.WalkSpeed = target
	end
end

function WalkSpeed.start()
	if started then
		return
	end
	started = true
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
