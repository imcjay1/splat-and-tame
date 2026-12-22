--!strict
-- Services.Cinematics (owner: Interface): the unlock moment of a tamed animal. play(result), isPlaying().
-- Queues TameResults and plays one at a time. What happens when is a sheet in CinematicTimeline (docs/unlock_moments.md
-- is the readable version); this file only conducts the pieces:
--   StandIn, CinematicPerform    the animal, planted, performing with its own clips
--   CinematicCamera              the stage's camera (Legendary and up); a field-of-view nod for Epic
--   CinematicCard                splat, tier word, ribbon, name, stamp, odds, income
--   CinematicSilhouette, CinematicPlinth
--   Fx/RareSetFx                 paint, cubes, emblem and finale in the world, started by the CinematicStarted event
-- finish() is the only way out: skip, the end, death, leaving, an error and the watchdog all go through it.

local Lighting = game:GetService("Lighting")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Fx = script.Parent.Parent:WaitForChild("Fx")

local Assets = require(script.Parent.Assets) :: any
local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local CameraLease = require(script.Parent.CameraLease)
local CardLayout = require(script.Parent.CardLayout)
local Celebrations = require(script.Parent.Celebrations)
local CineTarget = require(script.Parent.CineFrame)
local CinematicCamera = require(script.Parent.CinematicCamera)
local CinematicCard = require(script.Parent.CinematicCard)
local CinematicLayout = require(script.Parent.CinematicLayout)
local CinematicPerform = require(script.Parent.CinematicPerform)
local CinematicPlinth = require(script.Parent.CinematicPlinth)
local CinematicQueue = require(script.Parent.CinematicQueue)
local CinematicSilhouette = require(script.Parent.CinematicSilhouette)
local CinematicState = require(script.Parent.CinematicState)
local CinematicStyle = require(script.Parent.CinematicStyle)
local CinematicTimeline = require(script.Parent.CinematicTimeline)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local FxScreen = require(script.Parent.FxScreen)
local Luck = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Luck")) :: any
local PetDress = require(script.Parent.Parent:WaitForChild("Pets"):WaitForChild("PetDress")) :: any
local PetPopupModel = require(script.Parent.PetPopupModel)
local TierArt = require(script.Parent.TierArt)
local TierFx = require(script.Parent.Parent:WaitForChild("Pets"):WaitForChild("TierFx")) :: any
local Hud = require(script.Parent.Hud)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Panels = require(script.Parent.Panels)
local Present = require(script.Parent.Present)
local RareSetClip = require(Fx:WaitForChild("RareSetClip"))
local RareSetData = require(Fx:WaitForChild("RareSetData"))
local RevealPolicy = require(script.Parent.RevealPolicy)
local StandIn = require(script.Parent.StandIn)
local Theme7 = require(script.Parent.Theme7)
local LensPaint = require(script.Parent.LensPaint)
local UnlockCard = require(script.Parent.UnlockCard)
local Toasts = require(script.Parent.Toasts)
local Ui: any = require(script.Parent.UiKit)

local Cinematics = {}

local Config = Deps.Config
local Events = Deps.Events
local Net = Deps.Net
local World = Deps.World
local localPlayer = Players.LocalPlayer

local RENDER_NAME = "SplatCinematic"

local queue = CinematicQueue.new(2)
local running = false
local activeFinish: ((skipped: boolean) -> ())? = nil
local currentCard: CinematicCard.Card? = nil
local currentUid: string? = nil

------------------------------------------------------------------------ the two guis
-- SplatCinematic (42) is over the screen layers (SplatFx, 40), so no glow or confetti ever washes the words; Skip has
-- its own gui above everything of ours (45).
local gui: ScreenGui? = nil
local root: Frame? = nil
local rootScale: UIScale? = nil
local skipButton: any = nil
local skipGui: ScreenGui? = nil

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local function layer(name: string, order: number): (ScreenGui, Frame, UIScale)
		local g = Ui.make("ScreenGui", {
			Name = name, ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = order, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
		}, playerGui)
		local r = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
		return g, r, Ui.make("UIScale", { Scale = 1 }, r)
	end
	local g, r, s = layer("SplatCinematic", 42)
	local g2, r2, s2 = layer("SplatCinematicSkip", 45)
	gui, root, rootScale, skipGui = g, r, s, g2
	s:GetPropertyChangedSignal("Scale"):Connect(function()
		s2.Scale = s.Scale
	end)
	r:GetPropertyChangedSignal("Size"):Connect(function()
		r2.Size = r.Size
	end)
	skipButton = Ui.button({
		Name = "Skip", text = Copy.buttons.skip, icon = if Assets.has("skip") then "skip" else nil, iconSize = 24, width = CinematicLayout.SKIP.w, height = CinematicLayout.SKIP.h,
		minSize = 48, variant = "quiet", size = 18, elevation = 1, AnchorPoint = Vector2.zero,
	}, r2)
end

-- Design-px size of the screen, and its scale. Sets the root to match, so layout runs in the same px as the HUD.
local function fitScreen(): (number, number, number)
	local g, r, s = gui :: ScreenGui, root :: Frame, rootScale :: UIScale
	local screen = g.AbsoluteSize
	local _, scale = Layout.scaleFor(screen.X, screen.Y, UserInputService.TouchEnabled)
	if s.Scale ~= scale then
		s.Scale = scale
		r.Size = UDim2.fromScale(1 / scale, 1 / scale)
	end
	return screen.X / scale, screen.Y / scale, scale
end

------------------------------------------------------------------------ where creatures were last seen
-- A tamed creature is usually gone from Workspace by the time its TameResult arrives, so the blaster's aim target is
-- remembered at 10 Hz and the moment happens where the animal was.
type Snap = { pos: Vector3, size: Vector3, at: number }
local snaps: { [string]: Snap } = {}
local snapOrder: { string } = {}
local SNAP_KEEP = 24

local function remember(uid: string, model: Model)
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not ok then
		return
	end
	if snaps[uid] == nil then
		table.insert(snapOrder, uid)
		if #snapOrder > SNAP_KEEP then
			snaps[table.remove(snapOrder, 1) :: string] = nil
		end
	end
	snaps[uid] = { pos = (cf :: CFrame).Position, size = size :: Vector3, at = os.clock() }
end

local trackAcc = 0
RunService.Heartbeat:Connect(function(dt)
	trackAcc += dt
	if trackAcc < 0.1 then
		return
	end
	trackAcc = 0
	local m = BlasterLink.getAimTarget()
	if m then
		local uid = m:GetAttribute(World.CreatureAttributes.Uid)
		if type(uid) == "string" then
			remember(uid, m)
		end
	end
end)

------------------------------------------------------------------------ the animal on stage
-- This moment's hold on the shared stand-in (UI/StandIn). The last holder's drop removes it.
local stages: { [string]: Model } = {}

local function alive(m: Instance?): boolean
	return m ~= nil and m.Parent ~= nil
end

local function takeStage(uid: string, creatureId: any, at: Vector3?, beside: boolean?): Model?
	if alive(stages[uid]) then
		return stages[uid]
	end
	local m = StandIn.hold(uid, creatureId, at, beside)
	stages[uid] = m :: any
	return m
end

local function dropStage(uid: string)
	if stages[uid] then
		stages[uid] = nil
		StandIn.drop(uid)
	end
end

-- CineTarget's order: our copy, the live creature, its last spot, else beside the player. nil = this species has no art.
local function resolveStage(result: any): Model?
	local uid = result.uid
	local snap = snaps[uid] or snaps[StandIn.wildOf(uid)]
	local hasArt = StandIn.template(result.creatureId) ~= nil
	local cands: { CineTarget.Cand } = {
		{ kind = "stage", alive = alive(stages[uid]) },
		{ kind = "live", alive = alive(StandIn.findReal(uid)) },
		{ kind = "snap", alive = true, age = if snap then os.clock() - snap.at else nil, hasArt = hasArt },
		{ kind = "beside", alive = true, hasArt = hasArt },
	}
	local i = CineTarget.pick(cands)
	local kind = if i then cands[i].kind else nil
	if kind == "stage" then
		return stages[uid]
	elseif kind == "live" then
		return takeStage(uid, result.creatureId, nil, false)
	elseif kind == "snap" then
		return takeStage(uid, result.creatureId, (snap :: Snap).pos, false)
	elseif kind == "beside" then
		return takeStage(uid, result.creatureId, nil, true)
	end
	return nil
end

------------------------------------------------------------------------ what the card says
-- The luck that landed on this pet, when a full-screen reveal can show it: "Gold", "Rainbow" or "Cosmic".
local function luckOf(result: any, onStage: boolean): string?
	return if onStage and type(result.tier) == "string" and TierArt.look[result.tier] then result.tier else nil
end

local function cardSpec(result: any, rarity: any, plan: CinematicTimeline.Plan, jackpot: boolean): CinematicCard.Spec
	local def = Config.CreatureById[result.creatureId]
	local finish = Config.FinishById[result.finish]
	local isAlpha = result.source == "Alpha"
	local name = if def then def.displayName else tostring(result.creatureId)
	if isAlpha then
		name = Copy.render(Copy.cinematic.alphaName, { creature = name })
	end
	local luck = luckOf(result, plan.style == "stage")
	local mult = if luck then PetPopupModel.multText(Luck.tierOf(luck, Config.LuckTiers or Luck.DEFAULT_TIERS).power) else nil
	return {
		stage = plan.style == "stage",
		luck = if jackpot then luck else nil,
		rarity = if jackpot and rarity.rank < 5 then "Legendary" else result.rarity,
		-- the jackpot is about the luck that landed, not the (often Common) animal it landed on
		tier = if jackpot and type(result.tier) == "string" and result.tier ~= "Normal" then result.tier else rarity.displayName,
		name = name,
		isNew = result.isNewToIndex == true,
		guaranteed = result.guaranteed == true,
		odds = if rarity.rank >= 4 and not jackpot and type(result.oddsOneIn) == "number" then result.oddsOneIn else nil,
		income = Copy.render(Copy.cinematic.income, { rate = Format.rate(result.incomePerSecond or 0) }),
		note = if result.penFull then Copy.cinematic.penFull elseif isAlpha then Copy.cinematic.alphaMeta else nil,
		finish = if finish and result.finish ~= "None" and finish.displayName ~= "" then finish.displayName
			elseif jackpot then mult elseif luck then luck .. " " .. tostring(mult) else nil,
	}
end

local function confettiPalette(rarityId: string, luck: string?): { number }
	if luck then
		return TierArt.look[luck].face
	end
	local row = (Theme7.rarity :: any)[rarityId] or Theme7.rarity.Common
	local recipe = if row.animated == "aurora" then Theme7.recipes.aurora elseif row.animated == "mythic" then Theme7.recipes.mythic else nil
	if recipe then
		return { recipe.stops[1][2], recipe.stops[2][2], recipe.stops[3][2], 0xFFFFFF }
	end
	return { row.top, row.base, 0xFFFFFF }
end

-- The pet goes home: a paint drop flies to the Pets button when there is one (hidden early in the game).
local function flyHome(from: Vector3)
	local target = Hud.buttonObject("pets")
	if target and target.Visible and Motion.isShown(target) and not Motion.isReduced() then
		pcall(Motion.flyFromWorld, from, target, "pets", 1, { size = 52, onArrive = function()
			if target.Parent then
				Motion.pop(target, { peak = 1.2 })
			end
		end })
	end
end

------------------------------------------------------------------------ one moment
local function runOne(item: CinematicQueue.Item)
	local result = item.payload
	local uid: string = result.uid
	local rarity = Config.RarityById[result.rarity]
	if not rarity then
		return
	end
	currentUid = uid
	ensureGui()
	local g = gui :: ScreenGui
	local state = ClientState.get()
	local settings: any = if state and state.settings then state.settings else {}
	local reduced = Motion.isReduced()
	local lowEffects = settings.lowEffects == true
	local sfxOn = settings.sfx ~= false
	-- the first-session lucky tame gets the Legendary stage whatever its rarity
	local jackpot = result.jackpot == true
	local rank = if jackpot then math.max(rarity.rank, 5) else rarity.rank
	local plan = CinematicTimeline.plan({
		rank = rank, repeatTame = result.firstKind == nil and result.isNewToIndex == false and not jackpot, skipSetting = settings.skipCinematics == true,
		lowEffects = lowEffects, quick = item.quick, reduced = reduced, isFirst = state ~= nil and state.stats ~= nil and (state.stats.tames or 0) <= 1,
	})
	local onStage = plan.style == "stage"
	local b = plan.beats
	local spec = cardSpec(result, rarity, plan, jackpot)
	local row = (Theme7.rarity :: any)[spec.rarity] or Theme7.rarity.Common
	if spec.luck then
		row = TierArt.row(spec.luck, row)
	end
	local luck = luckOf(result, onStage)

	------------------------------------------------------------------ cast and stage
	-- its mesh and texture first: a pet seen for the first time stood there grey (seen in Studio). Never waits long.
	local art = StandIn.template(result.creatureId)
	if art then
		local parts = {}
		for _, d in art:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(parts, d)
			end
		end
		pcall(PetDress.warm, art, result.creatureId, result.finish, luck) -- and the Gold or Rainbow skin it turns into at the word
		local loaded = false
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, parts)
			loaded = true
		end)
		local asked = os.clock()
		while not loaded and os.clock() - asked < 1.5 do
			task.wait()
		end
	end
	local model = resolveStage(result)
	local actor = StandIn.actor(uid)
	local camera = Workspace.CurrentCamera
	local vw, vh, scale = fitScreen()
	local touchTop = math.ceil(Theme7.keepOut.topBar / scale)
	local function measureLayout(): CinematicLayout.Stage
		return CinematicLayout.stage(vw, vh, if vh > vw then touchTop else 8, math.ceil(16 / scale), #spec.tier, Theme7.type("mega", Ui.form(), scale))
	end
	local layout = measureLayout()

	if onStage then
		-- the screen is cleared before the camera moves; the toasts and popups held here come back in finish
		CinematicState.setStage(true)
		Panels.close(true)
		Toasts.setPaused(true)
		Hud.setHidden(true)
	end
	local size = if actor then actor.size else Vector3.new(4, 4, 4)
	local W, H = math.max(size.X, size.Z), size.Y
	local side = if math.random() < 0.5 then -1 else 1
	local move = if actor then actor.move else "Walk"
	local alt = CinematicPerform.altitude(move, H)
	local plinthH = if onStage and actor then CinematicPlinth.height(H) else 0
	local floor = Vector3.zero
	if actor then
		floor = actor.base.Position
	else
		-- a species with no art at all: the words play above the player
		local ch = localPlayer.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		floor = if r and r:IsA("BasePart") then r.Position else floor
	end
	local subject = floor + Vector3.new(0, H / 2 + alt * 0.8 + plinthH, 0)

	local rig: CinematicCamera.Rig? = nil
	local removePlinth: (() -> ())? = nil
	local shape: CinematicSilhouette.Shape? = nil
	-- until finish exists below, an error while the stage is being set still gives everything back
	activeFinish = function(_skipped: boolean)
		if rig then
			rig.release()
		end
		if removePlinth then
			removePlinth()
		end
		if shape then
			shape.destroy()
		end
		if currentCard then
			currentCard.destroy()
			currentCard = nil
		end
	end
	if onStage and model then
		rig = CinematicCamera.take(subject, size, model, plan.total + 5, lowEffects, layout)
	end
	-- It picks its facing now, once: three quarters to wherever the picture is taken from.
	local view = Vector3.new(0, 0, -1) -- level, from the animal towards the camera
	if rig then
		view = Vector3.new(math.sin(rig.yaw), 0, math.cos(rig.yaw))
	elseif camera then
		local v = camera.CFrame.Position - floor
		if Vector3.new(v.X, 0, v.Z).Magnitude > 0.1 then
			view = Vector3.new(v.X, 0, v.Z).Unit
		end
	end
	local base = CFrame.lookAt(floor, floor + view) * CFrame.Angles(0, math.rad(CineTarget.TURN_DEG) * side, 0)
	local params: CinematicPerform.Params? = nil
	local depth = 0 -- how far behind its mark the trick takes it
	if actor and model then
		StandIn.plant(uid, base)
		StandIn.drive(uid, true)
		local fx = RareSetData.get(result.creatureId)
		local revealLen = actor.lengths.Reveal
		local room = if onStage then actor.room else math.min(actor.room, W * 0.6)
		params = {
			move = move, rank = plan.rank, stage = onStage, beats = b, total = plan.total, w = W, h = H, room = room, side = side,
			own = revealLen ~= nil, burst = if revealLen then (fx.burst or revealLen * 0.35) else nil,
			clipEnd = if revealLen then math.min(fx.clipEnd or revealLen, revealLen) else nil, reduced = reduced, stays = false,
		}
		if revealLen == nil then
			depth = if move == "Walk" then room * 1.1 elseif move == "Fly" then H * 0.35 else room * 0.45
		end
		if onStage then
			-- wide enough for the lap it runs behind its mark
			local lap = if move == "Walk" and not revealLen then room * 0.55 else 0
			removePlinth = CinematicPlinth.build(base * CFrame.new(0, 0, lap), W * 0.55 + lap, plinthH, row, not lowEffects)
		end
		if plan.rank >= 3 then
			shape = CinematicSilhouette.new(model)
		end
	end

	g.Enabled = true -- before the card: text can only be measured on a gui that is on
	local card = CinematicCard.open(root :: Frame, spec, scale, vw, layout)
	currentCard = card
	card.layout(layout)
	local grade: ColorCorrectionEffect? = nil
	if onStage and plan.rank >= 6 then
		local e = Instance.new("ColorCorrectionEffect")
		e.Name = "SplatCineGrade"
		e.Parent = Lighting
		grade = e
	end
	CinematicState.setLeft(nil)
	local sg = skipGui :: ScreenGui
	sg.Enabled = onStage
	local skipHolder: GuiObject = skipButton.Parent
	skipHolder.Visible = false

	-- plan, phases: the tame jingle lands on the "Flash" phase. The rest is for the world effects (Fx/RareSetFx).
	Events.client:emit(Events.Names.CinematicStarted, {
		rarity = result.rarity, plan = plan.id, phases = plan.phases, uid = uid, creatureId = result.creatureId, rank = plan.rank, stage = onStage,
		beats = b, total = plan.total, view = view, lift = plinthH + alt, depth = depth, hush = plan.hush, hearts = plan.hearts,
	})
	if jackpot then
		task.delay(b.flash, function()
			local ok, snd = pcall(Audio.play, "Jackpot", 1)
			if not ok or snd == nil then
				pcall(Audio.play, "flashStinger", 1)
			end
		end)
		if not result.preview then
			pcall(function()
				Net.send("ClientEvent", "JackpotShown", string.format("%.1f|%s", Workspace.DistributedGameTime, tostring(result.tier or result.finish)))
			end)
		end
	end

	------------------------------------------------------------------ the one-off beats
	local fov0 = if camera then camera.FieldOfView else 70
	local t0 = os.clock()
	local watched = 0
	local done, skipped, left = false, false, false
	local leftAt = 0
	-- a first Legendary or better ends on its collectible card, which then flies into the Index
	local reward: UnlockCard.Handle? = nil
	local endsOnCard = onStage and result.isNewToIndex == true
	local finished = Instance.new("BindableEvent")
	local conns: { RBXScriptConnection } = {}
	local top = floor + Vector3.new(0, H + alt, 0) -- where the sticker's foot rides

	-- where the HUD's coin bar is, in this gui's design px, so the sticker never lands on it
	local coinPill: Instance? = nil
	local function coinBar(): CinematicLayout.Rect?
		if not coinPill or not coinPill.Parent then
			local at: Instance? = Players.LocalPlayer:FindFirstChild("PlayerGui")
			for _, name in { "SplatUI", "Root", "Coins", "Inner", "Pill" } do
				at = at and at:FindFirstChild(name)
			end
			coinPill = at
		end
		local pill, holder = coinPill, root
		if pill and pill:IsA("GuiObject") and pill.Visible and holder then
			local p, sz = (pill.AbsolutePosition - holder.AbsolutePosition) / scale, pill.AbsoluteSize / scale
			return { x = p.X, y = p.Y, w = sz.X, h = sz.Y }
		end
		return nil
	end

	local function screenOf(at: Vector3): (Vector2, boolean)
		if not camera then
			return Vector2.new(vw * scale / 2, vh * scale / 2), false
		end
		local v = camera:WorldToViewportPoint(at)
		return Vector2.new(v.X, v.Y), v.Z > 0
	end

	-- the exit, once: the card folds, the animal leaps away, the HUD comes back to catch the coins and the pet
	local function leave()
		if left then
			return
		end
		left = true
		if params and CinematicState.wanted(uid) and not luck then
			params.stays = true -- a luck spin wants this very animal next: it keeps standing there
		end
		leftAt = os.clock() - t0
		CinematicState.setLeft(os.clock())
		card.out()
		if removePlinth then
			task.delay(0.2, removePlinth)
		end
		local from = screenOf(subject)
		if endsOnCard and not skipped then
			reward = UnlockCard.show({
				root = root :: Frame, vw = vw, vh = vh, scale = scale, from = from, creatureId = result.creatureId, rarity = spec.rarity, rank = plan.rank,
				tier = spec.tier, name = spec.name, odds = spec.odds, palette = confettiPalette(spec.rarity, spec.luck), sound = sfxOn,
				target = function()
					local b = Hud.buttonObject("index")
					return if b and b.Visible then b else Hud.buttonObject("pets")
				end,
				onLeave = function()
					Hud.setHidden(false)
					Hud.coinBurst(plan.coins, nil, Vector2.new(vw * scale / 2, vh * scale * 0.47))
				end,
			})
			return
		end
		if onStage then
			Hud.setHidden(false)
		end
		task.delay(if onStage then 0.2 else 0.05, function()
			Hud.coinBurst(plan.coins, nil, from)
			if result.penFull ~= true and not (params and params.stays) then
				flyHome(subject + Vector3.new(0, H * 0.4, 0))
			end
		end)
	end

	local once: { { t: number, fn: () -> () } } = {}
	local function at(t: number, fn: () -> ())
		table.insert(once, { t = t, fn = fn })
	end
	at(plan.ui.ribbon, card.ribbon)
	at(plan.ui.name, card.name)
	at(plan.ui.word, card.word)
	if luck and model then
		CinematicState.showTier(uid)
		-- cine1: the pet turns Gold, Rainbow or Cosmic here, in the light of the flash, as its word lands
		at(plan.ui.word, function()
			model:SetAttribute("LuckTier", luck)
			pcall(PetDress.still, model, result.creatureId, "Meadow", result.finish, 0)
			TierFx.set(model, luck)
			TierFx.burst(model, luck)
		end)
	end
	at(plan.ui.stamp, card.stamp)
	at(plan.ui.odds, card.odds)
	at(plan.ui.income, card.income)
	if plan.ui.shine then
		at(plan.ui.shine, card.shine)
	end
	if plan.confetti > 0 then
		at(plan.ui.confetti or b.flash, function()
			local px = screenOf(subject)
			Motion.confetti(px, plan.confetti, confettiPalette(spec.rarity, spec.luck), { spread = if onStage then 1.2 else nil })
		end)
	end
	if onStage then
		-- a breath of the tier's light over the picture, never a white-out
		at(b.flash, function()
			Motion.flash(row.glow, 0.16 + 0.05 * (plan.rank - 5), 0.4)
			LensPaint.burst(root :: Frame, vw, vh, plan.rank, RareSetData.get(result.creatureId).paints)
		end)
	end
	if result.source == "Alpha" then
		at(b.hero, function()
			Motion.confetti((screenOf(subject)), 24, { Theme7.accent.gold.top, Theme7.accent.gold.bottom, 0xFFFFFF })
		end)
	end
	if sfxOn then
		for _, c in plan.cues do
			at(c[1], function()
				Audio.play(c[2], c[3])
			end)
		end
	end
	at(b.out, function()
		leave()
	end)
	table.sort(once, function(x, y)
		return x.t < y.t
	end)
	local nextOnce = 1

	local function finish(bySkip: boolean)
		if done then
			return
		end
		done = true
		activeFinish = nil
		skipped = skipped or bySkip
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_NAME)
		end)
		for _, c in conns do
			c:Disconnect()
		end
		leave() -- a cut that never reached the exit still pays out and puts the HUD back
		if rig then
			rig.release()
		elseif plan.camera == "Nod" and camera then
			camera.FieldOfView = fov0
		end
		if grade then
			grade:Destroy()
		end
		if shape then
			shape.destroy()
		end
		FxScreen.clear()
		card.destroy()
		if currentCard == card then
			currentCard = nil
		end
		skipHolder.Visible = false
		sg.Enabled = false
		if not reward then
			g.Enabled = false
			if onStage then
				CinematicState.setStage(false)
				Toasts.setPaused(false)
			end
		end
		if params and params.stays then
			StandIn.drive(uid, false)
		end
		dropStage(uid)
		CinematicState.release(uid, result.wildUid)
		if not result.preview then
			Net.send("ClientEvent", if skipped then "CinematicSkipped" else "CinematicShown", ClientEvents.cinematic(watched, result.rarity))
		end
		Events.client:emit(Events.Names.CinematicEnded, { rarity = result.rarity, skipped = skipped })
		finished:Fire()
	end
	activeFinish = finish

	table.insert(conns, skipButton.Activated:Connect(function()
		if skipHolder.Visible and not skipped then
			skipped = true
			if actor then
				local r = actor.rig -- its clip jumps with the clock: fade from the pose it is in
				r.from, r.fromT, r.mix = r.last, r.lastT, 0
			end
			leave()
		end
	end))
	table.insert(conns, localPlayer.CharacterRemoving:Connect(function()
		finish(true)
	end))

	------------------------------------------------------------------ every frame
	local lastW, lastH = vw, vh
	local cutFrom = base
	local function step(dt: number)
		if done then
			return
		end
		local t = os.clock() - t0
		watched = math.min(t, plan.total)
		-- after a skip the clock jumps to the exit and runs from there
		local pt = t
		if skipped then
			pt = b.out + (t - leftAt)
		end
		if pt >= plan.total or (model ~= nil and not alive(model)) then
			finish(skipped)
			return
		end
		vw, vh, scale = fitScreen()
		if vw ~= lastW or vh ~= lastH then
			lastW, lastH = vw, vh -- the phone was turned
			layout = measureLayout()
			card.layout(layout)
		end
		while nextOnce <= #once and pt >= once[nextOnce].t do
			local fn = once[nextOnce].fn
			nextOnce += 1
			if not skipped then
				fn()
			end
		end
		local f = CinematicTimeline.sample(plan, pt)

		-- the animal
		local lean = Vector3.zero
		local hop = 0
		if params and actor then
			local q = CinematicPerform.sample(params, pt)
			local lift = plinthH * math.clamp((pt / math.max(b.wind, 0.01) - 0.3) / 0.5, 0, 1)
			if params.stays then
				lift *= 1 - math.clamp((pt - b.out - 0.15) / 0.25, 0, 1) -- the plinth sinks under it and it stays
			end
			local place = base * CFrame.new(q.x, q.y + lift, -q.f) * CFrame.Angles(0, q.yaw, 0)
			if q.pitch ~= 0 or q.roll ~= 0 then
				-- loops and rolls turn about the middle of the body, not its feet
				local mid = CFrame.new(0, H / 2, 0)
				place = place * mid * CFrame.Angles(q.pitch, 0, q.roll) * mid:Inverse()
			end
			if skipped then
				place = cutFrom:Lerp(place, math.clamp((t - leftAt) / 0.15, 0, 1)) -- cut mid-trick: glide to the exit
			else
				cutFrom = place
			end
			local gy: number? = nil
			local gp: number? = nil
			if q.glance > 0.01 and camera and not params.own then
				local v = place:PointToObjectSpace(camera.CFrame.Position) - Vector3.new(0, H * 0.75, 0)
				gy = math.clamp(math.atan2(-v.X, -v.Z), -0.7, 0.7) * q.glance
				gp = math.clamp(math.atan2(v.Y, math.sqrt(v.X * v.X + v.Z * v.Z)), -0.25, 0.25) * q.glance
			end
			local clip = CinematicPerform.clip(params, actor.lengths, pt)
			RareSetClip.pose(actor.rig, place, if clip then clip.name else nil, if clip then clip.t else 0, {
				tall = q.tall, scale = q.scale, glanceYaw = gy, glancePitch = gp, dt = dt,
			})
			hop = q.y - alt
			local mv = base:VectorToWorldSpace(Vector3.new(q.x, 0, -q.f))
			lean = mv * 0.3 + Vector3.new(0, hop * 0.22, 0)
			if shape then
				local rim = if f.rim then (Theme7.rarity :: any)[f.rim].glow else row.glow
				shape.set(f.silhouette, f.glint, rim)
			end
		end

		-- the picture
		if rig then
			local function ease(x: number): number
				local k = math.clamp(x, 0, 1)
				return k * k * (3 - 2 * k)
			end
			local blend = math.min(ease(pt / 0.55), 1 - ease((pt - b.out - 0.08) / math.max(plan.total - b.out - 0.1, 0.1)))
			rig.step(dt, t, f, layout, blend, lean)
		elseif plan.camera == "Nod" and camera and not reduced then
			camera.FieldOfView = fov0 + f.fovDelta
		end
		if plan.rank >= 3 then
			FxScreen.setVignette(f.vignette)
			FxScreen.setEdge(row.glow, f.edge)
		end
		if grade then
			grade.Saturation = -CinematicStyle.drain * f.drain
		end

		-- the sticker rides above the head; the stage's pieces have their own places
		if not onStage then
			local px, front = screenOf(top + Vector3.new(0, math.max(hop, 0) * 0.5 + 0.35, 0))
			local x, y = CinematicLayout.sticker(px.X / scale, px.Y / scale, front, card.width, card.height, vw, vh, touchTop, coinBar())
			card.place(x, y)
		else
			skipHolder.Visible = f.skipAvailable and not skipped
			skipHolder.Position = UDim2.fromOffset(layout.skip.x, layout.skip.y)
		end
	end

	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("Cinematics step: " .. tostring(err))
			finish(true)
		end
	end)
	local guard = task.delay(plan.total + 4, finish, true) -- watchdog: the camera and the HUD always come back
	if not done then
		finished.Event:Wait()
	end
	pcall(task.cancel, guard)
	finished:Destroy()
	if reward then
		reward.wait() -- it ends by itself (or by a tap); then the screen is the player's again
		g.Enabled = false
		CinematicState.setStage(false)
		Toasts.setPaused(false)
	end
end

local function loop()
	-- A reveal owns the centre of the screen through the presentation queue. It waits for a card that is up (the card
	-- keeps its read time) and nothing else starts until the last queued reveal has played.
	Present.hold("cinematic")
	while true do
		local item = CinematicQueue.pop(queue)
		if not item then
			break
		end
		local ok, err = pcall(runOne, item)
		if not ok then
			warn("Cinematics: " .. tostring(err))
			if activeFinish then
				pcall(activeFinish, true)
				activeFinish = nil
			end
			pcall(function()
				RunService:UnbindFromRenderStep(RENDER_NAME)
			end)
			-- it may have failed before it could tidy up after itself
			CinematicState.setStage(false)
			CinematicState.release(item.uid, item.payload.wildUid)
			dropStage(item.uid)
			BlasterLink.unlock("cinematic")
			CameraLease.release("cinematic")
			Hud.setHidden(false)
			Toasts.setPaused(false)
			FxScreen.clear()
			if gui then
				gui.Enabled = false
			end
			if skipGui then
				skipGui.Enabled = false
			end
		end
		currentUid = nil
		task.wait(CinematicStyle.gap)
	end
	running = false
	Present.release("cinematic")
end

------------------------------------------------------------------------ public API
-- Queues one tame. Safe to call twice for the same uid (the Blaster may forward TameResult too).
-- `approved`: the caller has already run RevealPolicy (UI.client, the Panels hooks). A bare call (BlasterController's
-- forward of the same TameResult) is dropped once the UI owns reveals, so it cannot skip the panel-open deferral.
local uiOwnsReveals = false
function Cinematics.setUiOwnsReveals(on: boolean)
	uiOwnsReveals = on
end

function Cinematics.play(result: any, approved: boolean?)
	if not RevealPolicy.mayPlay(uiOwnsReveals, approved) then
		return
	end
	if type(result) ~= "table" or type(result.uid) ~= "string" then
		return
	end
	local rarity = Config.RarityById[result.rarity]
	if not rarity then
		return
	end
	StandIn.link(result.uid, result.wildUid)
	if not CinematicQueue.push(queue, result.uid, rarity.rank, result) then
		return
	end
	CinematicState.claim(result.uid, result.wildUid)
	-- the server takes the real one away any moment now: our copy of it goes up at once and idles until its turn
	local real = StandIn.findReal(result.uid)
	if real then
		remember(result.uid, real)
		if takeStage(result.uid, result.creatureId, nil, false) then
			local uid = result.uid
			task.delay(45, function()
				if not Cinematics.isShowing(uid) then
					dropStage(uid) -- one that never got its turn does not stand there for ever
				end
			end)
		end
	end
	if not running then
		running = true -- set before spawning so a second play() in the same frame cannot start a second loop
		task.spawn(loop)
	end
end

-- Vertical span of the ribbon in design px while it is on screen, else nil (the unlock ribbon stacks around it).
function Cinematics.cardSpan(): CardLayout.Span?
	local s = if currentCard then currentCard.span() else nil
	if not s then
		return nil
	end
	local k = if rootScale then rootScale.Scale else 1
	return { top = s.top / k, bottom = s.bottom / k }
end

function Cinematics.isPlaying(): boolean
	return running or CinematicQueue.size(queue) > 0
end

-- Where a creature was last seen (position, size), so its popup can put a copy of it back there.
function Cinematics.lastSeen(uid: string): (Vector3?, Vector3?)
	local snap = snaps[uid] or snaps[StandIn.wildOf(uid)]
	if snap and os.clock() - snap.at <= CineTarget.SNAP_MAX_AGE then
		return snap.pos, snap.size
	end
	return nil, nil
end

-- True while this creature's reveal is playing or waiting.
function Cinematics.isShowing(uid: string?): boolean
	if uid == nil then
		return false
	end
	if running and currentUid == uid then
		return true
	end
	for _, it in queue.items do
		if it.uid == uid then
			return true
		end
	end
	return false
end

Celebrations.init()
Celebrations.setCardProbe(Cinematics.cardSpan)
Celebrations.setBusyProbe(Cinematics.isPlaying)

return Cinematics
