--!strict
-- approach11: one small world label per interactable landmark (pod shop, egg altars, daily gift, rebirth, index,
-- leaderboards, luck stand, portals, skill shrine, fusion forge). Roblox runtime, client only; the rules are
-- LandmarkModel (Lune-tested). It replaces the big white "Pod Shop" pill (PodShopMarker) and the far-reaching altar
-- price signs (FindThings): a compact icon + 2-word pill that fades and grows in as the player walks up (from 30
-- studs, full at 12), nearest 3 only, never over a HUD plate, hidden while a panel is open, and absent for anything
-- locked (FeatureGate, or a stand StandGate has hidden).
--
-- Other places opt in by tagging a Part or Model "LandmarkLabel" with attributes LandmarkIcon (Icons7 key),
-- LandmarkText (<= 2 words) and optionally FeatureId (a FeatureGate id), or "IslandPortal" (drawn as Travel).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Blocks7 = require(script.Parent.Blocks7)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local LandmarkModel = require(script.Parent.LandmarkModel)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local LandmarkLabels = {}

local T = Theme7
local TICK = 0.1 -- seconds: a task loop, not a per-frame handler
local RISE = 2.5 -- studs above the landmark's top

type Kind = { tag: string, icon: string, text: string?, feature: string?, merge: boolean? }

-- One row per landmark kind. `text` is a Copy.landmarks key (nil: the caller sets it, e.g. an altar's price).
local World = Deps.World
local KINDS: { [string]: Kind } = {
	shop = { tag = World.Tags.EggStand, icon = "egg", text = "shop", feature = "EggShop", merge = true },
	altar = { tag = World.Tags.EggAltar, icon = "egg", text = nil, feature = "EggShop" },
	daily = { tag = World.Tags.DailyGiftChest, icon = "daily", text = "daily", feature = "DailyGift" },
	rebirth = { tag = World.Tags.RebirthStand, icon = "rebirth", text = "rebirth", feature = "Rebirth" },
	index = { tag = World.Tags.IndexBoard, icon = "index", text = "index", feature = "Index" },
	leaderboard = { tag = World.Tags.Leaderboard, icon = "leaderboard", text = "leaderboard", merge = true },
	luck = { tag = "LuckStand", icon = "stat_luck", text = "luck", feature = "luck_odds" },
	portal = { tag = World.Tags.IslandGate, icon = "island", text = "portal", feature = "island_portal" },
	portal2 = { tag = "IslandPortal", icon = "island", text = "portal", feature = "island_portal" },
	skills = { tag = World.Tags.SkillShrine, icon = "skills", text = "skills", feature = "StatTree" },
	forge = { tag = World.Tags.FusionForge, icon = "fuse", text = "forge", feature = "Fusion" },
	custom = { tag = "LandmarkLabel", icon = "info", text = nil },
}
LandmarkLabels.KINDS = KINDS

type Label = {
	key: string,
	kind: string,
	members: { Instance },
	anchor: Part,
	gui: BillboardGui,
	group: CanvasGroup,
	scaler: UIScale,
	icon: GuiObject,
	label: TextLabel,
	text: string,
	tint: number?,
	hidden: boolean, -- set by the caller (an altar on a locked stage)
	shownAlpha: number,
	pos: Vector3,
}

local labels: { [string]: Label } = {}
local byInst: { [Instance]: string } = {} -- member -> label key
local started = false
local avoidFn: (() -> { LandmarkModel.Rect })? = nil
local blockFn: (() -> boolean)? = nil
local viewport = Vector2.new(0, 0)
local painters: { [string]: (Instance) -> () } = {}

local function posOf(inst: Instance): (Vector3?, number)
	if inst:IsA("Model") then
		local ok, cf, size = pcall(function()
			return inst:GetBoundingBox()
		end)
		if ok and size.Magnitude > 0.1 then
			return cf.Position, size.Y / 2
		end
		return inst:GetPivot().Position, 0
	elseif inst:IsA("BasePart") then
		return inst.Position, inst.Size.Y / 2
	end
	return nil, 0
end

local function topOf(inst: Instance): Vector3?
	local p, half = posOf(inst)
	return if p then p + Vector3.new(0, half + RISE, 0) else nil
end

local function textFor(kind: string, inst: Instance?): string
	if kind == "custom" and inst then
		local t = inst:GetAttribute("LandmarkText")
		return if type(t) == "string" then t else ""
	end
	local k = KINDS[kind]
	local key = k and k.text
	local L: any = (Copy :: any).landmarks or {}
	return if key and type(L[key]) == "string" then L[key] else ""
end

local function iconFor(kind: string, inst: Instance?): string
	if kind == "custom" and inst then
		local i = inst:GetAttribute("LandmarkIcon")
		if type(i) == "string" and i ~= "" then
			return i
		end
	end
	return KINDS[kind].icon
end

local function featureFor(kind: string, inst: Instance?): string?
	if inst then
		local f = inst:GetAttribute("FeatureId")
		if kind == "custom" and type(f) == "string" then
			return f
		end
	end
	return KINDS[kind].feature
end

local function layout(l: Label)
	local s = LandmarkModel.size(l.text, viewport.X, viewport.Y)
	l.gui.Size = UDim2.fromOffset(s.w, s.h)
	local M = LandmarkModel
	local pad = math.floor(M.PAD * s.fit + 0.5)
	l.icon.Size = UDim2.fromOffset(s.icon, s.icon)
	l.icon.Position = UDim2.new(0, pad, 0.5, 0)
	l.label.TextSize = s.text
	l.label.Visible = l.text ~= ""
	l.label.Text = LandmarkModel.words(l.text)
	local gap = math.floor(M.GAP * s.fit + 0.5)
	l.label.Position = UDim2.fromOffset(pad + s.icon + gap, 0)
	l.label.Size = UDim2.new(1, -(pad + s.icon + gap + pad), 1, 0)
end

local function build(key: string, kind: string, first: Instance): Label
	local part = Instance.new("Part")
	part.Name = "LandmarkAnchor"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Parent = Workspace
	local gui = Instance.new("BillboardGui")
	gui.Name = "LandmarkLabel"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = LandmarkModel.APPEAR + 4
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Adornee = part
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local group = Instance.new("CanvasGroup")
	group.Name = "Pill"
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Position = UDim2.fromScale(0.5, 0.5)
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundColor3 = Ui.rgb(T.colours.ink)
	group.BackgroundTransparency = 0.15
	group.BorderSizePixel = 0
	group.GroupTransparency = 1
	group.Parent = gui
	Ui.corner(group, 999)
	Ui.stroke(group, 2, T.colours.white, 0.35)
	local scaler = Instance.new("UIScale")
	scaler.Scale = LandmarkModel.MIN_SCALE
	scaler.Parent = group
	local icon = Blocks7.icon(iconFor(kind, first), LandmarkModel.ICON, group)
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local label = Instance.new("TextLabel")
	label.Name = "Words"
	label.BackgroundTransparency = 1
	label.FontFace = Blocks7.font(T.typeFont("heading"))
	label.TextColor3 = Ui.rgb(T.colours.white)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextScaled = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = group
	local l: Label = {
		key = key, kind = kind, members = {}, anchor = part, gui = gui, group = group, scaler = scaler, icon = icon,
		label = label, text = textFor(kind, first), tint = nil, hidden = false, shownAlpha = 0, pos = Vector3.zero,
	}
	layout(l)
	return l
end

local function reposition(l: Label)
	local sum, n, top = Vector3.zero, 0, -math.huge
	for _, m in l.members do
		local p = topOf(m)
		if p then
			sum += p
			n += 1
			top = math.max(top, p.Y)
		end
	end
	if n == 0 then
		return
	end
	local c = sum / n
	l.pos = Vector3.new(c.X, top, c.Z)
	l.anchor.Position = l.pos
end

-- Which label a new member joins: merge kinds join a same-kind label whose centre is within MERGE studs.
local counter = 0
local function keyFor(kind: string, inst: Instance): string
	if KINDS[kind].merge then
		local p = posOf(inst)
		if p then
			for key, l in labels do
				if l.kind == kind then
					local dx, dz = l.pos.X - p.X, l.pos.Z - p.Z
					if math.sqrt(dx * dx + dz * dz) <= LandmarkModel.MERGE then
						return key
					end
				end
			end
		end
	end
	counter += 1
	return kind .. ":" .. counter
end

local function add(kind: string, inst: Instance)
	if byInst[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) or not inst:IsDescendantOf(Workspace) then
		return
	end
	-- a model streams its parts in after the tag: wait until it has a real position
	if not topOf(inst) then
		return
	end
	local key = keyFor(kind, inst)
	local l = labels[key]
	if not l then
		l = build(key, kind, inst)
		labels[key] = l
	end
	table.insert(l.members, inst)
	byInst[inst] = key
	reposition(l)
	local paint = painters[kind]
	if paint then
		task.spawn(paint, inst)
	end
	inst.Destroying:Once(function()
		byInst[inst] = nil
		local i = table.find(l.members, inst)
		if i then
			table.remove(l.members, i)
		end
		if #l.members == 0 then
			labels[key] = nil
			l.gui:Destroy()
			l.anchor:Destroy()
		else
			reposition(l)
		end
	end)
end

local function locked(l: Label): boolean
	if l.hidden then
		return true
	end
	for _, m in l.members do
		if m:GetAttribute("FgHidden") == true then
			return true
		end
	end
	local f = featureFor(l.kind, l.members[1])
	return f ~= nil and not FeatureGateClient.isUnlocked(f)
end

local function screenRect(cam: Camera, l: Label): LandmarkModel.Rect?
	local v, on = cam:WorldToViewportPoint(l.pos)
	if not on then
		return nil
	end
	local s = LandmarkModel.size(l.text, viewport.X, viewport.Y)
	return { x = v.X - s.w / 2, y = v.Y - s.h / 2, w = s.w, h = s.h }
end

local function fadeTo(l: Label, a: number)
	if math.abs(a - l.shownAlpha) < 0.01 then
		return
	end
	local was = l.shownAlpha
	l.shownAlpha = a
	if a > 0 then
		l.gui.Enabled = true
	end
	local info = TweenInfo.new(if Motion.isReduced() then 0 else TICK * 1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l.group, info, { GroupTransparency = 1 - a }):Play()
	TweenService:Create(l.scaler, info, { Scale = LandmarkModel.scale(a) }):Play()
	if a <= 0 then
		task.delay(TICK * 1.5, function()
			if l.shownAlpha <= 0 then
				l.gui.Enabled = false
			end
		end)
	elseif was <= 0 and not Motion.isReduced() then
		-- a small pop as it arrives
		l.scaler.Scale = LandmarkModel.MIN_SCALE * 0.85
	end
end

local function tick()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.ViewportSize ~= viewport then
		viewport = cam.ViewportSize
		for _, l in labels do
			layout(l)
		end
	end
	local lp = Players.LocalPlayer
	local char = lp.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local from = if root and root:IsA("BasePart") then root.Position else cam.CFrame.Position
	local blocked = blockFn ~= nil and blockFn()
	local items: { LandmarkModel.Item } = {}
	local dist: { [string]: number } = {}
	for key, l in labels do
		local d = (l.pos - from).Magnitude
		dist[key] = d
		table.insert(items, { key = key, d = d, hidden = blocked or locked(l) })
	end
	local pick = LandmarkModel.pick(items)
	local avoid = if avoidFn then avoidFn() else nil
	for key, l in labels do
		local a = 0
		if pick[key] then
			a = LandmarkModel.step(dist[key])
			if a > 0 and avoid and #avoid > 0 then
				local r = screenRect(cam, l)
				if r and not LandmarkModel.clearOf(r, avoid, 8) then
					a = 0
				end
			end
		end
		fadeTo(l, a)
	end
end

-- Set the words (or a number) and the pill colour of the label over `inst` (an altar's price: green when payable).
function LandmarkLabels.set(inst: Instance, text: string, tint: number?, hidden: boolean?)
	local key = byInst[inst]
	local l = key and labels[key]
	if not l then
		return
	end
	l.hidden = hidden == true
	if l.text ~= text then
		l.text = text
		layout(l)
	end
	if l.tint ~= tint then
		l.tint = tint
		l.group.BackgroundColor3 = Ui.rgb(tint or T.colours.ink)
	end
end

-- Called for each new member of `kind` (FindThings paints an altar's price as it streams in).
function LandmarkLabels.setPainter(kind: string, fn: (Instance) -> ())
	painters[kind] = fn
end

-- HUD plates the labels keep clear of (screen rects); and a probe that hides every label (a panel is open).
function LandmarkLabels.setAvoid(fn: (() -> { LandmarkModel.Rect })?)
	avoidFn = fn
end
function LandmarkLabels.setBlocked(fn: (() -> boolean)?)
	blockFn = fn
end

function LandmarkLabels.init()
	if started then
		return
	end
	started = true
	for kind, k in KINDS do
		local function try(inst: Instance)
			task.defer(function()
				if byInst[inst] then
					return
				end
				add(kind, inst)
				if not byInst[inst] and inst:IsA("Model") then
					-- streamed model with no parts yet: try once its first part arrives
					local conn: RBXScriptConnection? = nil
					conn = inst.DescendantAdded:Connect(function(d)
						if d:IsA("BasePart") and conn then
							conn:Disconnect()
							conn = nil
							task.defer(add, kind, inst)
						end
					end)
				end
			end)
		end
		for _, inst in CollectionService:GetTagged(k.tag) do
			try(inst)
		end
		CollectionService:GetInstanceAddedSignal(k.tag):Connect(try)
	end
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(tick)
			if not ok then
				warn("LandmarkLabels: " .. tostring(err))
				task.wait(1)
			end
		end
	end)
end

-- Headless layout tests (tests/ui_approach11.spec.luau): draw one label for `kind` with `text` on a vw x vh screen.
function LandmarkLabels.renderForTest(kind: string, text: string, vw: number, vh: number): BillboardGui
	viewport = Vector2.new(vw, vh)
	local holder = Instance.new("Part")
	local l = build("test:" .. kind, kind, holder)
	l.text = text
	layout(l)
	return l.gui
end

-- for tests and the Map: the live labels
function LandmarkLabels.count(): number
	local n = 0
	for _ in labels do
		n += 1
	end
	return n
end

return LandmarkLabels
