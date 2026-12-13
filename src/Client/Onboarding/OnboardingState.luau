--!strict
-- The onboarding step as the client sees it, for other screens (Roblox runtime, no UI of its own):
--   OnboardingState.get()        -> { step, id, done, hint? }  (hint: the coach line now showing, if any)
--   OnboardingState.onChanged(fn) -> disconnect
--   OnboardingState.isActive()   -> true while the flow runs (retention4's goal chip shows the hint as its rule 1)
--   OnboardingState.skip()       -> Settings' "Skip tutorial": ends the flow on the server (SkipOnboarding)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any

local OnboardingState = {}

export type State = { step: number, id: string, done: boolean, hint: string? }

local state: State = { step = 0, id = "", done = false, hint = nil }
local listeners: { (State) -> () } = {}
local skipHook: (() -> ())? = nil

function OnboardingState.get(): State
	return table.clone(state)
end

function OnboardingState.isActive(): boolean
	return state.step > 0 and not state.done
end

function OnboardingState.onChanged(fn: (State) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Director only.
function OnboardingState.set(next: State)
	if next.step == state.step and next.id == state.id and next.done == state.done and next.hint == state.hint then
		return
	end
	state = table.clone(next)
	for _, fn in table.clone(listeners) do
		task.spawn(fn, table.clone(state))
	end
end

-- Director only: clears the visuals at once when the player skips.
function OnboardingState.setSkipHook(fn: () -> ())
	skipHook = fn
end

function OnboardingState.skip()
	if state.done then
		return
	end
	Net.send("SkipOnboarding")
	if skipHook then
		skipHook()
	end
end

return OnboardingState
