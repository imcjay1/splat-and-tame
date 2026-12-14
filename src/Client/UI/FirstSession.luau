--!strict
-- The first-session pop-up budget at runtime (docs/retention9.md R1; rules in FirstSessionModel). Installed into Present:
-- in a player's first session, cards wait for the first tame, only the onboarding flow's four cards show in the first
-- ten minutes (never two within 20 s in the first three), and every other interrupting card plays its toast form
-- (item.downgrade) or, with none, waits until the ten minutes are up. Roblox runtime.

local ClientState = require(script.Parent.ClientState)
local FirstSessionModel = require(script.Parent.FirstSessionModel)
local Present = require(script.Parent.Present)

local FirstSession = {}

local st: FirstSessionModel.State? = nil
local waiting: { [string]: { item: Present.Item, gen: number } } = {}
local gen = 0

local function tamesNow(): number
	local s = ClientState.get()
	return if s and s.stats then s.stats.tames or 0 else 0
end

-- The item's verdict now; "show" records it as one of the window's cards.
local function decide(item: Present.Item): (string, number)
	local s = st
	if not s then
		return "show", 0
	end
	s.tamed = s.tamed or tamesNow() >= 1
	local class = FirstSessionModel.classify(item.id)
	local hasDown = item.downgrade ~= nil
	local verdict, wait = FirstSessionModel.decide(s, class, os.clock(), hasDown)
	if verdict == "show" and class ~= "exempt" and s.firstSession and os.clock() - s.start < FirstSessionModel.config.windowSeconds then
		FirstSessionModel.shown(s, os.clock())
	end
	return verdict, wait
end

local function downgrade(item: Present.Item)
	local fn = item.downgrade
	if fn then
		task.spawn(fn)
	end
end

-- Present's budget hook: true = held here (shown later, or as its toast).
local function hook(item: Present.Item, push: (Present.Item) -> ()): boolean
	local verdict, wait = decide(item)
	if verdict == "show" then
		return false
	elseif verdict == "downgrade" then
		downgrade(item)
		return true
	end
	-- wait: the same id again replaces the one waiting (as Present does)
	gen += 1
	local mine = gen
	waiting[item.id] = { item = item, gen = mine }
	task.spawn(function()
		local left = wait
		while true do
			task.wait(math.clamp(left, 0.5, 2))
			local w = waiting[item.id]
			if not w or w.gen ~= mine then
				return
			end
			local v, again = decide(item)
			if v == "show" then
				waiting[item.id] = nil
				push(item)
				return
			elseif v == "downgrade" then
				waiting[item.id] = nil
				downgrade(item)
				return
			end
			left = again
		end
	end)
	return true
end

-- How many cards the window has shown (tests and the dev overlay).
function FirstSession.count(): number
	return if st then FirstSessionModel.count(st) else 0
end

function FirstSession.start()
	task.spawn(function()
		ClientState.waitForReady()
		local s = ClientState.get()
		local sessions = if s and s.stats then s.stats.sessions or 1 else 1
		st = FirstSessionModel.new(sessions <= 1, os.clock())
		Present.setBudget(hook)
		Present.onCancel(function(id: string): boolean
			if waiting[id] then
				waiting[id] = nil
				return true
			end
			return false
		end)
	end)
end

return FirstSession
