--!strict
-- Services.Cinematics (owner: Interface): play(result), isPlaying().
-- Queues TameResults, plays one at a time. Tiers come from Config.Rarities[rarity].cinematic. All timing and
-- animation values come from CinematicTimeline, CinematicFx and Celebration (pure, Lune-tested); this file only
-- drives Roblox instances: the card, the screen layers in SplatFx, the HUD, the camera and the world creature.
-- Camera work is per-frame relative to the creature, always restored (finish() is idempotent and watchdogged).
--
-- Spec 5.1 (tame pops) and 5.2 (Mythic and Secret reveals, shot by shot). Reduced motion: shorter, no shake, no orbit,
-- no slow motion, no slam, no confetti, flashes capped at 0.35. Low effects: half the particles, no rays.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local CameraRig = require(script.Parent.CameraRig)
local Celebration = require(script.Parent.Celebration)
local Celebrations = require(script.Parent.Celebrations)
local ClientEvents = require(script.Parent.ClientEvents)
local BlasterLink = require(script.Parent.BlasterLink)
local CinematicFx = require(script.Parent.CinematicFx)
local CinematicQueue = require(script.Parent.CinematicQueue)
local CinematicStyle = require(script.Parent.CinematicStyle)
local CinematicTimeline = require(script.Parent.CinematicTimeline)
local ClientState = require(script.Parent.ClientState)
local CreatureIcon = require(script.Parent.CreatureIcon)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local FxScreen = require(script.Parent.FxScreen)
local Hud = require(script.Parent.Hud)
local HudFrame = require(script.Parent.HudFrame)
local Layout = require(script.Parent.Layout)
local Present = require(script.Parent.Present)
local Motion = require(script.Parent.Motion)
local Panels = require(script.Parent.Panels)
local RevealPolicy = require(script.Parent.RevealPolicy)
local Sky = require(script.Parent.Sky)
local SkipPlace = require(script.Parent.SkipPlace)
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)
local TierWord = require(script.Parent.TierWord)
local Theme7 = require(script.Parent.Theme7)
local CardLayout = require(script.Parent.CardLayout)
local CameraLease = require(script.Parent.CameraLease)
local CineTarget = require(script.Parent.CineTarget)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Cinematics = {}

local Config = Deps.Config
local Events = Deps.Events
local Net = Deps.Net
local World = Deps.World
local localPlayer = Players.LocalPlayer

local RENDER_NAME = "SplatCinematic"
local LOCK = "cinematic"
local DROPS = 24
-- The big tier word sits above the full-screen flash: the Secret aurora wash used to lie over its dark plate and turn
-- purple on purple (QA 11 Dec retest 2 issue 3, 1.7:1). Pure white and ink never get washed this way.
local FLASH_Z = 9
local TITLE_Z = FLASH_Z + 1

local queue = CinematicQueue.new(2)
local running = false
local gui: ScreenGui? = nil
local ui: any = {}
local activeCleanup: (() -> ())? = nil

------------------------------------------------------------------------ overlay
local function colourSeq(stops: { { number } }): ColorSequence
	local pts: { ColorSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(pts, ColorSequenceKeypoint.new(s[1], Ui.rgb(s[2])))
	end
	return ColorSequence.new(pts)
end

local function roundBlob(parent: Instance, name: string, size: number, z: number): GuiObject
	-- the splat atlas when it is uploaded, a round frame until then
	local atlas = (require(script.Parent.Assets) :: any).splat
	if atlas.id ~= "" and atlas.id ~= "rbxassetid://0" then
		local cell = (require(script.Parent.Assets) :: any).cell(atlas, math.random(1, atlas.count))
		return Ui.make("ImageLabel", {
			Name = name, BackgroundTransparency = 1, Image = atlas.id, ImageRectOffset = Vector2.new(cell[1], cell[2]),
			ImageRectSize = Vector2.new(cell[3], cell[4]), Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false, ZIndex = z, Rotation = math.random(0, 359),
		}, parent)
	end
	local b = Ui.frame({ Name = name, Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = z }, parent)
	Ui.pill(b)
	return b
end

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	-- DisplayOrder 30: above the panels (20) and the toasts (25), below SplatFx (40) which holds the letterbox,
	-- vignette and edge glow, so those lie over the card edges as the spec wants
	local g = Ui.make("ScreenGui", {
		Name = "SplatCinematic", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	}, localPlayer:WaitForChild("PlayerGui"))
	gui = g
	local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, g)
	ui.root = root
	ui.scale = Ui.make("UIScale", { Scale = 1 }, root)
	-- root is sized in screen px / scale each frame so design px work like the HUD
	ui.flash = Ui.frame({ Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(0xFFFFFF), BackgroundTransparency = 1, ZIndex = FLASH_Z, Active = false }, root)
	ui.flashAurora = Ui.make("UIGradient", { Name = "Aurora", Color = colourSeq(Theme.recipes.aurora.stops), Rotation = 0, Enabled = false }, ui.flash)

	-- paint droplets that converge on the creature during the freeze (screen-space)
	ui.drops = {}
	for i = 1, DROPS do
		local d = Ui.frame({ Name = "Drop" .. i, Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 2, Active = false }, root)
		Ui.pill(d)
		ui.drops[i] = { frame = d, angle = (i / DROPS) * math.pi * 2 + math.random() * 0.4, jitter = 0.8 + math.random() * 0.4 }
	end
	-- splat blobs that burst out of the centre at the flash
	ui.burst = {}
	for i = 1, 28 do
		local size = math.random(40, 90)
		local b = roundBlob(root, "Burst" .. i, size, 2)
		ui.burst[i] = { frame = b, angle = (i / 28) * math.pi * 2 + math.random() * 0.3, speed = 0.6 + math.random() * 0.4, size = size }
	end
	-- Centre-screen creature icon. With no icon for the creature nothing is drawn.
	ui.splat = Ui.make("ImageLabel", { Name = "Splat", BackgroundTransparency = 1, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(150, 150), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Visible = false, ZIndex = 3 }, root)
	ui.hasIcon = false
	-- rays sit behind the creature or the card; Motion.rays draws inside this host
	ui.rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(200, 200), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3, Active = false }, root)
	-- twinkles around the creature in shot 4
	ui.sparks = {}
	for i = 1, 16 do
		local sp = Ui.frame({ Name = "Spark" .. i, Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, Visible = false, ZIndex = 4, Active = false }, root)
		Ui.corner(sp, 3)
		ui.sparks[i] = { frame = sp, born = -10, life = 0.4, x = 0, y = 0 }
	end
	-- Secret: lightning crackle at the screen edges
	ui.bolts = {}
	for i = 1, 2 do
		local bolt = Ui.frame({ Name = "Bolt" .. i, Size = UDim2.fromOffset(8, 260), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Ui.rgb(0xFFFFFF), Visible = false, ZIndex = 8, Active = false }, root)
		Ui.corner(bolt, 4)
		Ui.stroke(bolt, 3, 0x3FE0D0)
		ui.bolts[i] = bolt
	end

	-- the big centre tier word (Mythic, Secret), with two glitch copies for Secret
	-- Paintbox: the big word is the hero face in mega, the tier gradient in the glyphs and the ink stroke, no plate
	ui.title = TierWord.build(root, { Name = "BigTier", size = 64, bare = true, Size = UDim2.fromOffset(10, 96), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.22), ZIndex = TITLE_Z })
	ui.titleScale = Ui.make("UIScale", { Scale = 1 }, ui.title.holder)
	ui.titleGhosts = {}
	for i, tint in { 0x3FE0D0, 0xFF4FA3 } do
		local gl = Ui.text({ Name = "Ghost" .. i, text = "", size = 64, colour = tint, outline = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 1), ZIndex = ui.title.label.ZIndex - 1 }, ui.title.plate)
		gl.AutomaticSize = Enum.AutomaticSize.X
		gl.TextTransparency = 1
		ui.titleGhosts[i] = gl
	end
	ui.title.holder.Visible = false

	-- the tier card: shadow, then a CanvasGroup face (fades as one), wrapped in an auto-sized holder
	local holder = Ui.make("Frame", { Name = "CardHolder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(300, 200), Visible = false, ZIndex = 5, Active = false }, root)
	ui.cardHolder = holder
	ui.cardH = 200 -- set from CardLayout in setCard; the holder and card are never AutomaticSize (no feedback)
	ui.cardScale = Ui.make("UIScale", { Scale = 1 }, holder)
	-- Paintbox card (brand 6: the collected-pet card is the Pets rarity block): the tier's block edge under a white
	-- card, the tier frame round it, a flat ink shadow straight down
	ui.cardShadow = Ui.frame({ Name = "Shadow", Size = UDim2.new(1, 0, 1, Theme7.edge.card), Position = UDim2.fromOffset(0, Theme7.edge.card + Theme7.shadow.offsetY), BackgroundColor3 = Ui.rgb(Theme7.colours.shadow), BackgroundTransparency = Theme7.shadow.transparency, ZIndex = 3 }, holder)
	Ui.corner(ui.cardShadow, Theme7.radius.panel)
	ui.cardEdge = Ui.frame({ Name = "Edge", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, Theme7.edge.card), BackgroundColor3 = Ui.rgb(Theme7.rarity.Common.edge), ZIndex = 4 }, holder)
	Ui.corner(ui.cardEdge, Theme7.radius.panel)
	Ui.stroke(ui.cardEdge, Theme7.outline.normal, Theme7.colours.ink)
	local card = Ui.make("CanvasGroup", { Name = "Card", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.05, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, holder)
	Ui.corner(card, Theme7.radius.panel)
	-- The face colour lives on a background frame under the content. A UIGradient on the CanvasGroup itself tints the
	-- tier word and every text row (QA 11 Dec issue 5: dark text on a dark plate).
	card.BackgroundTransparency = 1
	local cardFill = Ui.canvasFill(card)
	cardFill.BackgroundTransparency = 0
	ui.cardFace = Ui.gradient(cardFill, Theme7.colours.card, Theme7.colours.paper, 90)
	ui.cardStroke = Ui.stroke(card, 5, Theme7.colours.ink)
	ui.cardStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	-- The list layout lives on an inner Content frame, never on the card itself: Ui.shineLayer (and any other overlay)
	-- parented into a layout container becomes a list row and inflates it (QA 10 Dec issue 1).
	local content = Ui.make("Frame", { Name = "Content", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Active = false }, card)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, content)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, CardLayout.PAD_TOP), PaddingBottom = UDim.new(0, CardLayout.PAD_BOTTOM), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, content)
	ui.cardContent = content
	local function row(name: string, order: number, h: number, size: number): TextLabel
		-- ink on the paper card: no outline (brand 2.3)
		local l = Ui.text({ text = "", Name = name, size = size, ink = true, font = if name == "Name" then "display" else "bodyBold", Size = UDim2.new(1, 0, 0, h) }, content)
		l.LayoutOrder = order
		l.TextScaled = true
		Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 11 }, l)
		return l
	end
	ui.card = card
	-- icon box: the icon sits inside a fixed holder so Motion.pop scales it from its centre
	local iconBox = Ui.make("Frame", { Name = "IconBox", BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 120), LayoutOrder = 0, Visible = false }, content)
	ui.cardIconBox = iconBox
	ui.cardIcon = Ui.make("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, iconBox)
	-- tier word: ink stroke, gradient fill and a dark plate, so SECRET reads on the dark card (QA test 2 issue 7)
	ui.tierWord = TierWord.build(content, { Name = "Tier", size = 26, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
	ui.tier = ui.tierWord.label
	ui.name = row("Name", 2, 44, 40)
	ui.finish = row("Finish", 3, 24, 22)
	ui.odds = row("Odds", 4, 38, 34)
	ui.meta = row("Meta", 5, 22, 18)
	ui.rows = { ui.name, ui.finish, ui.odds, ui.meta }

	do -- Skip lives in its own gui above SplatFx (40): under the vignette it rendered as a blank dark box.
		-- Built here directly (moving a built button lost its face), and always driven through its holder.
		local sg = Ui.make("ScreenGui", {
			Name = "SplatCinematicSkip", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 45,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
		}, localPlayer:WaitForChild("PlayerGui"))
		local skipRoot = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, sg)
		local skipScale = Ui.make("UIScale", { Scale = ui.scale.Scale }, skipRoot)
		ui.scale:GetPropertyChangedSignal("Scale"):Connect(function()
			skipScale.Scale = ui.scale.Scale
		end)
		ui.skip = Ui.button({ Name = "Skip", text = Copy.buttons.skip, width = 150, height = 56, variant = "quiet", size = 22, AnchorPoint = Vector2.zero, ZIndex = 7 }, skipRoot)
		ui.skipHolder = ui.skip.Parent
		ui.skipHolder.Visible = false
		local g2: any = gui
		sg.Enabled = g2.Enabled
		g2:GetPropertyChangedSignal("Enabled"):Connect(function()
			sg.Enabled = g2.Enabled
		end)
	end
end

------------------------------------------------------------------------ creature lookup
local function modelHolds(m: Instance, uid: string): boolean
	return m:GetAttribute(World.CreatureAttributes.Uid) == uid
end

local function findCreature(uid: string): Model?
	local live = Workspace:FindFirstChild(World.Folders.Creatures)
	if live then
		for _, m in live:GetChildren() do
			if m:IsA("Model") and modelHolds(m, uid) then
				return m
			end
		end
	end
	local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
	local mine = if pens then pens:FindFirstChild(tostring(localPlayer.UserId)) else nil
	if mine then
		for _, m in mine:GetChildren() do
			if m:IsA("Model") and modelHolds(m, uid) then
				return m
			end
		end
	end
	return nil
end

-- Last known position and size of creatures. A tamed creature is usually gone from Workspace by the time the
-- TameResult reaches the client, so the reveal orbits the spot it was last seen (QA test 2 issue 6: the camera used
-- to circle "a point in front of the player"). The blaster's aim target is polled at 10 Hz; play() adds the model
-- itself if it is still there.
type Snap = { pos: Vector3, size: Vector3, at: number }
local snaps: { [string]: Snap } = {}
local snapOrder: { string } = {}
local SNAP_KEEP = 24
local SNAP_MAX_AGE = 20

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

------------------------------------------------------------------------ stage copies (feel11)
-- The server removes a tamed creature as it is caught, so the reveal frames a client-only "stage" copy of it: the
-- wild model copied the moment the TameResult arrives, else the creature's template where it was last seen, else
-- beside the player (rewards, starters, hatches). Rules and order: CineTarget. A stage lives for its reveal only.
local stages: { [string]: Model } = {}
local stageFolder: Folder? = nil
local function stageHost(): Folder
	if stageFolder and stageFolder.Parent then
		return stageFolder
	end
	local f = Instance.new("Folder")
	f.Name = "CinematicStage" -- outside Creatures / PenCreatures so nothing mistakes it for a pet
	f.Parent = Workspace
	stageFolder = f
	return f
end

local function alive(m: Instance?): boolean
	return m ~= nil and m.Parent ~= nil
end

-- Still, client-only: anchored, no collisions, no queries (the camera casts and the blaster never hit it), no
-- scripts, GUIs, sounds or attributes.
local function prepStage(m: Model, at: CFrame?): Model?
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("LuaSourceContainer") or d:IsA("LayerCollector") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	for a in m:GetAttributes() do
		m:SetAttribute(a, nil)
	end
	if not m.PrimaryPart then
		m.PrimaryPart = m:FindFirstChildWhichIsA("BasePart", true)
	end
	if not m.PrimaryPart then
		m:Destroy()
		return nil
	end
	m.Name = "CinematicStage"
	if at then
		m:PivotTo(at)
	end
	m.Parent = stageHost()
	return m
end

local function templateOf(creatureId: any): Model?
	local def = if type(creatureId) == "string" then Config.CreatureById[creatureId] else nil
	local lib = game:GetService("ReplicatedStorage"):FindFirstChild("CreatureModels")
	local src = if def and lib then lib:FindFirstChild(def.modelKey) else nil
	return if src and src:IsA("Model") then src else nil
end

-- Ground height under a point (the stage stands on the floor, not in the air), else the point itself.
local function groundAt(pos: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = { stageHost() }
	if localPlayer.Character then
		table.insert(ex, localPlayer.Character)
	end
	params.FilterDescendantsInstances = ex
	local hit = Workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position else pos
end

-- A template copy standing on the ground at `pos` (bottom on the floor), facing the camera.
local function templateStage(creatureId: any, pos: Vector3): Model?
	local src = templateOf(creatureId)
	if not src then
		return nil
	end
	local ok, copy = pcall(function()
		return src:Clone()
	end)
	if not ok or not copy then
		return nil
	end
	local floor = groundAt(pos)
	local cam = Workspace.CurrentCamera
	local face = if cam then Vector3.new(cam.CFrame.Position.X, floor.Y, cam.CFrame.Position.Z) else floor + Vector3.zAxis
	local at = if (face - floor).Magnitude > 0.1 then CFrame.lookAt(floor, face) else CFrame.new(floor)
	local m = prepStage(copy, at)
	if m then
		local okB, cf, size = pcall(function()
			return m:GetBoundingBox()
		end)
		if okB then
			-- lift so the box's bottom rests on the floor
			m:PivotTo(m:GetPivot() + Vector3.new(0, floor.Y - ((cf :: CFrame).Position.Y - (size :: Vector3).Y / 2), 0))
		end
	end
	return m
end

-- Copies the wild model now, while it still exists (play() calls this as the TameResult lands).
local function stageFromLive(uid: string, live: Model): Model?
	if alive(stages[uid]) then
		return stages[uid]
	end
	local ok, copy = pcall(function()
		return live:Clone()
	end)
	if not ok or not copy then
		return nil
	end
	local m = prepStage(copy, live:GetPivot())
	if m then
		stages[uid] = m
	end
	return m
end

local function dropStage(uid: string)
	local m = stages[uid]
	stages[uid] = nil
	if m then
		m:Destroy()
	end
end

local function penCopy(uid: string): Model?
	local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
	local mine = if pens then pens:FindFirstChild(tostring(localPlayer.UserId)) else nil
	if mine then
		for _, m in mine:GetDescendants() do
			if m:IsA("Model") and m:GetAttribute(World.CreatureAttributes.Uid) == uid then
				return m
			end
		end
	end
	return nil
end

-- Distance from `from` to the first solid thing on the way to `to`, or nil when the way is clear. Skips the player,
-- creatures, blaster effects and see-through parts (re-casting past them), as the spec asks.
local function castHitLen(from: Vector3, to: Vector3, model: Model?): number?
	local total = (to - from).Magnitude
	if total < 0.1 then
		return nil
	end
	local unit = (to - from).Unit
	local ex: { Instance } = {}
	if localPlayer.Character then
		table.insert(ex, localPlayer.Character)
	end
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures, "BlasterEffects", "SplatGuide" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	if model then
		table.insert(ex, model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local origin, travelled = from, 0
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ex
		local res = Workspace:Raycast(origin, unit * (total - travelled), params)
		if not res then
			return nil
		end
		if res.Instance.Transparency >= 0.5 then
			table.insert(ex, res.Instance)
			origin = res.Position
			travelled = (res.Position - from).Magnitude
			if travelled >= total then
				return nil
			end
		else
			return (res.Position - from).Magnitude
		end
	end
	return nil
end

-- Like castHitLen, but with a radius margin: casts one ray per CameraRig.RAY_OFFSETS entry (centre plus four sides) and
-- keeps the shortest hit, so the camera cannot clip scenery that only the edge of its sphere would touch.
local function castHitLenR(from: Vector3, to: Vector3, model: Model?): number?
	local dir = to - from
	if dir.Magnitude < 0.1 then
		return nil
	end
	local unit = dir.Unit
	local right = unit:Cross(Vector3.yAxis)
	if right.Magnitude < 0.05 then
		right = unit:Cross(Vector3.xAxis)
	end
	right = right.Unit
	local up = right:Cross(unit).Unit
	local best: number? = nil
	for _, o in CameraRig.RAY_OFFSETS do
		local off = right * (o[1] * CameraRig.RADIUS) + up * (o[2] * CameraRig.RADIUS)
		local hit = castHitLen(from + off, to + off, model)
		if hit and (best == nil or hit < best) then
			best = hit
		end
	end
	return best
end

-- Pass 11 QA1: is a camera spot inside solid scenery (a bush, a rock)? Ignores the player, creatures, effects and
-- see-through parts, like castHitLen.
local function insideScenery(at: Vector3, model: Model?): boolean
	local ex: { Instance } = {}
	if localPlayer.Character then
		table.insert(ex, localPlayer.Character)
	end
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures, "BlasterEffects", "SplatGuide" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	if model then
		table.insert(ex, model)
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = ex
	op.MaxParts = 8
	for _, p in Workspace:GetPartBoundsInRadius(at, CameraRig.RADIUS, op) do
		if p.Transparency < 0.5 then
			return true
		end
	end
	return false
end

------------------------------------------------------------------------ one cinematic
-- Confetti colours per tier (spec 5.1 and 5.2).
local function confettiPalette(rank: number, rarityId: string): { number }
	local row = (Theme7.rarity :: any)[rarityId] or Theme7.rarity.Common
	if rank == 2 then
		return { Theme7.accent.green.top, 0xFFFFFF }
	elseif rank == 3 then
		return { row.top, row.base, 0xFFFFFF }
	elseif rank == 4 then
		return { row.top, row.base, 0xFFFFFF }
	elseif rank == 5 then
		return { Theme7.accent.gold.top, 0xFFFFFF, row.top }
	elseif rarityId == "Secret" then
		return { Theme7.recipes.aurora.stops[1][2], Theme7.recipes.aurora.stops[2][2], Theme7.recipes.aurora.stops[3][2], 0xFFFFFF }
	elseif rank >= 6 then
		return { Theme7.recipes.mythic.stops[1][2], Theme7.recipes.mythic.stops[2][2], Theme7.recipes.mythic.stops[3][2], 0xFFFFFF }
	end
	return { Theme7.accent.green.top, 0xFFFFFF }
end

-- Drops every shine layer a previous reveal left on or beside the card, so each reveal starts from a clean card.
local function resetCardShine()
	for _, host in { ui.card, ui.cardHolder } do
		for _, c in host:GetChildren() do
			if string.sub(c.Name, 1, 10) == "ShineLayer" then
				c:Destroy()
			end
		end
	end
end

-- Card height from the rows that are visible now; called after setCard has set every row's Visible.
local function sizeCard()
	local rows: { number } = {}
	for _, r in ui.cardContent:GetChildren() do
		if r:IsA("GuiObject") and r.Visible and not r:IsA("UIListLayout") then
			table.insert(rows, r.Size.Y.Offset)
		end
	end
	ui.cardH = CardLayout.height(rows)
end

local function setCard(result: any, rarity: any, plan: any, preset: Celebration.Preset)
	local def = Config.CreatureById[result.creatureId]
	local finish = Config.FinishById[result.finish]
	-- text, borders and particles use the readable tier colour: Secret's own colour is near black
	local colour = Theme.rarityText(result.rarity)
	TierWord.set(ui.tierWord, result.rarity, string.upper(rarity.displayName) .. (if result.isNewToIndex then "  " .. Copy.cinematic.newEntry else ""))
	TierWord.set(ui.title, result.rarity, string.upper(rarity.displayName))
	ui.title.label.TextSize = Theme7.type("mega", Ui.form(), Ui.scale())
	TierWord.styleLabel(ui.title.label, result.rarity, ui.title.label.TextSize)
	for _, gl in ui.titleGhosts do
		gl.Text = string.upper(rarity.displayName)
		gl.TextSize = ui.title.label.TextSize
		gl.TextTransparency = 1
	end
	-- R3: a pity Legendary (or a forced Mythic) carries the gold "Guaranteed!" stamp on the card's corner; it slams in
	-- with the tier word (tierPop)
	local stamp = ui.cardHolder:FindFirstChild("Guaranteed")
	if result.guaranteed == true then
		if not stamp then
			local holder, face = Ui.surface({
				Name = "Guaranteed", Size = UDim2.fromOffset(176, 40), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 12, 0, 4),
				fill = "gold", radius = Theme7.radius.chip, elevation = 1, stroke = Theme7.outline.normal, ZIndex = 40,
			}, ui.cardHolder)
			holder.Rotation = -6
			Ui.text({ Name = "Label", text = Copy.cinematic.guaranteed, font = "hero", size = 24, colour = Theme7.colours.ink, outline = false,
				Size = UDim2.new(1, -12, 1, -4), Position = UDim2.fromOffset(6, 2), fit = true, ZIndex = 41 }, face)
			stamp = holder
		end
		(stamp :: GuiObject).Visible = true
	elseif stamp then
		(stamp :: GuiObject).Visible = false
	end
	local isAlpha = result.source == "Alpha"
	ui.name.Text = if def then def.displayName else result.creatureId
	if isAlpha then
		ui.name.Text = Copy.render(Copy.cinematic.alphaName, { creature = ui.name.Text })
	end
	local row7 = (Theme7.rarity :: any)[result.rarity] or Theme7.rarity.Common
	ui.name.TextColor3 = Ui.rgb(Theme7.colours.ink)
	if finish and result.finish ~= "None" and finish.displayName ~= "" then
		ui.finish.Text = finish.displayName
		ui.finish.TextColor3 = Ui.rgb(row7.onLight)
		ui.finish.Visible = true
	else
		ui.finish.Visible = false
	end
	if rarity.rank >= 4 and type(result.oddsOneIn) == "number" then
		ui.odds.Text = Format.odds(result.oddsOneIn)
		ui.odds.TextColor3 = Ui.rgb(CinematicStyle.card.oddsText)
		ui.odds.Visible = true
	else
		ui.odds.Visible = false
	end
	local meta: string
	if result.penFull then
		meta = Copy.cinematic.penFull
	elseif rarity.rank >= 5 then
		meta = Copy.render(Copy.cinematic.tamedBy, { name = localPlayer.DisplayName })
	else
		meta = Copy.render(Copy.cinematic.income, { rate = Format.rate(result.incomePerSecond or 0) })
	end
	if isAlpha and not result.penFull then
		meta = Copy.cinematic.alphaMeta
	end
	ui.meta.Text = meta
	ui.meta.TextColor3 = Ui.rgb(if result.penFull then Theme7.accent.orange.onLight else Theme7.colours.inkSoft)
	-- card face: white into paper for every tier (Secret too: its word and frame carry it); the block edge under the
	-- card is the tier's edge colour, the frame round it the tier gradient
	ui.cardFace.Color = ColorSequence.new(Ui.rgb(Theme7.colours.card), Ui.rgb(Theme7.colours.paper))
	ui.cardEdge.BackgroundColor3 = Ui.rgb(row7.edge)
	ui.cardStroke.Thickness = row7.frame + 2
	local old = ui.cardStroke:FindFirstChild("StrokeGradient")
	if old then
		Motion.cancelAll(old)
		old:Destroy()
	end
	ui.cardStroke.Color = Color3.new(1, 1, 1)
	Ui.gradientFor(ui.cardStroke, "rarity:" .. result.rarity).Name = "StrokeGradient"
	-- icon: small flourish centre-screen for every tame, in the card for Rare and up
	local icon = CreatureIcon.iconFor(Config.Icons, result.creatureId, true)
	ui.hasIcon = icon ~= nil
	if icon then
		ui.splat.Image = icon.image
		ui.cardIcon.Image = icon.image
		ui.cardIcon.ImageColor3 = Ui.rgb(CreatureIcon.NORMAL)
	end
	ui.cardIconBox.Visible = icon ~= nil and (rarity.rank >= 3 or isAlpha)
	if isAlpha then
		-- an Alpha is a boss kill: a gold flash and a second confetti burst land just after the tier card settles
		task.delay(0.9, function()
			Motion.flash(Theme.grad.gold.top, 0.3, 0.4)
			local p = ui.cardHolder.AbsolutePosition
			Motion.confetti(Vector2.new(p.X + ui.cardHolder.AbsoluteSize.X / 2, p.Y + 6), 36, { Theme.grad.gold.top, Theme.grad.gold.bottom, 0xFFFFFF, colour })
			Audio.play("flashStinger", 0.8)
		end)
	end
	local scale = ui.cardIcon:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 1
	end
	ui.tierWord.plate.Position = UDim2.fromScale(0.5, 0.5)
	Motion.scaleOf(ui.tierWord.plate).Scale = 1
	for _, r in ui.rows do
		r.TextTransparency = 0
		local st = r:FindFirstChildOfClass("UIStroke")
		if st then
			st.Transparency = 0
		end
	end
	ui.card.GroupTransparency = 0
	resetCardShine()
	sizeCard()
end

local currentUid: string? = nil -- the reveal on screen now (PetPopup waits for it)

local function runOne(item: CinematicQueue.Item)
	currentUid = item.uid
	ensureGui()
	local g = gui :: ScreenGui
	local result = item.payload
	local rarity = Config.RarityById[result.rarity]
	if not rarity then
		return
	end
	local state = ClientState.get()
	local settings = if state and state.settings then state.settings else {}
	local lowEffects = settings.lowEffects == true
	local reduced = Motion.isReduced()
	local isFirst = state ~= nil and state.stats ~= nil and (state.stats.tames or 0) <= 1
	-- pass 4: UI.client marks a first-time reveal with firstKind ("species" | "variant", CollectRule). A new variant
	-- of a known species is not a repeat: it gets the full reveal for its rarity too.
	-- pass 11 (Config.FirstSession.jackpot): the first-session lucky tame plays as a Legendary-sized reveal whatever its
	-- rarity: pull-in, slow motion, flash, rays, letterbox, the tier colour sweep and the Jackpot stinger. No buttons,
	-- it never waits for a tap, so it is allowed during the tutorial.
	local jackpot = result.jackpot == true
	local legend = Config.Rarities[5]
	local useRarity = if jackpot and rarity.rank < 5 and legend then legend else rarity
	local plan = CinematicTimeline.plan({
		cinematic = useRarity.cinematic, seconds = useRarity.cinematicSeconds, rank = useRarity.rank,
		repeatTame = result.firstKind == nil and result.isNewToIndex == false, skipSetting = settings.skipCinematics == true,
		lowEffects = lowEffects, quick = item.quick, reduced = reduced,
	})
	-- celebrations draw below the coins pill and the first toast rows
	local hudRows = HudFrame.toastRows(g.AbsoluteSize)
	local toastRowsSeen = math.min(2, hudRows)
	local preset = Celebration.forRank(useRarity.rank, { lowEffects = lowEffects, reduced = reduced, isFirst = isFirst })
	if jackpot then
		-- the loudest thing in the first ten minutes: Mythic-sized confetti and flash on a Legendary timeline
		local top = Celebration.forRank(6, { lowEffects = lowEffects, reduced = reduced })
		preset.confetti, preset.flashPeak, preset.edgeGlow = top.confetti, top.flashPeak, math.max(preset.edgeGlow, top.edgeGlow)
		task.delay(plan.flashStart or 1, function()
			local okJ, snd = pcall(Audio.play, "Jackpot", 1)
			if not okJ or snd == nil then
				pcall(Audio.play, "flashStinger", 1)
			end
		end)
		pcall(function()
			Net.send("ClientEvent", "JackpotShown", string.format("%.1f|%s", workspace.DistributedGameTime, tostring(result.tier or result.finish)))
		end)
	end
	if plan.id == "Card" then
		-- skip setting or a backed-up queue: the short card only, no extras
		preset.confetti, preset.edgeGlow, preset.shine, preset.cardEntry = 0, 0, false, "slide"
		preset.vignette, preset.rays, preset.hudHidden, preset.letterbox, preset.slowMo = 0, 0, false, false, false
	end
	local events = CinematicFx.events(plan, preset, if not jackpot and useRarity.rank >= 4 and type(result.oddsOneIn) == "number" then result.oddsOneIn else nil)
	local sfxOn = settings.sfx ~= false
	local bigReveal = plan.id == "Reveal" or plan.id == "Mythic" or plan.id == "Secret"
	local usesLayers = preset.letterbox or preset.vignette > 0 or preset.edgeGlow > 0 or plan.id == "Mythic" or plan.id == "Secret"

	setCard(result, rarity, plan, preset)
	g.Enabled = true
	Events.client:emit(Events.Names.CinematicStarted, { rarity = result.rarity, plan = plan.id, phases = plan.phases }) -- plan and phases: audio lands the tame jingle on the reveal

	local camera = Workspace.CurrentCamera
	local prevType, prevFov, prevCf = camera.CameraType, camera.FieldOfView, camera.CFrame
	local takeCamera = plan.camera ~= "None" and camera ~= nil
	local _ = prevType
	-- an orbit scripts the camera: through its lease (UI/CameraLease, QA pass 10, v156). The old cleanup restored the
	-- camera type found at the start, which could be another moment's Scriptable, and left the camera stuck
	local lease: number? = nil
	if plan.camera == "Orbit" then
		BlasterLink.lock(LOCK)
		if takeCamera then
			lease = CameraLease.take("cinematic", plan.total + 6)
		end
	end

	-- big reveals clear the stage: panels closed, toasts held back, HUD faded out (events), grade effect for the freeze
	if bigReveal then
		Panels.close(true)
		Toasts.setPaused(true)
	end
	local grade: ColorCorrectionEffect? = nil
	if plan.id == "Mythic" or plan.id == "Secret" then
		local e = Instance.new("ColorCorrectionEffect")
		e.Name = "SplatCineGrade"
		e.Parent = Lighting
		grade = e
	end

	-- creature pivot (feel11): always a real model, resolved by CineTarget's order. The old code orbited a stale aim
	-- snapshot, a pen copy across the island, or an empty point in front of the player.
	local model: Model? = nil
	local pivot: Vector3 = prevCf.Position + prevCf.LookVector * CinematicStyle.camera.fallbackDistance
	local extent = 4
	local modelSize = Vector3.new(4, 4, 4)
	local havePivot = false -- true once the pivot is the creature
	local headY: number? = nil -- QA4: the head's height (Head part or a Head/Face attachment), for the face framing
	local function resolveTarget(): Model?
		local uid = result.uid
		local live = findCreature(uid)
		local wild = if live and not (Workspace:FindFirstChild(World.Folders.PenCreatures) and live:IsDescendantOf(Workspace:FindFirstChild(World.Folders.PenCreatures) :: Instance)) then live else nil
		local snap = snaps[uid]
		local hasArt = templateOf(result.creatureId) ~= nil
		local pen = penCopy(uid)
		local cands: { CineTarget.Cand } = {
			{ kind = "stage", alive = alive(stages[uid]) },
			{ kind = "live", alive = alive(wild) },
			{ kind = "snap", alive = true, age = if snap then os.clock() - snap.at else nil, hasArt = hasArt },
			{ kind = "beside", alive = true, hasArt = hasArt },
			{ kind = "pen", alive = alive(pen) },
		}
		local i = CineTarget.pick(cands, SNAP_MAX_AGE)
		local kind = if i then cands[i].kind else nil
		if kind == "stage" then
			return stages[uid]
		elseif kind == "live" then
			return stageFromLive(uid, wild :: Model)
		elseif kind == "snap" then
			local m = templateStage(result.creatureId, (snap :: Snap).pos)
			if m then
				stages[uid] = m
			end
			return m
		elseif kind == "beside" then
			local char = localPlayer.Character
			local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local at = if root and root:IsA("BasePart")
				then (function()
					local r, a = CineTarget.besideOffset()
					return root.Position + root.CFrame.RightVector * r + root.CFrame.LookVector * a
				end)()
				else prevCf.Position + prevCf.LookVector * 8
			local m = templateStage(result.creatureId, at)
			if m then
				stages[uid] = m
			end
			return m
		elseif kind == "pen" then
			return pen
		end
		return nil
	end
	local function adopt(m: Model?)
		model = m
		if m and alive(m) then
			local okB, cf, size = pcall(function()
				return m:GetBoundingBox()
			end)
			if okB then
				pivot, modelSize, havePivot = (cf :: CFrame).Position, size :: Vector3, true
				extent = math.max(modelSize.X, modelSize.Y, modelSize.Z)
				headY = nil
				local head = m:FindFirstChild("Head", true)
				if head and head:IsA("BasePart") then
					headY = head.Position.Y
				else
					for _, d in m:GetDescendants() do
						if d:IsA("Attachment") and (d.Name == "HeadAttachment" or d.Name == "FaceAttachment" or d.Name == "FaceFrontAttachment" or d.Name == "Head") then
							headY = d.WorldPosition.Y
							break
						end
					end
				end
			end
		end
	end
	adopt(resolveTarget())
	if not havePivot then
		-- nothing to frame: keep the player's own camera rather than orbit an empty spot
		takeCamera = false
		if lease then
			CameraLease.release("cinematic", lease)
			lease = nil
		end
	end
	-- depth of field on the subject while the camera orbits it (Lighting effects disabled meanwhile are restored)
	local dof: DepthOfFieldEffect? = nil
	local mutedBlurs: { BlurEffect } = {}
	if takeCamera and plan.camera == "Orbit" and not lowEffects then
		local e = Instance.new("DepthOfFieldEffect")
		e.Name = "SplatCineFocus"
		e.FarIntensity = 0.35
		e.NearIntensity = 0
		e.Parent = Lighting
		dof = e
		for _, holder in { Lighting, camera } do
			for _, b in holder:GetChildren() do
				if b:IsA("BlurEffect") and b.Enabled then
					b.Enabled = false -- a panel or gate blur left on would smear the whole reveal
					table.insert(mutedBlurs, b)
				end
			end
		end
	end
	local startOffset = prevCf.Position - pivot
	local flat = Vector3.new(startOffset.X, 0, startOffset.Z)
	local baseYaw = if flat.Magnitude > 0.1 then math.atan2(flat.X, flat.Z) else math.atan2(-prevCf.LookVector.X, -prevCf.LookVector.Z)
	local lookupUntil = os.clock() + (if havePivot then 0.6 else 2.0) -- eggs and lures can spawn the model a moment late
	local camK: number? = nil -- smoothed pull-in factor (instant in, eased out)
	local yawTarget, yawDelta, lastYawPick = 0, 0, -10 -- alternate orbit angle chosen by CameraRig.pickView
	local liftTarget, liftNow = 0, 0 -- pass 11 QA1: studs above the wanted height when every angle there is occluded

	local finished = Instance.new("BindableEvent")
	local done = false
	local skipped = false
	local skipClock = 0
	local skipSpot: SkipPlace.Spot? = nil
	local t0 = os.clock()
	local cueIndex = 1
	local cues = (Sounds.cues :: any)[plan.id] or {}
	-- cue times were written for the full-length Mythic and Secret; the reduced plan is shorter after the first second
	local cueShift = 0
	if reduced and (plan.id == "Mythic" or plan.id == "Secret") then
		cueShift = (plan.flashStart :: number) - (if plan.id == "Secret" then 3.4 else 3.0)
	end
	local watched = 0
	local evIndex = 1
	local coinsFired = false
	local rays: any = nil
	local lastTimeScale = 1
	local slamStart: number? = nil
	local sparkNext = 0

	local tierColour = Theme.rarityText(result.rarity)
	local palette = { tierColour, 0xFF4FA3 }
	local confetti = confettiPalette(rarity.rank, result.rarity)
	local viewportCentre = Vector2.new(0, 0)

	-- where the creature is on screen (px, SplatFx space), or nil when it is behind the camera or unknown
	local function creatureScreen(): Vector2?
		if not havePivot or not camera then
			return nil
		end
		local v, onScreen = camera:WorldToViewportPoint(pivot)
		if v.Z <= 0 or not onScreen then
			return nil
		end
		return Vector2.new(v.X, v.Y)
	end

	local function fireCoins(count: number)
		if coinsFired then
			return
		end
		coinsFired = true
		-- QA pass 9 m3: coins rising from a creature behind the card crossed its last line ("+2/s"). While the card
		-- shows, they start beside it (the side nearer the creature), level with its middle, clear of the text
		local from = creatureScreen()
		local holder = ui.cardHolder
		if holder and holder.Visible and holder.AbsoluteSize.X > 1 then
			local p, sz = holder.AbsolutePosition, holder.AbsoluteSize
			local c = CardLayout.coinStart(if from then { x = from.X, y = from.Y } else nil, { x = p.X, y = p.Y, w = sz.X, h = sz.Y }, 48)
			from = Vector2.new(c.x, c.y)
		end
		Hud.coinBurst(count, nil, from)
	end

	local function setTimeScale(k: number)
		if model and model.Parent and k ~= lastTimeScale then
			model:SetAttribute(World.ClientModelAttributes.CineTimeScale, if k >= 1 then nil else k)
			lastTimeScale = k
		end
	end

	local function cleanup()
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_NAME)
		end)
		if takeCamera then
			if lease then
				CameraLease.release("cinematic", lease)
			end
			camera.FieldOfView = prevFov
		end
		BlasterLink.unlock(LOCK)
		if plan.sky then
			Sky.set(0, {})
		end
		if grade then
			grade:Destroy()
		end
		if dof then
			dof:Destroy()
		end
		for _, b in mutedBlurs do
			if b.Parent then
				b.Enabled = true
			end
		end
		-- the pet popup that follows puts its own copy back exactly where the stage stood
		local st = stages[result.uid]
		if st and st.Parent then
			remember(result.uid, st)
		end
		if model and model.Parent then
			model:SetAttribute(World.ClientModelAttributes.CineTimeScale, nil)
		end
		if rays then
			rays:cancel(false)
			rays = nil
		end
		if usesLayers then
			FxScreen.clear()
		end
		if preset.hudHidden then
			Hud.setHidden(false)
		end
		if bigReveal then
			Toasts.setPaused(false)
		end
		g.Enabled = false
		ui.flash.BackgroundTransparency = 1
		ui.flashAurora.Enabled = false
		ui.splat.Visible = false
		ui.cardHolder.Visible = false
		ui.cardSpan = nil
		ui.title.holder.Visible = false
		ui.skipHolder.Visible = false
		for _, b in ui.burst do
			b.frame.Visible = false
		end
		for _, d in ui.drops do
			d.frame.Visible = false
		end
		for _, sp in ui.sparks do
			sp.frame.Visible = false
		end
		for _, bolt in ui.bolts do
			bolt.Visible = false
		end
		Motion.cancelAll(ui.card)
		resetCardShine()
		dropStage(result.uid)
	end
	activeCleanup = cleanup

	local function finish()
		if done then
			return
		end
		done = true
		if skipped and not coinsFired and not preset.hudHidden then
			fireCoins(preset.coins)
		elseif bigReveal and not coinsFired then
			fireCoins(preset.coins)
		end
		cleanup()
		activeCleanup = nil
		if skipped then
			Net.send("ClientEvent", "CinematicSkipped", ClientEvents.cinematic(watched, result.rarity))
		else
			Net.send("ClientEvent", "CinematicShown", ClientEvents.cinematic(watched, result.rarity))
		end
		Events.client:emit(Events.Names.CinematicEnded, { rarity = result.rarity, skipped = skipped })
		finished:Fire()
	end

	local skipConn = ui.skip.Activated:Connect(function()
		if not skipped and ui.skipHolder.Visible then
			skipped = true
			skipClock = os.clock()
		end
	end)

	-- events: the one-offs from CinematicFx
	local function handle(e: CinematicFx.Event, t: number, vw: number, vh: number, scale: number)
		local k = e.kind
		if k == "hudHide" then
			Hud.setHidden(true)
		elseif k == "hudShow" then
			Hud.setHidden(false)
		elseif k == "coins" then
			fireCoins(e.arg or preset.coins)
		elseif k == "tick" then
			local i: number = e.arg
			local rid = plan.fakeOut[i]
			local row = (Theme.rarity :: any)[rid]
			if row then
				Motion.flash(row.glow, 0.15, 0.18) -- 0.06 in, 0.12 out (Motion.flash splits 30/70)
			end
			if sfxOn and not skipped then
				Audio.play("coinTick", 0.5 + 0.12 * i)
			end
		elseif k == "crackle" and not reduced then
			for _, bolt in ui.bolts do
				local edge = math.random(1, 4)
				local x = if edge == 1 then math.random(10, 60) elseif edge == 2 then vw - math.random(10, 60) else math.random(40, vw - 40)
				local y = if edge == 3 then math.random(10, 60) elseif edge == 4 then vh - math.random(10, 60) else math.random(40, vh - 40)
				bolt.Position = UDim2.fromOffset(x, y)
				bolt.Rotation = math.random(-25, 25) + (if edge <= 2 then 0 else 90)
				bolt.Visible = true
				task.delay(0.12, function()
					bolt.Visible = false
				end)
			end
		elseif k == "slam" then
			slamStart = t
			if plan.id == "Secret" then
				ui.glitchFrom = t
			end
		elseif k == "rays" and (e.arg or 0) > 0 then
			if rays then
				rays:cancel(false)
			end
			local colour = if rarity.rank >= 6 then Theme.rarity[result.rarity].glow else Theme.rarity[result.rarity].glow
			rays = Motion.rays(ui.rayHost, colour)
			ui.raysBig = e.arg >= 1
		elseif k == "confetti" and (e.arg or 0) > 0 then
			local top = ui.cardHolder.AbsolutePosition
			local at = Vector2.new(top.X + ui.cardHolder.AbsoluteSize.X / 2, top.Y + 6)
			if rarity.rank >= 6 then
				at = Vector2.new(g.AbsoluteSize.X / 2, g.AbsoluteSize.Y * 0.5)
			end
			Motion.confetti(at, e.arg, confetti, { spread = if rarity.rank >= 6 then 1.4 else nil })
		elseif k == "shine" then
			Motion.shine(ui.card, { once = true })
		elseif k == "iconPop" then
			if ui.cardIconBox.Visible then
				Motion.pop(ui.cardIcon, { peak = 1.25 })
			end
		elseif k == "tierPop" then
			Motion.pop(ui.tierWord.plate, { peak = 1.3 })
			local g = ui.cardHolder:FindFirstChild("Guaranteed")
			if g and g:IsA("GuiObject") and g.Visible then
				-- the stamp slams from 1.4 (A8 claimed stamp)
				local sc = Motion.scaleOf(g)
				sc.Scale = 1.4
				Motion.tween(sc, Motion.dur.fast, "decel", { Scale = 1 }) -- no card shake: the timeline owns its position
			end
		elseif k == "odds" and e.arg and ui.odds.Visible then
			Motion.countTo(ui.odds, 1, e.arg, if plan.id == "Secret" then 0.8 else 0.6, Format.odds)
		end
	end

	local function step(dt: number)
		if done then
			return
		end
		local now = os.clock()
		local t = now - t0
		watched = t
		local screen = g.AbsoluteSize
		local scale = select(2, Layout.scaleFor(screen.X, screen.Y, UserInputService.TouchEnabled))
		ui.scale.Scale = scale
		ui.root.Size = UDim2.fromScale(1 / scale, 1 / scale)
		local vw, vh = screen.X / scale, screen.Y / scale
		viewportCentre = Vector2.new(screen.X / 2, screen.Y / 2)

		-- skip fade-out (0.25 s) then finish
		local skipK = 0
		if skipped then
			skipK = math.clamp((now - skipClock) / 0.25, 0, 1)
			if skipK >= 1 then
				finish()
				return
			end
		end
		local frame = CinematicTimeline.sample(plan, t)
		if frame.done and not skipped then
			finish()
			return
		end
		local fade = 1 - skipK
		local layers = CinematicFx.layers(plan, preset, t, reduced)

		-- sound cues
		while cueIndex <= #cues and t >= cues[cueIndex][1] + (if cues[cueIndex][1] >= 1.0 then cueShift else 0) do
			if sfxOn and not skipped then
				local vol = cues[cueIndex][3]
				if isFirst and cues[cueIndex][2] == "tameCommon" then
					vol = 1
				end
				Audio.play(cues[cueIndex][2], vol)
			end
			cueIndex += 1
		end
		-- one-off events (not after a skip: finish() pays out the coins)
		while evIndex <= #events and t >= events[evIndex].t do
			if not skipped then
				handle(events[evIndex], t, vw, vh, scale)
			end
			evIndex += 1
		end

		-- creature tracking (feel11): the target is re-resolved the moment it is destroyed, never framed after
		if CineTarget.needsResolve(model ~= nil, alive(model)) and (model ~= nil or now < lookupUntil) then
			adopt(resolveTarget())
		elseif model and alive(model) then
			adopt(model) -- a pen copy wanders; a stage stands still, this is cheap
		end
		-- slow motion for the creature's own animation and FX (spec 6.6); none in reduced motion
		if preset.slowMo and not reduced then
			setTimeScale(if skipped then 1 else frame.timeScale)
		end
		local cs = creatureScreen()
		local anchorPx = if cs then Vector2.new(cs.X / scale, cs.Y / scale) else Vector2.new(vw / 2, vh * 0.42)

		-- screen layers (letterbox, vignette, edge glow, grade, sky pre-darken)
		if usesLayers then
			FxScreen.setLetterbox(layers.letterbox * fade)
			FxScreen.setVignette(layers.vignette * fade)
			if layers.edge.rarity then
				FxScreen.setEdge(Theme.rarity[layers.edge.rarity].glow, layers.edge.amount * fade)
			else
				FxScreen.setEdge(0xFFFFFF, 0)
			end
		end
		if grade then
			grade.Saturation = layers.saturation * fade
			grade.Brightness = layers.skyDim * fade
		end

		-- the creature icon in the middle of the screen. Mythic and Secret keep it a black silhouette through the fake-out.
		ui.splat.Visible = ui.hasIcon and frame.splat.visible and fade > 0
		if ui.splat.Visible then
			local hidden = plan.flashStart ~= nil and (plan.id == "Mythic" or plan.id == "Secret") and t < plan.flashStart
			ui.splat.ImageColor3 = Ui.rgb(if hidden then CreatureIcon.SILHOUETTE else CreatureIcon.NORMAL)
			local s = 150 * frame.splat.scale
			ui.splat.Size = UDim2.fromOffset(s, s)
			local tremble = if frame.phase == "Freeze" and not reduced then math.sin(t * 60) * 3 else 0 -- 3 px, shot 1
			ui.splat.Position = UDim2.new(0.5, tremble, 0.42, 0)
		end

		-- paint droplets converging on the creature during the freeze (radius 300 to 0 over 1.0 s, ease-in)
		local dropsOn = (plan.id == "Mythic" or plan.id == "Secret") and t < 1.0 and not skipped
		local nDrops = if lowEffects then DROPS / 2 else DROPS
		for i, d in ui.drops do
			local on = dropsOn and i <= nDrops
			d.frame.Visible = on
			if on then
				local k = t / 1.0
				local r = 300 * (1 - k * k) * d.jitter
				d.frame.Position = UDim2.fromOffset(vw / 2 + math.cos(d.angle) * r, vh * 0.42 + math.sin(d.angle) * r * 0.8)
				d.frame.BackgroundColor3 = Ui.rgb(Theme.lerpHex(0xFFFFFF, tierColour, 0.6))
				d.frame.BackgroundTransparency = 0.1 + 0.7 * k
			end
		end

		-- flash: the big tiers have their own curve (white, tier or the Secret black and aurora); the rest use the timeline
		local flashAlpha, flashColour = frame.flash.alpha * preset.flashPeak, Theme.lerpHex(CinematicStyle.flashFrom, tierColour, frame.flash.toTier)
		ui.flashAurora.Enabled = false
		if layers.flash then
			local f = layers.flash
			flashAlpha = f.alpha
			if f.mode == "black" then
				flashColour = 0x000000
			elseif f.mode == "aurora" then
				flashColour = 0xFFFFFF
				ui.flashAurora.Enabled = true
				ui.flashAurora.Offset = Vector2.new(math.sin(t * 2.1), 0)
			elseif f.mode == "tier" then
				flashColour = Theme.lerpHex(0xFFFFFF, tierColour, f.mix)
			else
				flashColour = 0xFFFFFF
			end
		end
		if reduced then
			flashAlpha = math.min(flashAlpha, 0.35)
		end
		ui.flash.BackgroundColor3 = Ui.rgb(flashColour)
		ui.flash.BackgroundTransparency = 1 - flashAlpha * fade

		-- blob burst at the flash
		local showBurst = frame.burst > 0 and frame.burst < 1 and not skipped
		local nBurst = if lowEffects then CinematicStyle.burst.low else CinematicStyle.burst.full
		for i, b in ui.burst do
			local on = showBurst and i <= nBurst
			b.frame.Visible = on
			if on then
				local r = frame.burst * b.speed * math.max(vw, vh) * 0.42
				b.frame.Position = UDim2.fromOffset(vw / 2 + math.cos(b.angle) * r, vh * 0.42 + math.sin(b.angle) * r * 0.7)
				local c = if i % 3 == 0 then 0xFFFFFF elseif i % 3 == 1 then tierColour else Theme.lerpHex(tierColour, 0xFF4FA3, 0.5)
				if b.frame:IsA("ImageLabel") then
					b.frame.ImageColor3 = Ui.rgb(c)
					b.frame.ImageTransparency = frame.burst * 0.9
				else
					b.frame.BackgroundColor3 = Ui.rgb(c)
					b.frame.BackgroundTransparency = frame.burst * 0.9
				end
			end
		end

		-- the big centre tier word, slamming in after the flash (Mythic, Secret)
		local title = layers.title
		ui.title.holder.Visible = title.alpha > 0.01 and fade > 0
		if ui.title.holder.Visible then
			ui.title.holder.Position = UDim2.new(0.5, title.shake, 0.22, 0)
			ui.titleScale.Scale = title.scale
			local a = 1 - title.alpha * fade
			ui.title.label.TextTransparency = a
			ui.title.plate.BackgroundTransparency = a
			ui.title.rim.Transparency = math.max(0.15, a)
			local stroke = ui.title.label:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = a
			end
			-- Secret glitch: two tinted copies jump +-3 px every 0.05 s for 0.6 s, then merge
			local gf = ui.glitchFrom
			for i, gl in ui.titleGhosts do
				local g0 = if gf then t - gf else 99
				if plan.id == "Secret" and g0 >= 0 and g0 < 0.6 and not reduced then
					local bucket = math.floor(g0 / 0.05)
					local dx = math.noise(bucket * 1.7 + i * 9.1, 0.3) * 6
					local dy = math.noise(bucket * 2.3 + i * 4.7, 1.9) * 6
					gl.Position = UDim2.new(0.5, dx, 0.5, dy)
					gl.TextTransparency = 0.5 + (1 - title.alpha) * 0.5
				else
					gl.TextTransparency = 1
				end
			end
		end

		-- rays: on the creature in the big reveals, behind the card icon for Epic and Legendary
		if rays then
			-- pass 11 pet popups: the screen card is gone, so the rays always sit on the creature
			if true then
				local ext = if cs and camera then math.clamp((extent / (2 * math.max((camera.CFrame.Position - pivot).Magnitude, 1) * math.tan(math.rad(camera.FieldOfView / 2)))) * screen.Y / scale, 80, vh * 0.9) else 220
				ui.rayHost.Position = UDim2.fromOffset(anchorPx.X, anchorPx.Y)
				ui.rayHost.Size = UDim2.fromOffset(ext * 2.6 / 2.2, ext * 2.6 / 2.2)
			else
				local box = ui.cardIconBox
				local p = (box.AbsolutePosition + box.AbsoluteSize / 2 - ui.root.AbsolutePosition) / scale
				ui.rayHost.Position = UDim2.fromOffset(p.X, p.Y)
				local s = 260 * (if ui.raysBig then 1 else 0.75)
				ui.rayHost.Size = UDim2.fromOffset(s, s)
			end
		end
		-- sparkles twinkling around the creature in shot 4 (16, 0.3 to 0.6 s lives)
		if (plan.id == "Mythic" or plan.id == "Secret") and t >= (plan.flashEnd :: number) and t < plan.total - 0.4 and not skipped then
			local nSparks = if lowEffects then 8 else 16
			if now >= sparkNext then
				sparkNext = now + 0.05
				for i = 1, nSparks do
					local sp = ui.sparks[i]
					if now - sp.born > sp.life then
						sp.born, sp.life = now, 0.3 + math.random() * 0.3
						local a, r = math.random() * math.pi * 2, 60 + math.random() * 120
						sp.x, sp.y = math.cos(a) * r, math.sin(a) * r
						break
					end
				end
			end
		end
		for _, sp in ui.sparks do
			local age = now - sp.born
			local on = age >= 0 and age < sp.life and not skipped
			sp.frame.Visible = on
			if on then
				local k = age / sp.life
				sp.frame.Position = UDim2.fromOffset(anchorPx.X + sp.x, anchorPx.Y + sp.y)
				local s = 18 * math.sin(k * math.pi)
				sp.frame.Size = UDim2.fromOffset(s, s)
				sp.frame.BackgroundColor3 = Ui.rgb(0xFFFFFF)
			end
		end

		-- card: centre third, width inside the 9:16 crop
		local big = rarity.rank >= 4
		local pose = CinematicFx.cardPose(plan, preset, t, reduced)
		ui.card.GroupTransparency = 1 - pose.alpha * fade
		ui.cardShadow.BackgroundTransparency = 1 - 0.6 * pose.alpha * fade
		ui.cardScale.Scale = pose.scale
		local cw = Layout.cardWidth(screen.X, screen.Y) / scale
		ui.cardHolder.Size = UDim2.fromOffset(cw, ui.cardH)
		-- latch the toast rows upward only, so the card moves down for a new toast but never jitters back up
		toastRowsSeen = math.max(toastRowsSeen, math.min(Toasts.rowCount(), hudRows))
		local safeNow = HudFrame.safeTop(screen, toastRowsSeen, scale)
		local centreY = if big then 0.70 * vh else CardLayout.centreY(vh, ui.cardH, safeNow)
		local centreX = vw / 2
		-- Pass 11 pet popups (Cameron 21 Dec: "if a new pet is unlocked the UI should always pop up above the
		-- animal"): the reveal's card is the world popup above the creature now (PetPopup, fired at the tame by
		-- UI.client). This reveal keeps only its screen-level effects: letterbox, flash, rays, confetti, camera.
		ui.cardHolder.Visible = false
		ui.cardHolder.Position = UDim2.fromOffset(centreX, centreY + pose.dy)
		ui.cardSpan = nil
		-- tier word slam on the card (Legendary) and the row stagger (Mythic, Secret: 60 ms apart)
		if slamStart and preset.tierSlam and not (plan.id == "Mythic" or plan.id == "Secret") then
			local sc, shake = CinematicFx.slam(t - slamStart, 2, 0.18, preset.slamShake, reduced)
			Motion.scaleOf(ui.tierWord.plate).Scale = sc
			ui.tierWord.plate.Position = UDim2.new(0.5, shake, 0.5, 0)
		end
		if plan.id == "Mythic" or plan.id == "Secret" then
			for i, r in ui.rows do
				local a = math.clamp((t - (plan.cardStart + 0.12 + 0.06 * (i - 1))) / 0.2, 0, 1)
				r.TextTransparency = 1 - a
				local st = r:FindFirstChildOfClass("UIStroke")
				if st then
					st.Transparency = 1 - a
				end
			end
		end

		-- skip button: inside the letterbox bars and clear of the card's rect on every device size (QA 11 Dec issue 4).
		-- It takes a corner; SkipPlace keeps the last corner while it stays clear so the button never jumps.
		ui.skipHolder.Visible = frame.skipAvailable and not skipped
		local barFrac = FxScreen.barFraction(layers.letterbox)
		local margin = Layout.margins(nil, scale)
		local cardH = 0 -- the card is hidden (pet popups): the skip button may take any corner
		local cardRect: SkipPlace.Rect? = nil
		if cardH > 1 then
			cardRect = { x = centreX - cw / 2, y = centreY - cardH / 2, w = cw, h = cardH }
		end
		local skipSize = ui.skipHolder.AbsoluteSize / scale
		local spot, rect = SkipPlace.pick(
			{ w = vw, h = vh }, { w = math.max(skipSize.X, 150), h = math.max(skipSize.Y, 56) },
			{ top = barFrac * vh + margin.top + 4, bottom = barFrac * vh + margin.bottom + 4, left = margin.left, right = margin.right },
			cardRect, skipSpot
		)
		skipSpot = spot
		ui.skipHolder.Position = UDim2.fromOffset(rect.x, rect.y)

		-- camera
		if takeCamera then
			local blendIn = CinematicTimeline.track({ { 0, 0 }, { 0.4, 1 } }, t)
			local blendOut = 1 - CinematicTimeline.track({ { plan.total - 0.35, 0 }, { plan.total, 1 } }, t)
			local blend = math.min(blendIn, blendOut, fade)
			camera.FieldOfView = prevFov + frame.fovDelta * blend * (if reduced then 0.5 else 1)
			if plan.camera == "Orbit" then
				camera.CameraType = Enum.CameraType.Scriptable
				-- QA4: FOV-based radius, the whole silhouette at 45-55% of the screen height (the dolly moves inside
				-- that band), looking slightly up at the face (CineTarget framing rules)
				local floor = CameraRig.floorFor(CameraRig.boundingRadius(modelSize.X, modelSize.Y, modelSize.Z))
				local sil = CineTarget.silhouette(modelSize.X, modelSize.Y, modelSize.Z)
				local dist = math.max(CineTarget.distanceFor(sil, camera.FieldOfView, CineTarget.fillFor(frame.dolly)), floor)
				local ly = CineTarget.faceLookY(pivot.Y, modelSize.Y, headY)
				local look = Vector3.new(pivot.X, ly, pivot.Z)
				local height = (ly - pivot.Y) + CineTarget.cameraRise(dist, ly, pivot.Y - modelSize.Y / 2)
				local function spot(yaw: number, h: number): Vector3
					local ox, oz = CameraRig.orbitOffset(yaw, dist)
					return pivot + Vector3.new(ox, h, oz)
				end
				-- Wanted spot, then a radius-margin raycast from the look point: pull in before any wall (spec 5.2). When the
				-- wanted angle is cramped (a Secret against Thunderhead rock) every 0.15 s try the alternate orbit angles and
				-- keep the clearest; the chosen angle eases in so the camera never snaps round.
				local function cand(delta: number, lift: number): CameraRig.Candidate
					local w = spot(baseYaw + frame.orbit + delta, height + lift)
					local wl = (w - look).Magnitude
					local l, b = CameraRig.pullIn(wl, castHitLenR(look, w, model), floor)
					-- pass 11 QA1: also look back from where the camera would really sit; a cast that starts inside a
					-- bush round the subject cannot see that bush
					local at = look + (w - look) * (l / math.max(wl, 0.001))
					local occ = CameraRig.occluded(castHitLen(at, look, model), l, insideScenery(at, model))
					return { delta = delta, len = l, wantLen = wl, blocked = b, occluded = occ, lift = lift }
				end
				if now - lastYawPick >= 0.15 then
					lastYawPick = now
					local cands: { CameraRig.Candidate } = {}
					for _, lift in CameraRig.LIFTS do
						local clear = false
						for _, d in CameraRig.YAW_DELTAS do
							local c = cand(d, lift)
							table.insert(cands, c)
							clear = clear or (not c.blocked and not c.occluded)
						end
						if clear and lift >= liftTarget then
							break -- the lowest height with a clear angle is enough (and never drop below the current one mid-shot)
						end
					end
					yawTarget, liftTarget = CameraRig.pickView(cands, yawTarget, liftTarget)
				end
				yawDelta += (yawTarget - yawDelta) * math.clamp(dt * 5, 0, 1)
				liftNow += (liftTarget - liftNow) * math.clamp(dt * 4, 0, 1)
				local want = spot(baseYaw + frame.orbit + yawDelta, height + liftNow)
				local wantLen = (want - look).Magnitude
				local len, blocked = CameraRig.pullIn(wantLen, castHitLenR(look, want, model), floor)
				if blocked then
					-- still no room: back to the opening yaw and four studs higher
					want = spot(baseYaw, height + liftNow + CameraRig.RAISE)
					wantLen = (want - look).Magnitude
					len = CameraRig.pullIn(wantLen, castHitLenR(look, want, model), floor)
				end
				camK = CameraRig.smooth(camK, len / math.max(wantLen, 0.001), dt)
				local pos = look + (want - look) * (camK :: number)
				local shake = if reduced then 0 else frame.shake * 0.35
				if shake > 0 then
					pos += Vector3.new(math.noise(t * 25, 1) * shake, math.noise(t * 25, 2) * shake, math.noise(t * 25, 3) * shake)
				end
				camera.CFrame = prevCf:Lerp(CFrame.lookAt(pos, look), blend)
				if dof then
					local fd, fr = CineTarget.focus((pos - look).Magnitude, CameraRig.boundingRadius(modelSize.X, modelSize.Y, modelSize.Z))
					dof.FocusDistance, dof.InFocusRadius = fd, fr
					dof.FarIntensity = 0.35 * blend
				end
			end
		end

		-- sky takeover for our own Secret, timed to the flash
		if plan.sky then
			Sky.set(frame.sky * fade, palette, lowEffects)
		end
	end

	if takeCamera then
		RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, step)
	else
		RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Last.Value, step)
	end
	local guard = task.delay(plan.total + 6, finish) -- watchdog: the camera is always handed back
	if not done then
		finished.Event:Wait()
	end
	pcall(task.cancel, guard)
	skipConn:Disconnect()
	finished:Destroy()
end

local function loop()
	-- Pass 7: a reveal owns the centre of the screen through the presentation queue. It waits for a card that is up
	-- (the card keeps its read time; after PresentQueue.config.holdWait it steps aside) and nothing else starts
	-- until the last queued reveal has played.
	Present.hold("cinematic")
	while true do
		local item = CinematicQueue.pop(queue)
		if not item then
			break
		end
		local ok, err = pcall(runOne, item)
		if not ok then
			warn("Cinematics: " .. tostring(err))
			if activeCleanup then
				pcall(activeCleanup)
				activeCleanup = nil
			end
			pcall(function()
				RunService:UnbindFromRenderStep(RENDER_NAME)
			end)
			BlasterLink.unlock(LOCK)
			Hud.setHidden(false)
			Toasts.setPaused(false)
			FxScreen.clear()
			if gui then
				gui.Enabled = false
			end
			CameraLease.release("cinematic") -- a failed run never keeps the camera
		end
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
	-- the model may still be around right now; remember where it is before it is removed
	local live = findCreature(result.uid)
	if live then
		remember(result.uid, live)
		local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
		if not (pens and live:IsDescendantOf(pens)) then
			if stageFromLive(result.uid, live) then -- the server removes the real one any moment now
				local uid = result.uid
				task.delay(45, function()
					if not Cinematics.isShowing(uid) then
						dropStage(uid) -- a reveal dropped from the queue never leaves its copy standing
					end
				end)
			end
		end
	end
	if CinematicQueue.push(queue, result.uid, rarity.rank, result) and not running then
		running = true -- set before spawning so a second play() in the same frame cannot start a second loop
		task.spawn(loop)
	end
end

-- Vertical span of the tier card in design px while it is on screen, else nil (the unlock ribbon stacks around it).
function Cinematics.cardSpan(): CardLayout.Span?
	return (ui :: any).cardSpan
end

function Cinematics.isPlaying(): boolean
	return running or CinematicQueue.size(queue) > 0
end

-- Pass 11 pet popups: where a creature was last seen (position, size), so its popup can put a clone of it back
-- there after the server has taken the real one away.
function Cinematics.lastSeen(uid: string): (Vector3?, Vector3?)
	local snap = snaps[uid]
	if snap and os.clock() - snap.at <= SNAP_MAX_AGE then
		return snap.pos, snap.size
	end
	return nil, nil
end

-- Pass 11 pet popups: true while this creature's reveal is playing or waiting, so its world popup comes after the
-- card instead of on top of it.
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
