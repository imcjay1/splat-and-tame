--!strict
-- The onboarding step machine (docs/pass4_design.md section 7). Pure: Config.Onboarding.steps, a progress snapshot
-- and the session's seen events in, the step to save and the step to show out. No requires, no Roblox globals, so
-- Lune loads it by path (tests/onboard_machine.spec.luau).
--
-- Rules:
--   * saved = PlayerData.onboarding.step: the first step that is neither skipped nor completed. It only moves forward.
--   * A step is skipped when its `skipIf` holds on the live progress (returning players, and anyone who simply did
--     the thing early). Skips are re-checked on every event, so the flow never asks for something already done.
--   * A step is completed by its `done` event while it is the active step, or at once if that server event was
--     already seen this session (a Puff Bun painted while the Welcome card was up still counts).
--   * A step that introduces a feature waits until the feature is unlocked (SkillsIntro waits for level 3). While it
--     waits the next steps run; it comes back the moment the feature opens.
--   * Past `expireStage` the flow is over whatever is left: veterans never see it.

local Machine = {}

export type Step = { id: string, guide: string, popup: boolean, hint: boolean, done: string, skipIf: string?, targetMinute: number }
export type Progress = {
	tames: number,
	stage: number, -- PlayerData.highestStage (Stage.order)
	level: number,
	nodes: number, -- ranks bought in the stat tree
	equipped: number,
	upgrades: { [string]: number },
}
export type Resolved = {
	saved: number, -- what to persist in onboarding.step
	active: number?, -- the step to show (nil while only a waiting step is left)
	waiting: number?, -- the first step held back by a locked feature
	done: boolean, -- the flow is over (persist done = true)
}

-- Steps that open a feature's screen wait for that feature (Config.Unlocks ids). Kept here, not in Config, because
-- it is a rule of the flow, and pinned against Config.Onboarding by the tests.
Machine.waitFeature = {
	QuestsIntro = "Quests",
	SkillsIntro = "StatTree",
	PetsIntro = "Pets",
	PetUpgradeIntro = "PetUpgrade",
} :: { [string]: string }

-- Past this Stage.order the flow is finished for good (the last step is about Meadow_04 and Meadow_05).
Machine.expireStage = 6

-- Completion events the client may send (OnboardingEvent); everything else comes from server events.
Machine.clientEvents = { PopupClosed = true, PanelOpened = true } :: { [string]: boolean }

-- "tames>=1", "stage>=3", "nodes>=1", "equipped>=1", "level>=3", "upgrade:FireRate>=2". Unknown text never holds.
function Machine.conditionHolds(cond: string?, p: Progress): boolean
	if cond == nil or cond == "" then
		return false
	end
	local key, num = string.match(cond, "^([%w_:]+)%s*>=%s*(%d+)$")
	if not key or not num then
		return false
	end
	local need = tonumber(num) :: number
	local up = string.match(key, "^upgrade:(%w+)$")
	if up then
		return (p.upgrades[up] or 0) >= need
	end
	local have: number? = if key == "tames" then p.tames
		elseif key == "stage" then p.stage
		elseif key == "level" then p.level
		elseif key == "nodes" then p.nodes
		elseif key == "equipped" then p.equipped
		else nil
	return have ~= nil and have >= need
end

-- The key an event is remembered under in `seen`: "CreaturePainted", "StageEntered:Meadow_01", "PanelOpened:Quests".
function Machine.eventKey(name: string, arg: string?): string
	return if arg and arg ~= "" then name .. ":" .. arg else name
end

-- Does `done` (a step's done text) complete on this progress plus these seen events? Client events (PopupClosed,
-- PanelOpened:X) are never taken from `seen`: they only count when sent for the active step (see Machine.apply).
function Machine.doneHolds(done: string, p: Progress, seen: { [string]: boolean }): boolean
	local tames = string.match(done, "^Tames:(%d+)$")
	if tames then
		return p.tames >= (tonumber(tames) :: number)
	end
	local head = string.match(done, "^(%w+)")
	if head and Machine.clientEvents[head] then
		return false
	end
	return seen[done] == true
end

function Machine.skipped(step: Step, p: Progress): boolean
	return Machine.conditionHolds(step.skipIf, p)
end

local function finishedAt(steps: { Step }, i: number, p: Progress, seen: { [string]: boolean }, completed: { [string]: boolean }): boolean
	local s = steps[i]
	return completed[s.id] == true or Machine.skipped(s, p) or Machine.doneHolds(s.done, p, seen)
end

-- Where the flow stands. `completed` is the set of step ids finished this session (client events and server
-- events); `unlocked(featureId)` is UnlockService.isUnlocked (or Design4.featureUnlocked on the profile).
function Machine.resolve(steps: { Step }, savedStep: number, savedDone: boolean, p: Progress, seen: { [string]: boolean }, completed: { [string]: boolean }, unlocked: (string) -> boolean): Resolved
	local n = #steps
	if savedDone or p.stage >= Machine.expireStage then
		return { saved = n + 1, active = nil, waiting = nil, done = true }
	end
	local saved = math.clamp(math.floor(savedStep), 1, n + 1)
	while saved <= n and finishedAt(steps, saved, p, seen, completed) do
		saved += 1
	end
	if saved > n then
		return { saved = n + 1, active = nil, waiting = nil, done = true }
	end
	local active: number? = nil
	local waiting: number? = nil
	for i = saved, n do
		if not finishedAt(steps, i, p, seen, completed) then
			local feature = Machine.waitFeature[steps[i].id]
			if feature and not unlocked(feature) then
				if waiting == nil then
					waiting = i
				end
			else
				active = i
				break
			end
		end
	end
	if active == nil and waiting == nil then
		return { saved = n + 1, active = nil, waiting = nil, done = true }
	end
	return { saved = saved, active = active, waiting = waiting, done = false }
end

-- An event arrived. Server events are remembered in `seen` (so a step reached later completes at once); a client
-- event counts only when it is exactly the active step's `done`. Returns true when the event completed the active
-- step (for the celebration), and mutates `seen` and `completed`.
function Machine.apply(steps: { Step }, active: number?, eventKey: string, fromClient: boolean, seen: { [string]: boolean }, completed: { [string]: boolean }): boolean
	local head = string.match(eventKey, "^(%w+)") or eventKey
	if fromClient then
		if not Machine.clientEvents[head] then
			return false
		end
	elseif Machine.clientEvents[head] then
		return false -- a server path can never fake a client completion
	else
		seen[eventKey] = true
	end
	if active == nil then
		return false
	end
	local s = steps[active]
	if s and s.done == eventKey then
		completed[s.id] = true
		return true
	end
	return false
end

-- Counts the stat tree ranks in PlayerData.tree.ranks.
function Machine.countNodes(ranks: { [string]: number }?): number
	local n = 0
	for _, r in ranks or {} do
		if type(r) == "number" and r > 0 then
			n += r
		end
	end
	return n
end

return Machine
