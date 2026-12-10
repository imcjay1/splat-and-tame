--!strict
-- Safety rules for the "fire button is held" state. Pure: no requires, no Roblox globals.
-- The blaster fires while a button is held. If the window loses focus, a GUI swallows the release, or
-- the character dies with a finger down, InputEnded never reaches us and the blaster would keep firing
-- (the tester logged about 2 shots a second for 86 s and an aim-assist tame nobody asked for).

local HeldGuard = {}

HeldGuard.TOUCH_IDLE_SECONDS = 5 -- no input event of any kind for this long while a touch is "held"

-- Why the held state is cleared, for the tests and for logs.
HeldGuard.Reasons = {
	FocusLost = "FocusLost",
	TextBox = "TextBox",
	Gui = "Gui",
	Died = "Died",
	Reset = "Reset",
	Idle = "Idle",
	Released = "Released",
}

-- Touch safety stop: held, but nothing has arrived for a while.
function HeldGuard.touchIdleExpired(touchHeld: boolean, lastEventAt: number, now: number, idleSeconds: number?): boolean
	if not touchHeld then
		return false
	end
	return now - lastEventAt >= (idleSeconds or HeldGuard.TOUCH_IDLE_SECONDS)
end

-- An InputObject whose state is End or Cancel is finished even if its InputEnded was missed.
function HeldGuard.stateFinished(stateName: string): boolean
	return stateName == "End" or stateName == "Cancel"
end

-- A press that a GUI took (gameProcessed) is not a shot at the world, and it also ends any hold, since
-- the matching release may go to the GUI instead of to us.
function HeldGuard.pressClearsHold(processed: boolean): boolean
	return processed
end

-- The mouse button state the engine reports beats our own flag.
function HeldGuard.mouseStillHeld(flag: boolean, engineSaysPressed: boolean): boolean
	return flag and engineSaysPressed
end

return HeldGuard
