--!strict
-- Who may buy random items (docs/robux12.md E4). Asks PolicyService once per player per session and tells the save.
-- No answer after three tries counts as restricted: a player who may not see random items must never see them by accident.

local PolicyService = game:GetService("PolicyService")
local RunService = game:GetService("RunService")

local Policy = {}

local TRIES = 3
local forced: { [number]: boolean } = {} -- DevHooks "policy" (Studio only): userId -> restricted

local function ask(player: Player): boolean
	for attempt = 1, TRIES do
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and type(info) == "table" and type((info :: any).ArePaidRandomItemsRestricted) == "boolean" then
			return (info :: any).ArePaidRandomItemsRestricted
		end
		if attempt < TRIES then
			task.wait(attempt * 2)
		end
		if player.Parent == nil then
			return true
		end
	end
	warn("Commerce: no policy answer for " .. player.Name .. "; random items stay restricted this session")
	return true
end

-- Yields. Reads the policy and hands it to the loaded save.
function Policy.load(player: Player, ds: any)
	local restricted = ask(player)
	if ds.waitForData(player) == nil or player.Parent == nil then
		return
	end
	if forced[player.UserId] ~= nil then
		restricted = forced[player.UserId]
	end
	ds.act(player, function(s: any)
		ds.engine.setStorePolicy(s, restricted)
	end)
end

-- Studio only: "restricted" or "open" at once, and for a later rejoin in the same test server.
function Policy.force(player: Player, ds: any, restricted: boolean): boolean
	if not RunService:IsStudio() then
		return false
	end
	forced[player.UserId] = restricted
	ds.act(player, function(s: any)
		ds.engine.setStorePolicy(s, restricted)
	end)
	return true
end

return Policy
