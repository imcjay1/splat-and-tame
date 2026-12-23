--!strict
-- The one walk-up prompt (pass 9). Every ProximityPrompt in the game is styled through PromptUi.style: the engine draws
-- nothing, and ONE Paintbox card docks at the bottom centre, above the XP bar (between the thumbs on a phone), for the
-- nearest and most relevant prompt in reach (PromptModel.select). Only that prompt holds the E key and the gamepad X
-- button, so a key press can never fire a prompt the player cannot see. Touch taps (and holds) the card.
--   * an ordinary prompt: the thing's 3D icon, the verb over the object, the cost (prompt attribute PromptCost, red
--     while short: PromptReady false), the key block, and a gold hold bar when the action holds;
--   * a gate (prompt attribute PromptKind "Gate" and StageId): the gate approach card. The island and stage with the
--     stage badge, the cost on a bar, the reward strip (the next stage's silhouettes with their rarity, the features
--     it unlocks, the pet slot), the time to afford it, and one action: green "Hold to open" when ready, else the
--     A4 progress button with the hint that unblocks it.
-- The card waits behind every centre moment (Present) and never shows over an open panel (Panels turns the prompt
-- service off). Layout and selection are PromptModel (Lune-tested). Roblox runtime.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Present = require(script.Parent.Present)
local PromptModel = require(script.Parent.PromptModel)
local Silhouette = require(script.Parent.Silhouette)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))
local PaintLayout = require(Onboarding:WaitForChild("PaintLayout"))

local PromptUi = {}

local T = Theme7
local C = T.colours
local CP = Copy.promptUi
local Config = Deps.Config
local player = Players.LocalPlayer

------------------------------------------------------------------------ what a prompt is
local STAND_ICONS = { FireRate = "stat_firerate", PaintStrength = "stat_paint", BlasterRange = "stat_range", PenSpace = "pen" } :: { [string]: string }

-- The prompt's kind (PromptModel.KIND_WEIGHT) and 3D icon: attributes PromptKind and PromptIcon on the prompt or an
-- ancestor win; otherwise they are read from the tag of what the prompt sits on.
local function lookOf(prompt: ProximityPrompt): (string, string)
	local kind = prompt:GetAttribute("PromptKind")
	local icon = prompt:GetAttribute("PromptIcon")
	local node: Instance? = prompt.Parent
	local CS = game:GetService("CollectionService")
	for _ = 1, 6 do
		if not node or (type(kind) == "string" and type(icon) == "string") then
			break
		end
		if type(icon) ~= "string" and type(node:GetAttribute("PromptIcon")) == "string" then
			icon = node:GetAttribute("PromptIcon")
		end
		local k, i: string? = nil, nil
		if CS:HasTag(node, "SkillShrine") then
			k, i = "Shrine", "skills"
		elseif CS:HasTag(node, "FusionForge") then
			k, i = "Forge", "fuse"
		elseif CS:HasTag(node, "UpgradeStand") then
			local id = node:GetAttribute("UpgradeId")
			k, i = "Stand", if type(id) == "string" then STAND_ICONS[id] or "upgrade" else "upgrade"
		elseif CS:HasTag(node, "StageChest") or CS:HasTag(node, "BonusChest") then
			k, i = "Chest", "chest"
		elseif CS:HasTag(node, "DailyGiftChest") then
			k, i = "Daily", "daily"
		elseif CS:HasTag(node, "StageGate") then
			k, i = "Gate", "gate"
		elseif CS:HasTag(node, "EggStand") or CS:HasTag(node, "EggAltar") then
			k, i = "Egg", "egg"
		elseif CS:HasTag(node, "RebirthStand") then
			k, i = "Rebirth", "rebirth"
		elseif CS:HasTag(node, "IndexBoard") then
			k, i = "Index", "index"
		elseif node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then
			k, i = "Player", "medal" -- another player's card prompt (Social)
		end
		if k then
			kind = if type(kind) == "string" then kind else k
			icon = if type(icon) == "string" then icon else i
		end
		node = node.Parent
	end
	return if type(kind) == "string" then kind else "Other", if type(icon) == "string" then icon else "info"
end

local function worldPos(prompt: ProximityPrompt): Vector3?
	local p = prompt.Parent
	if p and p:IsA("Attachment") then
		return p.WorldPosition
	elseif p and p:IsA("BasePart") then
		return p.Position
	elseif p and p:IsA("Model") then
		return p:GetPivot().Position
	end
	return nil
end

------------------------------------------------------------------------ registry and keys
type Reg = { id: string, gate: string?, prompt: ProximityPrompt, key: Enum.KeyCode, pad: Enum.KeyCode }
local reg: { [ProximityPrompt]: Reg } = {}
local shown: { [ProximityPrompt]: boolean } = {}
local current: ProximityPrompt? = nil
local nextId = 0
local started = false

-- Only the chosen prompt owns the keys (AlwaysShow lets every prompt in reach report itself; without this every one
-- of them would fire on E).
local NO_KEY: Enum.KeyCode = (Enum.KeyCode :: any).Unknown

local function giveKeys(prompt: ProximityPrompt, on: boolean)
	local r = reg[prompt]
	if not r then
		return
	end
	prompt.KeyboardKeyCode = if on then r.key else NO_KEY
	prompt.GamepadKeyCode = if on then r.pad else NO_KEY
end

------------------------------------------------------------------------ the dock
local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local view: { holder: GuiObject, prompt: ProximityPrompt, kind: string, full: boolean, refresh: (() -> ())?, hold: () -> Frame?, key: string,
	conns: { RBXScriptConnection }, stageId: any, openedAt: number, holds: boolean }? = nil
local showingFns: { (boolean) -> () } = {}

local OPTS = { quest = true, utility = 4, players = true }

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui :: ScreenGui, root :: Frame
	end
	-- the HUD's own frame (CoreUISafeInsets, under Roblox's top bar), so Layout.hud's XP bar rect is where it is drawn
	local g = Ui.make("ScreenGui", {
		Name = "SplatPrompt", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 19, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- over the HUD (10, 15), under the panels (20)
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

-- 23 Dec: on some stages an egg altar is in reach from a price stand, and both cards dock at the bottom centre: the prompt
-- covered the stand's card. It now stands on top of it. `top`: the other card's top edge, nil when there is none.
local lifted = 0
function PromptUi.standOn(top: number?)
	local v, r = view, root
	local want = 0
	if top and v and r and v.holder.Parent then
		local h = v.holder.AbsoluteSize.Y
		local y = v.holder.AbsolutePosition.Y + lifted -- where it docks by itself
		want = PromptModel.lift(y, h, top)
	end
	if r and want ~= lifted then
		lifted = want
		r.Position = UDim2.fromOffset(0, -want)
	end
end

local function inputKind(): string
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "touch"
	elseif string.find(last.Name, "Gamepad", 1, true) then
		return "gamepad"
	end
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "touch" else "keyboard"
end

local function dockCtx(): PromptModel.DockCtx
	local g, r = ensure()
	local a = g.AbsoluteSize
	local touch = UserInputService.TouchEnabled
	local info = Layout.compute(math.max(a.X, 1), math.max(a.Y, 1), touch, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local hud = Layout.hud(info, 6, OPTS)
	local z = Layout.phoneZones(info)
	return {
		viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = PromptModel.xpClearTop(hud.xp, hud.xpScale),
		stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
	}
end

local function keyBlock(parent: Instance, r: PromptModel.Rect, prompt: ProximityPrompt, z: number): Frame
	local reg0 = reg[prompt]
	local kind = inputKind()
	local text = PromptModel.glyph(kind, if reg0 then reg0.key.Name else "E", if reg0 then reg0.pad.Name else "ButtonX", CP.tap)
	local key = Paint.block(parent, {
		name = "Key", ramp = "gold", size = UDim2.fromOffset(r.w, r.h - T.edge.chip), position = UDim2.fromOffset(r.x, r.y),
		radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip, zindex = z,
	})
	Paint.text(key.face, { text = text, token = if #text > 1 then "label" else "heading", colour = C.ink, size = UDim2.fromScale(1, 1), zindex = z + 2 })
	return key.holder
end

-- Tapping (and holding) the card works the prompt on touch; a mouse click works it too.
local function tapArea(parent: GuiObject, prompt: ProximityPrompt, z: number): TextButton
	local btn = Ui.make("TextButton", { Name = "Tap", BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = z, AutoButtonColor = false }, parent)
	btn.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldBegin()
		end
	end)
	btn.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldEnd()
		end
	end)
	return btn
end

-- An ordinary prompt card.
local function buildCard(parent: Frame, prompt: ProximityPrompt, kind: string, icon: string): (GuiObject, Frame?)
	local ctx = dockCtx()
	local cost = prompt:GetAttribute("PromptCost")
	local hasCost = type(cost) == "number" and cost > 0
	local holds = prompt.HoldDuration > 0.05
	local R = PromptModel.card(ctx, hasCost, holds)
	local block = Paint.block(parent, {
		name = "PromptCard", ramp = "plate", size = UDim2.fromOffset(R.card.w, R.card.h), position = UDim2.fromOffset(R.card.x, R.card.y),
		radius = T.component.hudPlate.radius, outline = T.outline.normal, edge = PromptModel.EDGE, zindex = 2, bevel = false,
	})
	local face = block.face
	-- the 3D icon on a paper tile
	local tile = Paint.block(face, {
		name = "IconTile", ramp = "paper", size = UDim2.fromOffset(R.icon.w, R.icon.h - T.edge.chip), position = UDim2.fromOffset(R.icon.x, R.icon.y),
		radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip, zindex = 4, bevel = false,
	})
	local ic = Paint.icon(tile.face, icon, math.floor(R.icon.w * 0.78), 6)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	Paint.text(face, { name = "Verb", text = prompt.ActionText, token = "heading", onColour = true, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.verb.w, R.verb.h), position = UDim2.fromOffset(R.verb.x, R.verb.y), zindex = 5 })
	Paint.text(face, { name = "Object", text = prompt.ObjectText, token = "label", colour = T.accent.grey.top, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.object.w, R.object.h), position = UDim2.fromOffset(R.object.x, R.object.y), zindex = 5 })
	if R.cost and hasCost then
		local ready = prompt:GetAttribute("PromptReady") ~= false
		local chip = Paint.chip(face, Format.coins(cost :: number), if ready then "gold" else "plate", {
			icon = "coin", position = UDim2.fromOffset(R.cost.x, R.cost.y), height = R.cost.h, zindex = 5,
			textColour = if ready then nil else PaintLayout.RED_ON_DARK,
		})
		chip.holder.Name = "Cost"
	end
	keyBlock(face, R.key, prompt, 5)
	local fill: Frame? = nil
	if R.hold then
		local track = Paint.make("Frame", { Name = "HoldTrack", BackgroundColor3 = Paint.rgb(C.plateEdge), BorderSizePixel = 0,
			Size = UDim2.fromOffset(R.hold.w, R.hold.h), Position = UDim2.fromOffset(R.hold.x, R.hold.y), ZIndex = 5, Active = false }, face)
		Paint.corner(track, 999)
		local f = Paint.make("Frame", { Name = "Fill", BackgroundColor3 = Paint.rgb(T.accent.gold.base), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 6, Active = false }, track) :: Frame
		Paint.corner(f, 999)
		fill = f
	end
	tapArea(face, prompt, 9)
	return block.holder, fill
end

------------------------------------------------------------------------ the gate approach card
local loggedGate: { [string]: boolean } = {}
local fullSeen: { [string]: boolean } = {} -- gates whose full approach card has shown this session

local function gateData(stageId: string): any?
	local state = ClientState.get()
	local stage = Deps.stages.byId[stageId]
	if not state or not stage then
		return nil
	end
	local coins = ClientState.coinsNow()
	local gate = Deps.StageModel.gateView(state, stage, coins, { creatures = Config.Creatures, rarityById = Config.RarityById })
	local preview = Deps.StageModel.preview(stage, Config.CreatureById, Config.RarityById)
	local features = {}
	for _, f in Config.Unlocks do
		if f.lock == "Stage" and f.stage == stage.order then
			table.insert(features, f.id)
		end
	end
	local slot = false
	for _, r in stage.firstEntry or {} do
		if r.kind == "PetSlot" then
			slot = true
		end
	end
	local rate = state.incomePerSecond or 0
	local island = Config.IslandById[stage.island]
	return {
		stage = stage, gate = gate, preview = preview, features = features, slot = slot, rate = rate,
		islandName = if island then island.displayName else "", state = PromptModel.gateState(gate),
		seconds = PromptModel.timeToAfford(coins, gate.cost, rate),
	}
end

-- Another route to a gate's coins (Stage Stamps, built by another pass): fn(stageId) -> "catch 2 species here for a
-- stamp" or nil. Nothing is set until that feature lands; the hint then names it after the income ETA.
local gateAlternative: ((string) -> string?)? = nil
function PromptUi.setGateAlternative(fn: ((string) -> string?)?)
	gateAlternative = fn
end

-- The stamp route (Stage Stamps, docs/retention9.md R5): a stamp on the stage the player stands on pays part of the next
-- gate, so the gate card's next step offers it while that stamp is still to earn: "..., or catch 2 more species here
-- for a stamp". UI/StageStamps answers from the same Logic the server pays with.
gateAlternative = function(_stageId: string): string?
	local mod = script.Parent:FindFirstChild("StageStamps")
	if not mod then
		return nil
	end
	local ok, SS = pcall(require, mod)
	if not ok or type(SS) ~= "table" then
		return nil
	end
	local hint = (SS :: any).nextHint(nil, nil)
	if type(hint) ~= "table" or hint.stamped or (hint.need or 0) <= 0 then
		return nil
	end
	return (SS :: any).hintText(hint)
end

-- The other faster routes for a long wait (PromptModel.gateNext): a quest or achievement reward, an income upgrade, a
-- rebirth. Each is a ready sentence or nil. Optional modules are looked up lazily so the card never breaks without them.
local function optional(parent: Instance?, name: string): any
	local mod = parent and parent:FindFirstChild(name)
	if not mod then
		return nil
	end
	local ok, m = pcall(require, mod)
	return if ok and type(m) == "table" then m else nil
end

local function taskRoute(state: any): string?
	local QA = optional(script.Parent, "QuestAdapter")
	if QA then
		local ok, view = pcall(QA.view)
		if ok and type(view) == "table" then
			for _, r in view.rows or {} do
				if r.done and not r.expired then
					return CP.route.claimQuest
				end
			end
			for _, r in view.rows or {} do
				if not r.expired and (r.ratio or 0) >= 0.75 then
					return CP.route.finishQuest
				end
			end
		end
	end
	local shared = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
	local AL = optional(shared and shared:FindFirstChild("Logic"), "Achievements")
	local list = Config.Achievements and Config.Achievements.list
	if AL and list then
		local claimed = if type(state.achievements) == "table" and type(state.achievements.claimed) == "table" then state.achievements.claimed else {}
		local ok, all = pcall(function()
			return AL.all(list, AL.metrics(state, nil), claimed)
		end)
		if ok and type(all) == "table" then
			for _, st in all do
				if st.state == "ready" then
					return CP.route.claimAchievement
				end
			end
		end
	end
	return nil
end

local function upgradeRoute(state: any): string?
	-- Pen Space raises income only while the pen is full
	local pen = if type(state.pen) == "table" then #state.pen else 0
	local cap = state.penCapacity or math.huge
	if pen >= cap then
		local lvl = (state.upgrades and state.upgrades.PenSpace) or 1
		local u = Config.UpgradeById and Config.UpgradeById.PenSpace
		local max = if u then u.maxLevel else nil
		if max == nil or lvl < max then
			return CP.route.penSpace
		end
	end
	local TC = optional(script.Parent.Parent:FindFirstChild("StatTree"), "TreeController")
	if TC and TC.pointsLeft then
		local ok, n = pcall(TC.pointsLeft)
		if ok and type(n) == "number" and n > 0 then
			return CP.route.skillPoint
		end
	end
	return nil
end

local function rebirthRoute(state: any, d: any): string?
	local Locks = optional(script.Parent, "Locks")
	if Locks and Locks.isLocked and Locks.isLocked("Rebirth") then
		return nil
	end
	local PM2 = optional(script.Parent, "PanelModels")
	if not PM2 then
		return nil
	end
	local ok, rb = pcall(PM2.rebirth, state, Config.Economy, Deps.rebirthCosts)
	if not ok or type(rb) ~= "table" or not rb.canAfford then
		return nil
	end
	if not PromptModel.rebirthShortens(d.gate.coins, d.gate.cost, d.rate, rb.multiplier, rb.nextMultiplier) then
		return nil
	end
	return Copy.render(CP.route.rebirth, { mult = PromptModel.multText(rb.nextMultiplier / rb.multiplier) })
end

-- The hint, and the small line under it (the income time when a faster route leads; see PromptModel.gateNext).
local function hintFor(d: any): (string, string?)
	if d.state == "coins" then
		local alt: string? = nil
		if gateAlternative then
			local ok, res = pcall(gateAlternative :: any, d.stage.id)
			alt = if ok and type(res) == "string" then res else nil
		end
		local routes: { [string]: string? } = { stamp = alt }
		if d.seconds == nil or d.seconds > PromptModel.LONG_ETA then
			local state = ClientState.get() or {}
			routes.task = taskRoute(state)
			routes.upgrade = upgradeRoute(state)
			routes.rebirth = rebirthRoute(state, d)
		end
		return PromptModel.gateNext(Format.coins(math.max(0, d.gate.cost - d.gate.coins)), d.seconds, routes, CP)
	end
	if d.state == "ready" then
		return CP.ready
	elseif d.state == "blocked" then
		return PromptModel.hint(d.gate.reqs, CP.hint, {
			island = function(id: string): string?
				local i = Config.IslandById[id]
				return if i then i.displayName else nil
			end,
			upgrade = function(id: string): string?
				local u = Config.UpgradeById[id]
				return if u then u.displayName else nil
			end,
		}) or CP.ready
	end
	return PromptModel.affordText(d.seconds, CP.time)
end

-- Keep a gate prompt's readiness, hold and cost current, whichever card shows it (the compact prompt reads PromptCost
-- and PromptReady; Gates reads PromptReady before it asks the server).
local function syncGatePrompt(prompt: ProximityPrompt, stageId: string)
	local d = gateData(stageId)
	if not d then
		return
	end
	prompt:SetAttribute("PromptReady", d.state == "ready")
	prompt:SetAttribute("PromptCost", d.gate.cost)
	prompt.HoldDuration = PromptModel.gateHold(d.state)
	-- the compact card says so too (QA pass 9 m5: it read "Open gate" with a bare E, so a hold looked like a tap)
	prompt.ActionText = if d.state == "ready" then CP.holdToOpen else CP.gateAction
end

-- Pass 11 QA2: "Hold to open" as a picture: a thick ring with a filled dot in it (press here and keep pressing). The
-- button's gold hold fill shows the hold itself.
local function holdRing(parent: Instance, size: number, z: number): Frame
	local ring = Paint.make("Frame", { Name = "HoldRing", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, ZIndex = z, Active = false }, parent)
	Paint.corner(ring, 999)
	Paint.make("UIStroke", { Thickness = math.max(3, math.floor(size * 0.12)), Color = Color3.new(1, 1, 1) }, ring)
	local dot = Paint.make("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.42, 0.42), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = z, Active = false }, ring)
	Paint.corner(dot, 999)
	Paint.stroke(dot, T.outline.thin, C.ink)
	pcall(Motion.breathe, ring, { peak = 1.12, period = 1.1 })
	return ring
end

local function rewardTile(parent: Instance, t: PromptModel.RewardTile, size: number, order: number)
	local tile = Paint.make("Frame", { Name = "Reward", Size = UDim2.fromOffset(size, size), BackgroundColor3 = Paint.rgb(C.paperWell),
		BorderSizePixel = 0, LayoutOrder = order, ZIndex = 6 }, parent)
	Paint.corner(tile, T.radius.chip)
	if t.kind == "creature" then
		local look = (T.rarity :: any)[t.rarity or "Common"] or T.rarity.Common
		-- the rarity is the tile's 2 px line and its corner dot: what kind of find waits behind the gate
		Paint.stroke(tile, T.outline.thin, look.base)
		Silhouette.draw(tile, Config.Icons, Config.CreatureById[t.id], { Size = UDim2.fromScale(0.82, 0.82), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 7, transparency = 0.2 })
		-- the dot sits inside the tile's corner, so the strip's drawn edge is only the tile's 2 px line (PromptModel)
		local dot = Paint.make("Frame", { Name = "Rarity", Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 3),
			BackgroundColor3 = Paint.rgb(look.base), BorderSizePixel = 0, ZIndex = 8 }, tile)
		Paint.corner(dot, 999)
		Paint.stroke(dot, T.outline.thin, C.ink)
	else
		Paint.stroke(tile, T.outline.thin, C.ink)
		local key = if t.kind == "petSlot" then "pets" else ((PaintLayout.featureLooks :: any)[t.id] or { icon = "unlock" }).icon
		local ic = Paint.icon(tile, key, math.floor(size * 0.8), 7)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		if t.kind == "petSlot" then
			Paint.text(tile, { text = CP.petSlot, token = "label", colour = T.accent.green.onLight, size = UDim2.fromOffset(size, 14),
				position = UDim2.new(0, 0, 1, -14), zindex = 8 })
		end
	end
end

local function buildGate(parent: Frame, prompt: ProximityPrompt, stageId: string): (GuiObject, () -> Frame?, () -> ())
	local ctx = dockCtx()
	local R = PromptModel.gateCard(ctx)
	local d = gateData(stageId)
	local block = Paint.block(parent, {
		name = "GateCard", ramp = "paper", size = UDim2.fromOffset(R.card.w, R.card.h), position = UDim2.fromOffset(R.card.x, R.card.y),
		radius = T.radius.card, outline = T.outline.normal, edge = PromptModel.EDGE, zindex = 2, bevel = false,
	})
	local face = block.face
	local stage = if d then d.stage else Deps.stages.byId[stageId]
	-- the stage badge: gold, the stage number in the hero face
	local badge = Paint.block(face, {
		name = "Badge", ramp = "gold", size = UDim2.fromOffset(R.badge.w, R.badge.h - T.edge.chip), position = UDim2.fromOffset(R.badge.x, R.badge.y),
		radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip, zindex = 5,
	})
	Paint.text(badge.face, { text = tostring(if stage then stage.index else ""), token = "heading", colour = C.ink, size = UDim2.fromScale(1, 1), zindex = 7 })
	-- pass 11 QA2: while the wordless tutorial runs the card is pictures and numbers: no kicker, no stage name, and the
	-- hint lines keep only their numbers (TutorialText)
	local wordless = FeatureGateClient.wordless() -- pass 11 QA3: gate cards stay wordless to stage 3
	if R.island and d and not wordless then
		Paint.text(face, { name = "Island", text = Copy.render(CP.gateKicker, { island = d.islandName, n = d.stage.index }), token = "label", colour = C.inkSoft,
			align = Enum.TextXAlignment.Left, size = UDim2.fromOffset(R.island.w, R.island.h), position = UDim2.fromOffset(R.island.x, R.island.y), zindex = 5 })
	end
	Paint.text(face, { name = "Stage", text = if stage and not wordless then stage.displayName else "", token = "heading", colour = C.ink, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.name.w, R.name.h), position = UDim2.fromOffset(R.name.x, R.name.y), zindex = 5 })
	local timeLabel: TextLabel? = nil
	if R.time then
		local chip = Paint.make("Frame", { Name = "Time", Size = UDim2.fromOffset(R.time.w, R.time.h), Position = UDim2.fromOffset(R.time.x, R.time.y),
			BackgroundColor3 = Paint.rgb(C.paperWell), BorderSizePixel = 0, ZIndex = 5 }, face)
		Paint.corner(chip, T.radius.chip)
		Paint.stroke(chip, T.outline.thin, C.ink)
		local ic = Paint.icon(chip, "clock", R.time.h - 8, 6)
		ic.Position = UDim2.fromOffset(4, 4)
		timeLabel = Paint.text(chip, { name = "Label", text = "", token = "label", colour = C.ink, size = UDim2.new(1, -(R.time.h + 4), 1, 0), position = UDim2.fromOffset(R.time.h, 0), zindex = 6 })
	end
	-- the cost and its bar (PC and tablet)
	local costLabel: TextLabel? = nil
	local bar: any = nil
	if R.cost and R.bar then
		local ic = Paint.icon(face, "coin", R.cost.h, 6)
		ic.Position = UDim2.fromOffset(R.cost.x, R.cost.y)
		local l = Ui.text({ Name = "Cost", text = "", font = "hero", size = T.type("button", ctx.form), colour = C.ink, outline = false, align = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(R.cost.w - R.cost.h - 6, R.cost.h), Position = UDim2.fromOffset(R.cost.x + R.cost.h + 6, R.cost.y), fit = true, ZIndex = 6 }, face)
		costLabel = l
		bar = Ui.progress(face, { ratio = 0, variant = "gold", height = R.bar.h, stripes = true, stroke = T.outline.thin })
		bar.frame.Position = UDim2.fromOffset(R.bar.x, R.bar.y)
		bar.frame.Size = UDim2.fromOffset(R.bar.w, R.bar.h)
		bar.frame.ZIndex = 6
	end
	-- the reward strip
	local strip = Paint.make("Frame", { Name = "Rewards", BackgroundTransparency = 1, Size = UDim2.fromOffset(R.strip.w, R.strip.h), Position = UDim2.fromOffset(R.strip.x, R.strip.y), ZIndex = 5 }, face)
	Paint.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, R.tileGap), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = if R.compact then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left }, strip)
	local tiles: { GuiObject } = {}
	if d then
		for i, t in PromptModel.rewardTiles(d.preview, d.features, d.slot, R.tiles) do
			rewardTile(strip, t, R.tile, i)
		end
		for _, c in strip:GetChildren() do
			if c:IsA("GuiObject") then
				table.insert(tiles, c)
			end
		end
	end
	-- the action and the hint
	local actionHost = Paint.make("Frame", { Name = "Action", BackgroundTransparency = 1, Size = UDim2.fromOffset(R.button.w, R.button.h), Position = UDim2.fromOffset(R.button.x, R.button.y), ZIndex = 6 }, face)
	local hint = Paint.text(face, { name = "Hint", text = "", token = "label", colour = C.inkSoft, align = Enum.TextXAlignment.Left, wrapped = true,
		size = UDim2.fromOffset(R.hint.w, R.hint.h), position = UDim2.fromOffset(R.hint.x, R.hint.y), zindex = 6 })
	-- the small line under a faster route: the income time, never the headline on a long wait
	local smallH = math.floor(R.hint.h * 0.38)
	local small = Paint.text(face, { name = "Small", text = "", token = "label", colour = C.inkFaint, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.hint.w, smallH), position = UDim2.fromOffset(R.hint.x, R.hint.y + R.hint.h - smallH), zindex = 6 })
	small.TextSize = math.max(12, small.TextSize - 2)
	small.Visible = false
	local holdFill: Frame? = nil
	local lastState = ""
	local stateBtn: any = nil
	local function paintAction(dd: any)
		if dd.state == lastState then
			return
		end
		lastState = dd.state
		holdFill = nil
		stateBtn = nil
		for _, c in actionHost:GetChildren() do
			c:Destroy()
		end
		if dd.state == "ready" then
			-- the one green action; holding fills it from the left
			local btn = Ui.button({ Name = "Open", text = CP.holdToOpen, variant = "green", width = R.button.w, height = R.button.h - T.edge.button, minSize = 1, sound = false }, actionHost)
			local fillHost = Paint.make("Frame", { Name = "HoldFill", BackgroundColor3 = Paint.rgb(T.accent.gold.base), BackgroundTransparency = 0.35, BorderSizePixel = 0,
				Size = UDim2.fromScale(0, 1), ZIndex = 4, Active = false }, btn)
			Paint.corner(fillHost, T.radius.button)
			holdFill = fillHost
			holdRing(btn, math.floor((R.button.h - T.edge.button) * 0.58), 7)
			if inputKind() ~= "touch" then
				keyBlock(btn, { x = 6, y = 6, w = R.button.h - T.edge.button - 12, h = R.button.h - T.edge.button - 12 + T.edge.chip }, prompt, 6)
			end
			tapArea(btn, prompt, 9)
			pcall(Motion.shine, btn, { period = 3.5 })
		else
			local ratio, label
			if dd.state == "coins" then
				ratio = Deps.StageModel.coinRatio(dd.gate.coins, dd.gate.cost)
				label = Copy.render(CP.needCoins, { have = Format.coins(math.min(dd.gate.coins, dd.gate.cost)), need = Format.coins(dd.gate.cost) })
			else
				local blocking = nil
				for _, r in dd.gate.reqs do
					if not r.ok and r.kind ~= "Coins" then
						blocking = r
						break
					end
				end
				ratio = if blocking and blocking.need > 0 then math.clamp(blocking.have / blocking.need, 0, 1) else 0
				label = if blocking then Copy.render(CP.needReq, { have = math.min(blocking.have, blocking.need), need = blocking.need }) else ""
			end
			stateBtn = Ui.stateButton(actionHost, { state = "progress", width = R.button.w, height = R.button.h, text = label, ratio = math.min(ratio, 0.999), ramp = "gold",
				onClick = function()
					Motion.shake(block.holder, { amplitude = 4 })
					Deps.Net.send("ClientEvent", "GateCardTapped", ClientEvents.gateCard(math.floor(ratio * 100), stageId, dd.state))
				end })
		end
	end
	local function refresh()
		local dd = gateData(stageId)
		if not dd then
			return
		end
		paintAction(dd)
		local lead, sub = hintFor(dd)
		if wordless then
			lead = "" -- gate11: the bar and the clock already say it; bare digits ("291 40") meant nothing
			sub = nil
			if sub == "" then
				sub = nil
			end
		end
		hint.Text = lead
		small.Text = sub or ""
		small.Visible = sub ~= nil
		hint.Size = UDim2.fromOffset(R.hint.w, if sub then R.hint.h - smallH else R.hint.h)
		if timeLabel then
			timeLabel.Text = PromptModel.affordText(dd.seconds, CP.time)
		end
		if costLabel then
			costLabel.Text = Copy.render(CP.needCoins, { have = Format.coins(math.min(dd.gate.coins, dd.gate.cost)), need = Format.coins(dd.gate.cost) })
		end
		if bar then
			bar.set(Deps.StageModel.coinRatio(dd.gate.coins, dd.gate.cost), true)
		end
		if stateBtn and dd.state == "coins" then
			stateBtn.set(math.min(Deps.StageModel.coinRatio(dd.gate.coins, dd.gate.cost), 0.999),
				Copy.render(CP.needCoins, { have = Format.coins(math.min(dd.gate.coins, dd.gate.cost)), need = Format.coins(dd.gate.cost) }))
		end
		-- the prompt holds only when it can open; otherwise a press is an instant "not yet" (Gates reads PromptReady)
		prompt:SetAttribute("PromptReady", dd.state == "ready")
		prompt.HoldDuration = PromptModel.gateHold(dd.state)
	end
	refresh()
	if d and not loggedGate[stageId] then
		loggedGate[stageId] = true
		Deps.Net.send("ClientEvent", "GateCardShown", ClientEvents.gateCard(math.floor(Deps.StageModel.coinRatio(d.gate.coins, d.gate.cost) * 100), stageId, d.state))
	end
	if #tiles > 0 then
		pcall(Motion.entrance, tiles, { step = 0.06, delay = 0.12 })
	end
	-- the hold fill is rebuilt when the gate turns ready, so the view asks for the live one
	return block.holder, function(): Frame?
		return holdFill
	end, refresh
end

------------------------------------------------------------------------ show and hide
-- The full gate card counts as seen (and turns compact next time) only after a real read or an interaction (M2).
local function commitFullSeen(v: any, interacted: boolean)
	if v.full and type(v.stageId) == "string" and PromptModel.gateFullCounts(os.clock() - v.openedAt, interacted) then
		fullSeen[v.stageId] = true
	end
end

local function closeView(animate: boolean)
	local v = view
	if not v then
		return
	end
	commitFullSeen(v, false)
	view = nil
	for _, c in v.conns do
		c:Disconnect()
	end
	local h = v.holder
	Motion.cancelAll(h)
	if animate and h.Parent then
		local sc = Motion.scaleOf(h)
		Motion.tween(sc, Motion.dur.fast, "exit", { Scale = 0.9 }):onDone(function()
			h:Destroy()
		end)
		task.delay(0.4, function()
			if h.Parent then
				h:Destroy()
			end
		end)
	else
		h:Destroy()
	end
	for _, fn in showingFns do
		task.spawn(fn, false)
	end
end

local function openView(prompt: ProximityPrompt, keepFull: boolean?, openedAt: number?)
	local _, r = ensure()
	local kind, icon = lookOf(prompt)
	local stageId = prompt:GetAttribute("StageId")
	local holder: GuiObject, hold: () -> Frame?, refresh: (() -> ())?
	local full = false
	if kind == "Gate" and type(stageId) == "string" then
		syncGatePrompt(prompt, stageId)
	end
	if kind == "Gate" and type(stageId) == "string" and (keepFull or PromptModel.gateVariant(fullSeen, stageId) == "full") then
		full = true
		holder, hold, refresh = buildGate(r, prompt, stageId)
	else
		local h0, fill = buildCard(r, prompt, kind, icon)
		holder = h0
		hold = function(): Frame?
			return fill
		end
	end
	local v = {
		holder = holder, prompt = prompt, kind = kind, full = full, refresh = refresh, hold = hold, key = inputKind(), conns = {},
		stageId = stageId, openedAt = openedAt or os.clock(), holds = prompt.HoldDuration > 0.05, cardKey = "",
	}
	view = v
	if full then
		-- still on screen after the read time: it counts now, whatever ends the view later
		task.delay(math.max(PromptModel.GATE_FULL_MIN_READ - (os.clock() - v.openedAt), 0) + 0.05, function()
			if view == v then
				commitFullSeen(v, false)
			end
		end)
	end
	-- A8 popup in: from 0.6, bouncy
	pcall(Motion.popIn, holder, { from = 0.6 })
	table.insert(v.conns, prompt.PromptButtonHoldBegan:Connect(function()
		commitFullSeen(v, true)
		local f = v.hold()
		if f and f.Parent then
			f.Size = UDim2.fromScale(0, 1)
			Motion.tween(f, math.max(prompt.HoldDuration, 0.05), "linear", { Size = UDim2.fromScale(1, 1) })
		end
	end))
	table.insert(v.conns, prompt.PromptButtonHoldEnded:Connect(function()
		local f = v.hold()
		if f and f.Parent then
			Motion.cancelAll(f)
			f.Size = UDim2.fromScale(0, 1)
		end
	end))
	table.insert(v.conns, prompt.Triggered:Connect(function()
		commitFullSeen(v, true)
		if v.holder.Parent then
			pcall(Motion.punch, v.holder, 0.1)
		end
	end))
	if not full then
		-- live card: a purchase changes the stand's level line, price and readiness; redraw in place with a level pop
		-- on the card and a tick on the price chip (the stand plays upgradeBuy and floats the coins spent)
		local function keyNow(): string
			return PromptModel.cardKey(prompt.ActionText, prompt.ObjectText, prompt:GetAttribute("PromptCost"), prompt:GetAttribute("PromptReady"))
		end
		v.cardKey = keyNow()
		local pending = false
		local function rebuild()
			pending = false
			if view ~= v or not prompt.Parent then
				return
			end
			local key = keyNow()
			if key == v.cardKey then
				return
			end
			local costBefore = prompt:GetAttribute("PromptCost")
			local priceMoved = string.match(v.cardKey, "^[^|]*|[^|]*|([^|]*)") ~= string.match(key, "^[^|]*|[^|]*|([^|]*)")
			v.cardKey = key
			local old = v.holder
			local h1, fill1 = buildCard(r, prompt, kind, icon)
			v.holder = h1
			v.hold = function(): Frame?
				return fill1
			end
			Motion.cancelAll(old)
			old:Destroy()
			if priceMoved and costBefore ~= nil then
				pcall(Motion.punch, h1, 0.12)
				local chip = h1:FindFirstChild("Cost", true)
				if chip and chip:IsA("GuiObject") then
					pcall(Motion.punch, chip, 0.3)
				end
			end
		end
		local function queue()
			if not pending then
				pending = true
				task.defer(rebuild)
			end
		end
		table.insert(v.conns, prompt:GetPropertyChangedSignal("ObjectText"):Connect(queue))
		table.insert(v.conns, prompt:GetPropertyChangedSignal("ActionText"):Connect(queue))
		table.insert(v.conns, prompt:GetAttributeChangedSignal("PromptCost"):Connect(queue))
		table.insert(v.conns, prompt:GetAttributeChangedSignal("PromptReady"):Connect(queue))
	end
	for _, fn in showingFns do
		task.spawn(fn, true)
	end
end

-- A deny on a gate that is not ready (Gates calls this instead of the server): the card shakes.
function PromptUi.deny(_prompt: ProximityPrompt?)
	local v = view
	Audio.play("denied", 0.5)
	if v and v.holder.Parent then
		Motion.shake(v.holder, { amplitude = 4 })
	end
end

function PromptUi.isShowing(): boolean
	return view ~= nil
end

-- robux12 (UI/Store/GateButton): the gate card on screen now, full or compact: its stage, where it stands in the dock,
-- and the dock itself to draw beside it. nil when the card showing is not a gate's.
function PromptUi.gateDock(): { stageId: string, rect: PromptModel.Rect, root: Frame, ctx: PromptModel.DockCtx, input: string }?
	local v = view
	if v == nil or v.kind ~= "Gate" or type(v.stageId) ~= "string" or v.holder.Parent == nil or root == nil then
		return nil
	end
	local p, s = v.holder.Position, v.holder.Size
	return { stageId = v.stageId, rect = { x = p.X.Offset, y = p.Y.Offset, w = s.X.Offset, h = s.Y.Offset }, root = root :: Frame, ctx = dockCtx(), input = v.key }
end

function PromptUi.onShowing(fn: (boolean) -> ()): () -> ()
	table.insert(showingFns, fn)
	return function()
		local i = table.find(showingFns, fn)
		if i then
			table.remove(showingFns, i)
		end
	end
end

------------------------------------------------------------------------ the loop
local function choose()
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	local pick: ProximityPrompt? = nil
	if hrp and hrp:IsA("BasePart") and not Present.isBusy() and ProximityPromptService.Enabled then
		local cands: { PromptModel.Candidate } = {}
		local byId: { [string]: ProximityPrompt } = {}
		local cam = Workspace.CurrentCamera
		for p in shown do
			local r = reg[p]
			local at = worldPos(p)
			if r and at and p.Enabled and p.Parent and p:IsDescendantOf(Workspace) and FeatureGateClient.promptVisible(r.gate) then
				local kind = lookOf(p)
				local onScreen: boolean? = nil
				if cam then
					local v, inView = cam:WorldToViewportPoint(at)
					onScreen = inView and v.Z > 0
				end
				-- each prompt's OWN reach (MaxActivationDistance), measured here from the character, not the engine's
				-- shown list alone: PromptUi.style prompts are AlwaysShow, so that list is wider than what may show
				table.insert(cands, {
					id = r.id, dist = (at - hrp.Position).Magnitude, max = p.MaxActivationDistance + 2, kind = kind,
					ready = p:GetAttribute("PromptReady") == true, onScreen = onScreen,
				})
				byId[r.id] = p
			end
		end
		local curId = if current and reg[current] then reg[current].id else nil
		local id = PromptModel.select(cands, curId)
		pick = if id then byId[id] else nil
	end
	if pick ~= current then
		if current then
			giveKeys(current, false)
		end
		closeView(true)
		current = pick
		if pick then
			giveKeys(pick, true)
			openView(pick)
		end
	elseif view and view.key ~= inputKind() and current then
		-- the player switched between keyboard, gamepad and touch: redraw with the right glyph
		local wasFull, wasOpenedAt = view.full, view.openedAt
		closeView(false)
		openView(current, wasFull, wasOpenedAt)
	end
end

local function start()
	if started then
		return
	end
	started = true
	ProximityPromptService.PromptShown:Connect(function(p: ProximityPrompt)
		if reg[p] then
			shown[p] = true
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(p: ProximityPrompt)
		shown[p] = nil
	end)
	-- a 10 Hz loop, not a per-frame handler (tests/perf_budget): the choice at 10 Hz, the live card at 2 Hz
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.1)
			tick += 1
			-- one error must never stop the loop: a stopped loop leaves the last card up wherever the player walks
			local ok, err = pcall(choose)
			if not ok then
				warn("PromptUi: " .. tostring(err))
			end
			if tick % 5 == 0 then
				local v = view
				local okR, errR = pcall(function()
					if v and v.refresh then
						v.refresh()
					elseif v and v.kind == "Gate" then
						local sid = v.prompt:GetAttribute("StageId")
						if type(sid) == "string" then
							syncGatePrompt(v.prompt, sid)
							-- the gate turned ready (or stopped being ready) under the compact card: redraw it so the
							-- card shows the hold bar and "Hold to open" (m5)
							if view == v and (v.prompt.HoldDuration > 0.05) ~= v.holds then
								closeView(false)
								openView(v.prompt, false, v.openedAt)
							end
						end
					end
				end)
				if not okR then
					warn("PromptUi: " .. tostring(errR))
				end
			end
		end
	end)
	Present.onBusyChanged(function()
		choose()
	end)
end

-- spawn11: prompts whose Enabled only the gate decides; for the rest the owner switches it too (a stand hidden by
-- StandGate, a nest with nothing in it, an opened chest), and choose() alone keeps a locked one away.
local GATE_OWNS_ENABLED = { DailyGiftChest = true, IndexBoard = true, SkillShrine = true, FusionForge = true, PlayerCard = true, EggAltar = true }

-- Switch `prompt` to the shared Paintbox card. Idempotent. The prompt keeps its own Triggered handlers; PromptUi only
-- decides which one is live and draws it. `gate` is its FeatureGate.prompts id: until that feature is open the prompt
-- is absent (no card, no key, not enabled).
function PromptUi.style(prompt: ProximityPrompt, gate: string)
	if prompt:GetAttribute("SplatPromptUi") then
		return
	end
	prompt:SetAttribute("SplatPromptUi", true)
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	nextId += 1
	local key = if prompt.KeyboardKeyCode ~= NO_KEY then prompt.KeyboardKeyCode else Enum.KeyCode.E
	local pad = if prompt.GamepadKeyCode ~= NO_KEY then prompt.GamepadKeyCode else Enum.KeyCode.ButtonX
	reg[prompt] = { id = string.format("p%05d", nextId), gate = gate, prompt = prompt, key = key, pad = pad }
	giveKeys(prompt, false)
	local unwatch: (() -> ())? = nil
	if GATE_OWNS_ENABLED[gate] then
		local function sync()
			prompt.Enabled = FeatureGateClient.promptVisible(gate)
		end
		unwatch = FeatureGateClient.onChanged(sync)
		sync()
	end
	prompt.Destroying:Connect(function()
		if unwatch then
			unwatch()
		end
		reg[prompt] = nil
		shown[prompt] = nil
		if current == prompt then
			current = nil
			closeView(false)
		end
	end)
	start()
end

return PromptUi
