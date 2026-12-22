--!strict
-- Retention on the client (pass 4, design sections 5 to 7): unlock moments, the welcome-back card, the away-earnings
-- notifier, level-up moments, rush quests, milestone notices, the Goals slot and panel, the goal chip's claim and
-- skill-point lines with the next-unlock line, and the locks on the stand boards. Only draws; every reward is
-- the server's answer. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent
local UI = Client:WaitForChild("UI")
local Announce = require(UI:WaitForChild("UnlockAnnounce"))
local Audio = require(UI:WaitForChild("Audio"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Copy = require(UI:WaitForChild("Copy"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Hud = require(UI:WaitForChild("Hud"))
local HudSlots = require(UI:WaitForChild("HudSlots"))
local Locks = require(UI:WaitForChild("Locks"))
local Motion = require(UI:WaitForChild("Motion"))
local Notify = require(UI:WaitForChild("Notify"))
local Theme = require(UI:WaitForChild("Theme"))
local Toasts = require(UI:WaitForChild("Toasts"))
local TutorialHold = require(UI:WaitForChild("TutorialHold"))
local Present = require(UI:WaitForChild("Present"))
local Guide = require(UI:WaitForChild("Guide")) :: any
local StageActions = require(UI:WaitForChild("StageActions")) :: any
local FeatureGateClient = require(UI:WaitForChild("FeatureGateClient")) :: any
local FirstGate = require(UI:WaitForChild("FirstGate")) :: any

local R = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
local RC = require(script.Parent:WaitForChild("RetentionCopy"))
local GoalsPanel = require(script.Parent:WaitForChild("GoalsPanel"))

-- Onboarding (onboarding4) owns the tutorial's state, its unlock cards and the guide path.
local Onboarding = Client:WaitForChild("Onboarding")
local OnboardingState = require(Onboarding:WaitForChild("OnboardingState")) :: any
local UnlockCards = require(Onboarding:WaitForChild("UnlockCards")) :: any
local GuidePath = require(Onboarding:WaitForChild("GuidePath")) :: any

local Net = Deps.Net
local onGoalTap: (any) -> ()
local Config = Deps.Config
local Events = Deps.Events
local Ret = Config.Retention
local player = Players.LocalPlayer
local sessionStart = os.clock()

local function render(template: string, params: { [string]: any }?): string
	return Copy.render(template, params, function(_: string, v: any): string
		if type(v) == "number" then
			return Format.coins(v)
		end
		return tostring(v)
	end)
end

local function screenCentre(): Vector2
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1024, 768)
	return Vector2.new(vp.X / 2, vp.Y * 0.42)
end

-- A big claim: coins burst from the centre to the counter, a coin-coloured confetti pop and the coin sound.
local function coinShower(count: number?)
	local n = count or 24
	Audio.play("coinBurst", 1)
	Motion.confetti(screenCentre(), 36, { Theme.colours.coin, Theme.grad.gold.top, Theme.colours.white })
	local target = Hud.coinsTarget()
	if target then
		Motion.flyTo(screenCentre(), target, "coin", n, {})
	else
		Hud.coinBurst(n)
	end
end

local function waitForIntro()
	local intro = Client:FindFirstChild("Intro")
	local sig = intro and intro:FindFirstChild("IntroSignal")
	if sig then
		local ok, mod = pcall(require, sig)
		if ok and type(mod) == "table" and (mod :: any).waitDone then
			(mod :: any).waitDone(30)
		end
	end
end

------------------------------------------------------------------------ the Goals slot
local goalsSlot = HudSlots.register({
	id = "goals", icon = "goals", label = RC.panel.slot, order = 15, variant = "buttonAlt",
	onActivated = function()
		local s = ClientState.get()
		local tabIndex = 1
		if s then
			local c = GoalsPanel.counts(s)
			tabIndex = if c.milestones > 0 then 1 elseif c.weekly > 0 then 2 elseif c.sets > 0 then 3 else 1
		end
		GoalsPanel.open(tabIndex)
	end,
	badge = function(): number?
		local s = ClientState.get()
		if not s then
			return 0
		end
		local c = GoalsPanel.counts(s)
		return c.milestones + c.weekly + c.sets
	end,
})

-- Pass 9: the one Gift entry (playtime gifts and the daily spin) and the server event line (Sessions).
require(script.Parent:WaitForChild("Sessions")).start()

local SLOT_FOR_FEATURE = {
	Quests = "quests", Pets = "pets", StatTree = "skills", Index = "index", TravelMap = "map", DailyGift = "daily", Rebirth = "rebirth",
}

------------------------------------------------------------------------ unlock moments
Net.onEvent("FeatureUnlocked", function(featureId: any)
	if type(featureId) ~= "string" then
		return
	end
	local slotId = (SLOT_FOR_FEATURE :: any)[featureId]
	local function seen()
		Net.send("UnlockSeen", featureId)
		local slot = if slotId then HudSlots.get(slotId) else nil
		if slot then
			slot.pulse(4)
		end
	end
	-- The one card is onboarding's (UnlockCards); features without one unlock with the lock's own shine and chime
	-- on the button or board. UnlockSeen goes out when the card closes.
	local shown = UnlockCards.show(featureId, seen)
	if shown then
		Events.client:emit(Events.Names.CelebrationQueued, { kind = "Unlock", id = featureId })
	else
		seen()
	end
end)

------------------------------------------------------------------------ welcome back
-- One card, coins ticking up and flying to the counter, then a coin shower. It replaces the old Offline panel
-- popup for this join (UI.client and Data's OfflineEarnings toast still queue that panel; cancel it while ours
-- is up so the player never sees the same coins twice).
local welcomeUp = false
Net.onEvent("OfflineSummary", function(coins: any, seconds: any, capSeconds: any, _rate: any, capped: any)
	if type(coins) ~= "number" or coins <= 0 then
		return
	end
	task.spawn(function()
		welcomeUp = true
		task.spawn(function()
			local untilAt = os.clock() + 40
			while welcomeUp and os.clock() < untilAt do
				Notify.cancelPopup("panel:offline")
				Notify.cancelPopup("offline:panel")
				task.wait(0.4)
			end
		end)
		waitForIntro()
		-- pass 7: the welcome-back card is brief 4's Offline panel (mock ui7_mock_welcome_*), opened through the Present
		-- queue. It reads the pending coins from state and its Collect pays through ClaimOfflineEarnings and flies the
		-- coins to the coin plate, so nothing here pays or counts.
		-- the loop above keeps dropping the older "panel:offline" copies (Data's notify) for its full 40 s
		Notify.offlineEarnings({ priority = Notify.priority.high })
	end)
end)

------------------------------------------------------------------------ level-up moments
local LEVEL_BANNER_SECONDS = 1.8 -- how long the floating LEVEL banner owns the centre (its float text fades by then)
Net.onEvent("LevelUp", function(level: any, points: any, rewards: any)
	if type(level) ~= "number" then
		return
	end
	local m = R.levelMoment(Config.Progression, level)
	local rows = { { icon = "star", text = RC.level.point } }
	for _, rw in if type(rewards) == "table" then rewards else {} do
		if type(rw) == "table" then
			if rw.kind == "Egg" then
				table.insert(rows, { icon = "egg", text = RC.level.pod })
			elseif rw.kind == "LuckBoost" then
				table.insert(rows, { icon = "stat_luck", text = render(RC.level.luck, { minutes = rw.minutes or m.luckMinutes }) })
			end
		end
	end
	-- pass 11 QA1: the "LEVEL N" banner is a top-centre moment, so it waits for the tutorial (TutorialHold); one per
	-- player, the latest level wins
	TutorialHold.run("levelUp", function()
		if m.big then
			Events.client:emit(Events.Names.CelebrationQueued, { kind = "LevelUp", id = tostring(level) })
			Notify.levelUp({ level = level, big = true, rows = rows })
		else
			-- the banner: big gold "LEVEL 6" punching in at the top centre, the point under it. Pass 11 QA2: it is a
			-- Present item now (the level 3 banner was drawn straight over the Shop reveal card, "BOOSTS AND MORE"), so
			-- it waits for the card on screen and the next card waits for it.
			Present.enqueue({
				id = "levelUp:banner",
				priority = Present.priority.normal,
				-- pass 11 summary11: the level and its point are tiles on the one unlock summary (the banner is the fallback)
				summary = {
					{ key = "level", kind = "level", icon = "level_up", count = level, countPrefix = "Lv", value = level },
					{ key = "skillpoint", kind = "skillpoint", icon = "skillpoint", count = 1 },
				},
				ttl = 30,
				maxSeconds = 4,
				show = function(done: () -> ())
					local at = screenCentre() - Vector2.new(0, 120)
					Audio.play("petLevelUp", 0.7)
					Motion.floatText(at, render(RC.level.title, { level = level }), Theme.grad.gold.top, { size = 52 })
					task.delay(0.2, function()
						Motion.floatText(at + Vector2.new(0, 48), RC.level.point, Theme.grad.good.top, { size = 26 })
					end)
					Motion.confetti(at, 16, { Theme.grad.gold.top, Theme.grad.good.top, Theme.colours.white })
					task.delay(LEVEL_BANNER_SECONDS, done)
				end,
			})
		end
		local skills = HudSlots.get("skills")
		if skills then
			skills.pulse(5)
			skills.setBadge(if type(points) == "number" then points else 1)
		end
	end)
end)

------------------------------------------------------------------------ rush quests
local rushSeenDone: string? = nil
local rushWasActive = false
Net.onEvent("RushOffer", function(def: any, target: any, seconds: any, offerEndsAt: any, coins: any)
	if type(def) ~= "string" or type(target) ~= "number" then
		return
	end
	local task_ = render((RC.rush :: any)[def] or RC.rush.RushTame, { n = target })
	Audio.play("flockWarning", 0.6)
	Notify.popup({
		id = "rush", priority = Notify.priority.normal, accent = "buttonAlt", icon = "rush",
		title = RC.rush.title,
		body = render(RC.rush.offer, { task = task_, minutes = math.floor((seconds or 300) / 60), coins = coins or 0 }),
		amount = { value = coins or 0, icon = "coin" },
		button = { text = RC.rush.accept, variant = "good", onClick = function()
			local res = Net.invoke("RushQuest", "Accept")
			if res and res.ok then
				Audio.play("flockStart", 0.6)
			else
				Toasts.showCode(if res then res.code else "Invalid")
			end
		end },
		secondary = { text = RC.rush.later, variant = "neutral" },
		autoClose = math.max(3, (offerEndsAt or os.time() + 45) - os.time()),
	})
end)

local function rushTick()
	local s = ClientState.get()
	local rush = s and s.rush
	if type(rush) ~= "table" then
		return
	end
	local active = rush.def ~= "" and rush.accepted == true
	if active then
		rushWasActive = true
		local left = math.max(0, (rush.endsAt or 0) - os.time())
		if rush.progress >= rush.target then
			if rushSeenDone ~= rush.def .. tostring(rush.endsAt) then
				rushSeenDone = rush.def .. tostring(rush.endsAt)
				Audio.play("goalDone", 0.8)
				Notify.popup({
					id = "rushDone", priority = Notify.priority.high, accent = "gold", icon = "medal", confetti = 30,
					title = RC.rush.done, amount = { value = math.floor(GoalsPanel.gateCoins(s) * Ret.rush.gateFraction), icon = "coin" },
					button = { text = RC.rush.claim, variant = "good", onClick = function()
						local res = Net.invoke("RushQuest", "Claim")
						if res and res.ok then
							coinShower(20)
						else
							Toasts.showCode(if res then res.code else "Invalid")
						end
					end },
				})
			end
		else
			Notify.side({
				key = "rush", tone = "info", icon = "rush", seconds = 3,
				text = render(RC.rush.progress, { have = math.floor(rush.progress), need = rush.target, time = Format.clock(left) }),
			})
		end
	elseif rushWasActive and rush.def == "" then
		rushWasActive = false
		if rushSeenDone == nil then
			Notify.side({ key = "rushFailed", tone = "bad", icon = "clock", text = RC.rush.failed })
		end
		rushSeenDone = nil
	end
end

------------------------------------------------------------------------ milestones ready
local readySeen: { [string]: boolean }? = nil
local function checkMilestones(state: any)
	local list = R.milestones(Ret, R.milestoneCounts(state, GoalsPanel.shinyOrBetter), state.milestones or {})
	local first = readySeen == nil
	local seen: { [string]: boolean } = readySeen or {}
	readySeen = seen
	for _, m in list do
		if m.ready and not seen[m.id] then
			seen[m.id] = true
			if not first then
				Audio.play("toast", 0.6)
				Notify.side({ key = "ms:" .. m.id, tone = "good", icon = "medal", text = render(RC.milestoneReady, { text = render((RC.milestones :: any)[m.track], { n = m.need }) }) })
				goalsSlot.pulse(4)
			end
		end
	end
end

------------------------------------------------------------------------ goal chip
local pointsLeft = 0
Net.onEvent("TreeState", function(_stats: any, left: any)
	if type(left) == "number" then
		pointsLeft = left
		local skills = HudSlots.get("skills")
		if skills then
			skills.setBadge(left)
		end
	end
end)

local REQUIREMENT_GOALS = { Tame3 = true, TamesFor = true, UpgradeFor = true, IndexFor = true, LevelFor = true, RebirthFor = true, UnlockReady = true, FirstTame = true, CrossBridge = true, EquipPet = true, PenSpace = true }

local function refreshGoalChip()
	local s = ClientState.get()
	if not s then
		return
	end
	-- next-unlock line (section 5.6): always there while something is still locked
	local n = R.nextUnlock(Config.Unlocks, s.highestStage or 1, s.level or 1, (s.stats and s.stats.tames) or 0)
	local line: string? = nil
	if n then
		local feature = (RC.features :: any)[n.featureId] or n.featureId
		if n.kind == "Stage" then
			local st = Deps.stages.byOrder[n.value]
			line = render(RC.nextUnlock.Stage, { feature = feature, stage = if st then st.displayName else tostring(n.value) })
		else
			local key = if n.kind == "Tames" and n.value == 1 then "Tames1" else n.kind
			line = render((RC.nextUnlock :: any)[key], { feature = feature, n = n.value })
		end
	end
	Hud.setNextUnlockLine(line)

	-- rule 1: while the tutorial runs, the chip is its coach line; the old Goals tutorial ids never show
	if OnboardingState.isActive() then
		-- onb7: at the first gate the card is that gate's button, with its price filling up
		local gate = if OnboardingState.get().id == "OpenGate" then FirstGate.goal() else nil
		if gate then
			Hud.setGoalOverride(gate)
			return
		end
		local hint = OnboardingState.get().hint
		Hud.setGoalOverride({ id = "Onboarding", text = if type(hint) == "string" and hint ~= "" then hint else RC.goals.Onboarding } :: any)
		return
	end
	local c = GoalsPanel.counts(s)
	local rushDone = type(s.rush) == "table" and s.rush.def ~= "" and s.rush.accepted and s.rush.progress >= s.rush.target
	local kind, count = R.firstClaim({
		offline = (s.offline and s.offline.pendingCoins or 0) > 0, milestones = c.milestones, weekly = c.weekly, rush = rushDone, sets = c.sets,
	})
	if kind and (kind == "Offline" or FeatureGateClient.isUnlocked("Goals")) then -- its tap opens the Goals panel
		local text = if kind == "Milestone" and count > 1 then render(RC.goals.MilestoneMany, { n = count }) else (RC.goals :: any)[kind]
		Hud.setGoalOverride({ id = "Claim", text = text, panelId = "goals" } :: any)
		return
	end
	-- skill points come after a ready gate and a missing requirement (section 5.6 order)
	local base = Hud.baseGoal()
	if pointsLeft > 0 and not Locks.isLocked("StatTree") and not (base and REQUIREMENT_GOALS[base.id]) then
		Hud.setGoalOverride({ id = "SpendPoints", text = if pointsLeft == 1 then RC.goals.SpendPoint else render(RC.goals.SpendPoints, { n = pointsLeft }), panelId = "skills" } :: any)
	else
		Hud.setGoalOverride(nil)
	end
end

------------------------------------------------------------------------ goal chip tap
-- Points the guide at what the goal is about: the gate, the stand, or the HUD button. A claim opens the Goals
-- panel; skill points open the tree. While the tutorial runs, onboarding already drives the guide.
local tapClear = 0
local function findTagged(tag: string, stageId: string): Instance?
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:GetAttribute("StageId") == stageId then
			return inst
		end
	end
	return nil
end

local function standFor(upgradeId: string): Instance?
	local best, bestD = nil, math.huge
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, m in CollectionService:GetTagged("UpgradeStand") do
		if m:GetAttribute("UpgradeId") == upgradeId then
			local pos = if m:IsA("Model") then m:GetPivot().Position elseif m:IsA("BasePart") then m.Position else nil
			local d = if pos and root then (pos - root.Position).Magnitude else 0
			if d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best
end

onGoalTap = function(g: any)
	-- pass 11 QA2: during the tutorial the goal card is the first gate's button: a tap opens Clover Steps from home
	-- (the server allows it anywhere before the tutorial ends, Logic/HomeStart), so nobody walks ~200 studs for it.
	-- onb7: this comes first, because a waiting claim or skill point sent the tap to a panel that is still shut
	local gate = FirstGate.stage()
	if gate then
		if not FirstGate.ready() then
			Audio.play("denied", 0.5)
			Hud.pulseGoal() -- the card shows how many coins are missing
		elseif not StageActions.unlock(gate.id) then
			Hud.pulseGoal()
		end
		return
	end
	if g.id == "Claim" then
		GoalsPanel.open()
		return
	end
	local slotId = g.panelId
	if slotId then
		local slot = HudSlots.get(slotId)
		if slot then
			slot.pulse(3)
		end
		if g.id == "SpendPoints" then
			-- QA4: the goal card sits where the walk-up BuyPanel docks; a tap that fell through it never opens the tree
			local OpenGuard = require(UI:WaitForChild("OpenGuard")) :: any
			if not OpenGuard.tapMayOpen("skills") then
				return
			end
			local okP, Panels = pcall(require, UI:WaitForChild("Panels"))
			if okP and type(Panels) == "table" and (Panels :: any).open then
				(Panels :: any).open("skills")
			end
		end
		return
	end
	if OnboardingState.isActive() then
		return
	end
	local target: Instance? = nil
	if g.standUpgradeId then
		target = standFor(g.standUpgradeId)
	elseif g.id == "LevelFor" then
		target = nil -- QA4: a level is earned by taming, not at the gate: never walk the player to a locked portal
	elseif g.stageId then
		target = findTagged("StageGate", g.stageId) or findTagged("Waypoint", g.stageId)
	end
	if not target then
		Hud.pulseGoal()
		return
	end
	Audio.play("toast", 0.5)
	-- one beam at a time: the old UI Guide beams stand down while the tapped one shows (review #9)
	Guide.setSuppressed(true)
	GuidePath.point(target, { kind = "goal" }) -- clean11: a goal-card tap is a goal cue, never a tutorial one
	tapClear += 1
	local mine = tapClear
	task.delay(20, function()
		if tapClear ~= mine or OnboardingState.isActive() then
			return
		end
		if GuidePath.current() == target then
			GuidePath.clear()
		end
		Guide.setSuppressed(false)
	end)
end

------------------------------------------------------------------------ away earnings notifier
-- display9: the hours the pen earns while away, summed the way Data pays them (Logic/AwayRules: tree, streak and
-- the late fall past Candy_10), as "2" or "2.5" for the "{hours}h" lines.
local LogicFolder = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic")
local AwayRules = require(LogicFolder:WaitForChild("AwayRules")) :: any
local AWAY_L = { Design4 = require(LogicFolder:WaitForChild("Design4")), Daily = require(LogicFolder:WaitForChild("Daily")) }
local function awayHours(s: any): string
	local h = AwayRules.rules(AWAY_L, Config, s, os.time()).capSeconds / 3600
	return if math.abs(h - math.round(h)) < 0.01 then tostring(math.round(h)) else string.format("%.1f", h)
end

local lastIncome: number? = nil
local remindedThisSession = false
local firstEarnPending = false -- the pen earned before Away earnings was announced: tell them once it is
local function checkAway(s: any)
	local hours = awayHours(s)
	Hud.setPenHint(if R.announced(Config.Unlocks, "OfflineEarnings", s) then render(RC.away.chip, { hours = hours }) else nil)
	local firstSession = (s.stats and s.stats.sessions or 1) <= 1
	local income = s.incomePerSecond or 0
	-- Cameron asked for a notifier: the first time the pen earns, a new player is told it keeps earning while away
	if firstSession and lastIncome ~= nil and lastIncome <= 0 and income > 0 then
		firstEarnPending = true
	end
	lastIncome = income
	-- QA B5: nothing about away earnings until its unlock moment has played; the notice waits for it
	local announced = R.announced(Config.Unlocks, "OfflineEarnings", s)
	if firstEarnPending and announced then
		firstEarnPending = false
		-- it restates the away-earnings unlock, so it is that unlock's toast: it plays only when no card or gate beat
		-- has announced away earnings this session (QA ui7d M2: "Your pen earns for 2h while away" after the card)
		Announce.weak("OfflineEarnings", "side", function()
			Audio.play("toast", 0.6)
			Notify.side({ key = "offlineOn", tone = "good", icon = "clock", seconds = 7, text = render(RC.away.firstEarn, { hours = hours }) })
		end)
	end
	if firstSession and announced and not remindedThisSession and os.clock() - sessionStart >= Ret.offline.leaveReminderMinutes * 60 then
		remindedThisSession = true
		Notify.side({ key = "offlineReminder", tone = "info", icon = "clock", seconds = 7, text = render(RC.away.reminder, { hours = hours }) })
	end
end

------------------------------------------------------------------------ stand boards
local STAND_FEATURE = { FireRate = "StandFireRate", PaintStrength = "StandPaint", BlasterRange = "StandRange", PenSpace = "StandPen" }

local function lockStand(model: Instance)
	local upgradeId = model:GetAttribute("UpgradeId")
	local featureId = if type(upgradeId) == "string" then (STAND_FEATURE :: any)[upgradeId] else nil
	if not featureId then
		return
	end
	local name = (RC.features :: any)[featureId]
	local function bindBoard(inst: Instance)
		if inst:IsA("BillboardGui") and inst.Name == "StandBoard" then
			local card = inst:FindFirstChild("Card")
			if card and card:IsA("GuiObject") then
				Locks.bind(card, featureId, { name = name })
			end
		elseif inst:IsA("ProximityPrompt") then
			-- a locked stand takes no purchase; Stands re-enables the prompt on refresh, so hold it off
			local function hold()
				if Locks.isLocked(featureId) and inst.Enabled then
					inst.Enabled = false
				end
			end
			inst:GetPropertyChangedSignal("Enabled"):Connect(hold)
			Locks.onChanged(featureId, function(locked: boolean)
				if not locked then
					inst.Enabled = true
				else
					hold()
				end
			end)
			hold()
		end
	end
	for _, d in model:GetDescendants() do
		bindBoard(d)
	end
	model.DescendantAdded:Connect(function(d)
		task.defer(bindBoard, d)
	end)
end

------------------------------------------------------------------------ daily streak moments
-- Engine emits StreakChanged on the server only; the claim lands in state.daily (streak, graceDay). A rise in the
-- streak is a kept streak (a toast, and a "grace day used" line when graceDay is today); crossing a
-- Retention.streak tier adds the tier toast. The Daily button pops and glows either way.
local lastStreak: number? = nil
local function checkStreak(s: any)
	local daily = s.daily
	if type(daily) ~= "table" then
		return
	end
	local streak = daily.streak or 0
	local before = lastStreak
	lastStreak = streak
	if before == nil or streak <= before then
		return -- first look this session, or a reset: no moment
	end
	local today = math.floor(os.time() / 86400)
	local grace = (daily.graceDay or 0) == today
	Audio.play("goalDone", 0.6)
	Notify.text("streakKept", render(if grace then RC.streak.keptGrace else RC.streak.kept, { n = streak }), "good", 3.5)
	local beforeTier, afterTier = nil, nil
	for _, t in Ret.streak.tiers do
		if before >= t.days then
			beforeTier = t
		end
		if streak >= t.days then
			afterTier = t
		end
	end
	if afterTier and afterTier ~= beforeTier then
		task.delay(0.8, function()
			Audio.play("petLevelUp", 0.6)
			Notify.text("streakTier", render(RC.streak.tier, { days = afterTier.days, coins = Format.percent(afterTier.coins), hours = afterTier.offlineCapHours }), "good", 4.5)
			Motion.confetti(screenCentre() - Vector2.new(0, 140), 20, { Theme.grad.gold.top, Theme.colours.coin, Theme.colours.white })
		end)
	end
	local slot = HudSlots.get("daily")
	if slot then
		slot.pulse(if afterTier and afterTier ~= beforeTier then 5 else 3)
	end
end

------------------------------------------------------------------------ locks before the first push
-- Until the server's Unlock_ attribute arrives, derive the lock from the same rule it uses (Config.Unlocks on the
-- client state); with no state yet, locked. A missing attribute never reads as open (review #5).
local stageIdByOrder: { [number]: string } = {}
for _, st in Config.Stages do
	stageIdByOrder[st.order] = st.id
end
Locks.setResolver(function(featureId: string, state: any): (boolean?, any)
	local f = Config.UnlockById[featureId]
	if not f then
		return nil, nil
	end
	local stage = if state then state.highestStage or 1 else 0
	local level = if state then state.level or 1 else 0
	local tames = if state and state.stats then state.stats.tames or 0 else 0
	if f.tames ~= nil and tames < f.tames then
		return true, { kind = "Tames", value = f.tames }
	elseif f.level ~= nil and level < f.level then
		return true, { kind = "Level", value = f.level }
	elseif f.stage ~= nil and stage < f.stage then
		return true, { kind = "Stage", value = stageIdByOrder[f.stage] }
	end
	return state == nil, nil
end)

------------------------------------------------------------------------ start
task.spawn(function()
	ClientState.waitForReady()
	for _, m in CollectionService:GetTagged("UpgradeStand") do
		lockStand(m)
	end
	CollectionService:GetInstanceAddedSignal("UpgradeStand"):Connect(lockStand)

	local function onState()
		local s = ClientState.get()
		if not s then
			return
		end
		checkMilestones(s)
		checkStreak(s)
		checkAway(s)
		refreshGoalChip()
	end
	-- the first gate's coins count up on the card (income ticks on the client, with no state patch to hear); this ends
	-- with the tutorial
	task.spawn(function()
		while not FeatureGateClient.tutorialDone() do
			if OnboardingState.get().id == "OpenGate" then
				refreshGoalChip()
			end
			task.wait(0.5)
		end
	end)
	OnboardingState.onChanged(function()
		refreshGoalChip()
	end)
	Hud.onGoalTap(onGoalTap)
	for _, path in { "stats", "index", "pen", "milestones", "weekly", "indexRewards", "offline", "rush", "level", "highestStage", "onboarding", "incomePerSecond", "daily" } do
		ClientState.onChanged(path, onState)
	end
	onState()
	while true do
		task.wait(1)
		local okTick, err = pcall(function()
			rushTick()
			local s = ClientState.get()
			if s then
				checkAway(s)
			end
		end)
		if not okTick then
			warn("Retention: " .. tostring(err))
		end
	end
end)

local _ = player
