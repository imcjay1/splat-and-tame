--!strict
-- Studio-only developer tools. Creates NOTHING outside Studio (start() returns at once on a live server).
--   Chat (TextChatService): /grant N, /reset, /unlock <IslandId or StageId> (opens every stage up to it)
--   ServerStorage.DevHooks.Call (BindableFunction): (userId, action, arg) -> plain table
--     actions: "grant" (arg = coins), "reset", "unlock" (arg = IslandId or StageId), "flock" (arg = seconds until a Golden Flock), "forceRare" (arg = Mythic/Secret
--     CreatureId; the next tame rolls it, nil clears), "state"
-- The hook exists because command-bar code gets its own copy of every module, so it cannot require
-- DataService and see the live profiles.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TextChatService = game:GetService("TextChatService")

local DataService = require(script.Parent.DataService)

local DevCommands = {}

local function run(player: Player, action: string, arg: any): { [string]: any }
	if action == "grant" then
		local n = tonumber(arg)
		if not n or n <= 0 or n > 1e12 then
			return { ok = false, error = "grant needs a number from 1 to 1e12" }
		end
		DataService.devGrant(player, n)
	elseif action == "reset" then
		DataService.devReset(player)
	elseif action == "unlock" then
		if type(arg) ~= "string" or not DataService.devUnlock(player, arg) then
			return { ok = false, error = "unknown island or stage " .. tostring(arg) }
		end
	elseif action == "forceRare" then
		-- required lazily: CreatureService requires DataService, so a top-level require would be circular
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		CreatureService.setForcedRare(player.UserId, if type(arg) == "string" and arg ~= "" then arg else nil)
	elseif action == "flock" then
		local CreatureService = require(script.Parent.Parent.Creatures.CreatureService) :: any
		CreatureService.devFlockIn(tonumber(arg) or 15)
	elseif action ~= "state" then
		return { ok = false, error = "unknown action " .. tostring(action) }
	end
	local state = DataService.devState(player)
	if not state then
		return { ok = false, error = "profile not loaded" }
	end
	state.ok = true
	return state
end
DevCommands.run = run

local function addCommand(name: string, handler: (Player, string) -> ())
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "Dev_" .. name
	cmd.PrimaryAlias = "/" .. name
	cmd.Parent = TextChatService
	cmd.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then
			local arg = string.match(text, "^/%S+%s+(%S+)")
			handler(player, arg or "")
		end
	end)
end

function DevCommands.start()
	if not RunService:IsStudio() then
		return
	end

	addCommand("grant", function(player, arg)
		run(player, "grant", arg)
	end)
	addCommand("reset", function(player)
		run(player, "reset", nil)
	end)
	addCommand("unlock", function(player, arg)
		run(player, "unlock", arg)
	end)
	addCommand("rare", function(player, arg)
		run(player, "forceRare", arg)
	end)

	local folder = Instance.new("Folder")
	folder.Name = "DevHooks"
	local call = Instance.new("BindableFunction")
	call.Name = "Call"
	call.OnInvoke = function(userId: number, action: string, arg: any)
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			return { ok = false, error = "no such player" }
		end
		local ok, res = pcall(run, player, action, arg)
		if not ok then
			return { ok = false, error = tostring(res) }
		end
		return res
	end
	call.Parent = folder
	folder.Parent = ServerStorage
end

return DevCommands
