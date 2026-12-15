--!strict
-- How long each player has been the only one in this server (pass 10). Event driven: it reads the clock only when a
-- player joins or leaves, so there is no loop. Used by AloneService (the busier-server offer) and by AnalyticsService
-- (secondsAlone and serverPlayers on the session-end twin event). Roblox runtime.

local Players = game:GetService("Players")

local AloneState = {}

local started = false
local sole: Player? = nil
local soleSince = 0
local totals: { [number]: number } = {} -- userId -> closed alone intervals this session

local function close(now: number)
	if sole ~= nil then
		totals[sole.UserId] = (totals[sole.UserId] or 0) + math.max(0, now - soleSince)
	end
	sole = nil
end

-- `leaving`: the player who is going (PlayerRemoving fires while they are still in Players:GetPlayers()).
local function refresh(leaving: Player?)
	local now = os.clock()
	local here: { Player } = {}
	for _, p in Players:GetPlayers() do
		if p ~= leaving then
			table.insert(here, p)
		end
	end
	if #here == 1 then
		if sole ~= here[1] then
			close(now)
			sole, soleSince = here[1], now
		end
	else
		close(now)
	end
end

function AloneState.forget(player: Player)
	totals[player.UserId] = nil
end

function AloneState.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function()
		refresh(nil)
	end)
	Players.PlayerRemoving:Connect(function(p: Player)
		refresh(p)
		task.delay(5, AloneState.forget, p) -- after the session-end event has read it
	end)
	refresh(nil)
end

-- Players in the server now (a leaving player already left out is the caller's business: this counts everyone present).
function AloneState.count(): number
	return #Players:GetPlayers()
end

-- Seconds `player` has been the only one here right now (0 when not alone).
function AloneState.aloneFor(player: Player): number
	if sole == player then
		return os.clock() - soleSince
	end
	return 0
end

-- Seconds alone over the whole session so far, including the current spell.
function AloneState.secondsAlone(player: Player): number
	return (totals[player.UserId] or 0) + AloneState.aloneFor(player)
end

return AloneState
