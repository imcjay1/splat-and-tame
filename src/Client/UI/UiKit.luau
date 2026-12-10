--!strict
-- Small instance helpers: chunky rounded look, strokes, buttons, tweens. Roblox runtime only.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local CreatureIcon = require(script.Parent.CreatureIcon)

local Ui = {}

function Ui.rgb(hex: number): Color3
	local r, g, b = Theme.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

local function pickFont(): Enum.Font
	for _, name in Theme.fonts do
		local ok, font = pcall(function()
			return (Enum.Font :: any)[name]
		end)
		if ok and font then
			return font
		end
	end
	return Enum.Font.GothamBold
end
Ui.font = pickFont()

function Ui.make(className: string, props: { [string]: any }?, parent: Instance?): any
	local inst: any = Instance.new(className)
	if props then
		for k, v in props do
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Ui.corner(parent: Instance, radius: number?): any
	return Ui.make("UICorner", { CornerRadius = UDim.new(0, radius or Theme.radius.normal) }, parent)
end

function Ui.pill(parent: Instance): any
	return Ui.make("UICorner", { CornerRadius = UDim.new(1, 0) }, parent)
end

-- Outline. On a TextLabel this strokes the glyphs, on a Frame the border.
function Ui.stroke(parent: Instance, thickness: number?, hex: number?, transparency: number?): any
	return Ui.make("UIStroke", {
		Thickness = thickness or Theme.stroke.normal,
		Color = Ui.rgb(hex or Theme.colours.ink),
		Transparency = transparency or 0,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

function Ui.frame(props: { [string]: any }, parent: Instance?): any
	local p = { BackgroundColor3 = Ui.rgb(Theme.colours.panel), BorderSizePixel = 0 }
	for k, v in props do
		p[k] = v
	end
	return Ui.make("Frame", p, parent)
end

-- Creature icon image (transparent PNG, drawn square). Returns nil, and creates nothing, when there is no icon.
function Ui.creatureIcon(parent: Instance, icons: { [string]: string }?, id: string?, found: boolean, props: { [string]: any }?): ImageLabel?
	local icon = CreatureIcon.iconFor(icons, id, found)
	if not icon then
		return nil
	end
	local p: { [string]: any } = {
		Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Image = icon.image,
		ImageColor3 = Ui.rgb(icon.colour), ScaleType = Enum.ScaleType.Fit,
	}
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Ui.make("ImageLabel", p, parent)
end

-- Bold outlined text. props.size is the text size in design px.
function Ui.text(props: { [string]: any }, parent: Instance?): any
	local size = props.size or 22
	local p: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Ui.font,
		TextSize = size,
		TextColor3 = Ui.rgb(props.colour or Theme.colours.text),
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = props.wrapped or false,
		Text = props.text or "",
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		ZIndex = props.ZIndex or 1,
		Name = props.Name or "Text",
		RichText = false,
	}
	local label = Ui.make("TextLabel", p, parent)
	-- an ink outline on ink-coloured (dark) glyphs blots them into a smear, so dark text never gets one
	local dark = (props.colour or Theme.colours.text) == Theme.colours.ink
	if props.outline ~= false and not dark then
		Ui.stroke(label, props.strokeThickness or Theme.stroke.normal, Theme.colours.ink)
	end
	return label
end

-- Chunky button. minSize is the touch minimum in design px (Layout.minTouch); the button never goes below it.
function Ui.button(props: { [string]: any }, parent: Instance?): any
	local minSize: number = props.minSize or 56
	local w = math.max(props.width or minSize, minSize)
	local h = math.max(props.height or minSize, minSize)
	local fill = props.fill or Theme.colours.button
	local btn = Ui.make("TextButton", {
		Name = props.Name or "Button",
		Size = UDim2.fromOffset(w, h),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = Ui.rgb(fill),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Ui.font,
		Text = props.text or "",
		TextSize = props.size or 20,
		TextColor3 = Ui.rgb(Theme.textOn(fill)),
		TextWrapped = true,
		ZIndex = props.ZIndex or 1,
	}, parent)
	Ui.corner(btn, Theme.radius.normal)
	local outline = Ui.stroke(btn, Theme.stroke.thick, Theme.colours.ink)
	if Theme.textOn(fill) == Theme.colours.ink then
		-- dark label on a light fill: an ink stroke on the glyphs would blot them out, so outline the border only
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	if props.size then
		Ui.make("UITextSizeConstraint", { MaxTextSize = props.size, MinTextSize = math.min(10, props.size) }, btn)
	end
	local scale = Ui.make("UIScale", { Scale = 1 }, btn)
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.07), { Scale = 0.93 }):Play()
	end)
	local function release()
		TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	btn.MouseButton1Up:Connect(release)
	btn.MouseLeave:Connect(release)
	if props.onClick then
		btn.Activated:Connect(props.onClick)
	end
	return btn
end

function Ui.tween(inst: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, repeatCount: number?, reverses: boolean?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, repeatCount or 0, reverses or false), goal)
	tw:Play()
	return tw
end

-- A gold coin disc, used by the counter, stand costs and the coin burst.
function Ui.coin(size: number, parent: Instance?): any
	local c = Ui.frame({ Size = UDim2.fromOffset(size, size), BackgroundColor3 = Ui.rgb(Theme.colours.coin) }, parent)
	Ui.pill(c)
	Ui.stroke(c, math.max(2, size / 10), Theme.colours.ink)
	local inner = Ui.frame({ Size = UDim2.fromScale(0.56, 0.56), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Ui.rgb(0xFFE79A) }, c)
	Ui.pill(inner)
	return c
end

-- Client-side ProximityPrompt (touch-friendly: short hold, no line of sight needed).
function Ui.prompt(parent: Instance, props: { action: string, object: string?, distance: number?, hold: number? }): any
	return Ui.make("ProximityPrompt", {
		ActionText = props.action,
		ObjectText = props.object or "",
		HoldDuration = props.hold or 0.15,
		MaxActivationDistance = props.distance or 12,
		RequiresLineOfSight = false,
		KeyboardKeyCode = Enum.KeyCode.E,
		GamepadKeyCode = Enum.KeyCode.ButtonX,
		ClickablePrompt = true,
		Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton,
	}, parent)
end

-- Invisible anchored part at a world position, parented under `parent`; hosts billboards and prompts.
function Ui.anchor(parent: Instance, position: Vector3, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = position
	p.Parent = parent
	return p
end

return Ui
