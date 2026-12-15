--!strict
-- Pass 10: whether social prompts (the play-with-friends tip, team and invite nudges, assist-share copy) may show.
-- They need a second player, so they hide while the player is the only one in the server and come back when someone
-- joins. Event driven (PlayerAdded and PlayerRemoving): no per-frame work. Roblox runtime; the rule is Logic/Alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Alone")) :: any

local AloneHints = {}

local listeners: { (boolean) -> () } = {}
local lastVisible = Logic.socialHints(#Players:GetPlayers())

local function recount(leaving: Player?)
	local n = #Players:GetPlayers() - (if leaving then 1 else 0)
	local v = Logic.socialHints(n)
	if v ~= lastVisible then
		lastVisible = v
		for _, fn in listeners do
			task.spawn(fn, v)
		end
	end
end

Players.PlayerAdded:Connect(function()
	recount(nil)
end)
Players.PlayerRemoving:Connect(function(p: Player)
	recount(p)
end)

-- True when another player is here, so social copy may show.
function AloneHints.visible(): boolean
	return lastVisible
end

function AloneHints.count(): number
	return #Players:GetPlayers()
end

-- fn(visible) on every change. Returns the disconnect.
function AloneHints.onChange(fn: (boolean) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Yields until social copy may show.
function AloneHints.waitVisible()
	while not lastVisible do
		local th = coroutine.running()
		local off: (() -> ())? = nil
		off = AloneHints.onChange(function()
			if off then
				off()
			end
			task.spawn(th)
		end)
		coroutine.yield()
	end
end

return AloneHints
