--!strict
-- The Stage Stamp moment (pass 9, docs/retention9.md R5): a short centre card through Present. The card pops in, the
-- stamp slams down onto it with a thud and a little shake, the reward line counts in, and it leaves by itself (or on a
-- tap) after StampLook.MOMENT.hold seconds. The first stamp ever carries the one-line intro instead of a separate
-- coach tip. While onboarding is still running (the quiet first minutes, R1) a stamp is a toast instead.
-- Roblox runtime; timings and sizes are StampLook (Lune-tested). Own ScreenGui at DisplayOrder 27 with the other
-- celebrations (StageBanner).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local StampLook = require(script.Parent.StampLook)
local Theme7 = require(script.Parent.Theme7)
local Toasts = require(script.Parent.Toasts)
local Ui: any = require(script.Parent.UiKit)

local StampMoment = {}

local Config = Deps.Config
local M = StampLook.MOMENT
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local kill: (() -> ())? = nil -- removes the card on screen at once (Present asked it to leave)

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui, root
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatStamp", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 27, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false, ZIndex = 1 }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

local function viewport(): (number, number, any)
	local g, r = ensure()
	local a = g.AbsoluteSize
	local info = Layout.compute(a.X, a.Y, UserInputService.TouchEnabled, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	return info.viewW, info.viewH, info
end

local function onboardingRunning(): boolean
	local s = ClientState.get()
	local o = if s then s.onboarding else nil
	return type(o) == "table" and o.done == false
end

local function rewardRows(params: any): { { icon: string, text: string } }
	local rows: { { icon: string, text: string } } = {}
	if type(params.coins) == "number" and params.coins > 0 then
		table.insert(rows, { icon = "coin", text = "+" .. Format.coins(params.coins) })
	end
	if type(params.xp) == "number" and params.xp > 0 then
		table.insert(rows, { icon = "stat_xp", text = "+" .. tostring(math.floor(params.xp)) })
	end
	if type(params.points) == "number" and params.points > 0 then
		table.insert(rows, { icon = "skillpoint", text = Copy.stamps.momentPoint })
	end
	return rows
end

local function build(params: any, done: () -> ())
	local stage = Config.StageById[params.stageId]
	if not stage then
		done()
		return
	end
	local g, r = ensure()
	local viewW, viewH, info = viewport()
	local W, H = StampLook.momentSize(viewW, viewH, info.form)
	local first = params.total == 1
	local isl = Theme7.island[stage.island] or Theme7.island.Meadow
	local closing = false
	local shownAt = os.clock()

	-- a light dim on the ScreenGui itself (full screen whatever the scale); a tap on it closes after the guard
	local scrim = Ui.make("TextButton", {
		Name = "Scrim", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.rgb(Theme7.colours.scrim), BackgroundTransparency = 1, ZIndex = 0,
	}, g)
	Motion.tween(scrim, 0.15, "standard", { BackgroundTransparency = 0.6 })

	local holder, face = Ui.surface({
		Name = "StampCard", Size = UDim2.fromOffset(W, H), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		fill = "card", radius = Theme7.component.card.radius, elevation = 3, edge = Theme7.edge.card, stroke = Theme7.outline.thick, ZIndex = 2,
	}, r)
	local pad = 16
	-- the island band across the top: where this stamp belongs
	local band = Ui.make("Frame", {
		Name = "IslandBand", BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = Ui.rgb(isl.primary), ZIndex = 3, Active = false,
	}, face)
	Ui.corner(band, Theme7.component.card.radius)

	local medal = 84
	local y = 18
	local title = Ui.text({
		Name = "Title", text = Copy.stamps.momentTitle, type = "title", font = "hero", ink = true, fit = true, minSize = 14,
		Size = UDim2.fromOffset(W - 2 * pad - medal - 12, 34), Position = UDim2.fromOffset(pad, y), align = Enum.TextXAlignment.Left, ZIndex = 4,
	}, face)
	local stageName = Ui.text({
		Name = "Stage", text = stage.displayName, type = "heading", colour = isl.onLight, outline = false, fit = true, minSize = 12,
		Size = UDim2.fromOffset(W - 2 * pad - medal - 12, 26), Position = UDim2.fromOffset(pad, y + 36), align = Enum.TextXAlignment.Left, ZIndex = 4,
	}, face)
	local islandDef = Config.IslandById[stage.island]
	Ui.text({
		Name = "Where", text = Copy.render(Copy.stamps.momentStage, { island = if islandDef then islandDef.displayName else stage.island, n = stage.index }),
		type = "micro", ink = "soft", fit = true, minSize = 10, Size = UDim2.fromOffset(W - 2 * pad - medal - 12, 18), Position = UDim2.fromOffset(pad, y + 62),
		align = Enum.TextXAlignment.Left, ZIndex = 4,
	}, face)
	local _ = title
	local _s = stageName

	-- the stamp: the medal in a well that the medal slams into
	local well = Ui.make("Frame", {
		Name = "StampWell", BorderSizePixel = 0, Size = UDim2.fromOffset(medal, medal), Position = UDim2.fromOffset(W - pad - medal, y),
		BackgroundColor3 = Ui.rgb(Theme7.colours.paperWell), ZIndex = 4, Active = false,
	}, face)
	Ui.corner(well, medal)
	Ui.stroke(well, Theme7.outline.thin, Theme7.colours.ink)
	local stamp = Ui.icon("medal", medal - 8, nil, well)
	stamp.Name = "Stamp"
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Position = UDim2.fromScale(0.5, 0.5)
	stamp.ZIndex = 6
	stamp.ImageTransparency = 1
	local sc = Motion.scaleOf(stamp)
	sc.Scale = M.slamFrom

	-- reward line and the skill point line under it
	local rowsY = y + medal + 14
	local rows = rewardRows(params)
	local rowLine = Ui.make("Frame", {
		Name = "Rewards", BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, rowsY), Size = UDim2.fromOffset(W - 2 * pad, 30), ZIndex = 4,
	}, face)
	Ui.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, Theme7.spacing.panel.sibling + 8), VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, rowLine)
	local staged: { GuiObject } = {}
	for i, row in rows do
		local cell = Ui.make("Frame", { Name = "Reward" .. i, BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, ZIndex = 4 }, rowLine)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, cell)
		local ic = Ui.icon(row.icon, 26, nil, cell)
		ic.LayoutOrder = 1
		ic.ZIndex = 5
		local l = Ui.text({ text = row.text, type = "label", ink = true, Size = UDim2.fromOffset(0, 30), ZIndex = 5 }, cell)
		l.AutomaticSize = Enum.AutomaticSize.X
		l.LayoutOrder = 2
		table.insert(staged, cell)
	end
	local every = Config.Retention.stamps.pointEvery
	local nextLine: string
	if type(params.points) == "number" and params.points > 0 then
		nextLine = Copy.render(Copy.stamps.momentNext, { n = every })
	elseif params.untilPoint == 1 then
		nextLine = Copy.stamps.momentNextOne
	else
		nextLine = Copy.render(Copy.stamps.momentNext, { n = params.untilPoint or every })
	end
	local lineY = rowsY + 36
	local lineH = H - lineY - pad
	local text = if first then Copy.render(Copy.stamps.momentIntro, { every = every }) else nextLine
	local body = Ui.text({
		Name = "Next", text = text, type = "body", ink = "soft", wrapped = true, scaled = true, align = Enum.TextXAlignment.Left,
		alignY = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(W - 2 * pad, math.max(20, lineH)), Position = UDim2.fromOffset(pad, lineY), ZIndex = 4,
	}, face)
	table.insert(staged, body)

	local function close()
		if closing then
			return
		end
		closing = true
		Motion.tween(scrim, 0.15, "exit", { BackgroundTransparency = 1 })
		Motion.tween(Motion.scaleOf(holder), 0.15, "backIn", { Scale = 0.92 })
		Motion.tween(holder, 0.15, "exit", { Position = UDim2.new(0.5, 0, 0.5, 12) }):onDone(function()
			kill = nil
			holder:Destroy()
			scrim:Destroy()
			done()
		end)
	end
	kill = function()
		closing = true
		kill = nil
		holder:Destroy()
		scrim:Destroy()
	end
	scrim.Activated:Connect(function()
		if os.clock() - shownAt >= M.tapGuard then
			close()
		end
	end)
	local hit = Ui.make("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, face)
	hit.Activated:Connect(function()
		if os.clock() - shownAt >= M.tapGuard then
			close()
		end
	end)

	Motion.popIn(holder, { from = 0.7 })
	Audio.play("uiOpen", 0.5)
	for _, o in staged do
		(o :: any).Visible = false
	end
	-- the slam: big and clear, then down onto the card with a thud, a shake and a burst in the island's colours
	task.delay(M.slamAt, function()
		if closing or not stamp.Parent then
			return
		end
		Motion.tween(stamp, M.slamSeconds * 0.6, "standard", { ImageTransparency = 0 })
		Motion.tween(sc, M.slamSeconds, "backIn", { Scale = 1 }):onDone(function()
			if closing or not holder.Parent then
				return
			end
			Audio.play("stampThud", 0.75) -- pass 9 audio: the stamp's own thud (Config.Sounds)
			Motion.shake(holder, { amplitude = 4 })
			if not Motion.isReduced() then
				local at = well.AbsolutePosition + well.AbsoluteSize / 2
				Motion.confetti(at, 18, { isl.primary, isl.top, Theme7.accent.gold.base, Theme7.colours.white })
			end
			for i, o in staged do
				task.delay(0.05 * i, function()
					if o.Parent then
						(o :: any).Visible = true
						Motion.popIn(o, { from = 0.8 })
					end
				end)
			end
		end)
	end)
	local hold = if first then M.holdFirst else M.hold
	task.delay(Present.readSeconds(hold), close)
end

-- Plays the moment for a StageStamp notify ({ stageId, total, points, coins, xp, untilPoint }). During onboarding it is
-- a toast. The card waits a beat so the reveal of the species that completed the set takes the centre first.
function StampMoment.play(params: any)
	if type(params) ~= "table" or type(params.stageId) ~= "string" then
		return
	end
	local stage = Config.StageById[params.stageId]
	if not stage then
		return
	end
	if onboardingRunning() then
		Toasts.show("StageStamp", { stage = stage.displayName })
		return
	end
	task.delay(M.enqueueDelay, function()
		Present.enqueue({
			id = "stamp:" .. params.stageId,
			priority = Present.priority.normal,
			ttl = 90,
			maxSeconds = 12,
			show = function(done: () -> ())
				local ok, err = pcall(build, params, done)
				if not ok then
					warn("StampMoment: " .. tostring(err))
					done()
				end
			end,
			hide = function()
				local k = kill
				if k then
					k()
				end
			end,
			onDropped = function()
				Toasts.show("StageStamp", { stage = stage.displayName })
			end,
			-- R1 first-session budget: in a first session's first ten minutes the stamp is its toast
			downgrade = function()
				Toasts.show("StageStamp", { stage = stage.displayName })
			end,
		})
	end)
end

-- StageStampBackfill { count, total, points }: one toast for the stamps an older save qualified for on load.
function StampMoment.backfill(params: any)
	if type(params) ~= "table" or type(params.count) ~= "number" or params.count <= 0 then
		return
	end
	if type(params.points) == "number" and params.points > 0 then
		Toasts.show("StageStampBackfillPoints", { count = params.count, points = params.points })
	else
		Toasts.show("StageStampBackfill", { count = params.count })
	end
end

return StampMoment
