--!strict
-- Stage entry banner: the stage name and island drop in at the top whenever the player walks or travels into a stage.
-- The first visit is bigger: a "NEW STAGE" ribbon with rays, confetti, an edge glow and a line per first-entry reward.
-- Own ScreenGui (DisplayOrder 27, with the other celebrations). Roblox runtime; the reward lines are RewardAdapter.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local FxScreen = require(script.Parent.FxScreen)
local HudFrame = require(script.Parent.HudFrame)
local Layout = require(script.Parent.Layout)
local Present = require(script.Parent.Present)
local Motion = require(script.Parent.Motion)
local RewardAdapter = require(script.Parent.RewardAdapter)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local StageBanner = {}

local Config = Deps.Config
local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local busyProbe: (() -> boolean)? = nil
local current: Frame? = nil
local lastShownId = ""
local lastShownAt = -10
local firstAt: { [string]: number } = {}
local token = 0

function StageBanner.setBusyProbe(fn: () -> boolean)
	busyProbe = fn
end

local function lowEffects(): boolean
	local s = ClientState.get()
	return s ~= nil and s.settings ~= nil and s.settings.lowEffects == true
end

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui, root
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatStage", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 27, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

local function viewport(): (number, number, number, Layout.Info)
	local g, r = ensure()
	local a = g.AbsoluteSize
	local info = Layout.compute(a.X, a.Y, UserInputService.TouchEnabled, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	return info.viewW, info.viewH, info.scale, info
end

-- One line per first-entry reward, as text for a chip. Amounts come from RewardAdapter (Progress.firstEntryCoins: a
-- fraction of the next gate), the same numbers the server pays.
local function rewardLines(stage: any): { string }
	return RewardAdapter.rewardLines(stage.id)
end

-- `done` tells the presentation queue the card has left; it runs once however the card goes.
local currentDone: (() -> ())? = nil
local function gone(holder: Frame)
	Motion.cancelAll(holder)
	holder:Destroy()
	if current == holder then
		current = nil
		local d = currentDone
		currentDone = nil
		if d then
			d()
		end
	end
end

local function dismiss(holder: Frame, centreY: number, up: number)
	local finished = false
	local function finish()
		if not finished then
			finished = true
			gone(holder)
		end
	end
	Motion.tween(holder, 0.25, "exit", { Position = UDim2.new(0.5, 0, 0, centreY - up) }):onDone(finish)
	task.delay(0.5, finish) -- the queue must move on even if the motion is cancelled
end

local function build(stage: any, first: boolean, done: (() -> ())?)
	local g, r = ensure()
	local vw, vh, _, info = viewport()
	local island = Config.IslandById[stage.island]
	local c1 = if island then island.palette[1] else Theme.colours.button
	local c2 = if island then (island.palette[2] or c1) else c1
	if current then
		Motion.cancelAll(current)
		current:Destroy()
		current = nil
	end
	token += 1
	local mine = token
	local rewards = if first then rewardLines(stage) else {}
	local width = math.min(vw - 24, if first then 560 else 440)
	local height = if first then 118 + (if #rewards > 0 then 36 else 0) else 76
	local safeTop = HudFrame.safeTop(g.AbsoluteSize, 0, info.scale)
	local centreY = math.max(safeTop + height / 2 + 6, (if first then 0.3 else 0.22) * vh)
	local holder, face = Ui.surface({
		Name = if first then "FirstStageBanner" else "StageBanner", Size = UDim2.fromOffset(width, height), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, centreY - 160), radius = Theme.radius.large, elevation = 3, fill = c1, canvas = true, ZIndex = 5,
	}, r)
	current = holder
	-- a CanvasGroup face takes its colour on a child frame, so the text stays white (UiKit rule)
	Ui.setCanvasGradient(face, Theme.lerpHex(c1, 0xFFFFFF, 0.12), Theme.darken(c2, 0.15), 90)
	local rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(52, 52), Size = UDim2.fromOffset(120, 120), ZIndex = 3, Active = false }, holder)
	local kicker = Ui.text({
		Name = "Kicker", text = if first then Copy.stage.bannerNew else Copy.render(Copy.stage.bannerIsland, { island = if island then island.displayName else "" }),
		font = "heavy", size = if first then 18 else 15, colour = if first then Theme.grad.gold.top else Theme.colours.white, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -112, 0, 22), Position = UDim2.fromOffset(100, if first then 12 else 8), ZIndex = 8, fit = true, minSize = 11,
	}, face)
	local title = Ui.text({
		Name = "StageName", text = stage.displayName, font = "display", size = if first then 36 else 28, colour = Theme.colours.white, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -112, 0, if first then 46 else 36), Position = UDim2.fromOffset(100, if first then 34 else 28), ZIndex = 8, fit = true, minSize = 14,
	}, face)
	local subText = Copy.render(Copy.stage.bannerStage, { n = stage.index })
	if first and island then
		subText = island.displayName .. "  " .. subText
	end
	local sub = Ui.text({
		Name = "Sub", text = subText, font = "body", size = 16, colour = Theme.colours.white, outline = false, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -112, 0, 20), Position = UDim2.fromOffset(100, if first then 82 else 56), ZIndex = 8, fit = true, minSize = 11,
	}, face)
	if not first then
		sub.Visible = false
		kicker.Position = UDim2.fromOffset(100, 10)
		title.Position = UDim2.fromOffset(100, 30)
		sub.Visible = true
		sub.Position = UDim2.fromOffset(100, 56)
		sub.Size = UDim2.new(1, -112, 0, 16)
	end
	-- stage number medallion on the left
	local mHolder, mFace = Ui.surface({ Name = "Medal", Size = UDim2.fromOffset(60, 60), radius = Theme.radius.pill, elevation = 1, fill = "gold", stroke = Theme.stroke.normal, ZIndex = 9 }, holder)
	mHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	mHolder.Position = UDim2.fromOffset(52, if first then 52 else height / 2)
	Ui.text({ Name = "Num", text = tostring(stage.index), font = "display", size = 30, colour = Theme.colours.inkText, fit = true, minSize = 14, Size = UDim2.new(1, -8, 1, -4), Position = UDim2.fromOffset(4, 0), ZIndex = 10 }, mFace)
	rayHost.Position = UDim2.fromOffset(52, if first then 52 else height / 2)
	-- reward chips (first visit only)
	if first and #rewards > 0 then
		local row = Ui.make("Frame", { Name = "Rewards", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, height - 40), Size = UDim2.new(1, -24, 0, 30), ZIndex = 8, Active = false }, face)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local each = math.floor((width - 24 - 8 * (#rewards - 1)) / #rewards)
		for i, line in rewards do
			local chip = Ui.chip({ text = line, width = math.min(each, 200), height = 30, variant = "good", stroke = Theme.stroke.thin, LayoutOrder = i }, row)
			chip.LayoutOrder = i
		end
	end

	Motion.tween(holder, 0.4, "back", { Position = UDim2.new(0.5, 0, 0, centreY) })
	Motion.pop(mHolder, { delay = 0.15, peak = 1.3 })
	currentDone = done
	local hold = Present.readSeconds(if first then 3.6 else 2.2) -- never less than the queue's read time
	if first then
		Audio.play("stageBanner", 0.9)
		task.delay(0.55, function()
			if mine == token then
				Motion.rays(rayHost, c2)
			end
		end)
		local abs = g.AbsoluteSize
		task.delay(0.45, function()
			if mine == token then
				Motion.confetti(Vector2.new(abs.X / 2, centreY * abs.Y / vh), 44, { c1, c2, Theme.grad.gold.top, 0xFFFFFF })
			end
		end)
		Motion.shine(face, { once = true })
		if not lowEffects() then
			FxScreen.fadeEdge(c1, 0.6, 0.3)
			task.delay(1.0, function()
				FxScreen.fadeEdge(c1, 0, 0.5)
			end)
		end
	else
		Audio.play("uiOpen", 0.5)
	end
	task.delay(0.4 + hold, function()
		if mine == token and current == holder then
			dismiss(holder, centreY, 170)
		end
	end)
end

-- Pass 7: the stage card takes its turn in the one presentation queue (Present), so it never shares the centre with
-- an unlock card, an onboarding card, a level-up or a reveal. The first-entry card goes ahead of ordinary cards (its
-- reward pill is on the card itself); a plain "entering" banner is low priority and is dropped if its turn has not
-- come within a few seconds, because by then the player has moved on.
local function present(stage: any, first: boolean)
	Present.enqueue({
		id = "stage:" .. tostring(stage.id),
		priority = if first then Present.priority.high else Present.priority.low,
		ttl = if first then nil else 4,
		show = function(done: () -> ())
			build(stage, first, done)
		end,
		hide = function()
			local h = current
			if h then
				gone(h)
			end
		end,
	})
end

-- Server Notify "StageFirstEntry" { stageId }: the big one.
function StageBanner.firstEntry(stageId: string)
	local stage = Deps.stages.byId[stageId]
	if not stage then
		return
	end
	firstAt[stageId] = os.clock()
	lastShownId, lastShownAt = stageId, os.clock()
	present(stage, true)
end

-- CurrentStage changed: a normal banner, unless the first-entry notify is about to (or did) cover it.
local function entered(stageId: string)
	local stage = Deps.stages.byId[stageId]
	if not stage then
		return
	end
	if stageId == lastShownId and os.clock() - lastShownAt < 8 then
		return
	end
	task.delay(0.6, function() -- the first-entry notify and the attribute arrive within a beat of each other
		if firstAt[stageId] and os.clock() - firstAt[stageId] < 4 then
			return
		end
		if player:GetAttribute(Deps.World.PlayerAttributes.CurrentStage) ~= stageId then
			return
		end
		lastShownId, lastShownAt = stageId, os.clock()
		present(stage, false)
	end)
end

function StageBanner.init()
	local attr = Deps.World.PlayerAttributes.CurrentStage
	player:GetAttributeChangedSignal(attr):Connect(function()
		local v = player:GetAttribute(attr)
		if type(v) == "string" and v ~= "Home" then
			entered(v)
		end
	end)
end

return StageBanner
