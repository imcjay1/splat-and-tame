--!strict
-- The first-session pop-up budget at runtime (docs/retention9.md R1; rules in FirstSessionModel). Installed into Present:
-- in a player's first session, cards wait for the first tame, only the onboarding flow's four cards show in the first
-- ten minutes (never two within 20 s in the first three), and every other interrupting card plays its toast form
-- (item.downgrade) or, with none, waits until the ten minutes are up. Roblox runtime.

local Players = game:GetService("Players")

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local FirstSessionArrival = require(script.Parent.FirstSessionArrival)
local FirstSessionModel = require(script.Parent.FirstSessionModel)
local FirstSessionPlan = require(script.Parent.FirstSessionPlan)
local Present = require(script.Parent.Present)
local Toasts = require(script.Parent.Toasts)

local FirstSession = {}

local st: FirstSessionModel.State? = nil
local tutorialWatch: (boolean) -> ()
local releaseHeld: () -> ()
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
	-- pass 11 summary11: a summary item is one tile on the one panel, not a card of its own, so after the tutorial it is
	-- never downgraded or spaced out (the tutorial still holds it: decide waits for tutorialDone first)
	local class: FirstSessionModel.Class = if item.summary ~= nil then "exempt" else FirstSessionModel.classify(item.id)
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

-- pass 11 summary11: the tutorial is over: everything held goes out at once (not on each item's 2 s poll), so the
-- unlock summary gets it inside one merge window and shows it as ONE panel.
function releaseHeld()
	local ids: { string } = {}
	for id in waiting do
		table.insert(ids, id)
	end
	table.sort(ids, function(a: string, b: string): boolean
		return waiting[a].gen < waiting[b].gen -- first held, first out
	end)
	for _, id in ids do
		local w = waiting[id]
		if w then
			local v = decide(w.item)
			if v == "show" then
				waiting[id] = nil
				Present.enqueueHeld(w.item)
			elseif v == "downgrade" then
				waiting[id] = nil
				downgrade(w.item)
			end
		end
	end
end

-- How many cards the window has shown (tests and the dev overlay).
function FirstSession.count(): number
	return if st then FirstSessionModel.count(st) else 0
end

local function report(name: string, value: number, field: string)
	pcall(function()
		Deps.Net.send("ClientEvent", name, string.format("%.1f|%s", value, field))
	end)
end

-- Pass 10 (docs/first_session10.md): the arrival moment as the join cover lifts, for a player who never tamed.
local function arrival(joinedAt: number)
	local cfg = Deps.Config.FirstSession
	if not cfg then
		return
	end
	local intro = script.Parent.Parent:FindFirstChild("Intro")
	local sig = intro and intro:FindFirstChild("IntroSignal")
	if sig then
		(require(sig :: ModuleScript) :: any).waitDone(30)
	end
	local s = ClientState.get()
	if not s or not s.stats or (s.stats.tames or 0) > 0 then
		return
	end
	local c = Players.LocalPlayer:GetAttribute("PaintColour")
	local colour = if type(c) == "number" then Color3.fromHex(string.format("%06X", c)) else Color3.fromRGB(0xFF, 0x4F, 0x6D)
	local mode = FirstSessionArrival.play(cfg.arrival, s.settings, colour)
	if mode then
		report("ArrivalShown", os.clock() - joinedAt, mode)
	end
end

-- Pass 10: the tomorrow toasts at their minutes of the first session, and the starter nest toasts when the server
-- nests a free pod. Toasts only (ToastQueue), never a card.
local function tomorrow(joinedAt: number)
	local cfg = Deps.Config.FirstSession
	local Ret = Deps.Config.Retention
	if not cfg or not Ret or not Ret.nest then
		return
	end
	local tiers = Ret.nest.tiers
	local eggNames: { [string]: string } = {}
	for _, e in Deps.Config.Eggs.Eggs do
		eggNames[e.id] = e.displayName
	end
	local words = (Copy :: any).firstSession.giftWords
	for _, m in cfg.tomorrow.minutes do
		task.delay(math.max(0, m * 60 - (os.clock() - joinedAt)), function()
			local key, params = FirstSessionPlan.tomorrow(ClientState.get(), tiers, Deps.Config.Economy.dailyGift, eggNames, os.time(), words)
			Toasts.show(key, params)
			report("TomorrowPreview", m, if key == "TomorrowNest" then "Nest" else "Gift")
		end)
	end
	local s0 = ClientState.get()
	local last = if s0 and s0.milestones then table.clone(s0.milestones) else {}
	ClientState.onChanged("milestones", function(now: any)
		local key, params = FirstSessionPlan.nestNews(last, now, ClientState.get(), tiers, os.time())
		last = if type(now) == "table" then table.clone(now) else {}
		if key then
			-- the nest patch may land a beat after the milestone: read the timer once it is there
			task.delay(0.5, function()
				local k2, p2 = FirstSessionPlan.nestNews({}, { [if key == "StarterNestOvernight" then FirstSessionPlan.OVERNIGHT else FirstSessionPlan.STARTER] = true }, ClientState.get(), tiers, os.time())
				Toasts.show(k2 or key, p2 or params)
			end)
		end
	end)
end

-- Studio only: Players.LocalPlayer.DevHooks.Call (a client BindableFunction, the client twin of the server's
-- ServerStorage.DevHooks.Call), action "present" -> Present.devState() (current item, drawn, holds, queued, whether
-- the HUD is hidden for it and for how long). The tester logs it from a client-context script.
local function devHooks()
	if not game:GetService("RunService"):IsStudio() then
		return
	end
	local player = Players.LocalPlayer
	if player:FindFirstChild("DevHooks") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "DevHooks"
	local call = Instance.new("BindableFunction")
	call.Name = "Call"
	call.OnInvoke = function(action: string)
		if action == "present" then
			return (Present :: any).devState()
		end
		return { ok = false, error = "unknown action " .. tostring(action) }
	end
	call.Parent = folder
	folder.Parent = player
end

-- Pass 11 (docs/ftue11.md): the wordless tutorial. While it runs, toasts are paused (they queue, nothing is lost) and
-- the budget above holds every centre item. When FeatureGate says it is over, both are released: the queue plays its
-- items one at a time, then the reveal cards of everything that opened meanwhile. Features only the client knows
-- (Shop, Goals, Achievements, luck odds: not in Config.Unlocks, so no FeatureUnlocked event) get their reveal card
-- here when they open during the session.
local SERVER_FEATURES: { [string]: boolean } = {}
for _, f in Deps.Config.Unlocks do
	SERVER_FEATURES[f.id] = true
end

-- pass 11 QA2: every feature that opens gets its reveal from here, the server's (Config.Unlocks) ones too: the
-- Skills button appeared at level 3 with no card. Announce keeps it to one card when the server's FeatureUnlocked
-- event also arrives; a server feature revealed here sends UnlockSeen when its card closes, as Retention's path does.
local function revealClientFeatures(before: { [string]: boolean }, now: { [string]: boolean })
	local FG = FeatureGateClient.FeatureGate
	for _, id in FG.newlyOpen(before, now) do
		local okU, UC = pcall(function(): any
			local ob = script.Parent.Parent:FindFirstChild("Onboarding")
			return ob and require(ob:WaitForChild("UnlockCards", 5) :: any)
		end)
		if okU and UC then
			local onClose = if SERVER_FEATURES[id] then function()
				pcall(function()
					Deps.Net.send("UnlockSeen", id)
				end)
			end else nil
			if not UC.show(id, onClose) and FG.reveal(id) and not UC.announced(id) then
				warn("FirstSession: feature '" .. id .. "' opened with no reveal card")
			end
		end
	end
end

function tutorialWatch(doneAtStart: boolean)
	if not doneAtStart then
		Toasts.setPaused(true, "tutorial")
	end
	local open = FeatureGateClient.openNow()
	FeatureGateClient.onChanged(function()
		local s = st
		if s and not s.tutorialDone and FeatureGateClient.tutorialDone() then
			FirstSessionModel.endTutorial(s, os.clock())
			Toasts.setPaused(false, "tutorial")
			releaseHeld()
			report("TutorialDone", os.clock() - s.start, "gate")
		end
		local now = FeatureGateClient.openNow()
		revealClientFeatures(open, now)
		open = now
	end)
end

function FirstSession.start()
	local joinedAt = os.clock()
	devHooks()
	task.spawn(function()
		ClientState.waitForReady()
		local s = ClientState.get()
		-- stats.sessions never reaches the client (PlayerData.toClientState), so it always read 1 and every session
		-- got the quiet budget: a first session is now one that starts inside the budget window of play
		local first = FirstSessionPlan.isFirst(s, FirstSessionModel.config.windowSeconds)
		local tutorialDone = FeatureGateClient.tutorialDone()
		st = FirstSessionModel.new(first, os.clock(), tutorialDone)
		Present.setBudget(hook)
		tutorialWatch(tutorialDone)
		Present.onCancel(function(id: string): boolean
			if waiting[id] then
				waiting[id] = nil
				return true
			end
			return false
		end)
		if first then
			task.spawn(arrival, joinedAt)
			task.spawn(tomorrow, joinedAt)
		end
	end)
end

return FirstSession
