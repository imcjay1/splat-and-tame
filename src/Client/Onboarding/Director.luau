--!strict
-- Draws the onboarding step the server says the player is on (Roblox runtime). The server owns the step
-- (OnboardingStep); this module only shows it:
--   card     a Paintbox Card through Present (tap anywhere or the button closes it; it closes by itself after a while)
--   coach    the one-line hint above the bottom controls, with a quiet-spell nudge
--   guide    the ground path and bouncing arrow (world targets) or the ring and pointer (HUD buttons)
--   moments  a celebration on every step done, the pen glance on PenIntro, the "Your pet helps!" callout, the copies
--            tip, and "You're ready!" at the end
-- It sends only PopupClosed (for a card whose step ends on it) and PanelOpened:<name> (for the three intro steps).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local ClientState = require(UI:WaitForChild("ClientState")) :: any
local FirstGate = require(UI:WaitForChild("FirstGate")) :: any
local Guide = require(UI:WaitForChild("Guide"))
local CueArbiter = require(UI:WaitForChild("CueArbiter"))
local Motion = require(UI:WaitForChild("Motion"))
local CameraLease = require(UI:WaitForChild("CameraLease")) :: any
local Theme = require(UI:WaitForChild("Theme"))

local Coach = require(script.Parent.Coach)
local Present = require(UI:WaitForChild("Present"))
-- PromptUi is required lazily: it requires Onboarding's Paint, which must load first
local function promptShowing(): boolean
	local mod = UI:FindFirstChild("PromptUi")
	if not mod then
		return false
	end
	local ok, PU = pcall(require, mod)
	return ok and type(PU) == "table" and type((PU :: any).isShowing) == "function" and (PU :: any).isShowing() == true
end
local Copy = require(script.Parent.OnboardingCopy)
local GuidePath = require(script.Parent.GuidePath)
local HudPointer = require(script.Parent.HudPointer)
local Layers = require(script.Parent.Layers)
local Model = require(script.Parent.OnboardingModel)
local OnboardingState = require(script.Parent.OnboardingState)
local Card = require(script.Parent.Card)
local UnlockCards = require(script.Parent.UnlockCards)
local PaintLayout = require(script.Parent.PaintLayout)
local Targets = require(script.Parent.Targets)

local Director = {}

local STEPS = Config.Onboarding.steps
local HINT_IDLE = Config.Onboarding.hintIdleSeconds
local player = Players.LocalPlayer

-- Buttons inside the open panel the pointer moves to (pets4-ui and stattree4 set attribute OnboardingKey on them).
local PANEL_KEYS = { PetsIntro = "EquipBest", PetUpgradeIntro = "PetUpgrade", SkillsIntro = "SkillStart" } :: { [string]: string }

type Cur = { step: number, id: string, done: boolean }
local cur: Cur = { step = 0, id = "", done = false }
local heard = false -- an OnboardingStep arrived (the remote wins over the snapshot)
local released = false -- the intro has handed over
local liveStep = false -- a real step was drawn this session (so "done" later is a finish, not a join)
local token = 0
local cardShown: { [string]: boolean } = {}
local cleanup: { () -> () } = {}
local hintNow: string? = nil
local lastProgress = os.clock()
local calloutShown = false
local tipShown = false
local lastTames: number? = nil
local panelsMod: any = nil
local cinematicsMod: any = nil

------------------------------------------------------------------------ helpers
local function stepById(id: string): any?
	for _, s in STEPS do
		if s.id == id then
			return s
		end
	end
	return nil
end

local function lazy(name: string): any
	local m = UI:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, res = pcall(require, m)
		if ok then
			return res
		end
	end
	return nil
end

local function panels(): any
	if panelsMod == nil then
		panelsMod = lazy("Panels") or false
	end
	return panelsMod or nil
end

local function cinematicPlaying(): boolean
	if cinematicsMod == nil then
		cinematicsMod = lazy("Cinematics") or false
	end
	local c = cinematicsMod
	if c and type(c.isPlaying) == "function" then
		local ok, res = pcall(c.isPlaying)
		return ok and res == true
	end
	return false
end

local function panelOpen(): boolean
	local P = panels()
	if P and type(P.isOpen) == "function" then
		local ok, res = pcall(P.isOpen)
		return ok and res == true
	end
	return false
end

-- Is the named panel open? Panels.current() when the orchestrator adds it; until then any open panel counts
-- (the step's own card or pointer is what opened it).
local function panelIs(name: string): boolean
	local P = panels()
	if P and type(P.current) == "function" then
		local ok, res = pcall(P.current)
		return ok and res == name
	end
	return panelOpen()
end

local function openPanel(name: string)
	local P = panels()
	if P and type(P.open) == "function" then
		pcall(P.open, name)
	end
end

local function inputMode(): "Touch" | "Mouse" | "Pad"
	local last = UserInputService:GetLastInputType()
	if string.find(last.Name, "Gamepad") then
		return "Pad"
	end
	if last == Enum.UserInputType.Touch or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then
		return "Touch"
	end
	return "Mouse"
end

local function state(): any
	local ok, s = pcall(ClientState.get)
	return if ok then s else nil
end

local function tamesNow(): number
	local s = state()
	return if s and s.stats then s.stats.tames or 0 else 0
end

local function stageName(stageId: string): string
	local st = Config.StageById[stageId]
	return if st then st.displayName else stageId
end

local function fusionStage(): string
	local f = Config.UnlockById and Config.UnlockById.Fusion
	local order = f and f.stage or 8
	for _, st in Config.Stages do
		if st.order == order then
			return st.displayName
		end
	end
	return "Meadow"
end

local function firstCreatureName(): string?
	local s = state()
	local first = s and s.pen and s.pen[1]
	local def = first and Config.CreatureById[first.creatureId]
	return if def then def.displayName else nil
end

-- The lock that holds a feature step back, from the same rule the server uses (Logic/Design4 on the live state).
local function waitingLock(id: string): { kind: string, value: any }?
	local featureId = Model.waitFeature[id]
	local f = featureId and Config.UnlockById and Config.UnlockById[featureId]
	local s = state()
	if not f or not s then
		return nil
	end
	local level = s.level or 1
	local tames = if s.stats then s.stats.tames or 0 else 0
	if Design4.featureUnlocked(Config.Unlocks, featureId, s.highestStage or 1, level, tames) then
		return nil
	end
	if f.level and level < f.level then
		return { kind = "Level", value = f.level }
	end
	return { kind = "Stage", value = f.stage }
end

local function ctx(id: string): Model.Ctx
	return {
		input = inputMode(),
		tames = tamesNow(),
		stageName = stageName,
		fusionStage = fusionStage(),
		creatureName = firstCreatureName(),
		waitingLock = waitingLock(id),
	}
end

local function publish()
	OnboardingState.set({ step = cur.step, id = cur.id, done = cur.done, hint = hintNow })
end

local function setHint(text: string?, icon: string?)
	if text ~= hintNow then
		lastProgress = os.clock()
	end
	hintNow = text
	Coach.set(text, icon)
	publish()
end

local function clearStep()
	token += 1
	for _, fn in cleanup do
		pcall(fn)
	end
	cleanup = {}
	HudPointer.hide()
	Coach.attach(nil)
	GuidePath.clearAll()
end

------------------------------------------------------------------------ moments
-- PenIntro: the camera turns to the pen for a moment and a few coins fly from it to the counter.
local function penGlance()
	local pen = Targets.pen()
	local pos = if pen and pen:IsA("BasePart") then pen.Position elseif pen and pen:IsA("Model") then pen:GetPivot().Position else nil
	if not pos then
		return
	end
	local hud = lazy("Hud")
	local coins = hud and type(hud.coinsTarget) == "function" and hud.coinsTarget() or nil
	if coins then
		task.delay(0.5, function()
			Motion.flyFromWorld(pos, coins, "coin", 6, {})
			Audio.play("coinTick", 0.6)
		end)
	end
	local cam = Workspace.CurrentCamera
	if not cam or Motion.isReduced() or cinematicPlaying() or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local start = cam.CFrame
	local look = CFrame.lookAt(start.Position, pos)
	-- the camera through its lease (UI/CameraLease, QA pass 10): released at the end, or by its timeout
	local lease = CameraLease.take("director", 2.4)
	local restored = false
	local function restore()
		if not restored then
			restored = true
			CameraLease.release("director", lease)
		end
	end
	Motion.tween(cam, 0.55, "standard", { CFrame = look }):onDone(function()
		task.delay(0.6, function()
			Motion.tween(cam, 0.5, "standard", { CFrame = start }):onDone(restore)
		end)
	end)
	task.delay(2.2, restore) -- never leave the camera scripted, whatever happens to the tweens
end

-- The first touch steps: the paint button and the reticle breathe until the step ends.
local function pulseFire(my: number)
	task.spawn(function()
		local pg = player:WaitForChild("PlayerGui")
		local handles = {}
		for _ = 1, 20 do
			if token ~= my then
				return
			end
			for _, name in { "FireButton", "Crosshair" } do
				if not handles[name] then
					local g = pg:FindFirstChild(name, true)
					if g and g:IsA("GuiObject") and (name ~= "FireButton" or inputMode() == "Touch") then
						handles[name] = Motion.breathe(g, { peak = 1.1, period = 0.9 })
					end
				end
			end
			if handles.FireButton and handles.Crosshair then
				break
			end
			task.wait(0.5)
		end
		table.insert(cleanup, function()
			for _, h in handles do
				h:cancel()
			end
		end)
	end)
end

------------------------------------------------------------------------ guidance
local function startGuidance(view: Model.View, my: number)
	if token ~= my then
		return
	end
	local step0 = stepById(view.id)
	setHint(view.hint, PaintLayout.hintIcon(if step0 then step0.guide else "None", view.waiting))
	local g = view.guide
	if view.id == "FirstShot" or view.id == "FirstTame" then
		pulseFire(my)
	end
	if view.glance then
		penGlance()
	end
	if g.kind == "World" and g.key then
		local key = g.key :: string
		task.spawn(function()
			while token == my do
				if key == "Creatures" then
					local list = Targets.creatures(3)
					local first = list[1] or Targets.wayToCreatures()
					if first then
						GuidePath.point(first)
					end
					GuidePath.markers({ list[2], list[3] } :: any)
				else
					local target = Targets.world(key)
					if target then
						GuidePath.point(target, { hideWithin = if string.find(key, "^Stand:") then 6 else nil })
					end
				end
				task.wait(0.5)
			end
		end)
	elseif g.kind == "Hud" and g.key then
		local key = g.key :: string
		local inPanel = PANEL_KEYS[view.id]
		local function rect(): Targets.Rect?
			-- 22 Dec: the skill tree is not a Panel, so its first node never got the arrow
			local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
			local tree = pg and pg:FindFirstChild("SplatSkillTree")
			local inTree = tree ~= nil and tree:IsA("ScreenGui") and tree.Enabled
			Layers.pointerOverTree(inTree)
			if inTree then
				local r = if inPanel == "SkillStart" then Targets.inPanel(inPanel) else nil
				if r then
					r.bare = true -- a round node that already glows: a square frame cut its numbers
					r.side = "left" -- the branch tag is under the node and the cost at its right
				end
				return r
			end
			if panelOpen() then
				return if inPanel then Targets.inPanel(inPanel) else nil
			end
			-- onb7: "tap this" only once the tap works; until then the card's own bar shows the coins coming in
			if view.id == "OpenGate" and not FirstGate.ready() then
				return nil
			end
			return Targets.hud(key)
		end
		-- first10: until the first gate can be paid the arrow leads to the next animal, as long as the pen has room for
		-- it. Before, a new player stood about for most of a minute with nothing pointing anywhere.
		if view.id == "OpenGate" then
			task.spawn(function()
				local led = false
				while token == my do
					local s = ClientState.get()
					local room = s ~= nil and type(s.pen) == "table" and #s.pen < (s.penCapacity or math.huge)
					local target = if room and not FirstGate.ready() then Targets.creatures(1)[1] or Targets.wayToCreatures() else nil
					if target then
						GuidePath.point(target)
						led = true
					elseif led then
						GuidePath.clear()
						led = false
					end
					task.wait(0.5)
				end
			end)
		end
		HudPointer.show(rect)
		-- the coach bubble points at the same button (beside it, with its tail), never in the top bar row
		Coach.attach(rect)
	end
	-- PanelOpened steps: report the panel once it is really open
	local step = stepById(view.id)
	local want = step and string.match(step.done, "^PanelOpened:(%w+)$")
	if want then
		local name = Model.hudIds[want] or string.lower(want)
		task.spawn(function()
			while token == my do
				if panelIs(name) then
					Net.send("OnboardingEvent", step.done)
					return
				end
				task.wait(0.25)
			end
		end)
	end
end

local MAX_CARD_TRIES = 3

-- The card for a step (Paintbox Card through Present). A card a reveal had to clear away ("hidden") is queued again
-- once the centre is free (QA B8: the 6th tame's reveal used to swallow FirstUpgrade's card), and every card but
-- Welcome waits a beat before queueing so a reveal that is about to start goes first.
local function showCard(view: Model.View, step: any, my: number, tries: number?)
	local card = view.card :: Model.Card
	local id = "onboard_" .. view.id
	local attempt = (tries or 0) + 1
	local look = PaintLayout.stepCards[view.id] or { accent = "blue", icon = "star" }
	local function queue()
		if token ~= my then
			return
		end
		Card.show({
			id = id,
			accent = look.accent,
			icon = look.icon,
			title = card.title,
			body = card.body,
			button = card.button,
			autoClose = if view.id == "Welcome" then Model.welcomeAutoClose else Model.cardAutoClose,
			confetti = view.id == "Welcome" or view.id == "GoalChip",
			onShow = function()
				cardShown[view.id] = true
			end,
			onClose = function(how: Card.How)
				if token ~= my then
					return
				end
				if (how == "hidden" or how == "cancelled") and attempt < MAX_CARD_TRIES then
					cardShown[view.id] = nil
					task.delay(0.5, showCard, view, step, my, attempt)
					return
				end
				if how == "button" and card.openPanel then
					task.delay(0.15, openPanel, card.openPanel)
				end
				if step.done == "PopupClosed" then
					Net.send("OnboardingEvent", "PopupClosed")
				else
					startGuidance(view, my)
				end
			end,
		})
	end
	-- the Welcome card follows the intro at once (the first tame has a 20 s budget); the rest wait a beat
	if view.id == "Welcome" or attempt > 1 then
		queue()
	else
		task.delay(Model.cardDelay, queue)
	end
	table.insert(cleanup, function()
		Card.cancel(id)
	end)
end

------------------------------------------------------------------------ render
local function render(prev: Cur)
	clearStep()
	local my = token
	if cur.done then
		Guide.setSuppressed(false)
		CueArbiter.setTutorial(false) -- clean11: goal beams, the chest and the nest may guide again
		setHint(nil)
		if liveStep and prev.id == "GoalChip" then
			Coach.ready()
		end
		liveStep = false
		return
	end
	local step = stepById(cur.id) or STEPS[cur.step]
	if not step then
		return
	end
	Guide.setSuppressed(true)
	CueArbiter.setTutorial(true) -- clean11: only the tutorial's own arrow or pointer while it runs
	local advanced = liveStep and prev.id ~= "" and prev.id ~= cur.id and not prev.done
	liveStep = true
	if advanced then
		Coach.done()
	end
	local view = Model.view(Copy, step, ctx(step.id))
	-- a gate's unlock beat already introduced this feature (Quests, Pets, Skills, pet upgrades): no second card, the
	-- guidance starts at once (QA ui7b N5)
	local feature = Model.waitFeature[step.id]
	-- one announcement per unlock (QA ui7d M2): a gate beat, an unlock card or a toast that already said it wins; the
	-- intro card claims the announcement the first time it is about to show
	if view.card and feature and not cardShown[step.id] and not UnlockCards.claim(feature, "intro") then
		cardShown[step.id] = true
		if step.done == "PopupClosed" then
			Net.send("OnboardingEvent", "PopupClosed")
		else
			startGuidance(view, my)
		end
		return
	end
	if view.card and not cardShown[step.id] then
		-- the coach line steps aside while the card is up; the guide follows the card
		setHint(nil)
		showCard(view, step, my)
	elseif view.card and step.done == "PopupClosed" then
		-- seen this session already (a rejoin mid-step re-sends it): finish it quietly
		Net.send("OnboardingEvent", "PopupClosed")
	else
		startGuidance(view, my)
		if not view.card and step.done == "PopupClosed" and not view.waiting then
			-- R1 Quiet first minute: a chip that used to be a card (AwayEarnings, GoalChip). Its line stays up for
			-- Model.chipReadSeconds of uncovered time, then the step closes as the card's button did.
			task.spawn(function()
				local read = 0
				while token == my and read < Model.chipReadSeconds do
					task.wait(0.25)
					if not (Present.isBusy() or panelOpen()) then
						read += 0.25
					end
				end
				if token == my then
					Net.send("OnboardingEvent", "PopupClosed")
				end
			end)
		end
	end
end

local function apply(step: number, id: string, done: boolean)
	local prev = table.clone(cur)
	-- the flow went back (a DevHooks reset, or a new profile): forget what this session already showed
	if (prev.done and not done) or (not done and not prev.done and step < prev.step and prev.step > 0) then
		cardShown = {}
		calloutShown = false
		tipShown = false
		liveStep = false
	end
	cur = { step = step, id = id, done = done }
	publish()
	if released and (prev.step ~= step or prev.id ~= id or prev.done ~= done) then
		render(prev)
	end
end

------------------------------------------------------------------------ start
function Director.start()
	GuidePath.init()
	Layers.coach()
	OnboardingState.setSkipHook(function()
		apply(#STEPS + 1, "Done", true)
	end)
	Net.onEvent("OnboardingStep", function(step: number, id: string, done: boolean)
		heard = true
		apply(step, id, done)
	end)
	pcall(function()
		Net.onEvent("PetShotFx", function(ownerUserId: number, fromPos: Vector3)
			if calloutShown or ownerUserId ~= player.UserId or cur.id ~= "PetHelps" or typeof(fromPos) ~= "Vector3" then
				return
			end
			calloutShown = true
			local cam = Workspace.CurrentCamera
			if cam then
				local v = cam:WorldToViewportPoint(fromPos + Vector3.new(0, 3, 0))
				if v.Z > 0 then
					Motion.floatText(Vector2.new(v.X, v.Y), Copy.petCallout, Theme.colours.good, { size = 30 })
				end
			end
			Audio.play("petLevelUp", 0.6)
		end)
	end)

	task.spawn(function()
		local s = ClientState.waitForReady()
		if not heard and s and type(s.onboarding) == "table" then
			local ob = s.onboarding
			local st = STEPS[ob.step]
			if ob.done == true then
				apply(#STEPS + 1, "Done", true)
			elseif st then
				apply(ob.step, st.id, false)
			end
		end
		lastTames = tamesNow()
		ClientState.onChanged("stats", function()
			local tames = tamesNow()
			local grew = lastTames ~= nil and tames > (lastTames :: number)
			lastTames = tames
			if cur.id == "TameFive" and not cur.done and released then
				local step = stepById("TameFive")
				if step then
					setHint(Model.view(Copy, step, ctx("TameFive")).hint)
				end
				if grew and not tipShown and tames >= 2 then
					tipShown = true
					-- pass 11 QA3: no sentence toast ("Caught one before? You keep a copy..."): the "+1" PetPopup above
					-- the animal is the whole message for a repeat catch
				end
			end
		end)
		-- a waiting step (SkillsIntro before level 3) redraws when the lock opens
		for _, path in { "level", "highestStage" } do
			ClientState.onChanged(path, function()
				if released and not cur.done and Model.waitFeature[cur.id] then
					local prev = table.clone(cur)
					render(prev)
				end
			end)
		end
	end)

	-- Wait for the join cover to lift (IntroSignal), then draw. Never held up longer than 30 s.
	task.spawn(function()
		local intro = script.Parent.Parent:FindFirstChild("Intro")
		local sig = intro and intro:FindFirstChild("IntroSignal")
		if sig and sig:IsA("ModuleScript") then
			local ok, IntroSignal = pcall(require, sig)
			if ok and type(IntroSignal) == "table" and type((IntroSignal :: any).waitDone) == "function" then
				(IntroSignal :: any).waitDone(30)
			end
		end
		task.wait(0.6) -- let the world reveal land before the first card springs in
		released = true
		if cur.step > 0 then
			render({ step = 0, id = "", done = false })
		end
	end)

	-- Housekeeping: hide during reveals and panels, nudge after a quiet spell.
	task.spawn(function()
		while true do
			task.wait(0.2)
			if released and not cur.done and cur.step > 0 then
				-- QA ui7 M7: the tip and the edge arrow stayed up during the gate moment and cards. A centre moment is
				-- anything the presentation queue is showing, not only a tame reveal.
				-- a reveal, or any centre moment (gate card, level-up): the coach and the guide step aside with the HUD
				local busy = cinematicPlaying() or Present.isBusy()
				-- pass 9: the walk-up prompt card docks where the coach tip sits; the tip steps aside while it shows
				Coach.setHidden(busy or panelOpen() or promptShowing())
				-- ui8 plan #3: the floor guide and its edge arrow also stand down while a panel is open
				GuidePath.setHidden(busy or panelOpen())
				if hintNow and not busy and Model.shouldNudge(os.clock() - lastProgress, HINT_IDLE) then
					lastProgress = os.clock()
					Coach.nudge()
				end
			end
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function()
		if released and cur.id == "FirstShot" and not cur.done then
			local step = stepById("FirstShot")
			if step then
				setHint(Model.view(Copy, step, ctx("FirstShot")).hint)
			end
		end
	end)
end

return Director
