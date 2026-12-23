--!strict
-- Interface entry script (one per role). Builds the ScreenGui in code, wires every remote to its UI module.
-- Rojo: StarterPlayer.StarterPlayerScripts.Client.UI.UI (LocalScript); modules are its siblings.
-- First three minutes: no menu and no tutorial screen at spawn. The HUD, goal card and stand billboards carry it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local UI = script.Parent

local AlphaPlates = require(UI.AlphaPlates)
local Audio = require(UI.Audio)
local Music = require(UI.Music)
local Banners = require(UI.Banners)
local ClientState = require(UI.ClientState)
local Cinematics = require(UI.Cinematics)
local Hatch = require(UI.Hatch)
local NestSpot = require(UI.NestSpot)
local CollectRule = require(UI.CollectRule)
local Notify = require(UI.Notify)
local Present = require(UI.Present)
require(UI.CameraLease).start() -- QA pass 10, v156: the camera watchdog (a scripted camera with no lease goes back to Custom)
local Leaderboard = require(UI.Leaderboard)
local LeaderboardModel = require(UI.LeaderboardModel)
local CollectHook = require(script.Parent.PetsUi.CollectHook)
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
local BusierOffer = require(UI.BusierOffer)
local PanelModels = require(UI.PanelModels)
local Panels = require(UI.Panels)
local GateSigns = require(UI.GateSigns)
local StageActions = require(UI.StageActions)
local StageBanner = require(UI.StageBanner)
local StageStamps = require(UI.StageStamps) -- pass 9: Stage Stamps and the Legendary pity meter
local StampMoment = require(UI.StampMoment)
local RewardCard = require(UI.RewardCard)
local Stands = require(UI.Stands)
local Toasts = require(UI.Toasts)
local UnlockAnnounce = require(UI.UnlockAnnounce)
local UnlockAnnounceModel = require(UI.UnlockAnnounceModel)
local ToastQueue = require(script.Parent.ToastQueue)
local Theme = require(UI.Theme)
local Ui = require(UI.UiKit)

local Net = Deps.Net
local AloneLogic = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Alone")) :: any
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

-- Pass 11 luck tiers (W3): the upgrade spin on Gold-or-better tames and the odds panel (tap the spin to open it).
local LuckOdds = require(UI.LuckOdds)
local LuckSpin = require(UI.LuckSpin)
LuckOdds.start(Net)
LuckSpin.start(Net, function()
	LuckOdds.open()
end)
task.spawn(require(UI.LuckAura).start) -- tier glow on our own Gold, Rainbow and Cosmic creatures
-- Pass 11 pet popups: every per-pet reward (luck spin, jackpot, shiny, new pet, hatch, a repeat catch's +1) pops
-- above the animal, and a new pet flies to the Pets button.
local PetPopup = require(UI.PetPopup)
-- it plays at the tame itself, above the creature (kept on screen as a client clone); only the hatch screen, which
-- covers the world, makes it wait
PetPopup.setBusyProbe(function(_uid: string?): boolean
	return Hatch.isPlaying()
end)
PetPopup.setTopClearProbe(function(): number
	return Hud.topRowBottom()
end)
require(UI.BuyPanel).setDockHook(function(on: boolean)
	Hud.coverXp("buy", on)
end)
require(UI.PortalPanel).setDockHook(function(on: boolean)
	Hud.coverXp("portal", on)
end)
PetPopup.setLastSeen(Cinematics.lastSeen)
PetPopup.setCinematicProbe(Cinematics.isPlaying)
PetPopup.setPetsButton(function()
	return Hud.buttonObject("pets")
end)
-- the wordless beat above the pet for every tame (pass 11 QA3: TamePopupRoute picks the kind; a luck tier gets
-- LuckSpin's spin from its own TameResult listener, so only the hatch screen asks for that one here)
local TamePopupRoute = require(UI.TamePopupRoute)
local function petPopupFor(result: any, action: string)
	if type(result) ~= "table" then
		return
	end
	local k, via = TamePopupRoute.kind(result, action)
	if k == nil then
		return
	end
	if via == "luck" then
		if action == "hatch" then
			local luck = LuckSpin.specFor(result)
			if luck then
				PetPopup.show(luck)
			end
		end
		return
	end
	local rarity = Deps.Config.RarityById[result.rarity]
	local look = (Theme.rarity :: any)[result.rarity]
	local colour = if look then (if result.rarity == "Secret" then look.glow else look.base) else Deps.rarityColour(result.rarity)
	PetPopup.show({ kind = k, uid = result.uid, wildUid = result.wildUid, creatureId = result.creatureId, finish = result.finish, colour = colour, rank = if rarity then rarity.rank else nil })
end
Hatch.onLanded(function(result: any)
	petPopupFor(result, "hatch")
end)

Hud.init(root)
Toasts.init(root)
Banners.init(root)
local function openShop(args: any)
	Panels.open("shop", args)
end
Offers.init(root, openShop)
BusierOffer.init(root)
Panels.init(root, {
	-- pass 9: a pod the player just bought plays the egg hatch (the rolls are already the server's)
	playTame = function(r: any, ctx: any?)
		Hatch.play(r, ctx)
	end,
	autoHatch = function(eggId: string, art: string?)
		Hatch.startAuto(eggId, art)
	end,
	coinBurst = function(n: number)
		Hud.coinBurst(n)
	end,
	coinsTarget = Hud.coinsTarget,
})
-- Pass 4: one notification stack. Centre popups queue one at a time and wait for cinematics and open panels.
Notify.init({
	openPanel = Panels.open,
	isPanelOpen = Panels.isOpen,
	isBusy = function(): boolean
		return Cinematics.isPlaying() or Hatch.isPlaying() -- pass 9: the egg hatch owns the centre too
	end,
	coinsTarget = Hud.coinsTarget,
})
-- Pass 7: one presentation queue owns the centre of the screen (stage cards, every Notify card, island ribbons, the
-- rebirth stack and tame reveals). Nothing new starts while a panel is open, and while anything is in the centre the
-- top toasts are held back, so a toast never sits on a card. They show, merged, when the centre is clear.
Present.setBlockedProbe(Panels.isOpen)
-- pass 11 summary11: every reward and unlock card becomes a tile on ONE unlock summary panel (installs Present's collector)
local UnlockSummary = require(UI.UnlockSummary) :: any
local CinematicState = require(UI.CinematicState) :: any
UnlockSummary.setHoldProbe(PetPopup.active)
-- onb2: the reward panel has the middle of the screen; an open buy card steps aside for it (it squeezed the panel into
-- a tall strip at the left edge at the very first gate)
UnlockSummary.setAvoidProbe(function()
	return nil
end)
-- 23 Dec: the skill tree fills the screen; a tame's popup came down on top of a skill
local function treeOpen(): boolean
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local tree = pg and pg:FindFirstChild("SplatSkillTree")
	return tree ~= nil and tree:IsA("ScreenGui") and tree.Enabled
end
PetPopup.setPanelProbe(function(): boolean
	return UnlockSummary._view() ~= nil or treeOpen()
end)
UnlockSummary.setScreenProbe(function(): boolean
	return Panels.isOpen() or treeOpen() or Hatch.isPlaying()
end)
-- R1 Quiet first minute: the first-session pop-up budget sits in front of Present
require(UI.FirstSession).start()
-- Pass 10 pods in plain words: the Pod Shop sign in the world, and the first-time walk (shop, buy, nest, collect)
require(UI.PodShopMarker).init()
-- approach11: one compact label per landmark (pod shop, altars, gifts, portals...), fading in as you walk up
do
	local LandmarkLabels = require(UI.LandmarkLabels)
	local BuyPanel = require(UI.BuyPanel)
	LandmarkLabels.setAvoid(function()
		local out = Hud.plateRects()
		for _, r in Hud.blockRects() do
			table.insert(out, r)
		end
		local bp = BuyPanel.rect()
		if bp then
			table.insert(out, bp)
		end
		return out
	end)
	LandmarkLabels.setBlocked(function(): boolean
		return Panels.isOpen() or Present.isBusy()
	end)
	LandmarkLabels.init()
end
require(UI.PodGuide).start()
Present.onBusyChanged(function(busy: boolean)
	Toasts.setPaused(busy, "present")
	Hud.setCentreBusy(busy) -- pass 7: only the coin plate stays while a centre moment plays
end)
-- Roblox's PlayerList covered the top-right HUD column; our compact list opens on Tab under the stage strip.
Leaderboard.init(root)
Stands.init()
require(script.Parent.StandGate).init() -- pass 11: locked stands are absent
require(script.Parent.CameraClear).init() -- QA4: stand, altar and portal art never hides the player from the camera
-- QA4: full-screen panels open only from a deliberate tap, never over another panel or the BuyPanel (UI/OpenGuard)
do
	local BuyPanelMod = require(script.Parent.BuyPanel)
	require(script.Parent.OpenGuard).setProbes({
		current = function(): string?
			return Panels.current()
		end,
		buyPanelOpen = BuyPanelMod.isOpen,
		sinceBuyPanel = BuyPanelMod.sinceActive,
	})
end
do
	local EggBeacon = require(UI.EggBeacon) -- 23 Dec: eggs seen from across an area
	EggBeacon.setBlocked(function(): boolean
		return Panels.isOpen() or Present.isBusy()
	end)
	EggBeacon.init()
end
require(UI.FindThings).init() -- pass 11: a sign over every egg altar, and the nearest-altar / stand arrow
local StandSigns = require(UI.StandSigns)
StandSigns.init(Stands.levelFor)
Stands.onLevel(StandSigns.repaint)
-- clean11: a stand board keeps clear of every HUD block (it rose behind the coin plate and the goal card up close)
Stands.setAvoid(function()
	local out = Hud.plateRects()
	for _, r in Hud.blockRects() do
		table.insert(out, r)
	end
	return out
end)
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
Interact.init(Panels.open, Panels)
StageBanner.init()
StageBanner.setBusyProbe(function(): boolean
	return Cinematics.isPlaying() or Hatch.isPlaying()
end)
StageBanner.setCoinHooks(Hud.coinsTarget, function(n: number)
	Hud.coinBurst(n)
end)
AlphaPlates.init()
Banners.setCinematicProbe(function(): boolean
	return Cinematics.isPlaying() or Hatch.isPlaying()
end)
-- polish 8: the Golden Flock is a normal toast (tone "flock": the flock icon), so it waits for panels like the rest
Banners.setFlockToast(function(text: string, seconds: number)
	Toasts.showText("flock", text, "flock", seconds)
end)

------------------------------------------------------------------------ layout
-- live1: backstop insets if the HUD gui ever starts under the top bar or left of the safe area (Layout.guardInsets)
local function hudInsets(): any
	local ok, r = pcall(function()
		local tl = GuiService:GetGuiInset()
		-- the device's left safe edge comes from CoreUISafeInsets itself; only the top bar can be checked here
		-- AbsolutePosition counts from under the top bar (an inset gui reads 0, one that ignores the inset -58), so
		-- the bar is added back. Without it every HUD sat a whole top bar too low (onb1: 15% of a phone's screen).
		return Layout.guardInsets(gui.AbsolutePosition.X + tl.X, gui.AbsolutePosition.Y + tl.Y, tl.Y, 0)
	end)
	return if ok then r else nil
end
-- onb2: a phone's toasts sat on the crosshair and the player's head. The strip right of Roblox's own buttons is empty,
-- so they show there, one at a time, above the HUD. Elsewhere (or if the strip is too narrow) the lane is Layout's.
local function toastLane(info: Layout.Info, rects: any): (any, number)
	if not rects.compact then
		return rects.toasts, rects.toastRows
	end
	local ok, x0, barH = pcall(function(): (number, number)
		local r = (GuiService :: any).TopbarInset
		return r.Min.X, r.Height
	end)
	return Layout.toastBarLane(info, rects.toasts, if ok then x0 else nil, if ok then barH else nil), 1
end

local function applyLayout()
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local info = Layout.compute(size.X, size.Y, UserInputService.TouchEnabled, hudInsets())
	currentInfo = info
	Ui.setLayout(info)
	uiScale.Scale = info.scale
	root.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local rects = Layout.hud(info, Hud.buttonCount(), Hud.layoutOpts())
	Hud.applyLayout(info, rects)
	do
		local r, rows = toastLane(info, rects)
		Toasts.applyLayout(r, rows)
	end
	Banners.applyLayout(info)
	-- the coin plate stays while a panel is open, so the panel's top clears it (Cameron, 14 Dec)
	Panels.setTopClear(function(): number?
		local okI, tl = pcall(function()
			return GuiService:GetGuiInset()
		end)
		local inset = if okI and tl then (tl :: Vector2).Y else 0
		-- phones keep the full panel height: the coin plate moves into the header slab instead (Hud.setPlateSpot)
		if info.form == "phone" then
			return nil
		end
		return Layout.panelClearPx(rects, info.scale, inset)
	end)
	Panels.applyLayout(info)
	Notify.applyLayout(info, rects)
	Leaderboard.applyLayout(function(rowCount: number)
		-- pass 7: the list opens in rects.board (under the stage strip, and under the utility row on phones)
		local anchor = { x = rects.board.x, y = rects.board.y - 8, w = rects.board.w, h = 0 }
		-- clean11: the HUD's own right margin (Layout.hudMargins), so the list lines up under the stage card and chip
		local hm = Layout.hudMargins(info)
		return LeaderboardModel.place(info.viewW, info.viewH, hm.right, info.margin.bottom, anchor, rowCount)
	end, Notify.setSideClear)
	Offers.applyLayout(info, rects.side)
	BusierOffer.applyLayout(info)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
-- Pass 9: the player's "UI size" (Settings: Small, Normal, Large) is a factor on every UIScale (Layout.setUiSize),
-- so type and touch targets change together. A change lays the HUD and any open panel out again.
local function applyUiSize()
	local s = ClientState.get()
	if Layout.setUiSize(Layout.uiSizeOf(if s then s.settings else nil)) then
		applyLayout()
		Panels.applyLayout()
	end
end
ClientState.onChanged("settings", applyUiSize)
task.defer(applyUiSize)
UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(applyLayout)
require(script.Parent.HudSlots).onChanged(applyLayout)
applyLayout()

------------------------------------------------------------------------ buttons and goal
-- pass 7: the touch Players tile opens our compact player list (keyboards use Tab)
Hud.onButton("players", function()
	Leaderboard.toggle()
end)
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
-- pass 11 island11: the island portals (buy card, unlock sequence, walk-in travel, beacons)
local IslandPortals = require(script.Parent.IslandPortals)
local HubRoute = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("HubRoute"))
IslandPortals.init()
-- clean11: one guidance cue, and only the tutorial's own (home targets, the goal card) until the first gate opens
do
	local CueArbiter = require(script.Parent.CueArbiter)
	local FeatureGateClient = require(script.Parent.FeatureGateClient)
	local function syncTutorial()
		CueArbiter.setTutorial(not FeatureGateClient.tutorialDone(), "gate")
	end
	syncTutorial()
	FeatureGateClient.onChanged(syncTutorial)
end
PadNav.init(Panels, Hud.sideGroup, Hud.utilityGroup)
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
		local style = b.style
		-- island11: an island's first gate stands on that island, out of reach: point at the summit portal that sells it
		local portal = if b.part ~= "Waypoint" then IslandPortals.portalFor(b.stageId) else nil
		if portal then
			target = portal
			style = IslandPortals.guideStyle(b.stageId) or style
		end
		target = HubRoute.via(target) -- from the main island the way is its portal, not the long bridge
		if target then
			wanted[b.key] = true
			Guide.set(b.key, target, gold, if b.key == "bridge" then 12 else 10, style)
		end
	end
	for _, key in { "bridge", "gate" } do
		if not wanted[key] then
			Guide.clear(key)
		end
	end
	-- not in the tutorial: there the goal card opens the gate, and the queued line used to show after it was bought
	if goal.id == "UnlockReady" and goal.stageId and gateAnnounced ~= goal.stageId and require(script.Parent.FeatureGateClient).tutorialDone() then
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
			-- pass 11: no sentence; the HUD pen chip (n/n, full icon, pulse) and the beam to the stand say it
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
	itemName = function(id: string): string?
		local p = Deps.Config.ProductById[id]
		return if p then p.displayName else nil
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

StageStamps.start() -- the Legendary meter's toast nudges while playing
require(UI.BlasterReveal).start() -- pass 9: the new-blaster moment when a stage opens a blaster tier
Net.onEvent("Notify", function(key: string, params: any)
	if type(key) ~= "string" then
		return
	end
	-- pass 9: a Stage Stamp is its own short centre moment (a toast during onboarding); a load that claimed old stamps
	-- is one toast
	if key == "StageStamp" then
		StampMoment.play(params)
		return
	elseif key == "StageStampBackfill" then
		StampMoment.backfill(params)
		return
	end
	local action = NotifyPrep.prepare(key, if type(params) == "table" then params else nil, notifyCtx)
	-- pass 7: a gate opening is the gate moment (one Present item), never a toast
	if key == "StageUnlocked" and type(params) == "table" and type(params.stageId) == "string" then
		StageBanner.gateOpened(params.stageId)
		return
	end
	if action.kind == "toast" then
		-- Pet slots go through the unlock registry keyed by slot number (QA ui8 #21: the same "New pet slot unlocked"
		-- toasted three times between the cards of a run). A gate card that just opened showed the slot as a tile, so it
		-- owns that announcement (QA ui7c M4); otherwise the toast plays once, after the registry's short hold.
		if action.key == "PetSlotGained" or action.key == "PetSlotGainedOne" then
			local p: any = action.params
			local n = if type(p) == "table" and type(p.slots) == "number" then p.slots else 0
			local key = UnlockAnnounceModel.slotKey(n)
			if StageBanner.anyRecentGate(12) then
				UnlockAnnounce.strong(key, "beat")
				return
			end
			UnlockAnnounce.weak(key, "toast", function()
				-- 16 Dec reward bundling: a pet slot is an unlock row on the combined card
				local tpl = (Copy.toasts :: any)[action.key :: string]
				RewardCard.submit({
					id = key, kind = "unlock", icon = "pets", title = Copy.rewards.unlockTitle,
					line = if tpl then Copy.render(tpl.text, action.params or {}) else nil,
				})
			end)
			return
		end
		-- quest claims and Index milestones are reward items too (chips in Compact mode, rows when they batch)
		if action.key == "QuestClaimed" and type(action.params) == "table" and type((action.params :: any).coins) == "number" then
			RewardCard.submit({
				id = "quest:" .. tostring(os.clock()), kind = "quest", icon = "stat_coins", title = Copy.rewards.questTitle,
				coins = (action.params :: any).coins,
			})
			return
		elseif action.key == "IndexMilestone" and type(action.params) == "table" then
			local p: any = action.params
			RewardCard.submit({
				id = "ms:" .. tostring(p.milestone or p.species), kind = "milestone", icon = "medal", title = Copy.rewards.milestoneTitle,
				line = Copy.render(Copy.rewards.milestoneLine, { species = p.species, reward = p.reward }),
			})
			return
		end
		Toasts.show(action.key :: string, action.params)
	elseif action.kind == "panel" then
		-- through the popup queue: it waits for a cinematic or an open panel instead of landing on top of it
		Notify.popup({ id = "panel:" .. (action.panel :: string), panel = action.panel :: string, panelArgs = action.args,
			priority = if action.panel == "offline" then Notify.priority.high else Notify.priority.normal })
	elseif action.kind == "stageEntry" then
		StageBanner.firstEntry((action.params :: any).stageId)
	end
end)

-- Collect presentation (pass 4, CollectRule). The first time a player gets a species, and separately a variant of
-- it, the reveal plays scaled to rarity. Every later catch is one small toast at the top, tinted by rarity, merging
-- repeats ("x3"). A first-time reveal waits for an open panel to close instead of covering it.
local collect = CollectRule.new()
local deferred: { { result: any, verdict: CollectRule.Verdict } } = {}

Cinematics.setUiOwnsReveals(true)
local function playReveal(result: any, verdict: CollectRule.Verdict)
	local r = table.clone(result)
	r.firstKind = verdict.kind
	r.revealScale = verdict.scale
	Cinematics.play(r, true)
	petPopupFor(result, "reveal")
end

-- A repeat catch (pass 11 pet popups): a small "+1" above the creature instead of a toast at the top of the screen.
-- A Gold-or-better catch already gets its luck spin there.
local function collectToast(result: any)
	if type(result) ~= "table" or type(result.uid) ~= "string" then
		return
	end
	petPopupFor(result, "toast")
end

Net.onEvent("TameResult", function(result: any)
	if type(result) ~= "table" then
		return
	end
	local rarity = Deps.Config.RarityById[result.rarity]
	-- pass 11 (docs/ftue11.md): the first-session beats always get their own big moment. The first egg (a free pod on
	-- entering Clover Steps, floored at Epic) plays the full hatch: drop, wobble, crack, burst. The jackpot tame plays
	-- the full reveal even for a species already in the Index (CollectRule would make it a toast).
	if result.firstHatch == true then
		Hatch.play({ result }, { mode = "nest", eggId = "MeadowPod", art = "pod_meadow" })
		return
	end
	if result.jackpot == true then
		playReveal(result, { action = "reveal", kind = if result.isNewToIndex then "species" else "variant", scale = "full" })
		return
	end
	local verdict = CollectRule.decide(collect, result, if rarity then rarity.rank else 1, Panels.isOpen())
	if verdict.action == "reveal" then
		playReveal(result, verdict)
	elseif verdict.action == "defer" then
		local pushed = CollectRule.defer(deferred, { result = result, verdict = verdict })
		if pushed then
			collectToast(pushed.result)
		end
	else
		collectToast(result)
	end
end)

-- The reveals queued behind a closed panel; also re-seats the toast stack away from a panel's header.
local toastsOverPanel = false
local function seatToasts()
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local info = Layout.compute(size.X, size.Y, UserInputService.TouchEnabled, hudInsets())
	local rects = Layout.hud(info, Hud.buttonCount(), Hud.layoutOpts())
	local bottom = Panels.bandsBottom()
	if bottom then
		local r, rows = Layout.toastsOverPanel(info, rects, bottom)
		Toasts.applyLayout(r, rows)
	else
		-- polish 8 (Toasts 4): always 8 px under the coin plate, so a toast and the plate can never overlap
		-- a compact phone's lane is already under the whole top row (the objective sits beside the plate there)
		if rects.compact then
			Toasts.applyLayout(toastLane(info, rects))
		else
			Toasts.applyLayout(ToastQueue.underPlate(rects.toasts, rects.coins, info.viewW, info.margin.left), rects.toastRows)
		end
	end
end
local platePanel: string? = nil
-- Phones: where the coin plate goes while a panel is open (inside the header slab, left of the X). nil elsewhere.
-- Where the coin plate docks while a coin-spending panel is open: inside its header slab, left of the X (Layout.
-- plateInHeader), on every form. nil on a popup, whose header has no room (QA ui7 round 2, N9).
local function headerPlateSpot(): { x: number, y: number, scale: number }?
	local info = currentInfo
	if not info or Panels.isPopup() then
		return nil
	end
	local okI, tl = pcall(function()
		return GuiService:GetGuiInset()
	end)
	local insetTop = if okI and tl then (tl :: Vector2).Y else 0
	local shell, pscale = Panels.shell()
	local rects = Layout.hud(info, Hud.buttonCount(), Hud.layoutOpts())
	local spot = Layout.plateInHeader(shell, pscale, info.scale, insetTop, rects.coins)
	return { x = spot.x, y = spot.y, scale = spot.scale }
end

-- ui8 plan #3 (design lead, docs/ui_polish8.md): the floating coin plate competed with every panel. Only panels that
-- spend coins keep a coin readout, inside the header: Shop and Eggs draw their own; Pets (level up, fuse), Rebirth
-- and the stage pod stand dock the HUD plate in theirs. Everywhere else (Quests, Index, Skills, Settings, Map, Daily,
-- Welcome back...) the plate is put away while the panel is open.
local COIN_DOCK: { [string]: boolean } = { pets = true, rebirth = true, stageEgg = true }

local function plateHiddenFor(cur: string?): boolean
	if cur == nil then
		return false
	end
	return COIN_DOCK[cur] ~= true
end

local function panelPlateSpot(cur: string?): { x: number, y: number, scale: number }?
	local info = currentInfo
	if not info or plateHiddenFor(cur) then
		return nil
	end
	local spot = headerPlateSpot()
	if spot then
		return spot
	end
	-- a spending popup: the plate stays at its own place, lifted above the scrim at full brightness
	local rects = Layout.hud(info, Hud.buttonCount(), Hud.layoutOpts())
	return { x = rects.coins.x, y = rects.coins.y, scale = 1 }
end

task.spawn(function()
	while true do
		task.wait(0.25)
		-- a stand's prices are part of the world: never behind an unlock moment, an open panel or a hatching egg
		local noReward = UnlockSummary._view() == nil and not CinematicState.stage() and not Panels.isOpen() and not Hatch.isPlaying()
		require(UI.BuyPanel).setVisible(noReward)
		require(UI.PortalPanel).setVisible(noReward)
		;(require(UI.PromptUi) :: any).standOn((require(UI.BuyPanel) :: any).top())
		-- the player opened a screen while the unlock card was up: they have moved on, it does not stay on top of it
		if Panels.isOpen() then
			UnlockSummary.dismiss()
		end
		-- a small "new pet" card still up when a screen opens goes behind it (a full unlock moment closes screens itself)
		local cine = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("SplatCinematic")
		if cine and cine:IsA("ScreenGui") then
			cine.DisplayOrder = if Panels.isOpen() and not CinematicState.stage() then 19 else 42
		end
		local open = Panels.isOpen()
		local cur = if open then Panels.current() else nil
		Hud.setMoreOnTop(false) -- onb2: the Menu has its own X; the button on top of the header looked like a stray icon
		if open ~= toastsOverPanel then
			toastsOverPanel = open
			seatToasts()
			Toasts.setPanelOpen(open)
			Hud.setCoinsOnly("panel", open) -- QA ui7 B6: behind a panel only the coin plate stays
			Hud.setPlateSpot(if open then panelPlateSpot(cur) else nil) -- a coin-spending panel docks the plate in its header (ui8 #3)
		end
		-- one panel replaced by another (a popup-sized one has a different header): re-seat the plate
		if open and cur ~= platePanel then
			Hud.setPlateSpot(panelPlateSpot(cur))
		end
		-- one rule, every tick (an earlier second call un-hid the plate on PC a quarter second after it hid): after
		-- the move, so its fade is never cancelled
		Hud.setPlateHidden(open and plateHiddenFor(cur))
		platePanel = cur
		if not open then
			while #deferred > 0 do
				local d = table.remove(deferred, 1) :: any
				local ok, err = pcall(playReveal, d.result, d.verdict)
				if not ok then
					warn("UI: reveal failed: " .. tostring(err))
				end
			end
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

-- Pass 9 egg hatch: Auto open reads the pod shop and the coins, and goes back to the pod shelf when it stops.
Hatch.init({
	slots = function(): { any }
		return Panels.eggShopSlots()
	end,
	coins = function(): number
		local st = ClientState.get()
		return if st then st.coins or 0 else 0
	end,
	openShop = function()
		Panels.open("eggs")
	end,
	toast = function(text: string, tone: string)
		Toasts.showText("hatch", text, tone, 3)
	end,
})

-- Pass 9 R9 Paint Nest: the pedestal on the plot (billboard and prompt) and the "ready" toast.
NestSpot.init({
	open = function()
		Panels.open("nest")
	end,
	toast = function(text: string, tone: string)
		Toasts.showText("nest", text, tone, 3)
	end,
})

Net.onEvent("EggShopState", function(slots: any, restockAt: number)
	Panels.setEggShop(slots, restockAt)
end)

-- pass 10 empty servers: the busier-island card, and the ticker line about other servers (a low-priority info toast)
Net.onEvent("BusierOffer", function(players: any)
	BusierOffer.show(if type(players) == "number" then players else 0)
end)
local lastLifeSign = -math.huge
Net.onEvent("LifeSign", function(text: any)
	local now = os.clock()
	if type(text) == "string" and #text <= 80 and AloneLogic.tickerAllow(lastLifeSign, now, #Players:GetPlayers(), Deps.Config.Alone) then
		lastLifeSign = now
		Toasts.showText("lifesign", text, "info", Deps.Config.Alone.life.seconds)
	end
end)

-- robux12 store: pop-ups, the thank-you card and server boosts, the hub podiums, the VIP chat tag
Net.onEvent("OfferTrigger", function(offerId: string, reason: string)
	if type(offerId) == "string" and type(reason) == "string" then
		Offers.show(offerId, reason)
	end
end)
do
	local Store = UI:WaitForChild("Store")
	local StorePage: any = require(Store:WaitForChild("StorePage"))
	local Thanks: any = require(Store:WaitForChild("Thanks"))
	local Podiums: any = require(Store:WaitForChild("Podiums"))
	local VipTag: any = require(Store:WaitForChild("VipTag"))
	Thanks.init(root, function(): boolean
		return Panels.current() == "shop" and StorePage.isLive()
	end, StorePage.showResult)
	Podiums.init(openShop)
	VipTag.init()
end

------------------------------------------------------------------------ state-driven bits
task.spawn(function()
	local state = ClientState.waitForReady()
	require(UI.Parent.Intro.IntroSignal).waitDone(30) -- music and the offline popup wait for the intro
	Hud.playEntrance() -- the HUD pops in block by block as the world is revealed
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
	local Retention4 = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
	local Sessions9 = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Sessions9")) :: any
	local toldAboutGift = false
	local function checkDaily()
		local s = ClientState.get()
		if not s then
			return
		end
		local m = PanelModels.daily(s, Deps.Config.Economy.dailyGift, os.time(), s.incomePerSecond or 0)
		-- QA B5 (retention4): no dot or toast for the gift before its unlock moment has played
		local announced = (s.stats.tames or 0) >= 1 and Retention4.announced(Deps.Config.Unlocks, "DailyGift", s)
		local ready = m.claimable and announced
		-- pass 9: the tile is the one Gift entry, so a waiting daily spin lights the same single dot
		local spinReady = type(s.spin) == "table" and Sessions9.spinAvailable(s.spin, ClientState.serverNow())
		Hud.setBadge("daily", announced and (m.claimable or spinReady))
		if ready and not toldAboutGift and (s.stats.tames or 0) >= 3 then
			toldAboutGift = true
			Toasts.show("DailyGiftReady")
		end
	end
	ClientState.onChanged("daily", checkDaily)
	ClientState.onChanged("stats", checkDaily)
	ClientState.onChanged("spin", checkDaily)
	checkDaily()
	task.spawn(function()
		while true do
			task.wait(30)
			checkDaily()
		end
	end)

	CollectRule.seed(collect, state.index) -- what the player already has, for the first-time rule's fallback
	-- The welcome-back card now comes from Retention (OfflineSummary), pass 4.
end)

