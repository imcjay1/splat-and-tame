--!strict
-- Builds and animates the loading screen (Roblox runtime). All sizes come from IntroModel.layout in screen px; the
-- wordmark is drawn on a fixed 360 x 180 design box and scaled with one UIScale, because TextSize tops out at 100.
-- Everything goes through UiKit (surfaces, text, progress, button) and Motion (pop, loop, breathe, tween).

local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Assets = require(UI:WaitForChild("Assets"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui = require(UI:WaitForChild("UiKit"))

local Copy = require(script.Parent.IntroCopy)
local Model = require(script.Parent.IntroModel)

local IntroView = {}

-- Paintbox (pass 7): the first screen a player sees already carries the brand. Ramps come from Theme7 under the
-- names this file always used (top, bottom, shadow = the block edge), so the scenery code reads the same.
local function rampG(key: string): { top: number, bottom: number, shadow: number }
	local r = Theme7.ramp(key)
	return { top = r.top, bottom = r.bottom, shadow = r.edge }
end
local G = {
	gold = rampG("gold"), good = rampG("green"), pink = rampG("pink"), button = rampG("blue"), buttonAlt = rampG("teal"),
	surface = { top = Theme7.island.Home.top, bottom = Theme7.colours.paper, shadow = Theme7.colours.paperEdge },
}
local P = Theme7.colours

export type View = {
	gui: ScreenGui,
	setProgress: (ratio: number) -> (),
	setTip: (text: string, instant: boolean?) -> (),
	showPrompt: (onTap: () -> ()) -> (),
	exit: (kind: string, onReveal: () -> (), onDone: () -> ()) -> (),
	layout: () -> (),
	playIn: () -> (),
	destroy: () -> (),
}

local function seq(stops: { { number } }): ColorSequence
	local kps = {}
	for _, s in stops do
		table.insert(kps, ColorSequenceKeypoint.new(s[1], Ui.rgb(s[2])))
	end
	return ColorSequence.new(kps)
end

local function viewport(gui: ScreenGui): Vector2
	local s = gui.AbsoluteSize
	if s.X >= 10 and s.Y >= 10 then
		return s
	end
	local cam = workspace.CurrentCamera
	return if cam then cam.ViewportSize else Vector2.new(1280, 720)
end

-- One wordmark line: a hard-shadow copy under a gradient-filled copy, both with the chunky ink stroke.
-- The row is anchored on its centre so Motion.pop scales it from the middle.
local function wordmark(parent: Instance, text: string, size: number, gradKey: string, top: number): Frame
	local g = (G :: any)[gradKey]
	local row = Ui.make("Frame", {
		Name = "Line", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, top + size * 0.52), Size = UDim2.new(1, 0, 0, size * 1.05), Active = false,
	}, parent)
	local stroke = math.max(5, math.floor(size * 0.08))
	-- the hero face (Luckiest Guy), upper case, with the ink stroke; the block-edge copy under it is the voxel side
	Ui.text({
		Name = "Shadow", text = string.upper(text), size = size, font = "hero", colour = g.shadow, strokeThickness = stroke,
		Position = UDim2.fromOffset(0, math.floor(size * 0.09)), ZIndex = 1,
	}, row)
	local fill = Ui.text({
		Name = "Fill", text = string.upper(text), size = size, font = "hero", colour = P.white, strokeThickness = stroke, ZIndex = 2,
	}, row)
	Ui.gradient(fill, g.top, g.bottom, 90)
	return row
end

function IntroView.new(playerGui: Instance, kind: string): View
	local reduced = kind == "reduced"
	local touch = UserInputService.TouchEnabled

	local gui: any = Ui.make("ScreenGui", {
		Name = "SplatIntro", DisplayOrder = 100, IgnoreGuiInset = true, ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, ScreenInsets = Enum.ScreenInsets.None,
	}, playerGui)

	local content: any = Ui.make("Frame", {
		Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = true,
	}, gui)
	-- sky: the hub's bright blue down through the hub pink to a warm paper horizon (Theme7), the world's palette
	Ui.make("UIGradient", {
		Name = "Sky", Rotation = 90,
		Color = seq({ { 0, Theme7.island.Home.primary }, { 0.45, Theme7.island.Home.top }, { 0.8, Theme7.island.Home.secondary }, { 1, P.paper } }),
	}, content)

	local clouds: any = Ui.make("Frame", { Name = "Clouds", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Active = false }, content)
	local hills: any = Ui.make("Frame", { Name = "Hills", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Active = false }, content)
	local burst: any = Ui.make("Frame", { Name = "Burst", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Active = false }, content)
	local spin: any = Ui.make("Frame", { Name = "Spin", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Active = false }, burst)

	local logo: any = Ui.make("Frame", { Name = "Logo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5, Active = false }, content)
	local fit: any = Ui.make("Frame", {
		Name = "Fit", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(Model.LOGO_BOX_W, Model.LOGO_BOX_H), Active = false,
	}, logo)
	local fitScale: any = Ui.make("UIScale", { Scale = 1 }, fit)
	-- the Paintbox title card: a paper panel block (ink outline, block edge, flat shadow) the wordmark sits on
	local card: any = Ui.surface({
		Name = "TitleCard", fill = "paper", elevation = 3, gloss = false, radius = Theme7.radius.panel,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 48, 1, 32), ZIndex = 0,
	}, fit)
	card.ZIndex = 0
	local lineTop = wordmark(fit, Copy.titleTop, 100, "gold", 0)
	local lineBottom = wordmark(fit, Copy.titleBottom, 56, "buttonAlt", 108)

	local bottom: any = Ui.make("Frame", { Name = "Bottom", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), ZIndex = 6, Active = false }, content)
	local pct: any = Ui.text({ Name = "Percent", text = Copy.loading .. " 0%", font = "bodyBold", size = 14, ink = true, ZIndex = 6 }, bottom)
	local bar: any = Ui.progress(bottom, { height = 18, ratio = 0, variant = "green", stripes = true })
	bar.frame.ZIndex = 6
	local tip: any = Ui.text({
		Name = "Tip", text = "", font = "bodyBold", size = 18, ink = "soft", wrapped = true, alignY = Enum.TextYAlignment.Top,
		AnchorPoint = Vector2.new(0.5, 0), ZIndex = 6,
	}, bottom)

	local promptText = if touch then Copy.promptTouch else Copy.promptMouse
	local promptBtn: any = Ui.button({ Name = "Prompt", variant = "primary", label = promptText, width = 240, height = 64, sound = false, Visible = false }, content)
	local promptHolder: any = promptBtn.Parent
	promptHolder.AnchorPoint = Vector2.new(0.5, 1)
	promptHolder.ZIndex = 8
	promptHolder.Visible = false

	local tapArea: any = Ui.make("TextButton", {
		Name = "TapArea", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 20, Visible = false,
	}, content)

	local exiting = false
	local cloudGen = 0
	local lay: Model.Layout = Model.layout(1280, 720, touch)

	------------------------------------------------------------------ scenery
	local function buildHills()
		hills:ClearAllChildren()
		local heights = Model.hills(lay.hillCols, 7)
		for i, hFrac in heights do
			local col = Ui.make("Frame", {
				Name = "Hill" .. i, BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(Theme7.island.Meadow.deep),
				AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale((i - 1) / lay.hillCols, 1),
				Size = UDim2.new(1 / lay.hillCols, 1, hFrac, 0), Active = false,
			}, hills)
			Ui.make("Frame", {
				Name = "Cap", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(Theme7.island.Meadow.top), Size = UDim2.new(1, 0, 0, math.max(6, lay.cloudUnit * 0.5)), Active = false,
			}, col)
		end
	end

	local function buildClouds()
		cloudGen += 1
		local gen = cloudGen
		Motion.cancelAll(clouds)
		clouds:ClearAllChildren()
		local specs = Model.clouds(lay.cloudCount, 11)
		for i, spec in specs do
			local shape = Model.cloudShapes[spec.shape]
			local cu = lay.cloudUnit * spec.scale
			local holder = Ui.make("Frame", {
				Name = "Cloud" .. i, BackgroundTransparency = 1, Size = UDim2.fromOffset(shape.w * cu, shape.h * cu),
				AnchorPoint = Vector2.new(0, 0.5), Active = false,
			}, clouds)
			for _, cell in shape.cells do
				local block = Ui.make("Frame", {
					Name = "Voxel", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1 - spec.alpha,
					Position = UDim2.fromOffset(cell[1] * cu, cell[2] * cu), Size = UDim2.fromOffset(cell[3] * cu, cu), Active = false,
				}, holder)
				Ui.make("Frame", {
					Name = "Shade", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(0xC9C3F5), BackgroundTransparency = 1 - spec.alpha,
					AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, math.max(2, cu * 0.3)), Active = false,
				}, block)
			end
			local startX, endX = -0.25, 1.05
			local x0 = startX + spec.phase * (endX - startX)
			holder.Position = UDim2.fromScale(x0, spec.y)
			if not reduced then
				-- finish the first pass from the random start point, then loop the full width forever
				local remaining = spec.seconds * (endX - x0) / (endX - startX)
				Motion.tween(holder, remaining, "linear", { Position = UDim2.fromScale(endX, spec.y) }):onDone(function()
					if gen ~= cloudGen or exiting or not holder.Parent then
						return
					end
					holder.Position = UDim2.fromScale(startX, spec.y)
					Motion.loop(holder, spec.seconds, "linear", { Position = UDim2.fromScale(endX, spec.y) }, false)
				end)
			end
		end
	end

	-- paint-splat burst: the art lead's atlas when it has an id, otherwise gradient blobs around a centre disc
	local function buildBurst()
		spin:ClearAllChildren()
		local atlasId = Assets.splat.id
		if Assets.isReal(atlasId) then
			for n, cellIndex in { 1, 3 } do
				local r = Model.atlasCell(cellIndex, Assets.splat.cell, Assets.splat.cols)
				local scale = if n == 1 then 1 else 0.78
				Ui.make("ImageLabel", {
					Name = "Splat" .. n, BackgroundTransparency = 1, Image = atlasId, ScaleType = Enum.ScaleType.Fit,
					ImageRectOffset = Vector2.new(r[1], r[2]), ImageRectSize = Vector2.new(r[3], r[4]),
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(scale, scale),
					Rotation = if n == 1 then 0 else 40, Active = false,
				}, spin)
			end
			return
		end
		local keys = { "pink", "gold", "buttonAlt", "button" }
		local function disc(size: number, x: number, y: number, key: string, name: string)
			local g = (G :: any)[key]
			local d = Ui.make("Frame", {
				Name = name, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(size, size), Active = false,
			}, spin)
			Ui.pill(d)
			Ui.stroke(d, Theme7.outline.thick, P.ink)
			Ui.gradient(d, g.top, g.bottom, 90)
		end
		for i, blob in Model.splatBlobs(10, 5) do
			local a = math.rad(blob.angle)
			disc(blob.size, 0.5 + math.cos(a) * blob.dist * 0.5, 0.5 + math.sin(a) * blob.dist * 0.5, keys[(i - 1) % #keys + 1], "Blob" .. i)
		end
		disc(0.62, 0.5, 0.5, "pink", "Core")
	end

	------------------------------------------------------------------ layout
	local function applyLayout()
		if exiting then
			return
		end
		local v = viewport(gui)
		lay = Model.layout(v.X, v.Y, touch)
		local logoPos = UDim2.fromScale(0.5, lay.logoY)
		logo.Size = UDim2.fromOffset(lay.logoW, lay.logoH)
		logo.Position = logoPos
		fitScale.Scale = lay.logoK
		burst.Size = UDim2.fromOffset(lay.burst, lay.burst)
		burst.Position = logoPos

		local small, tipSize = lay.smallSize, lay.tipSize
		local tipW = math.min(v.X * 0.92, 640)
		local gap = 8
		local tipTop = small + 6 + lay.barH + gap
		bottom.Size = UDim2.fromOffset(lay.barW, tipTop + tipSize * 2.4)
		bottom.Position = UDim2.fromScale(0.5, 0.94)
		pct.TextSize = small
		pct.Size = UDim2.new(1, 0, 0, small + 4)
		bar.frame.Size = UDim2.new(1, 0, 0, lay.barH)
		bar.frame.Position = UDim2.fromOffset(0, small + 6)
		tip.TextSize = tipSize
		tip.Size = UDim2.fromOffset(tipW, tipSize * 2.4)
		tip.Position = UDim2.new(0.5, 0, 0, tipTop)

		promptBtn.Size = UDim2.fromOffset(lay.promptW, lay.promptH)
		promptHolder.Position = UDim2.fromScale(0.5, 0.9)
		local label = promptBtn:FindFirstChild("Label", true)
		if label and label:IsA("TextLabel") then
			(label :: any).TextScaled = true
			local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
			if constraint then
				constraint.MaxTextSize = lay.promptSize
			end
		end

		buildHills()
		buildClouds()
		buildBurst()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
	applyLayout()

	------------------------------------------------------------------ public
	local view: any = { gui = gui }
	local lastPct = -1

	function view.setProgress(ratio: number)
		local r = math.clamp(ratio, 0, 1)
		bar.set(r, false)
		local p = math.floor(r * 100 + 0.5)
		if p ~= lastPct then
			lastPct = p
			pct.Text = Copy.loading .. " " .. p .. "%"
		end
	end

	function view.setTip(text: string, instant: boolean?)
		if instant or tip.Text == "" then
			tip.Text = text
			return
		end
		Motion.fade(tip, 1, 0.12):onDone(function()
			if tip.Parent and not exiting then
				tip.Text = text
				Motion.fade(tip, 0, 0.16)
			end
		end)
	end

	function view.playIn()
		-- the pop-in: splat first, then each wordmark line
		if reduced then
			return
		end
		Motion.pop(burst, { peak = 1.1 })
		Motion.pop(lineTop, { peak = 1.18, delay = 0.12, rotate = -4 })
		Motion.pop(lineBottom, { peak = 1.18, delay = 0.36, rotate = 3 })
		-- slow float and a lazy splat spin
		local floatPx = math.max(5, math.floor(lay.logoH * 0.04))
		task.delay(0.9, function()
			if exiting or not logo.Parent then
				return
			end
			Motion.loop(logo, 2.6, "sine", { Position = UDim2.new(0.5, 0, lay.logoY, -floatPx) }, true)
			Motion.loop(spin, 48, "linear", { Rotation = 360 }, false)
		end)
	end

	function view.showPrompt(onTap: () -> ())
		local fired = false
		local function tapped()
			if fired then
				return
			end
			fired = true
			onTap()
		end
		for _, d in bottom:GetDescendants() do
			if d:IsA("GuiObject") then
				Motion.fade(d :: any, 1, 0.2)
			end
		end
		-- the progress bar fill does not fade with Motion.fade: hide the whole block once the fade is done
		task.delay(0.22, function()
			bottom.Visible = false
		end)
		promptHolder.Visible = true
		tapArea.Visible = true
		Motion.pop(promptBtn, { peak = 1.12 })
		Motion.breathe(promptBtn, { peak = 1.06, period = 0.9, glow = Theme7.accent.green.top })
		promptBtn.Activated:Connect(tapped)
		tapArea.Activated:Connect(tapped)
		-- keyboard and gamepad
		local conn: RBXScriptConnection
		conn = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed then
				return
			end
			local k = input.KeyCode
			if k == Enum.KeyCode.Space or k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
				conn:Disconnect()
				tapped()
			end
		end)
	end

	-- Reparents Content into a CanvasGroup so it can fade or be clipped to a shrinking circle. Done only at exit, so the
	-- animated scenery never pays for an offscreen buffer while the intro is up.
	local function intoCanvas(circle: boolean): any
		local size = viewport(gui)
		local group: any = Ui.make("CanvasGroup", { Name = "Exit", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1 }, gui)
		if circle then
			group.AnchorPoint = Vector2.new(0.5, 0.5)
			group.Position = UDim2.fromScale(0.5, 0.5)
			group.Size = UDim2.fromOffset(lay.diag, lay.diag)
			Ui.pill(group)
			content.AnchorPoint = Vector2.new(0.5, 0.5)
			content.Position = UDim2.fromScale(0.5, 0.5)
			content.Size = UDim2.fromOffset(size.X, size.Y) -- fixed px, so shrinking the group clips instead of scaling
		else
			group.Size = UDim2.fromScale(1, 1)
		end
		content.Parent = group
		return group
	end

	-- kind: "full" iris wipe, "reduced" and "fast" crossfade.
	function view.exit(kind: string, onReveal: () -> (), onDone: () -> ())
		if exiting then
			return
		end
		exiting = true
		tapArea.Visible = false
		local function finish()
			gui:Destroy()
			onDone()
		end
		local function fadeOut(seconds: number)
			local group = intoCanvas(false)
			onReveal()
			Motion.tween(group, seconds, "standard", { GroupTransparency = 1 }):onDone(finish)
		end
		if kind == "fast" then
			fadeOut(Model.FAST_FADE)
			return
		elseif kind == "reduced" then
			fadeOut(Model.REDUCED_FADE)
			return
		end
		-- full: logo and splat slide up, the prompt drops out, then the iris closes on the sky
		local v = viewport(gui)
		Motion.cancelAll(logo)
		Motion.cancelAll(spin)
		logo.Position = UDim2.fromScale(0.5, lay.logoY)
		Motion.slideOut(logo, "top", nil, { distance = v.Y * 0.75, dur = 0.4 })
		Motion.slideOut(burst, "top", nil, { distance = v.Y * 0.75, dur = 0.46 })
		promptHolder.Visible = false
		Motion.cancelAll(promptBtn)
		task.delay(0.42, function()
			if not gui.Parent then
				return
			end
			local group = intoCanvas(true)
			onReveal()
			Motion.tween(group, 0.65, "exit", { Size = UDim2.fromOffset(0, 0) }):onDone(function()
				finish()
			end)
		end)
	end

	function view.layout()
		applyLayout()
	end

	function view.destroy()
		exiting = true
		if gui.Parent then
			gui:Destroy()
		end
	end

	return view :: View
end

return IntroView
