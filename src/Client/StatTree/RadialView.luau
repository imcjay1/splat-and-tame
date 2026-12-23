--!strict
-- Pass 11: the one-page skill tree (Roblox runtime). A full-screen board the player works through: the centre node
-- (their unspent points) with every branch growing out of it (Splat, Tame, Pets, Coins, and Luck springing off
-- Coins), pan and zoom by touch, mouse and gamepad, nodes that show owned / can buy / locked, lines that light up,
-- and buying in one tap with a fill burst and a sound. Placement: RadialLayout; camera maths: PanZoom; looks and
-- chrome: RadialModel (all pure, pinned in tests/tree_radial11.spec.luau). The server decides every buy
-- (TreeController.buy -> BuyNode); this screen only draws.
--
--   RadialView.open(branch?)   RadialView.close()   RadialView.isOpen()
--
-- Words: icons and numbers first on the board; the card beside a node says the rest (RadialModel.cardAt, foot).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local BlasterLink = require(UI:WaitForChild("BlasterLink"))
local Cursor = require(UI:WaitForChild("Cursor"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Draw = require(script.Parent.TreeDraw)
local PanZoom = require(script.Parent.PanZoom)
local RadialLayout = require(script.Parent.RadialLayout)
local RadialModel = require(script.Parent.RadialModel)
local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)
local TreeModel = require(script.Parent.TreeModel)

local T7: any = Theme7
local C = T7.colours
local RadialView = {}

local LOCK = "skilltree"
local TREE: any = TreeController.tree
local LAYOUT = RadialLayout.build(TREE)
local player = Players.LocalPlayer

local function rgb(hex: number): Color3
	return Ui.rgb(hex)
end

local function accentOf(branch: string): any
	local b = T7.branch[branch]
	return T7.accent[if b then b.accent else "violet"] or T7.accent.violet
end

local function nodeDef(id: string): any
	for _, n in TREE.nodes do
		if n.id == id then
			return n
		end
	end
	return nil
end

-- Uploaded voxel art when there is one (by node, then by the copy's icon key), else the copy's glyph.
local function nodeIcon(parent: Instance, id: string, size: number, tint: number): (any, boolean)
	local copy = TreeCopy.nodes[id]
	local art = Draw.id("node", id)
	if art == "" and copy then
		art = Draw.id(copy.icon)
	end
	return Draw.icon(parent, art, if copy then copy.icon else "star", size, tint)
end

------------------------------------------------------------------------ state
type NodeUi = { id: string, button: any, fill: any, fillScale: any, ring: any, icon: any, art: boolean, rank: any, badge: any, badgeText: any, badgeIcon: any, breathe: any?, look: string }
type EdgeUi = { frame: any, lit: any, index: number }
local tagUi: { [string]: any } = {}
local firstShown: { [string]: boolean }? = nil -- the starters while nothing is bought (RadialModel.firstLook)

local gui: ScreenGui? = nil
local board: any = nil
local world: any = nil
local scaleObj: any = nil
local pointsText: any = nil -- the number on the centre node
local plateText: any = nil -- the number on the top plate
local chromeParts: { [string]: any } = {}
local chip: any = nil
local nodeUi: { [string]: NodeUi } = {}
local edgeUi: { EdgeUi } = {}
local cam: PanZoom.State = { x = 0, y = 0, zoom = 0.7 }
local limits: PanZoom.Limits = { min = 0.3, max = 1.6 }
local isOpenNow = false
local centreHub: GuiObject? = nil -- pass 11: the onboarding pointer's fallback target
local conns: { RBXScriptConnection } = {}
local unsubscribe: (() -> ())? = nil
local lastRanks: { [string]: number } = {}
local selected: string? = nil
local camTween: Tween? = nil
local camValue: Vector3Value? = nil
local stickLoop: RBXScriptConnection? = nil
local stickVec = Vector2.zero
local pointers: { [any]: { start: Vector2, last: Vector2 } } = {}
local dragged = false
local busy: { [string]: boolean } = {}

local function viewSize(): PanZoom.View
	local s = if board then board.AbsoluteSize else Vector2.new(1280, 720)
	return { w = math.max(1, s.X), h = math.max(1, s.Y) }
end

local onCam: () -> () = function() end -- the card beside a node moves with the board
local function applyCam()
	if not world or not scaleObj then
		return
	end
	local v = viewSize()
	cam = PanZoom.clamp(cam, LAYOUT.bounds, v, limits)
	scaleObj.Scale = cam.zoom
	world.Position = UDim2.fromOffset(v.w / 2 - cam.x * cam.zoom, v.h / 2 - cam.y * cam.zoom)
	onCam()
end

-- Glide the camera (event driven: a Vector3Value tween, no frame handler of our own).
local function glideTo(x: number, y: number, zoom: number?, seconds: number?)
	if camTween then
		camTween:Cancel()
	end
	local val = camValue
	if not val then
		return
	end
	val.Value = Vector3.new(cam.x, cam.y, cam.zoom)
	local goal = Vector3.new(x, y, zoom or cam.zoom)
	local tw = TweenService:Create(val, TweenInfo.new(seconds or 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = goal })
	camTween = tw
	tw:Play()
end

------------------------------------------------------------------------ drawing
local function circle(props: { [string]: any }, parent: Instance): any
	local f = Ui.make("Frame", props, parent)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
	return f
end

local function drawEdges()
	local layer = Ui.make("Frame", { Name = "Lines", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), ZIndex = 1 }, world)
	for i, e in LAYOUT.edges do
		local thick = if e.spring then 10 else 8
		local base = Ui.make("Frame", {
			Name = "Edge" .. i, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
			BackgroundColor3 = rgb(C.ink), BackgroundTransparency = 0.35,
			Position = UDim2.fromOffset((e.x1 + e.x2) / 2, (e.y1 + e.y2) / 2), Size = UDim2.fromOffset(e.length, thick),
			Rotation = e.rotation, ZIndex = 1,
		}, layer)
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, base)
		local def = nodeDef(e.to)
		local lit = Ui.make("Frame", {
			Name = "Lit", BorderSizePixel = 0, BackgroundColor3 = rgb(accentOf(if def then def.branch else "").base),
			Size = UDim2.fromScale(0, 1), ZIndex = 2,
		}, base)
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, lit)
		table.insert(edgeUi, { frame = base, lit = lit, index = i })
	end
end

local onNodeTap: (string) -> () = function(_id: string) end
local onNodeHover: (string, boolean) -> () = function(_id: string, _on: boolean) end

local function drawNode(id: string)
	local spot = LAYOUT.nodes[id]
	local def = nodeDef(id)
	if not spot or not def then
		return
	end
	local a = accentOf(def.branch)
	local d = spot.r * 2
	local btn = Ui.make("TextButton", {
		Name = id, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
		BackgroundColor3 = rgb(C.paper), Position = UDim2.fromOffset(spot.x, spot.y), Size = UDim2.fromOffset(d, d),
		ZIndex = 5, Selectable = true,
	}, world)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, btn)
	local ring = Ui.make("UIStroke", { Name = "Ring", Thickness = 5, Color = rgb(C.ink), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)
	-- the fill: a branch-coloured disc that grows from the middle when a node is bought
	local fill = circle({
		Name = "Fill", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = rgb(a.base), BorderSizePixel = 0, ZIndex = 6,
	}, btn)
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(a.top), rgb(a.bottom)) }, fill)
	local fillScale = Ui.make("UIScale", { Scale = 0 }, fill)
	local icon, art = nodeIcon(btn, id, math.floor(d * 0.62), C.white)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 8
	-- rank pill under the node: "2/5"
	local rank = Ui.make("Frame", {
		Name = "Rank", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(46, 22),
		BackgroundColor3 = rgb(C.ink), BorderSizePixel = 0, ZIndex = 9,
	}, btn)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, rank)
	Ui.text({ Name = "Text", text = "", size = 16, font = "display", ZIndex = 10 }, rank)
	-- badge top right: a cost (point icon + number) or a lock reason (icon + number)
	local badge = Ui.make("Frame", {
		Name = "Badge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(44, 26),
		BackgroundColor3 = rgb(C.ink), BorderSizePixel = 0, ZIndex = 11, Visible = false,
	}, btn)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, badge)
	local badgeIcon = Ui.make("Frame", { Name = "IconSlot", BackgroundTransparency = 1, Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(3, 3), ZIndex = 12 }, badge)
	local badgeText = Ui.text({ Name = "Text", text = "", size = 15, font = "display", ZIndex = 12, Size = UDim2.new(1, -22, 1, 0), Position = UDim2.fromOffset(22, 0) }, badge)
	btn.MouseEnter:Connect(function()
		onNodeHover(id, true)
	end)
	btn.MouseLeave:Connect(function()
		onNodeHover(id, false)
	end)
	btn.Activated:Connect(function()
		if dragged then
			return -- the finger was panning, not tapping
		end
		onNodeTap(id)
	end)
	nodeUi[id] = {
		id = id, button = btn, fill = fill, fillScale = fillScale, ring = ring, icon = icon, art = art, rank = rank,
		badge = badge, badgeText = badgeText, badgeIcon = badgeIcon, breathe = nil, look = "",
	}
end

local function drawCentre()
	local c = LAYOUT.centre
	local hub = circle({
		Name = "Centre", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(c.r * 2, c.r * 2),
		BackgroundColor3 = rgb(T7.accent.violet.base), BorderSizePixel = 0, ZIndex = 5,
	}, world)
	Ui.make("UIStroke", { Thickness = 6, Color = rgb(C.ink) }, hub)
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(T7.accent.violet.top), rgb(T7.accent.violet.bottom)) }, hub)
	local icon = Draw.icon(hub, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, math.floor(c.r * 0.9), C.white)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.42)
	icon.ZIndex = 7
	local n = Ui.text({ Name = "Points", text = "0", size = 26, font = "display", ZIndex = 8, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromScale(0, 0.62) }, hub)
	hub:SetAttribute("Centre", true)
	centreHub = hub
	return n
end

local function drawLabels()
	for branch, l in LAYOUT.labels do
		local a = accentOf(branch)
		local tag = Ui.make("Frame", {
			Name = "Tag" .. branch, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(l.x, l.y), Size = UDim2.fromOffset(RadialLayout.TAG_W, RadialLayout.TAG_H),
			BackgroundColor3 = rgb(a.base), BorderSizePixel = 0, ZIndex = 4,
		}, world)
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, tag)
		Ui.make("UIStroke", { Thickness = 3, Color = rgb(C.ink) }, tag)
		tagUi[branch] = tag
		local ic = Draw.icon(tag, Draw.id("branch", branch), TreeCopy.branchFallback[branch] or "star", 30, C.white)
		ic.Position = UDim2.fromOffset(6, 5)
		ic.ZIndex = 5
		Ui.text({ text = TreeCopy.radial[branch] or branch, size = 18, font = "display", ZIndex = 5, Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(38, 0) }, tag)
	end
end

------------------------------------------------------------------------ state into looks
local function ctxNow(): any
	return TreeController.ctx()
end

local function setBadge(u: NodeUi, spec: { icon: string, text: string }?)
	u.badge.Visible = spec ~= nil
	if not spec then
		return
	end
	u.badgeIcon:ClearAllChildren()
	local art = Draw.id(spec.icon)
	local ic = Draw.icon(u.badgeIcon, art, spec.icon, 20, C.white)
	ic.ZIndex = 13
	u.badgeText.Text = spec.text
	u.badge.Size = UDim2.fromOffset(if spec.text == "" then 26 else 44, 26)
end

-- Show only the starters, or everything. `reveal`: the first buy just landed, so the rest pops in and the camera pulls back.
local function applyFirstLook(shown: { [string]: boolean }?, reveal: boolean)
	firstShown = shown
	local branches: { [string]: boolean } = {}
	for _, n in TREE.nodes do
		local u = nodeUi[n.id]
		if u then
			local on = shown == nil or shown[n.id] == true
			if on and reveal and not u.button.Visible then
				Motion.pop(u.button, { peak = 1.15 })
			end
			u.button.Visible = on
			branches[n.branch] = branches[n.branch] or on
		end
	end
	for _, e in edgeUi do
		e.frame.Visible = shown == nil or shown[LAYOUT.edges[e.index].to] == true
	end
	for branch, tag in tagUi do
		tag.Visible = branches[branch] == true
	end
	for _, key in { "zoomIn", "home", "zoomOut" } do
		if chromeParts[key] then
			chromeParts[key].Visible = shown == nil
		end
	end
	if reveal then
		local v = viewSize()
		glideTo(0, RadialModel.homeY(v.h), RadialModel.startZoom(v.w, v.h), 0.7)
	end
end

local function refresh(animate: boolean)
	if not isOpenNow then
		return
	end
	local ctx = ctxNow()
	for _, t in { pointsText, plateText } do
		t.Text = tostring(ctx.pointsLeft)
	end
	local views: { [string]: any } = {}
	for _, n in TREE.nodes do
		views[n.id] = TreeModel.view(TreeController.Design4, TREE, n, ctx)
	end
	local looks: { [string]: string } = {}
	for id, view in views do
		looks[id] = RadialModel.look(view.state)
	end
	local shown = RadialModel.firstLook(TREE.nodes, ctx.ranks, looks)
	applyFirstLook(shown, animate and firstShown ~= nil and shown == nil)
	-- pass 11 (ftue/nolook11): the onboarding SkillsIntro pointer lands on the first node the player can buy (the
	-- ring next to the centre in tree order); with none, on the centre hub (Director PANEL_KEYS SkillsIntro = SkillStart)
	local startId: string? = nil
	for _, n in TREE.nodes do
		local v = views[n.id]
		if v and RadialModel.look(v.state) == "buy" then
			startId = n.id
			break
		end
	end
	if centreHub then
		centreHub:SetAttribute("OnboardingKey", if startId == nil then "SkillStart" else nil)
	end
	for _, n in TREE.nodes do
		local u = nodeUi[n.id]
		local v = views[n.id]
		if not u or not v then
			continue
		end
		u.button:SetAttribute("OnboardingKey", if n.id == startId then "SkillStart" else nil)
		local look = RadialModel.look(v.state)
		local a = accentOf(n.branch)
		local was = u.look
		u.look = look
		local full = look == "full"
		if not animate or not full or was == "full" then
			u.fillScale.Scale = if full then 1 else 0
		end
		u.button.BackgroundColor3 = rgb(if look == "locked" or look == "soon" then T7.accent.grey.bottom else C.paper)
		u.ring.Color = rgb(if v.state == "maxed" then T7.accent.gold.base elseif look == "buy" then a.base elseif full then C.white else C.ink)
		u.ring.Thickness = if look == "buy" then 7 else 5
		Draw.dimIcon(u.icon, u.art, look == "locked" or look == "soon", if full then C.white elseif look == "locked" then T7.accent.grey.edge else a.onLight)
		local text = u.rank:FindFirstChild("Text") :: any
		u.rank.Visible = v.rank > 0 or look ~= "locked"
		if text then
			text.Text = tostring(v.rank) .. "/" .. tostring(v.maxRank)
		end
		local gate = if look == "locked" then TreeModel.gate(TREE, n, ctx.ranks, ctx.level, ctx.highestStage, ctx.featureOpen, ctx.unlockLevel) else nil
		setBadge(u, RadialModel.badge(gate, n.cost, look))
		-- the nodes that can be bought now breathe; nothing else moves
		if look == "buy" and not u.breathe then
			u.breathe = Motion.breathe(u.button, { peak = 1.07, period = 0.9, glow = a.base })
		elseif look ~= "buy" and u.breathe then
			u.breathe:cancel(false)
			u.breathe = nil
		end
		if animate and look == "buy" and was == "locked" then
			Motion.pop(u.button, { peak = 1.25 })
		end
	end
	-- lines: lit from an owned node (and from the centre)
	local lightNow = RadialModel.newlyLit(lastRanks, ctx.ranks, LAYOUT.edges)
	for _, e in edgeUi do
		local edge = LAYOUT.edges[e.index]
		local on = RadialModel.lit(ctx.ranks, edge.from)
		if animate and table.find(lightNow, e.index) then
			e.lit.Size = UDim2.fromScale(0, 1)
			Motion.tween(e.lit, 0.45, "decel", { Size = UDim2.fromScale(1, 1) }, 0.12)
		else
			e.lit.Size = UDim2.fromScale(if on then 1 else 0, 1)
		end
		e.frame.BackgroundTransparency = if on then 0.1 else 0.45
	end
	lastRanks = table.clone(ctx.ranks)
end

------------------------------------------------------------------------ the card beside a node
-- What the node does, what it gives now and at the next rank, what that costs, and what is missing. Up while the pointer
-- is on a node; on touch and gamepad for the node last tapped or selected.
local cardFor: string? = nil

local function seatCard()
	local id = cardFor
	local spot = if id then LAYOUT.nodes[id] else nil
	if not chip or not spot or not chip.Visible then
		return
	end
	local v = viewSize()
	local r = RadialModel.cardAt(v.w / 2 + (spot.x - cam.x) * cam.zoom, v.h / 2 + (spot.y - cam.y) * cam.zoom, spot.r * cam.zoom + 8, v.w, v.h, chip.Size.X.Offset, chip.Size.Y.Offset)
	chip.Position = UDim2.fromOffset(r.x, r.y)
end
onCam = seatCard

local function hideCard(id: string?)
	if id == nil or cardFor == id then
		cardFor = nil
		if chip then
			chip.Visible = false
		end
	end
end

local function showChip(id: string)
	local n = nodeDef(id)
	if not chip or not n then
		return
	end
	local ctx = ctxNow()
	local view = TreeModel.view(TreeController.Design4, TREE, n, ctx)
	local tip = TreeModel.tip(TREE, ctx.ranks, n)
	local stat = TreeCopy.stats[n.stat] or { label = n.stat, kind = "percent" }
	local words = TreeCopy.nodes[id] or { name = id, line = "" }
	local a = accentOf(n.branch)
	local U = TreeCopy.ui
	local fresh = cardFor ~= id
	cardFor = id
	chip:ClearAllChildren()
	Ui.make("UICorner", { CornerRadius = UDim.new(0, 18) }, chip)
	Ui.make("UIStroke", { Thickness = 4, Color = rgb(C.ink) }, chip)
	local pad = 14
	local W = if viewSize().h < 500 then 268 else 312
	local inner = W - pad * 2
	local y = pad
	local function line(text: string, size: number, h: number, props: { [string]: any }?)
		local p: { [string]: any } = { text = text, size = size, font = "display", ink = true, align = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(inner, h), Position = UDim2.fromOffset(pad, y), ZIndex = 32, keepCase = true }
		for k, v in props or {} do
			p[k] = v
		end
		return Ui.text(p, chip)
	end
	line(words.name, 22, 26, { Size = UDim2.fromOffset(inner - 100, 26) })
	line(TreeCopy.render(U.cardRank, { rank = view.rank, max = view.maxRank }), 14, 26, { ink = "soft", align = Enum.TextXAlignment.Right })
	y += 28
	line(words.line, 15, 36, { ink = "soft", wrapped = true })
	y += 42
	-- now -> next, big, in the branch's colour
	local box = Ui.make("Frame", { Name = "Values", BackgroundColor3 = rgb(a.base), BackgroundTransparency = 0.82, BorderSizePixel = 0, Size = UDim2.fromOffset(inner, 60), Position = UDim2.fromOffset(pad, y), ZIndex = 31 }, chip)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, 12) }, box)
	Ui.text({ text = stat.label, size = 14, font = "display", ink = "soft", align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 5), ZIndex = 32, keepCase = true }, box)
	local now = TreeModel.nowText(stat.kind, tip.totalNow, U.on, U.off)
	if tip.totalNext then
		Ui.text({ text = now, size = 22, font = "display", ink = "soft", Size = UDim2.new(0.38, 0, 0, 30), Position = UDim2.fromOffset(4, 25), ZIndex = 32 }, box)
		local arrow = Ui.icon("arrow_right", 20, C.inkSoft, box)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.new(0.47, 0, 0, 40)
		arrow.ZIndex = 32
		Ui.text({ text = TreeModel.valueText(stat.kind, tip.totalNext, U.on, U.off), size = 28, font = "display", colour = a.onLight, ink = true, Size = UDim2.new(0.42, 0, 0, 32), Position = UDim2.new(0.54, 0, 0, 24), ZIndex = 32 }, box)
	else
		Ui.text({ text = now, size = 28, font = "display", colour = a.onLight, ink = true, Size = UDim2.new(1, 0, 0, 32), Position = UDim2.fromOffset(0, 24), ZIndex = 32 }, box)
	end
	y += 60 + 10
	-- the cost, always, and under it what to do or what is missing
	local gate = if view.canBuy or view.state == "maxed" then nil else TreeModel.gate(TREE, n, ctx.ranks, ctx.level, ctx.highestStage, ctx.featureOpen, ctx.unlockLevel)
	local foot = RadialModel.foot(view, gate, ctx.pointsLeft, UserInputService.TouchEnabled and not UserInputService.MouseEnabled)
	if foot.kind ~= "max" and foot.kind ~= "soon" then
		local pic = Draw.icon(chip, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, 24, C.white)
		pic.Position = UDim2.fromOffset(pad, y)
		pic.ZIndex = 32
		line(if n.cost == 1 then U.cardCostOne else TreeCopy.render(U.cardCost, { cost = n.cost }), 17, 24, { Position = UDim2.fromOffset(pad + 30, y), Size = UDim2.fromOffset(inner - 30, 24) })
		y += 30
	end
	local params = table.clone(foot.params)
	if params.id then
		local other = TreeCopy.nodes[params.id]
		params.what = if other then other.name else params.what
	end
	local colour = if foot.kind == "buy" then T7.accent.green.onLight elseif foot.kind == "max" then T7.accent.gold.onLight elseif foot.kind == "short" then T7.accent.orange.onLight else C.inkSoft
	line(TreeCopy.render((U :: any)[foot.copy], params), 17, 24, { colour = colour })
	y += 24 + pad
	chip.Size = UDim2.fromOffset(W, y)
	chip.Visible = true
	seatCard()
	if fresh then
		Motion.pop(chip, { peak = 1.03 })
	end
end
local function hoverNode(id: string, on: boolean)
	if on then
		if not dragged then
			showChip(id)
		end
	elseif UserInputService.MouseEnabled then
		hideCard(id)
	end
end
onNodeHover = hoverNode

------------------------------------------------------------------------ buying
local function playKey(key: string, volume: number?)
	pcall(Audio.play, key, volume or 1) -- W6 adds TreeNodeBuy / TreeBranchUnlock; an unknown key stays silent
end

local function floatGain(id: string, text: string, colour: number)
	local spot = LAYOUT.nodes[id]
	if not spot or not world then
		return
	end
	local t = Ui.text({ text = text, colour = colour, size = 30, font = "display", ZIndex = 20, AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(120, 36), Position = UDim2.fromOffset(spot.x, spot.y - spot.r - 6) }, world)
	Motion.tween(t, 0.8, "decel", { Position = UDim2.fromOffset(spot.x, spot.y - spot.r - 60), TextTransparency = 1 }, 0.25)
	task.delay(1.2, function()
		t:Destroy()
	end)
end

local function burst(u: NodeUi, colour: number)
	local ringFx = circle({
		Name = "Burst", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, ZIndex = 4,
	}, u.button)
	local stroke = Ui.make("UIStroke", { Thickness = 8, Color = rgb(colour) }, ringFx)
	Motion.tween(ringFx, 0.5, "decel", { Size = UDim2.fromScale(2.4, 2.4) })
	Motion.tween(stroke, 0.5, "decel", { Transparency = 1 })
	task.delay(0.6, function()
		ringFx:Destroy()
	end)
end

local function buy(id: string)
	if busy[id] then
		return
	end
	local n = nodeDef(id)
	local u = nodeUi[id]
	if not n or not u then
		return
	end
	busy[id] = true
	local before = table.clone(TreeController.ctx().ranks)
	local a = accentOf(n.branch)
	-- feel first: the disc fills, a ring bursts, the sound plays; the server's answer settles the look
	u.fillScale.Scale = 0
	Motion.tween(u.fillScale, 0.32, "back", { Scale = 1 })
	Motion.pop(u.button, { peak = 1.22 })
	burst(u, a.base)
	local first = RadialModel.firstInBranch(TREE, before, id)
	playKey(if first then "TreeBranchUnlock" else "TreeNodeBuy")
	local stat = TreeCopy.stats[n.stat] or { kind = "percent" }
	floatGain(id, TreeModel.valueText(stat.kind, n.perRank), a.base)
	task.spawn(function()
		local res = TreeController.buy(id)
		busy[id] = nil
		if not (type(res) == "table" and res.ok) then
			Motion.shake(u.button, { amplitude = 6 })
			refresh(false)
		elseif selected == id then
			showChip(id)
		end
	end)
end

onNodeTap = function(id: string)
	selected = id
	local ctx = ctxNow()
	local n = nodeDef(id)
	if not n then
		return
	end
	local v = TreeModel.view(TreeController.Design4, TREE, n, ctx)
	if v.canBuy then
		buy(id)
	else
		local u = nodeUi[id]
		if u and v.state ~= "maxed" then
			Motion.shake(u.button, { amplitude = 5 })
		end
		playKey("uiClick", 0.4)
	end
	showChip(id)
end

------------------------------------------------------------------------ input
local function toBoard(pos: Vector3 | Vector2): Vector2
	local inset = GuiService:GetGuiInset()
	local origin = if board then board.AbsolutePosition else Vector2.zero
	return Vector2.new(pos.X, pos.Y) + inset - origin
end

local function countPointers(): number
	local n = 0
	for _ in pointers do
		n += 1
	end
	return n
end

local function zoomBy(factor: number, at: Vector2?)
	local v = viewSize()
	local p = at or Vector2.new(v.w / 2, v.h / 2)
	if camTween then
		camTween:Cancel()
	end
	cam = PanZoom.zoomAt(cam, factor, p.X, p.Y, v, limits)
	applyCam()
end

local function bindInput()
	table.insert(conns, UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			local p = toBoard(input.Position)
			if countPointers() == 0 then
				dragged = false
			end
			pointers[input] = { start = p, last = p }
		elseif input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
			RadialView.close()
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			zoomBy(1.2)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 or input.KeyCode == Enum.KeyCode.ButtonL2 then
			zoomBy(1 / 1.2)
		end
	end))
	table.insert(conns, UserInputService.InputChanged:Connect(function(input: InputObject, _processed: boolean)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseWheel then
			zoomBy(if input.Position.Z > 0 then 1.12 else 1 / 1.12, toBoard(UserInputService:GetMouseLocation() - GuiService:GetGuiInset()))
			return
		end
		if input.KeyCode == Enum.KeyCode.Thumbstick1 or input.KeyCode == Enum.KeyCode.Thumbstick2 then
			-- right stick pans; the left stick moves the selection between nodes (Roblox's own gamepad selection)
			if input.KeyCode == Enum.KeyCode.Thumbstick2 then
				stickVec = Vector2.new(input.Position.X, input.Position.Y)
				if stickVec.Magnitude > 0.2 and not stickLoop then
					-- transient: connected only while the stick is held over (perf budget registry)
					stickLoop = RunService.Heartbeat:Connect(function(dt: number)
						if stickVec.Magnitude <= 0.2 or not isOpenNow then
							if stickLoop then
								stickLoop:Disconnect()
								stickLoop = nil
							end
							return
						end
						cam = PanZoom.stick(cam, stickVec.X, stickVec.Y, dt, 700)
						applyCam()
					end)
				end
			end
			return
		end
		local mouseMove = t == Enum.UserInputType.MouseMovement
		local key: any = input
		if mouseMove then
			-- the mouse button's own InputObject is not the movement one: drag whichever mouse pointer is down
			key = nil
			for k, _ in pointers do
				if k.UserInputType == Enum.UserInputType.MouseButton1 then
					key = k
				end
			end
		elseif t ~= Enum.UserInputType.Touch then
			return
		end
		local ptr = if key then pointers[key] else nil
		if not ptr then
			return
		end
		local p = toBoard(input.Position)
		local count = countPointers()
		if count >= 2 and t == Enum.UserInputType.Touch then
			-- pinch: this finger and the other one
			local other: any = nil
			for k, o in pointers do
				if k ~= key then
					other = o
				end
			end
			if other then
				if camTween then
					camTween:Cancel()
				end
				cam = PanZoom.pinch(cam, { ptr.last.X, ptr.last.Y }, { other.last.X, other.last.Y }, { p.X, p.Y }, { other.last.X, other.last.Y }, viewSize(), limits)
				dragged = true
				applyCam()
			end
		else
			local slop = PanZoom.tapSlop(t == Enum.UserInputType.Touch)
			if (p - ptr.start).Magnitude > slop then
				dragged = true
			end
			if dragged then
				if camTween then
					camTween:Cancel()
				end
				local d = p - ptr.last
				cam = PanZoom.drag(cam, d.X, d.Y)
				applyCam()
			end
		end
		ptr.last = p
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input: InputObject)
		if pointers[input] then
			pointers[input] = nil
			if countPointers() == 0 then
				-- Activated fires after InputEnded on the same frame: keep `dragged` for that one check
				task.defer(function()
					if countPointers() == 0 then
						dragged = false
					end
				end)
			end
		end
	end))
	-- gamepad: the camera follows the selected node
	table.insert(conns, GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local sel = GuiService.SelectedObject
		if sel and nodeUi[sel.Name] and nodeUi[sel.Name].button == sel then
			local s = LAYOUT.nodes[sel.Name]
			glideTo(s.x, s.y, nil, 0.25)
			selected = sel.Name
			showChip(sel.Name)
		end
	end))
end

------------------------------------------------------------------------ chrome
local function chromeButton(name: string, r: RadialModel.Rect, parent: Instance, draw: (any) -> (), onTap: () -> ())
	local b = Ui.make("TextButton", {
		Name = name, Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = rgb(C.plate),
		Position = UDim2.fromOffset(r.x, r.y), Size = UDim2.fromOffset(r.w, r.h), ZIndex = 30, Selectable = true,
	}, parent)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.3, 0) }, b)
	Ui.make("UIStroke", { Thickness = 3, Color = rgb(C.white), Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	draw(b)
	b.Activated:Connect(function()
		Motion.pop(b, { peak = 1.12 })
		onTap()
	end)
	return b
end

local function centredIcon(key: string, size: number): (any) -> ()
	return function(b: any)
		local ic = Ui.icon(key, size, C.white, b)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 31
	end
end

local function build()
	local pg = player:WaitForChild("PlayerGui")
	local g = Ui.make("ScreenGui", {
		Name = "SplatSkillTree", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 23, -- over the HUD (10 to 21) and popups (22), under toasts (25) and reveals (27+)
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	}, pg)
	gui = g
	board = Ui.make("Frame", {
		Name = "Board", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = rgb(0x1E1748), ClipsDescendants = true, Active = true,
	}, g)
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(0x2B1F66), rgb(0x10122B)) }, board)
	world = Ui.make("Frame", { Name = "World", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0) }, board)
	scaleObj = Ui.make("UIScale", { Scale = cam.zoom }, world)
	local val = Instance.new("Vector3Value")
	val.Name = "Cam"
	val.Parent = g
	camValue = val
	val.Changed:Connect(function(v: Vector3)
		cam = { x = v.X, y = v.Y, zoom = v.Z }
		applyCam()
	end)
	drawEdges()
	pointsText = drawCentre()
	drawLabels()
	for _, id in LAYOUT.order do
		drawNode(id)
	end

	local v = viewSize()
	local ch = RadialModel.chrome(v.w, v.h, 0)
	local top = Ui.make("Frame", { Name = "Chrome", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 30 }, g)
	-- points plate: point icon + number (the centre node says the same, this one never scrolls away)
	local plate = Ui.make("Frame", {
		Name = "Points", BackgroundColor3 = rgb(T7.accent.violet.base), BorderSizePixel = 0, ZIndex = 30,
		Position = UDim2.fromOffset(ch.points.x, ch.points.y), Size = UDim2.fromOffset(ch.points.w, ch.points.h),
	}, top)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, plate)
	Ui.make("UIStroke", { Thickness = 4, Color = rgb(C.ink) }, plate)
	local pic = Draw.icon(plate, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, ch.points.h - 12, C.white)
	pic.Position = UDim2.fromOffset(8, 6)
	pic.ZIndex = 31
	local ptxt = Ui.text({ Name = "Count", text = "0", size = 28, font = "display", ZIndex = 31, Size = UDim2.new(1, -ch.points.h, 1, 0), Position = UDim2.fromOffset(ch.points.h, 0) }, plate)
	plateText = ptxt
	chromeParts.points = plate
	chromeParts.close = chromeButton("Close", ch.close, top, centredIcon("close", 26), function()
		RadialView.close()
	end)
	chromeParts.zoomIn = chromeButton("ZoomIn", ch.zoomIn, top, centredIcon("plus", 24), function()
		zoomBy(1.25)
	end)
	chromeParts.home = chromeButton("Home", ch.home, top, function(b: any)
		local ic = Draw.icon(b, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, 28, C.white)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 31
	end, function()
		glideTo(0, RadialModel.homeY(viewSize().h), RadialModel.startZoom(viewSize().w, viewSize().h), 0.4)
	end)
	chromeParts.zoomOut = chromeButton("ZoomOut", ch.zoomOut, top, function(b: any)
		-- a minus: a white bar (no glyph for it in the icon set)
		local bar = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 5), BackgroundColor3 = rgb(C.white), BorderSizePixel = 0, ZIndex = 31 }, b)
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, bar)
	end, function()
		zoomBy(1 / 1.25)
	end)
	chip = Ui.make("Frame", {
		Name = "Chip", BackgroundColor3 = rgb(C.paper), BorderSizePixel = 0, ZIndex = 30, Visible = false,
		Position = UDim2.fromOffset(ch.chip.x, ch.chip.y), Size = UDim2.fromOffset(ch.chip.w, ch.chip.h),
	}, top)
	-- a phone turning or a window resizing: the chrome follows the new size and the camera re-clamps
	board:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local now = viewSize()
		local c2 = RadialModel.chrome(now.w, now.h, 0)
		for key, part in chromeParts do
			local r = (c2 :: any)[key]
			if r then
				part.Position = UDim2.fromOffset(r.x, r.y)
				part.Size = UDim2.fromOffset(r.w, r.h)
			end
		end
		limits = PanZoom.limits(LAYOUT.bounds, now)
		applyCam()
	end)
end

------------------------------------------------------------------------ open and close
function RadialView.isOpen(): boolean
	return isOpenNow
end

function RadialView.open(branch: string?)
	if isOpenNow then
		return
	end
	if not gui then
		-- a half-built screen opens blank: on any build error drop it, say why, and try again next open
		local okB, errB = pcall(build)
		if not okB then
			warn("RadialView: building the skill tree failed: " .. tostring(errB))
			if gui then
				(gui :: ScreenGui):Destroy()
				gui = nil
			end
			return
		end
	end
	local g = gui :: ScreenGui
	isOpenNow = true
	g.Enabled = true
	BlasterLink.lock(LOCK)
	Cursor.hold(LOCK)
	pcall(Audio.play, "uiOpen", 0.6)
	local v = viewSize()
	limits = PanZoom.limits(LAYOUT.bounds, v)
	lastRanks = table.clone(TreeController.ctx().ranks)
	refresh(false)
	-- open on the branch asked for, else on the first node that can be bought, else on the centre
	local ctx = TreeController.ctx()
	local views: { [string]: any } = {}
	for _, n in TREE.nodes do
		views[n.id] = TreeModel.view(TreeController.Design4, TREE, n, ctx)
	end
	local focus = RadialModel.focus(LAYOUT.order, views)
	local label = if branch then LAYOUT.labels[branch] else nil
	local z = RadialModel.startZoom(v.w, v.h)
	cam = { x = 0, y = 0, zoom = z * 0.8 }
	applyCam()
	if firstShown then
		local f = RadialModel.firstCam(LAYOUT, firstShown, v.w, v.h)
		glideTo(f.x, f.y, f.zoom, 0.5)
	elseif label then
		glideTo(label.x, label.y, z, 0.5)
	elseif focus then
		local s = LAYOUT.nodes[focus]
		glideTo(s.x * 0.5, s.y * 0.5, z, 0.5) -- halfway: the centre and the glowing node both in view
	else
		glideTo(0, 0, z, 0.5)
	end
	hideCard(nil)
	bindInput()
	unsubscribe = TreeController.onChanged(function()
		refresh(true)
		if cardFor then
			showChip(cardFor) -- the points or the rank changed under it
		end
	end)
	if UserInputService.GamepadEnabled and focus and nodeUi[focus] then
		GuiService.SelectedObject = nodeUi[focus].button
	end
end

function RadialView.close()
	if not isOpenNow then
		return
	end
	isOpenNow = false
	for _, c in conns do
		c:Disconnect()
	end
	table.clear(conns)
	table.clear(pointers)
	if stickLoop then
		stickLoop:Disconnect()
		stickLoop = nil
	end
	if unsubscribe then
		unsubscribe()
		unsubscribe = nil
	end
	for _, u in nodeUi do
		if u.breathe then
			u.breathe:cancel(false)
			u.breathe = nil
		end
		u.look = ""
	end
	if gui then
		gui.Enabled = false
	end
	if GuiService.SelectedObject and gui and GuiService.SelectedObject:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	BlasterLink.unlock(LOCK)
	Cursor.release(LOCK)
	pcall(Audio.play, "uiClose", 0.6)
end

return RadialView
