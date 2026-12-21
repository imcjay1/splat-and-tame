--!strict
-- Pass 11 W2 (docs/ftue11.md): the reveal card for a feature that has just opened. Wordless by design: a big 3D icon
-- on turning rays, a short demo of what it does (FeatureGate reveal.demo), at most four words, confetti and a chime.
-- No buttons: a tap anywhere (after a short guard) or the timer closes it, and the icon flies to its HUD button so the
-- player sees where it lives. One card at a time through Present, never during the tutorial (FirstSession holds every
-- Present item until FeatureGate.tutorialDone). Roblox runtime; the content is Logic/FeatureGate (Lune-tested).
--
--   RevealCard.show(featureId, onClose?)   queue the card; false when the feature has no reveal

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local Theme7 = require(script.Parent.Theme7) :: any
local Ui: any = require(script.Parent.UiKit)

local RevealCard = {}

RevealCard.SECONDS = 4.2 -- on screen when nobody taps
RevealCard.TAP_GUARD = 0.9 -- a thumb still firing cannot skip it unseen
RevealCard.WIDTH, RevealCard.HEIGHT = 360, 300 -- design points (UIScale does the rest)

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local hudTarget: ((string) -> GuiObject?)? = nil

-- Hud tells the card where each feature's button lives, for the fly-home at the end.
function RevealCard.setHudTarget(fn: (string) -> GuiObject?)
	hudTarget = fn
end

local function sfx(key: string, fallback: string, volume: number?)
	local ok, snd = pcall(Audio.play, key, volume)
	if not ok or snd == nil then
		pcall(Audio.play, fallback, volume)
	end
end

local function ensure(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Ui.make("ScreenGui", {
		Name = "SplatReveal", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 28, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	return gui :: ScreenGui
end

-- The demo: a few seconds of motion on the icon that says what the feature does, with no words. Tween loops and
-- one task loop only (no per-frame handler); everything stops when the card closes.
local function scaleOf(inst: GuiObject): UIScale
	local sc = inst:FindFirstChild("DemoScale")
	if sc and sc:IsA("UIScale") then
		return sc
	end
	return Ui.make("UIScale", { Name = "DemoScale", Scale = 1 }, inst)
end

local function demo(kind: string, icon: GuiObject, stage: GuiObject, accent: number, iconKey: string): { cancel: () -> () }
	local handles: { any } = {}
	local alive = true
	local stops = { cancel = function()
		alive = false
		for _, h in handles do
			pcall(function()
				h:cancel(false)
			end)
		end
	end }
	if Motion.isReduced() then
		return stops
	end
	if kind == "pulse" then
		table.insert(handles, Motion.breathe(icon, { peak = 1.14, period = 0.45, glow = accent }))
	elseif kind == "spin" then
		icon.Rotation = -12
		table.insert(handles, Motion.loop(icon, 0.7, "sine", { Rotation = 12 }, true))
	elseif kind == "grow" then
		local sc = scaleOf(icon)
		sc.Scale = 0.85
		table.insert(handles, Motion.loop(sc, 0.55, "back", { Scale = 1.2 }, true))
	elseif kind == "coins" or kind == "fly" then
		-- small copies (coins, or the icon itself) arc out of the big one again and again
		local key = if kind == "coins" then "coin" else iconKey
		task.spawn(function()
			while alive and stage.Parent do
				local c = Ui.icon(key, 34, nil, stage)
				c.AnchorPoint = Vector2.new(0.5, 0.5)
				c.Position = UDim2.fromScale(0.5, 0.45)
				c.ZIndex = 7
				local dx = (math.random() - 0.5) * 0.8
				Motion.tween(c, 0.6, "decel", { Position = UDim2.fromScale(0.5 + dx, 0.98), ImageTransparency = 1 }):onDone(function()
					c:Destroy()
				end)
				task.wait(0.28)
			end
		end)
	else -- "tap": a ghost hand presses the icon, and the icon dips with each press
		local hand = Ui.icon("guide_arrow", 54, Theme7.colours.white, stage)
		hand.AnchorPoint = Vector2.new(0.5, 0)
		hand.Rotation = 180
		hand.ZIndex = 8
		hand.Position = UDim2.fromScale(0.64, 0.66)
		table.insert(handles, Motion.loop(hand, 0.45, "sine", { Position = UDim2.fromScale(0.6, 0.56) }, true))
		local sc = scaleOf(icon)
		table.insert(handles, Motion.loop(sc, 0.45, "sine", { Scale = 0.9 }, true))
	end
	return stops
end

-- Pass 11 QA2: where the icon flies home. Hud may register its own lookup (setHudTarget); otherwise the HUD slot
-- FeatureGate.hud ties to this feature (HudSlots, required lazily: it is a sibling with its own requires).
local function defaultTarget(featureId: string): GuiObject?
	local FG = FeatureGateClient.FeatureGate
	local want = FG.canonical(featureId)
	for slotId, fid in FG.hud do
		if FG.canonical(fid) == want then
			local ok, HudSlots = pcall(function(): any
				return require(script.Parent.HudSlots :: any)
			end)
			local slot = if ok and HudSlots then HudSlots.get(slotId) else nil
			return if slot then slot.button else nil
		end
	end
	return nil
end

-- True when the object and every ancestor up to its ScreenGui are visible (a hidden HUD block hides the button).
local function onScreen(g: GuiObject): boolean
	local cur: Instance? = g
	while cur and not cur:IsA("ScreenGui") do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		if cur:IsA("CanvasGroup") and cur.GroupTransparency > 0.9 then
			return false
		end
		cur = cur.Parent
	end
	return cur ~= nil
end
RevealCard.onScreen = onScreen

-- The HUD button a feature's icon flies home to (UnlockSummary uses it too), nil when it has none.
function RevealCard.target(featureId: string): GuiObject?
	local ok, t = pcall(function(): GuiObject?
		return if hudTarget then hudTarget(featureId) else defaultTarget(featureId)
	end)
	return if ok then t else nil
end

-- Seconds between the card starting to leave (the HUD is told to come back: the item stops counting as drawn) and
-- the icon flying home, so the destination button is on screen when it lands.
RevealCard.FLY_WAIT = 0.35
RevealCard.FLY_SECONDS = 0.6

-- Draws the card; returns a close function and whether it is leaving. `finished` runs once, when it has left the
-- screen (after the fly-home).
local function draw(featureId: string, reveal: any, finished: () -> ()): (() -> (), () -> boolean)
	local g = ensure()
	local info = Layout.compute(g.AbsoluteSize.X, g.AbsoluteSize.Y, UserInputService.TouchEnabled, nil)
	local root = Ui.make("Frame", { Name = "Reveal_" .. featureId, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, g)
	-- a soft dim behind the card so it reads on any sky; it takes the tap
	local dim = Ui.make("TextButton", {
		Name = "Dim", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1,
	}, root)
	Motion.tween(dim, 0.25, "standard", { BackgroundTransparency = 0.55 })
	local w, h = RevealCard.WIDTH * info.scale, RevealCard.HEIGHT * info.scale
	local holder, face = Ui.surface({ Name = "Card", radius = Theme7.radius.panel, elevation = 3, fill = "paper", stroke = Theme7.outline.thick }, root)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.46)
	holder.Size = UDim2.fromOffset(w, h)
	holder.ZIndex = 4
	local accent = Theme7.accent.gold.base
	local stage = Ui.make("Frame", { Name = "Stage", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.74), ZIndex = 5 }, face)
	local icon = Ui.icon(reveal.icon, math.floor(h * 0.5), nil, stage)
	icon.Name = "BigIcon"
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 6
	local rays = if Motion.isLowEffects() then nil else Motion.rays(icon, accent)
	local words = Ui.text({
		Name = "Words", text = reveal.words, type = "hero", ink = true, scaled = true,
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.76), Size = UDim2.fromScale(0.86, 0.17), ZIndex = 6,
	}, face)
	words.TextXAlignment = Enum.TextXAlignment.Center
	Motion.popIn(holder, { from = 0.6 })
	Motion.popIn(icon, { from = 0.3, delay = 0.12 })
	local demoStop = demo(reveal.demo, icon, stage, accent, reveal.icon)
	local p = holder.AbsolutePosition + holder.AbsoluteSize / 2
	if not Motion.isReduced() then
		Motion.confetti(Vector2.new(p.X, p.Y - h * 0.2), if Motion.isLowEffects() then 14 else 32, { accent, 0xFF4F6D, 0x3DDC84, 0x4FA3FF })
	end
	sfx("Reveal", "goalDone", 0.9)
	local shownAt = os.clock()
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		demoStop.cancel()
		if rays then
			pcall(function()
				(rays :: any):cancel(false)
			end)
		end
		-- the icon flies home to its HUD button, so the player sees where the new thing lives. Pass 11 QA2: the HUD is
		-- hidden while a card is drawn, so the target was missing; the item now stops counting as drawn as it leaves
		-- (drawnProbe below), the HUD slides back, and the fly starts once it is there.
		local iconAt = icon.AbsolutePosition + icon.AbsoluteSize / 2
		Motion.tween(dim, 0.2, "standard", { BackgroundTransparency = 1 })
		Motion.tween(holder, 0.2, "backIn", { Size = UDim2.fromOffset(w * 0.7, h * 0.7) })
		task.delay(0.2, function()
			holder.Visible = false
		end)
		task.delay(RevealCard.FLY_WAIT, function()
			local target = if hudTarget then hudTarget(featureId) else defaultTarget(featureId)
			local flew = false
			if target and onScreen(target) and not Motion.isReduced() then
				flew = pcall(Motion.flyTo, Vector2.new(iconAt.X, iconAt.Y), target, reveal.icon, 1, { size = 56 })
				task.delay(RevealCard.FLY_SECONDS - 0.05, function()
					if target.Parent then
						Motion.pop(target, { peak = 1.2 })
					end
				end)
			end
			task.delay(if flew then RevealCard.FLY_SECONDS else 0, function()
				root:Destroy()
				finished()
			end)
		end)
	end
	dim.Activated:Connect(function()
		if os.clock() - shownAt >= RevealCard.TAP_GUARD then
			close()
		end
	end)
	task.delay(RevealCard.SECONDS, close)
	return close, function(): boolean
		return closed
	end
end

RevealCard._draw = draw -- tests/qa11b_fixes: the headless layout check draws the card at phone, iPad and PC sizes

function RevealCard.show(featureId: string, onClose: (() -> ())?): boolean
	local FG = FeatureGateClient.FeatureGate
	local id = FG.canonical(featureId)
	local reveal = FG.reveal(id)
	if not reveal then
		return false
	end
	local closeFn: (() -> ())? = nil
	local leaving: (() -> boolean)? = nil
	Present.enqueue({
		id = "reveal:" .. id,
		priority = Present.priority.normal,
		-- pass 11 summary11: a tile on the one unlock summary panel (the card below is the fallback); its icon flies
		-- to the feature's HUD button when the panel closes
		summary = { { key = "feature:" .. id, kind = "feature", icon = reveal.icon, label = reveal.words, featureId = id } },
		summaryClosed = onClose,
		-- drawn until it starts to leave: the HUD comes back for the fly-home (pass 11 QA2)
		drawnProbe = function(): boolean
			return leaving ~= nil and not (leaving :: () -> boolean)()
		end,
		show = function(done: () -> ())
			closeFn, leaving = draw(id, reveal, function()
				if onClose then
					task.spawn(onClose)
				end
				done()
			end)
		end,
		hide = function()
			if closeFn then
				closeFn()
			end
		end,
		onDropped = onClose,
	})
	return true
end

return RevealCard
