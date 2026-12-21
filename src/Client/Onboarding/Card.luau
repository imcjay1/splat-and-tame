--!strict
-- The Paintbox centre card for onboarding steps and feature unlocks (pass 7, docs/ui_brand.md sections 4.2 and 8).
-- Roblox runtime. One centre moment at a time: every card goes through Present (priority normal), so it waits for
-- reveals, gate moments and open panels, and nothing stacks on it.
--
-- Anatomy (mock ui7_mock_welcome_*): a paper panel with the 5 px ink outline and 8 px block edge; a header slab in
-- the feature's colour with voxel teeth along its lower edge and the white, ink-stroked title; on the left an art
-- tile in the feature colour with the 3D icon large over slowly turning rays; on the right one line of copy and the
-- one green button. On narrow screens the tile sits above the copy. Taps in the first tapGuard seconds are ignored,
-- then a tap anywhere closes it; it also closes by itself after `autoClose` seconds.

local Players = game:GetService("Players")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local Motion = require(UI:WaitForChild("Motion"))
local Present = require(UI:WaitForChild("Present"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Paint = require(script.Parent.Paint)
local PaintLayout = require(script.Parent.PaintLayout)

local Card = {}

local T = Theme7
local C = T.colours
-- Onboarding and unlock cards ignore taps for 1.2 s, twice the gate moment's guard: a player still clicking at
-- creatures dismissed cards unread after 0.6 s (QA ui7b N25). A card's spec may set its own.
local TAP_GUARD = 1.2

export type How = "button" | "secondary" | "tap" | "timeout" | "hidden" | "cancelled" | "downgraded"
export type Spec = {
	id: string,
	accent: string, -- Theme7.accent key: the feature's colour
	icon: string, -- ui7 icon key
	title: string,
	body: string,
	button: string,
	secondary: string?, -- a quiet second button ("Got it" beside "Show me")
	autoClose: number?,
	tapGuard: number?, -- seconds before a tap may close it (default 1.2)
	priority: number?,
	sound: string?,
	confetti: boolean?,
	onShow: (() -> ())?,
	onClose: ((how: How) -> ())?,
	downgrade: (() -> ())?, -- R1 first-session budget: its toast form (FirstSession), instead of the card
	-- pass 11 summary11: tiles for the one unlock summary panel; with them the card is only the fallback and onClose
	-- runs ("tap") when the panel closes
	summary: { any }?,
}

local gui: ScreenGui? = nil

local function screen(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Paint.make("ScreenGui", {
		Name = "SplatOnboardingCard", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 22, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	return gui :: ScreenGui
end

-- The view in design px (Ui.info from the UI layout, else the camera at scale 1).
local function view(): (PaintLayout.View, number)
	local info = Ui.info
	local scale = Paint.scale()
	local w, h = 844, 390
	if info and info.viewW then
		w, h = info.viewW, info.viewH
	else
		local cam = workspace.CurrentCamera
		if cam then
			w, h = cam.ViewportSize.X / scale, cam.ViewportSize.Y / scale
		end
	end
	local UserInputService = game:GetService("UserInputService")
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local ok, Layout = pcall(require, UI:WaitForChild("Layout") :: ModuleScript)
	local topClear = if ok and type(Layout) == "table" and (Layout :: any).TOP_CLEAR then (Layout :: any).TOP_CLEAR else 14
	return { w = w, h = h, form = Paint.form(), touch = touch, topClear = topClear, xpTop = nil }, scale
end

-- Builds the card and plays its entrance. Returns a close function.
local function build(spec: Spec, done: (How) -> ()): (How) -> ()
	local g = screen()
	local v, scale = view()
	local form = v.form
	local root = Paint.make("Frame", { Name = "Card_" .. spec.id, BackgroundTransparency = 1, Size = UDim2.fromScale(1 / scale, 1 / scale), Active = false }, g)
	Paint.make("UIScale", { Scale = scale }, root)

	-- dim the world (scrim at 45 percent), and take the tap that closes the card
	local scrim = Paint.make("TextButton", {
		Name = "Scrim", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = Paint.rgb(C.scrim),
		BackgroundTransparency = 1, Size = UDim2.fromScale(3, 3), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 1,
	}, root) :: TextButton
	Motion.tween(scrim, 0.2, "standard", { BackgroundTransparency = 0.55 })

	-- size: popup coverage, grown to fit
	local pad = T.pick(T.component.panel.padding, form)
	local headerH = T.pick(T.component.panel.header.height, form)
	local btnH = T.pick(T.component.button.height.large, form)
	local rect0 = PaintLayout.card(v, 0, T.popupCoverage, T.coverage)
	local wide = rect0.w >= 420
	local bodyPx = Paint.size("bodyL")
	local textW = if wide then rect0.w * 0.56 - pad * 2 else rect0.w - pad * 2
	local lines = math.max(1, math.ceil(#spec.body * bodyPx * 0.52 / math.max(textW, 80)))
	local bodyH = lines * (bodyPx + 6)
	local artH = if wide then 0 else math.floor(rect0.w * 0.34)
	local contentH = headerH + pad + artH + (if wide then 0 else pad) + bodyH + pad + btnH + pad + T.edge.panel
	if wide then
		contentH = math.max(contentH, headerH + pad + 150 + pad + T.edge.panel)
	end
	local rect = PaintLayout.card(v, contentH, T.popupCoverage, T.coverage)

	local holder = Paint.make("Frame", {
		Name = "Holder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(rect.x + rect.w / 2, rect.y + rect.h / 2), Size = UDim2.fromOffset(rect.w, rect.h), ZIndex = 2, Active = false,
	}, root) :: Frame
	-- slow rays behind the card (the popup moment); none with reduced motion (Motion.rays already respects it)
	local rayHost = Paint.make("Frame", { Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(rect.h, rect.h), Active = false, ZIndex = 2 }, holder)
	local rays = Motion.rays(rayHost, T.ramp(spec.accent).top)
	-- the panel block from the kit: paper, 5 px ink outline, 8 px edge, the flat shadow (elevation 3)
	local _, face = Ui.surface({
		Name = "Panel", fill = "paper", Size = UDim2.fromScale(1, 1), radius = T.radius.panel, elevation = 3, gloss = false, ZIndex = 3,
	}, holder)
	face.ClipsDescendants = true

	-- header slab from the kit, in the feature's colour (teeth, ink line, the icon breaking out, the stroked title)
	local ramp = T.ramp(spec.accent)
	local head = Ui.header(face, "unlock", spec.title, spec.icon, { height = headerH, variant = spec.accent })
	local hIcon: GuiObject = head.icon or head.title
	local title = head.title
	-- the kit header gives its title half the slab (the other half is for a context plate); a card has no plate and
	-- no close button, so the title takes the whole width and fits itself to one line (QA ui7 B4: "Get stron...")
	head.right.Visible = false
	local titleX = title.Position.X.Offset
	title.Size = UDim2.new(1, -(titleX + pad), 0, title.Size.Y.Offset)
	title:SetAttribute("FitMin", T.READABLE_FLOOR_PX)

	-- art tile: the feature colour, rays, the 3D icon large
	local bodyTop = headerH + 4 + pad
	local artRect = if wide
		then { x = pad, y = bodyTop, w = math.floor(rect.w * 0.40) - pad, h = rect.h - bodyTop - pad - T.edge.panel }
		else { x = pad, y = bodyTop, w = rect.w - pad * 2, h = artH }
	local art = Paint.block(face, {
		name = "Art", ramp = spec.accent, size = UDim2.fromOffset(artRect.w, artRect.h), position = UDim2.fromOffset(artRect.x, artRect.y),
		radius = T.radius.card, outline = T.outline.normal, edge = T.edge.card, zindex = 5, bevel = true,
	})
	-- the kit's burst behind the icon, turning slowly (a loop: off with reduced motion)
	local burst = Ui.burst(art.face)
	burst.ZIndex = 6
	local artRaysH = Motion.loop(burst, 14, "linear", { Rotation = 360 }, false)
	local big = math.floor(math.min(artRect.w, artRect.h) * 0.72)
	local bigIcon = Paint.icon(art.face, spec.icon, big, 8)
	bigIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	bigIcon.Position = UDim2.fromScale(0.5, 0.5)

	-- copy and the button
	local colX = if wide then artRect.x + artRect.w + pad else pad
	local colW = if wide then rect.w - colX - pad else rect.w - pad * 2
	local copyTop = if wide then bodyTop else bodyTop + artH + pad
	local btnY = rect.h - T.edge.panel - pad - btnH
	local body = Paint.text(face, {
		text = spec.body, token = "bodyL", colour = C.inkSoft, wrapped = true,
		size = UDim2.fromOffset(colW, math.max(bodyH, btnY - copyTop - pad)), position = UDim2.fromOffset(colX, copyTop), zindex = 6,
	})
	body.TextYAlignment = Enum.TextYAlignment.Center

	local closing = false
	local shownAt = os.clock()
	local function close(how: How)
		if closing then
			return
		end
		closing = true
		Audio.play("uiClose", 0.5)
		Motion.tween(scrim, 0.18, "exit", { BackgroundTransparency = 1 })
		Motion.tween(holder, Motion.dur.fast, "backIn", { Position = holder.Position + UDim2.fromOffset(0, 12) })
		local sc = Motion.scaleOf(holder)
		local finished = false
		local function finish()
			if finished then
				return
			end
			finished = true
			rays:cancel()
			artRaysH:cancel()
			Motion.cancelAll(holder)
			root:Destroy()
			done(how)
		end
		Motion.tween(sc, Motion.dur.fast, "backIn", { Scale = 0.9 }):onDone(finish)
		task.delay(0.6, finish) -- if the exit motion is ever cancelled, the queue must still move on
	end

	local function button(label: string, variant: string, x: number, w: number, how: How): GuiObject
		-- the kit button: role variant (primary green, quiet paper), press into its edge, click sound
		local btn = Ui.button({
			Name = "Button_" .. variant, text = label, variant = variant, width = w, height = btnH, minSize = math.min(btnH, 48),
			Position = UDim2.fromOffset(x, btnY), ZIndex = 7,
			onClick = function()
				if os.clock() - shownAt < (spec.tapGuard or TAP_GUARD) then
					return
				end
				close(how)
			end,
		}, face)
		return btn.Parent :: GuiObject
	end
	local primary: GuiObject? = nil
	if spec.secondary then
		local gap = 10
		local w2 = math.floor((colW - gap) * 0.38)
		button(spec.secondary, "quiet", colX, w2, "secondary")
		primary = button(spec.button, "primary", colX + w2 + gap, colW - w2 - gap, "button")
	else
		primary = button(spec.button, "primary", colX, colW, "button")
	end

	scrim.Activated:Connect(function()
		if os.clock() - shownAt >= (spec.tapGuard or TAP_GUARD) then
			close("tap")
		end
	end)

	-- entrance: the card pops in with the bouncy spring, then the big icon hops a beat later
	Audio.play(spec.sound or "uiOpen", 0.7)
	Motion.popIn(holder, { from = 0.6, spring = "bouncy" })
	Motion.pop(bigIcon, { peak = 1.25, rotate = 8, delay = 0.18 })
	Motion.pop(hIcon, { peak = 1.2, delay = 0.1 })
	if primary then
		Motion.breathe(primary :: GuiObject, { peak = 1.04, period = 1.2 })
	end
	if spec.confetti then
		task.delay(0.2, function()
			if holder.Parent then
				Motion.confetti(holder.AbsolutePosition + Vector2.new(holder.AbsoluteSize.X / 2, 10), 30, { ramp.base, T.ramp("gold").base, C.white, T.ramp("blue").base })
			end
		end)
	end
	local _ = title
	local _r = ramp
	if spec.autoClose then
		task.delay(spec.autoClose, function()
			close("timeout")
		end)
	end
	return close
end

-- Queues a card. Same id again while it waits replaces it. `onClose(how)` runs once, whichever way it left.
function Card.show(spec: Spec)
	local closeFn: ((How) -> ())? = nil
	local closed = false
	local function report(how: How)
		if closed then
			return
		end
		closed = true
		if spec.onClose then
			task.spawn(spec.onClose, how)
		end
	end
	Present.enqueue({
		id = spec.id,
		priority = spec.priority or Present.priority.normal,
		summary = spec.summary,
		summaryClosed = if spec.summary then function()
			report("tap")
		end else nil,
		show = function(done: () -> ())
			local ok, err = pcall(function()
				closeFn = build(spec, function(how: How)
					done()
					report(how)
				end)
			end)
			if not ok then
				warn("Onboarding card '" .. spec.id .. "' failed: " .. tostring(err))
				done()
				report("hidden")
				return
			end
			if spec.onShow then
				task.spawn(spec.onShow)
			end
		end,
		hide = function()
			-- a reveal could not wait: leave at once; the caller may queue the card again
			local g = gui
			local root = g and g:FindFirstChild("Card_" .. spec.id)
			if root then
				root:Destroy()
			end
			closeFn = nil
			report("hidden")
		end,
		onDropped = function()
			report("cancelled")
		end,
		downgrade = if spec.downgrade then function()
			(spec.downgrade :: () -> ())()
			report("downgraded")
		end else nil,
	})
end

function Card.cancel(id: string)
	Present.cancel(id)
end

return Card
