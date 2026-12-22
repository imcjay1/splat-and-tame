--!strict
-- Pass 11 W2 (docs/ftue11.md): the client side of Logic/FeatureGate. A feature the player has not unlocked is ABSENT:
-- its HUD button, rail entry, panel tab, world prompt or stand is hidden (Visible = false), never greyed or padlocked.
-- Roblox runtime; the rules are FeatureGate's (pure, tests/featuregate11.spec.luau).
--
--   FeatureGateClient.bind(guiObject, featureId)   hides it until unlocked; returns an unbind function
--   FeatureGateClient.isUnlocked(featureId)        FeatureGate.isUnlocked on the live client state
--   FeatureGateClient.tutorialDone()               the wordless tutorial is over
--   FeatureGateClient.wordless()                   the first-session phase: icons and numbers only (to stage 3)
--   FeatureGateClient.onChanged(fn)                fires (deferred) when any feature's state may have changed
--
-- Unlock state is derived from ClientState (highestStage, level, stats.tames, onboarding), the same numbers the server
-- uses, so nothing has to be pushed. It re-checks on those patches and once a second as a backstop (no per-frame work).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientState = require(script.Parent.ClientState)

local FeatureGate = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("FeatureGate")) :: any

local FeatureGateClient = {}

FeatureGateClient.FeatureGate = FeatureGate

type Bound = { obj: GuiObject, id: string }
local bound: { Bound } = {}
local listeners: { () -> () } = {}
local last: { [string]: boolean } = {}
local started = false
local pendingFire = false

function FeatureGateClient.isUnlocked(featureId: string): boolean
	return FeatureGate.isUnlocked(ClientState.get(), featureId)
end

function FeatureGateClient.tutorialDone(): boolean
	return FeatureGate.tutorialDone(ClientState.get())
end

-- Pass 11 QA3: the first-session wordless phase (FeatureGate.earlyPhase): on-screen text is icons and numbers.
function FeatureGateClient.wordless(): boolean
	return FeatureGate.earlyPhase(ClientState.get())
end

-- first10: the first six stages, while the HUD's buttons are still arriving (the last ones at stage 6).
function FeatureGateClient.firstStages(): boolean
	local s = ClientState.get()
	return s ~= nil and (s.highestStage or 1) <= 6
end

function FeatureGateClient.hudVisible(slotId: string): boolean
	return FeatureGate.hudVisible(ClientState.get(), slotId)
end

function FeatureGateClient.promptVisible(gateId: string?): boolean
	return FeatureGate.promptVisible(ClientState.get(), gateId)
end

function FeatureGateClient.panelAllowed(name: string): boolean
	return FeatureGate.panelAllowed(ClientState.get(), name)
end

local function apply(b: Bound)
	if b.obj.Parent == nil then
		return
	end
	local want = FeatureGateClient.isUnlocked(b.id)
	if b.obj.Visible ~= want then
		b.obj.Visible = want
	end
end

local function recheck()
	local s = ClientState.get()
	if s == nil then
		return
	end
	local changed = false
	for _, f in FeatureGate.list() do
		local v = FeatureGate.isUnlocked(s, f.id)
		if last[f.id] ~= v then
			last[f.id] = v
			changed = true
		end
	end
	local td = FeatureGate.tutorialDone(s)
	if last.__tutorial ~= td then
		last.__tutorial = td
		changed = true
	end
	for i = #bound, 1, -1 do
		local b = bound[i]
		if b.obj.Parent == nil then
			table.remove(bound, i)
		else
			apply(b)
		end
	end
	if changed and not pendingFire then
		pendingFire = true
		task.defer(function()
			pendingFire = false
			for _, fn in listeners do
				task.spawn(fn)
			end
		end)
	end
end

local function start()
	if started then
		return
	end
	started = true
	for _, path in { "highestStage", "level", "stats", "onboarding" } do
		ClientState.onChanged(path, function()
			recheck()
		end)
	end
	task.spawn(function()
		ClientState.waitForReady()
		while true do
			recheck()
			task.wait(1)
		end
	end)
end

-- Hides `obj` until `featureId` is unlocked. A feature id FeatureGate does not know stays hidden (a typo never shows
-- something early). "always" is never hidden.
function FeatureGateClient.bind(obj: GuiObject, featureId: string): () -> ()
	start()
	local b: Bound = { obj = obj, id = featureId }
	table.insert(bound, b)
	apply(b)
	return function()
		local at = table.find(bound, b)
		if at then
			table.remove(bound, at)
		end
	end
end

function FeatureGateClient.onChanged(fn: () -> ()): () -> ()
	start()
	table.insert(listeners, fn)
	return function()
		local at = table.find(listeners, fn)
		if at then
			table.remove(listeners, at)
		end
	end
end

-- Every feature open now (the reveal queue reads it after the tutorial).
function FeatureGateClient.openNow(): { [string]: boolean }
	start()
	local out = {}
	local s = ClientState.get()
	for _, f in FeatureGate.list() do
		if FeatureGate.isUnlocked(s, f.id) then
			out[f.id] = true
		end
	end
	return out
end

return FeatureGateClient
