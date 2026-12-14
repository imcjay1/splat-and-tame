--!strict
-- The hand-off between the join cover (Intro.client) and the rest of the client (Roblox runtime).
--   player attribute "SplatIntroState": nil (no intro) -> "active" -> "revealing" -> "done"
--   IntroSignal.ready: BindableEvent signal, fires once when the reveal starts (the world is about to show)
--   IntroSignal.waitDone(timeout): yields until the reveal starts, never longer than `timeout`; returns at once if the
--     intro never started (script missing or disabled), so a caller can never be held up forever.

local Players = game:GetService("Players")

local IntroSignal = {}

IntroSignal.ATTR = "SplatIntroState"

local player = Players.LocalPlayer
local readyEvent = Instance.new("BindableEvent")
IntroSignal.ready = readyEvent.Event

function IntroSignal.state(): string?
	local v = player:GetAttribute(IntroSignal.ATTR)
	return if type(v) == "string" then v else nil
end

function IntroSignal.isReleased(): boolean
	local s = IntroSignal.state()
	return s == "revealing" or s == "done"
end

-- Intro.client only.
function IntroSignal.set(state: string)
	player:SetAttribute(IntroSignal.ATTR, state)
	if state == "revealing" then
		readyEvent:Fire()
	end
end

-- Waits up to `timeout` seconds. If the intro has not announced itself within 3 s it is assumed absent.
function IntroSignal.waitDone(timeout: number?): boolean
	local limit = timeout or 30
	local t0 = os.clock()
	while not IntroSignal.isReleased() do
		local waited = os.clock() - t0
		if waited >= limit or (IntroSignal.state() == nil and waited >= 3) then
			return false
		end
		task.wait(0.1)
	end
	return true
end

return IntroSignal
