--!strict
-- Studio-only chat commands for the tester: "/grant 50000" and "/reset". Does nothing on live
-- servers (RunService:IsStudio() is false there), so it can ship in the place file safely.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DataService = require(script.Parent.DataService)

local DevCommands = {}

local function handle(player: Player, message: string)
	local cmd, arg = string.match(message, "^/(%a+)%s*(%S*)")
	if cmd == "grant" then
		local n = tonumber(arg)
		if n and n > 0 and n <= 1e12 then
			DataService.devGrant(player, n)
		end
	elseif cmd == "reset" then
		DataService.devReset(player)
	end
end

function DevCommands.start()
	if not RunService:IsStudio() then
		return
	end
	local function hook(player: Player)
		player.Chatted:Connect(function(msg)
			handle(player, msg)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do
		hook(p)
	end
end

DevCommands.handle = handle

return DevCommands
