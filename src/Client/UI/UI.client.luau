--!strict
-- Interface entry script (one per role). Builds the ScreenGui in code, wires every remote to its UI module.
-- Rojo: StarterPlayer.StarterPlayerScripts.Client.UI.UI (LocalScript); modules are its siblings.
-- First three minutes: no menu and no tutorial screen at spawn. The HUD, goal card and stand billboards carry it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent

local AlphaPlates = require(UI.AlphaPlates)
local Audio = require(UI.Audio)
local Music = require(UI.Music)
local Banners = require(UI.Banners)
local ClientState = require(UI.ClientState)
local Cinematics = require(UI.Cinematics)
local RevealPolicy = require(UI.RevealPolicy)
local Copy = require(UI.Copy)
local Deps = require(UI.Deps)
local FeedbackFx = require(UI.FeedbackFx)
local Format = require(UI.Format)
local DevChecks = require(UI.DevChecks)
local Guide = require(UI.Guide)
local GuideModel = require(UI.GuideModel)
local PadNav = require(UI.PadNav)
local ChestHint = require(UI.ChestHint)
local Hud = require(UI.Hud)
local Interact = require(UI.Interact)
local Layout = require(UI.Layout)
local Motion = require(UI.Motion)
local NotifyPrep = require(UI.NotifyPrep)
local Offers = require(UI.Offers)
local PanelModels = require(UI.PanelModels)
local Panels = require(UI.Panels)
local GateSigns = require(UI.GateSigns)
local StageActions = require(UI.StageActions)
local StageBanner = require(UI.StageBanner)
local Stands = require(UI.Stands)
local Toasts = require(UI.Toasts)
local Theme = require(UI.Theme)
local Ui = require(UI.UiKit)

local Net = Deps.Net
local player = Players.LocalPlayer

local gui = Ui.make("ScreenGui", {
	Name = "SplatUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, -- keeps clear of the notch and Roblox's own top bar
	DisplayOrder = 10,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, gui)
local uiScale = Ui.make("UIScale", { Scale = 1 }, root)

-- SplatFx: the top-most layer (above panels and the cinematic card). Motion draws flyTo icons, confetti, float text
-- and flashes on `Fx`; Cinematics, Banners and Toasts get the named layers (Letterbox bars, Vignette, EdgeGlow).
local fxGui = Ui.make("ScreenGui", {
	Name = "SplatFx",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 40,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
-- SplatHudFx: HUD float text ("+N" coins). Above the HUD (10), under the panels (20) and toasts (25), so an open
-- panel is never drawn over by a float.
local hudFxGui = Ui.make("ScreenGui", {
	Name = "SplatHudFx",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 15,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
local hudFxLayer = Ui.make("Frame", { Name = "HudFx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, hudFxGui)
local fxLayer = Ui.make("Frame", { Name = "Fx", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, fxGui)
Ui.make("Frame", { Name = "LetterboxTop", BackgroundColor3 = Ui.rgb(Theme.colours.scrim), BorderSizePixel = 0, Active = false, ZIndex = 5,
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 0.09) }, fxGui)
Ui.make("Frame", { Name = "LetterboxBottom", BackgroundColor3 = Ui.rgb(Theme.colours.scrim), BorderSizePixel = 0, Active = false, ZIndex = 5,
	AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.09) }, fxGui)
Ui.vignette(fxGui, "Vignette").ZIndex = 2
Ui.vignette(fxGui, "EdgeGlow").ZIndex = 3

local currentInfo: Layout.Info? = nil
Motion.init({ fxLayer = fxLayer, hudFxLayer = hudFxLayer, getLayout = function(): any
	return currentInfo
end })

Hud.init(root)
Toasts.init(root)
Banners.init(root)
Offers.init(root)
Panels.init(root, {
	playTame = function(r: any)
		Cinematics.play(r, true) -- a purchase the player just made, already approved
	end,
	coinBurst = function(n: number)
		Hud.coinBurst(n)
	end,
	coinsTarget = Hud.coinsTarget,
})
Stands.init()
GateSigns.init()
-- World owns the gate prompt; its UnlockStage replies come here for the toast, celebration and sign shake.
task.spawn(function()
	local world = UI.Parent:WaitForChild("World", 10)
	local gatesModule = if world then world:WaitForChild("Gates", 10) else nil
	if gatesModule then
		local ok, Gates = pcall(require, gatesModule)
		if ok then
			(Gates :: any).onUnlockResult(GateSigns.onResult)
			FeedbackFx.init(Gates)
		else
			FeedbackFx.init(nil)
		end
	else
		FeedbackFx.init(nil)
	end
end)
Interact.init(Panels.open)
StageBanner.init()
StageBanner.setBusyProbe(Cinematics.isPlaying)
AlphaPlates.init()
Banners.setCinematicProbe(Cinematics.isPlaying)

------------------------------------------------------------------------ layout
local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local info = Layout.compute(size.X, size.Y, UserInputService.TouchEnabled, nil)
	currentInfo = info
	Ui.setLayout(info)
	uiScale.Scale = info.scale
	root.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local rects = Layout.hud(info, Hud.buttonCount(), { quest = true })
	Hud.applyLayout(info, rects)
	Toasts.applyLayout(rects.toasts, rects.toastRows)
	Banners.applyLayout(info)
	Panels.applyLayout(info)
	Offers.applyLayout(info, rects.side)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(applyLayout)
applyLayout()

------------------------------------------------------------------------ buttons and goal
for _, id in { "index", "daily", "shop", "pets", "rebirth", "settings" } do
	Hud.onButton(id, function()
		Panels.open(id)
	end)
end

-- Stage strip: tap opens the travel map on the current island's tab; Continue travels to the highest stage reached.
local function currentIslandTab(): number
	local id = player:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
	local stage = if type(id) == "string" then Deps.stages.byId[id] else nil
	if not stage then
		local s = ClientState.get()
		stage = if s then Deps.StageModel.continueTarget(s, Deps.stages) else nil
	end
	local isl = if stage then Deps.Config.IslandById[stage.island] else nil
	return if isl then isl.order else 1
end
Hud.onButton("map", function()
	Panels.open("map", { tab = currentIslandTab() })
end)
Hud.onButton("quests", function()
	Panels.open("quests")
end)
Hud.onButton("continue", function()
	StageActions.continue()
end)
Panels.setHudHitTest(Hud.sideRects) -- a side-button tap while a panel is open switches to that panel
Guide.init()
ChestHint.init()
PadNav.init(Panels, Hud.sideGroup)
DevChecks.run()

local World = Deps.World
local gold = 0xFFB31A
local penNudged = false
local gateAnnounced: string? = nil

-- A tagged world part of a stage (tag StageGate or Waypoint, attribute StageId), for the beams.
local function findTagged(tag: string, stageId: string): Instance?
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:GetAttribute("StageId") == stageId then
			return inst
		end
	end
	return nil
end

-- Beam targets (GuideModel decides): the Puff Bridge goal points at Meadow_01; after the first minutes the next gate
-- always has a beam, dim until the gate can be opened, bright when one tap opens it. The Pen Space stand while full.
local function refreshGuides()
	local goal = Hud.currentGoal()
	local st = ClientState.get()
	local nextLocked = if st then Deps.StageModel.nextLocked(st, Deps.stages) else nil
	local wanted: { [string]: boolean } = {}
	for _, b in GuideModel.beams(goal.id, goal.stageId, if nextLocked then nextLocked.id else nil, goal.id == "UnlockReady") do
		local target = findTagged(if b.part == "Waypoint" then World.Tags.Waypoint else World.Tags.StageGate, b.stageId)
		if target then
			wanted[b.key] = true
			Guide.set(b.key, target, gold, if b.key == "bridge" then 12 else 10, b.style)
		end
	end
	for _, key in { "bridge", "gate" } do
		if not wanted[key] then
			Guide.clear(key)
		end
	end
	if goal.id == "UnlockReady" and goal.stageId and gateAnnounced ~= goal.stageId then
		gateAnnounced = goal.stageId
		Banners.showText(Copy.hud.ladderBanner, gold, 5, 2)
	end
	-- The first Buy goal: name and point at the hub plot stand, or the nearest outpost stand when one is closer.
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if goal.id == "BuyUpgrade" and goal.standUpgradeId and root and root:IsA("BasePart") then
		local cands = Stands.candidates(goal.standUpgradeId, player:GetAttribute(World.PlayerAttributes.PlotIndex))
		local pick, where = GuideModel.pickStand(cands, root.Position.X, root.Position.Z)
		Hud.setGoalWhere(where)
		if pick then
			Guide.set("stand", pick.key, gold, 8)
		else
			Guide.clear("stand")
		end
	else
		Guide.clear("stand")
	end
	local s = ClientState.get()
	local full = s ~= nil and #s.pen >= (s.penCapacity or math.huge)
	local penStand = Stands.getModel("PenSpace")
	local pen = s and s.upgrades and s.upgrades.PenSpace or 1
	local maxLevel = Deps.Config.UpgradeById.PenSpace.maxLevel
	if full and penStand and pen < maxLevel then
		if not Guide.has("pen") then
			Guide.set("pen", penStand, 0x3FE0D0, 8)
		end
		if not penNudged then
			penNudged = true
			Banners.showText(Copy.hud.penFullNudge, 0x3FE0D0, 4, 2)
		end
	else
		Guide.clear("pen")
		if not full then
			penNudged = false
		end
	end
end

local firstTamePulsed = false
Hud.onGoalChanged(function(goal)
	Stands.setGoalStand(goal.standUpgradeId)
	if not firstTamePulsed and goal.id ~= "FirstTame" then
		firstTamePulsed = true
		Hud.pulseGoal()
	end
	refreshGuides()
end)
ClientState.onChanged("pen", refreshGuides)
ClientState.onChanged("upgrades", refreshGuides)
task.spawn(function()
	while true do
		task.wait(1)
		refreshGuides() -- also catches the stand or ladder streaming in late
	end
end)

------------------------------------------------------------------------ remotes
local notifyCtx: NotifyPrep.Ctx = {
	islandName = function(id: string): string?
		local island = Deps.Config.IslandById[id]
		return if island then island.displayName else nil
	end,
	copy = Copy,
	coins = Format.coins,
	hasToast = function(key: string): boolean
		return Copy.toast(key) ~= nil
	end,
	stageName = function(id: string): string?
		local st = Deps.stages.byId[id]
		return if st then st.displayName else nil
	end,
	creatureName = function(id: string): string?
		local c = Deps.Config.CreatureById[id]
		return if c then c.displayName else nil
	end,
	petName = function(uid: string): string?
		local s = ClientState.get()
		for _, p in if s then s.pen else {} do
			if p.uid == uid then
				local c = Deps.Config.CreatureById[p.creatureId]
				return if c then c.displayName else nil
			end
		end
		return nil
	end,
}

Net.onEvent("Notify", function(key: string, params: any)
	if type(key) ~= "string" then
		return
	end
	local action = NotifyPrep.prepare(key, if type(params) == "table" then params else nil, notifyCtx)
	if action.kind == "toast" then
		Toasts.show(action.key :: string, action.params)
	elseif action.kind == "panel" then
		Panels.open(action.panel :: string, action.args)
	elseif action.kind == "stageEntry" then
		StageBanner.firstEntry((action.params :: any).stageId)
	end
end)

-- Tame reveals (RevealPolicy): an open panel or a run of Commons no longer gets a card and a toast per tame.
local reveals = RevealPolicy.new()
local deferred: { any } = {}

Cinematics.setUiOwnsReveals(true)
local function playReveal(result: any)
	Cinematics.play(result, true)
	local toast = NotifyPrep.tameToast(result, function(id: string): string?
		local c = Deps.Config.CreatureById[id]
		return if c then c.displayName else nil
	end)
	if toast then
		Toasts.show(toast.key :: string, toast.params)
	end
end

Net.onEvent("TameResult", function(result: any)
	if type(result) ~= "table" then
		return
	end
	local rarity = Deps.Config.RarityById[result.rarity]
	local rank = if rarity then rarity.rank else 1
	local verdict = RevealPolicy.decide(reveals, rank, Panels.isOpen(), os.clock(), RevealPolicy.isPlain(result))
	if verdict == "play" then
		playReveal(result)
	elseif verdict == "defer" then
		local pushed = RevealPolicy.defer(deferred, result)
		if pushed then
			RevealPolicy.addCount(reveals, os.clock())
		end
	else
		RevealPolicy.addCount(reveals, os.clock())
	end
end)

-- Counter toast and the queue behind a closed panel; also re-seats the toast stack away from a panel's header.
local toastsOverPanel = false
local function seatToasts()
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local info = Layout.compute(size.X, size.Y, UserInputService.TouchEnabled, nil)
	local rects = Layout.hud(info, Hud.buttonCount(), { quest = true })
	local bottom = Panels.bandsBottom()
	if bottom then
		local r, rows = Layout.toastsOverPanel(info, rects, bottom)
		Toasts.applyLayout(r, rows)
	else
		Toasts.applyLayout(rects.toasts, rects.toastRows)
	end
end
task.spawn(function()
	while true do
		task.wait(0.25)
		local open = Panels.isOpen()
		if open ~= toastsOverPanel then
			toastsOverPanel = open
			seatToasts()
			Toasts.setPanelOpen(open)
		end
		if not open then
			while #deferred > 0 do
				local ok, err = pcall(playReveal, table.remove(deferred, 1))
				if not ok then
					warn("UI: reveal failed: " .. tostring(err))
				end
			end
		end
		local ok, err = pcall(function()
			local n = RevealPolicy.flush(reveals, os.clock())
			if n > 0 then
				Toasts.show("TamedMany", { n = n })
			end
		end)
		if not ok then
			warn("UI: tame counter failed: " .. tostring(err))
		end
	end
end)

Net.onEvent("Announcement", function(kind: string, data: any)
	if type(kind) == "string" then
		Banners.announce(kind, data)
	end
end)

local lastFlockPhase: string? = nil
Net.onEvent("FlockState", function(phase: string, phaseEndsAt: number, nextFlockAt: number)
	Hud.setFlock(phase, phaseEndsAt, nextFlockAt)
	if phase ~= lastFlockPhase then
		if phase == "Warning" then
			Audio.play("flockWarning", 0.8)
		elseif phase == "Active" then
			Audio.play("flockStart", 0.9)
			Banners.showText(Copy.hud.flockBanner, 0xFFB31A, 4, 1)
		end
		lastFlockPhase = phase
	end
end)

Net.onEvent("EggShopState", function(slots: any, restockAt: number)
	Panels.setEggShop(slots, restockAt)
end)

Net.onEvent("OfferTrigger", function(offerId: string, reason: string)
	if type(offerId) == "string" and type(reason) == "string" then
		Offers.show(offerId, reason)
	end
end)

------------------------------------------------------------------------ state-driven bits
task.spawn(function()
	local state = ClientState.waitForReady()
	require(UI.Parent.Intro.IntroSignal).waitDone(30) -- music and the offline popup wait for the intro
	Audio.applySettings(state.settings or {})
	local function applyMotionSettings(st: any)
		Motion.setReduced(type(st) == "table" and st.reducedMotion == true)
		Motion.setLowEffects(type(st) == "table" and st.lowEffects == true)
		ChestHint.setLowEffects(type(st) == "table" and st.lowEffects == true)
	end
	applyMotionSettings(state.settings)
	Music.start()
	ClientState.onChanged("settings", function(settings: any)
		if type(settings) == "table" then
			Audio.applySettings(settings)
		end
		applyMotionSettings(settings)
	end)

	-- daily gift dot on the button, re-checked every 30 s (the UTC day can roll over mid-session)
	local toldAboutGift = false
	local function checkDaily()
		local s = ClientState.get()
		if not s then
			return
		end
		local m = PanelModels.daily(s, Deps.Config.Economy.dailyGift, os.time(), s.incomePerSecond or 0)
		local ready = m.claimable and (s.stats.tames or 0) >= 1
		Hud.setBadge("daily", ready)
		if ready and not toldAboutGift and (s.stats.tames or 0) >= 3 then
			toldAboutGift = true
			Toasts.show("DailyGiftReady")
		end
	end
	ClientState.onChanged("daily", checkDaily)
	ClientState.onChanged("stats", checkDaily)
	checkDaily()
	task.spawn(function()
		while true do
			task.wait(30)
			checkDaily()
		end
	end)

	-- welcome-back popup (pending offline coins are held until claimed)
	local off = PanelModels.offline(state, Deps.Config.Economy.offlineMinSeconds)
	if off.show then
		task.wait(1.5)
		Panels.open("offline")
	end
end)

