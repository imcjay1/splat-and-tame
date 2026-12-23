--!strict
-- The hand-off between the join cover (Intro.client) and the rest of the client (Roblox runtime).
--   player attribute "SplatIntroState": nil (no intro) -> "active" -> "revealing" -> "done"
--   IntroSignal.ready: BindableEvent signal, fires once when the reveal starts (the world is about to show)
--   IntroSignal.waitDone(timeout): yields until the reveal starts, never longer than `timeout`; returns at once if the
--     intro never started (script missing or disabled), so a caller can never be held up forever.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")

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

-- Roblox pre-roll ads (Dec 2026): a short advert can play in front of the game while it loads. Player.Presence is Loading
-- until the advert is over, then Connected (create.roblox.com/docs/reference/engine/enums/PlayerPresence). True once the
-- player can really see the game; an engine without the property never holds anyone.
-- To try it in Studio: put a NumberValue named PrerollSeconds in ReplicatedFirst (Edit mode; attributes of a service do not
-- reach the client) and that many seconds after the join count as an advert; or tick "Show Preroll Ad" in Studio's Player Emulator for Roblox's own.
local bornAt = os.clock()
local stand = if RunService:IsStudio() then ReplicatedFirst:FindFirstChild("PrerollSeconds") else nil
local pretend = if stand and stand:IsA("NumberValue") then stand.Value else 0
function IntroSignal.present(): boolean
	if os.clock() - bornAt < pretend then
		return false
	end
	local ok, here = pcall(function(): boolean
		return (player :: any).Presence == (Enum :: any).PlayerPresence.Connected
	end)
	return not ok or here
end

-- Intro.client only.
function IntroSignal.set(state: string)
	player:SetAttribute(IntroSignal.ATTR, state)
	if state == "revealing" then
		readyEvent:Fire()
	end
end

-- Waits up to `timeout` seconds of the player being here. If the intro has not announced itself within 3 s it is assumed absent.
function IntroSignal.waitDone(timeout: number?): boolean
	local limit = timeout or 30
	local t0 = os.clock()
	while not IntroSignal.isReleased() do
		if not IntroSignal.present() then
			t0 = os.clock() -- behind an advert: that is not waiting
		end
		local waited = os.clock() - t0
		if waited >= limit or (IntroSignal.state() == nil and waited >= 3) then
			return false
		end
		task.wait(0.1)
	end
	return true
end

return IntroSignal
