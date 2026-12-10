--!strict
-- Services.Cinematics (owner: Interface): play(result), isPlaying().
-- Queues TameResults, plays one at a time. Tiers come from Config.Rarities[rarity].cinematic. All timing and
-- animation values come from CinematicTimeline (Lune-tested); this file only drives Roblox instances.
-- Camera work is per-frame relative to the creature, always restored (finish() is idempotent and watchdogged).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local CameraRig = require(script.Parent.CameraRig)
local ClientEvents = require(script.Parent.ClientEvents)
local BlasterLink = require(script.Parent.BlasterLink)
local CinematicQueue = require(script.Parent.CinematicQueue)
local CinematicStyle = require(script.Parent.CinematicStyle)
local CinematicTimeline = require(script.Parent.CinematicTimeline)
local ClientState = require(script.Parent.ClientState)
local CreatureIcon = require(script.Parent.CreatureIcon)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Hud = require(script.Parent.Hud)
local Layout = require(script.Parent.Layout)
local Sky = require(script.Parent.Sky)
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)
local TierWord = require(script.Parent.TierWord)
local Ui = require(script.Parent.UiKit)

local Cinematics = {}

local Config = Deps.Config
local Events = Deps.Events
local Net = Deps.Net
local World = Deps.World
local localPlayer = Players.LocalPlayer

local RENDER_NAME = "SplatCinematic"
local LOCK = "cinematic"

local queue = CinematicQueue.new(2)
local running = false
local gui: ScreenGui? = nil
local ui: any = {}

------------------------------------------------------------------------ overlay
local function ensureGui()
	if gui and gui.Parent then
		return
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatCinematic", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	}, localPlayer:WaitForChild("PlayerGui"))
	gui = g
	local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, g)
	ui.root = root
	ui.scale = Ui.make("UIScale", { Scale = 1 }, root)
	-- root is sized in screen px / scale each frame so design px work like the HUD
	ui.flash = Ui.frame({ Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(0xFFFFFF), BackgroundTransparency = 1, ZIndex = 6 }, root)
	ui.burst = {}
	for i = 1, 28 do
		local b = Ui.frame({ Name = "Burst" .. i, Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 2 }, root)
		Ui.pill(b)
		ui.burst[i] = { frame = b, angle = (i / 28) * math.pi * 2 + math.random() * 0.3, speed = 0.6 + math.random() * 0.4 }
	end
	-- Centre-screen creature icon. This replaces the plain tier-coloured disc that used to sit here (it read as
	-- a placeholder: a large coral circle mid-reveal). With no icon for the creature nothing is drawn.
	ui.splat = Ui.make("ImageLabel", { Name = "Splat", BackgroundTransparency = 1, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(150, 150), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Visible = false, ZIndex = 3 }, root)
	ui.hasIcon = false

	local card = Ui.make("CanvasGroup", { Name = "Card", BackgroundColor3 = Ui.rgb(CinematicStyle.card.panel), BackgroundTransparency = CinematicStyle.card.panelAlpha, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromOffset(300, 0), Visible = false, ZIndex = 5 }, root)
	Ui.corner(card, 18)
	ui.cardStroke = Ui.stroke(card, 5, Theme.colours.ink)
	ui.cardScale = Ui.make("UIScale", { Scale = 1 }, card)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, card)
	local function row(name: string, order: number, h: number, size: number): TextLabel
		local l = Ui.text({ text = "", Name = name, size = size, Size = UDim2.new(1, 0, 0, h), strokeThickness = 3 }, card)
		l.LayoutOrder = order
		l.TextScaled = true
		Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10 }, l)
		return l
	end
	ui.card = card
	ui.cardIcon = Ui.make("ImageLabel", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Fit, Size = UDim2.fromOffset(120, 120), LayoutOrder = 0, Visible = false }, card)
	-- tier word: ink stroke, gradient fill and a dark plate, so SECRET reads on the dark card (QA test 2 issue 7)
	ui.tierWord = TierWord.build(card, { Name = "Tier", size = 26, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
	ui.tier = ui.tierWord.label
	ui.name = row("Name", 2, 44, 40)
	ui.finish = row("Finish", 3, 24, 22)
	ui.odds = row("Odds", 4, 38, 34)
	ui.meta = row("Meta", 5, 22, 18)

	ui.skip = Ui.button({ Name = "Skip", text = Copy.buttons.skip, width = 150, height = 56, fill = 0x7A7FA8, size = 22, AnchorPoint = Vector2.new(0.5, 1), ZIndex = 7 }, root)
	ui.skip.Visible = false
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

------------------------------------------------------------------------ one cinematic
local function setCard(result: any, rarity: any, plan: any, isFirst: boolean)
	local def = Config.CreatureById[result.creatureId]
	local finish = Config.FinishById[result.finish]
	-- text, borders and particles use the readable tier colour: Secret's own colour is near black
	local colour = Theme.rarityText(result.rarity)
	TierWord.set(ui.tierWord, result.rarity, string.upper(rarity.displayName) .. (if result.isNewToIndex then "  " .. Copy.cinematic.newEntry else ""))
	ui.name.Text = if def then def.displayName else result.creatureId
	ui.name.TextColor3 = Ui.rgb(Theme.colours.white)
	if finish and result.finish ~= "None" and finish.displayName ~= "" then
		ui.finish.Text = finish.displayName
		ui.finish.TextColor3 = Ui.rgb(Theme.lerpHex(colour, 0xFFFFFF, 0.35))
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
	ui.meta.Text = meta
	ui.meta.TextColor3 = Ui.rgb(if result.penFull then Theme.colours.warn else Theme.colours.muted)
	ui.cardStroke.Color = Ui.rgb(colour)
	-- icon: small flourish centre-screen for every tame, large in the card for Mythic and Secret
	local icon = CreatureIcon.iconFor(Config.Icons, result.creatureId, true)
	ui.hasIcon = icon ~= nil
	if icon then
		ui.splat.Image = icon.image
	end
	ui.cardIcon.Visible = icon ~= nil and rarity.rank >= 6
	if icon then
		ui.cardIcon.Image = icon.image
		ui.cardIcon.ImageColor3 = Ui.rgb(CreatureIcon.NORMAL)
	end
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

local function runOne(item: CinematicQueue.Item)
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
	local isFirst = state ~= nil and state.stats ~= nil and (state.stats.tames or 0) <= 1
	local plan = CinematicTimeline.plan({
		cinematic = rarity.cinematic, seconds = rarity.cinematicSeconds, rank = rarity.rank,
		repeatTame = result.isNewToIndex == false, skipSetting = settings.skipCinematics == true,
		lowEffects = lowEffects, quick = item.quick,
	})
	local sfxOn = settings.sfx ~= false

	setCard(result, rarity, plan, isFirst)
	g.Enabled = true
	Events.client:emit(Events.Names.CinematicStarted, { rarity = result.rarity })

	local camera = Workspace.CurrentCamera
	local prevType, prevFov, prevCf = camera.CameraType, camera.FieldOfView, camera.CFrame
	local takeCamera = plan.camera ~= "None" and camera ~= nil
	if plan.camera == "Orbit" then
		BlasterLink.lock(LOCK)
	end

	-- creature pivot: the model if we can find it, else a point in front of the player
	local model: Model? = nil
	local pivot: Vector3
	local extent = 4
	local modelSize = Vector3.new(4, 4, 4)
	local havePivot = false -- true once the pivot is the creature, not the fallback in front of the player
	do
		local snap = snaps[result.uid]
		if snap and os.clock() - snap.at <= SNAP_MAX_AGE then
			pivot, modelSize, havePivot = snap.pos, snap.size, true
			extent = math.max(modelSize.X, modelSize.Y, modelSize.Z)
		end
		local char = localPlayer.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if havePivot then
			-- keep the creature's last position
		elseif root and root:IsA("BasePart") then
			pivot = root.Position + root.CFrame.LookVector * CinematicStyle.camera.fallbackDistance
		else
			pivot = prevCf.Position + prevCf.LookVector * CinematicStyle.camera.fallbackDistance
		end
	end
	local style = CinematicStyle.camera
	local startOffset = prevCf.Position - pivot
	local flat = Vector3.new(startOffset.X, 0, startOffset.Z)
	local baseYaw = if flat.Magnitude > 0.1 then math.atan2(flat.X, flat.Z) else math.atan2(-prevCf.LookVector.X, -prevCf.LookVector.Z)
	local lookupUntil = os.clock() + (if havePivot then 0.6 else 2.0) -- eggs and lures can spawn the model a moment late
	local camK: number? = nil -- smoothed pull-in factor (instant in, eased out)

	local finished = Instance.new("BindableEvent")
	local done = false
	local skipped = false
	local skipClock = 0
	local t0 = os.clock()
	local cueIndex = 1
	local cues = (Sounds.cues :: any)[plan.id] or {}
	local burstDone = false
	local watched = 0

	local function finish()
		if done then
			return
		end
		done = true
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_NAME)
		end)
		if takeCamera then
			camera.CameraType = prevType
			camera.FieldOfView = prevFov
		end
		BlasterLink.unlock(LOCK)
		if plan.sky then
			Sky.set(0, {})
		end
		g.Enabled = false
		ui.flash.BackgroundTransparency = 1
		ui.splat.Visible = false
		ui.card.Visible = false
		ui.skip.Visible = false
		for _, b in ui.burst do
			b.frame.Visible = false
		end
		local secs = string.format("%.1f", watched)
		if skipped then
			Net.send("ClientEvent", "CinematicSkipped", ClientEvents.cinematic(watched, result.rarity))
		else
			Net.send("ClientEvent", "CinematicShown", ClientEvents.cinematic(watched, result.rarity))
		end
		Events.client:emit(Events.Names.CinematicEnded, { rarity = result.rarity, skipped = skipped })
		finished:Fire()
	end

	local skipConn = ui.skip.Activated:Connect(function()
		if not skipped and ui.skip.Visible then
			skipped = true
			skipClock = os.clock()
		end
	end)

	local tierColour = Theme.rarityText(result.rarity)
	local coinCount = if isFirst then CinematicStyle.coinBurst.first elseif lowEffects then CinematicStyle.coinBurst.low elseif rarity.rank >= 5 then CinematicStyle.coinBurst.first else CinematicStyle.coinBurst.normal
	local coinAt = if plan.flashEnd then plan.flashEnd else 0.2
	local coinsFired = false
	local palette = { tierColour, 0xFF4FA3 }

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

		-- sound cues
		while cueIndex <= #cues and t >= cues[cueIndex][1] do
			if sfxOn and not skipped then
				local vol = cues[cueIndex][3]
				if isFirst and cues[cueIndex][2] == "tameCommon" then
					vol = 1
				end
				Audio.play(cues[cueIndex][2], vol)
			end
			cueIndex += 1
		end
		if not coinsFired and t >= coinAt then
			coinsFired = true
			Hud.coinBurst(coinCount)
		end

		-- creature tracking
		if model == nil and now < lookupUntil then
			model = findCreature(result.uid)
		end
		if model and model.Parent then
			-- a pen copy appears elsewhere: only follow it when we have nothing better than the fallback
			local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
			local inPen = pens ~= nil and model:IsDescendantOf(pens)
			if not (inPen and havePivot) then
				local cf, size = model:GetBoundingBox()
				pivot, modelSize, havePivot = cf.Position, size, true
				extent = math.max(size.X, size.Y, size.Z)
			end
		end

		-- splat
		ui.splat.Visible = ui.hasIcon and frame.splat.visible and fade > 0
		if ui.splat.Visible then
			-- Mythic and Secret stay a black silhouette through the fake-out so the reveal still lands
			local hidden = plan.flashStart ~= nil and (plan.id == "Mythic" or plan.id == "Secret") and t < plan.flashStart
			ui.splat.ImageColor3 = Ui.rgb(if hidden then CreatureIcon.SILHOUETTE else CreatureIcon.NORMAL)
			local s = 150 * frame.splat.scale
			ui.splat.Size = UDim2.fromOffset(s, s)
			ui.splat.Position = UDim2.new(0.5, 0, 0.42, if frame.phase == "Freeze" then math.sin(t * 9) * 3 else 0)
		end

		-- flash and burst
		local flashColour = Theme.lerpHex(CinematicStyle.flashFrom, tierColour, frame.flash.toTier)
		ui.flash.BackgroundColor3 = Ui.rgb(flashColour)
		ui.flash.BackgroundTransparency = 1 - frame.flash.alpha * fade
		local showBurst = frame.burst > 0 and frame.burst < 1 and not skipped
		local nBurst = if lowEffects then CinematicStyle.burst.low else CinematicStyle.burst.full
		for i, b in ui.burst do
			local on = showBurst and i <= nBurst
			b.frame.Visible = on
			if on then
				local r = frame.burst * b.speed * math.max(vw, vh) * 0.42
				b.frame.Position = UDim2.fromOffset(vw / 2 + math.cos(b.angle) * r, vh * 0.42 + math.sin(b.angle) * r * 0.7)
				b.frame.BackgroundColor3 = Ui.rgb(tierColour)
				b.frame.BackgroundTransparency = frame.burst * 0.9
			end
		end

		-- card: centre third, width inside the 9:16 crop
		local big = rarity.rank >= 4
		ui.card.Visible = frame.card.alpha > 0.01
		ui.card.GroupTransparency = 1 - frame.card.alpha * fade
		ui.cardScale.Scale = frame.card.scale
		local cw = Layout.cardWidth(screen.X, screen.Y) / scale
		ui.card.Size = UDim2.fromOffset(cw, 0)
		ui.card.Position = UDim2.new(0.5, 0, if big then 0.70 else 0.30, 0)

		-- skip button
		ui.skip.Visible = frame.skipAvailable and not skipped
		ui.skip.Position = UDim2.new(0.5, 0, 1, -(Layout.margins(nil, scale).bottom + 4))

		-- camera
		if takeCamera then
			local blendIn = CinematicTimeline.track({ { 0, 0 }, { 0.4, 1 } }, t)
			local blendOut = 1 - CinematicTimeline.track({ { plan.total - 0.35, 0 }, { plan.total, 1 } }, t)
			local blend = math.min(blendIn, blendOut, fade)
			camera.FieldOfView = prevFov + frame.fovDelta * blend
			if plan.camera == "Orbit" then
				camera.CameraType = Enum.CameraType.Scriptable
				local dist = CameraRig.distance(modelSize.X, modelSize.Y, modelSize.Z, frame.dolly, style)
				local floor = CameraRig.floorFor(CameraRig.boundingRadius(modelSize.X, modelSize.Y, modelSize.Z))
				local height = math.max(style.minHeight, extent * style.heightScale)
				local look = pivot + Vector3.new(0, extent * style.lookAtHeightScale, 0)
				local function spot(yaw: number, h: number): Vector3
					local ox, oz = CameraRig.orbitOffset(yaw, dist)
					return pivot + Vector3.new(ox, h, oz)
				end
				-- wanted spot, then a raycast from the look point: pull in before any wall (spec 5.2)
				local want = spot(baseYaw + frame.orbit, height)
				local wantLen = (want - look).Magnitude
				local len, blocked = CameraRig.pullIn(wantLen, castHitLen(look, want, model), floor)
				if blocked then
					-- still no room: back to the opening yaw and four studs higher
					want = spot(baseYaw, height + CameraRig.RAISE)
					wantLen = (want - look).Magnitude
					len = CameraRig.pullIn(wantLen, castHitLen(look, want, model), floor)
				end
				camK = CameraRig.smooth(camK, len / math.max(wantLen, 0.001), dt)
				local pos = look + (want - look) * (camK :: number)
				local shake = frame.shake * 0.35
				if shake > 0 then
					pos += Vector3.new(math.noise(t * 25, 1) * shake, math.noise(t * 25, 2) * shake, math.noise(t * 25, 3) * shake)
				end
				camera.CFrame = prevCf:Lerp(CFrame.lookAt(pos, look), blend)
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
	while true do
		local item = CinematicQueue.pop(queue)
		if not item then
			break
		end
		local ok, err = pcall(runOne, item)
		if not ok then
			warn("Cinematics: " .. tostring(err))
			pcall(function()
				RunService:UnbindFromRenderStep(RENDER_NAME)
			end)
			BlasterLink.unlock(LOCK)
			if gui then
				gui.Enabled = false
			end
			local cam = Workspace.CurrentCamera
			if cam and cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
		end
		task.wait(CinematicStyle.gap)
	end
	running = false
end

------------------------------------------------------------------------ public API
-- Queues one tame. Safe to call twice for the same uid (the Blaster may forward TameResult too).
function Cinematics.play(result: any)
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
	end
	if CinematicQueue.push(queue, result.uid, rarity.rank, result) and not running then
		running = true -- set before spawning so a second play() in the same frame cannot start a second loop
		task.spawn(loop)
	end
end

function Cinematics.isPlaying(): boolean
	return running or CinematicQueue.size(queue) > 0
end

return Cinematics
