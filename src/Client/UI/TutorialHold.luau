--!strict
-- Pass 11 QA1 (docs/ftue11.md): nothing takes the centre or top-centre of the screen until the wordless tutorial is
-- over. Present items wait in FirstSessionModel and Toasts are paused (owner "tutorial"); every other producer
-- (Retention's level-up banner, Banners, goal reward floats, onboarding callouts) asks here:
--
--   TutorialHold.active()          true while the tutorial runs
--   TutorialHold.run(id, fn)       runs fn now after the tutorial, else holds it (one per id) and releases it,
--                                  one at a time, once the tutorial ends
--
-- tests/qa11_hold.spec.luau lists every producer and checks it routes through here, Present or Toasts.

local ClientState = require(script.Parent.ClientState)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Model = require(script.Parent.TutorialHoldModel)

local TutorialHold = {}

local st = Model.new()
local draining = false
local watching = false

function TutorialHold.active(): boolean
	if not ClientState.isReady() then
		return false -- before the first state the tutorial is unknown; FirstSession pauses toasts itself
	end
	return not FeatureGateClient.tutorialDone()
end

local function drain()
	if draining then
		return
	end
	draining = true
	task.spawn(function()
		while not TutorialHold.active() do
			local e = Model.pop(st)
			if not e then
				break
			end
			local ok, err = pcall(e.fn)
			if not ok then
				warn("TutorialHold: " .. e.id .. ": " .. tostring(err))
			end
			task.wait(Model.GAP)
		end
		draining = false
	end)
end

local function watch()
	if watching then
		return
	end
	watching = true
	FeatureGateClient.onChanged(function()
		if Model.count(st) > 0 and not TutorialHold.active() then
			drain()
		end
	end)
end

function TutorialHold.run(id: string, fn: () -> ())
	if Model.push(st, TutorialHold.active(), id, fn) == "now" then
		fn()
		return
	end
	watch()
end

function TutorialHold.count(): number
	return Model.count(st)
end

return TutorialHold
