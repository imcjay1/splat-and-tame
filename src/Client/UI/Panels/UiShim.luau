--!strict
-- Adapter for the UiKit additions and Theme tokens Builder A is adding (docs/ui_vfx_spec.md 1 and 7.1).
-- Real functions win; anything missing gets a local fallback built only from the existing Ui helpers.
-- Once A is merged, delete the fallback half. Roblox runtime.

local Copy = require(script.Parent.Parent.Copy)
local Theme = require(script.Parent.Parent.Theme)
local Base = require(script.Parent.Parent.UiKit)
local Motion = require(script.Parent.MotionShim)

local UiShim = {}

local C = Theme.colours :: any

------------------------------------------------------------------------ tokens
local GRAD: { [string]: { number } } = {
	button = { 0x8E81FF, 0x5242E6, 0x3A2DB0 },
	good = { 0x86EE92, 0x32B048, 0x217A32 },
	gold = { 0xFFE680, 0xFFAE1A, 0xC27A00 },
	bad = { 0xFF8592, 0xE0364A, 0x9E1F30 },
	warn = { 0xFFD060, 0xF09000, 0xA85F00 },
	buttonAlt = { 0x5BE3D2, 0x1DA393, 0x12706A },
	pink = { 0xFFB4DA, 0xF266AE, 0xB23F7E },
	neutral = { 0x989DC6, 0x5D628C, 0x3E4266 },
	disabled = { 0x57527F, 0x3D3960, 0x2A2747 },
	flock = { 0xFFE98A, 0xFFB31A, 0xB87A00 },
	surface = { 0x40368A, 0x2B2457, 0x0F0D22 },
	card = { 0x4A3F98, 0x3A3173, 0x0F0D22 },
	sunk = { 0x1F1A45, 0x1F1A45, 0x0F0D22 },
}
local RARITY: { [string]: { number } } = { -- top, bottom, glow, text
	Common = { 0xEEF1F5, 0x9AA2AF, 0xFFFFFF, 0xE6E9EE },
	Uncommon = { 0x93F29F, 0x2C9E40, 0x7EF08C, 0x86EE92 },
	Rare = { 0x86CCFF, 0x1C6BDB, 0x6CC0FF, 0x7CC6FF },
	Epic = { 0xD9A3FF, 0x7629DB, 0xC98BFF, 0xD49BFF },
	Legendary = { 0xFFE36B, 0xFF8400, 0xFFD25C, 0xFFD84D },
	Mythic = { 0xFF9AD5, 0xDB1F78, 0xFF7CC0, 0xFF8FD0 },
	Secret = { 0x2A1F5C, 0x0F0D22, 0xC9B6FF, 0xE6DCFF },
}

UiShim.colour = function(name: string, default: number): number
	return C[name] or default
end

function UiShim.darken(hex: number, k: number): number
	return Theme.lerpHex(hex, 0, k)
end

-- { top, bottom, shadow } for a Theme.grad key, "rarity:<id>" or a flat hex.
function UiShim.grad(key: string | number | nil): { top: number, bottom: number, shadow: number }
	if type(key) == "number" then
		return { top = key, bottom = key, shadow = UiShim.darken(key, 0.45) }
	end
	local name = (key or "surface") :: string
	local real = (Theme :: any).grad
	if real and real[name] then
		return real[name]
	end
	local rid = string.match(name, "^rarity:(%w+)$")
	if rid then
		local r = RARITY[rid] or RARITY.Common
		local realR = (Theme :: any).rarity
		if realR and realR[rid] then
			return { top = realR[rid].top, bottom = realR[rid].bottom, shadow = UiShim.darken(realR[rid].bottom, 0.5) }
		end
		return { top = r[1], bottom = r[2], shadow = UiShim.darken(r[2], 0.5) }
	end
	local g = GRAD[name] or GRAD.surface
	return { top = g[1], bottom = g[2], shadow = g[3] }
end

function UiShim.rarityGlow(id: string): number
	local realR = (Theme :: any).rarity
	if realR and realR[id] and realR[id].glow then
		return realR[id].glow
	end
	return (RARITY[id] or RARITY.Common)[3]
end

-- Tier word colour; Secret's base is near black so it never uses base.
function UiShim.rarityText(id: string): number
	local f = (Theme :: any).rarityText
	if f then
		return f(id)
	end
	return (RARITY[id] or RARITY.Common)[4]
end

function UiShim.radius(name: string, default: number): number
	local r = (Theme.radius :: any)[name]
	return r or default
end

function UiShim.strokeFor(size: number): number
	return if size <= 18 then Theme.stroke.thin elseif size <= 32 then Theme.stroke.normal else Theme.stroke.thick
end

-- Player copy with a local fallback, so a key A has not landed yet never shows a raw key.
function UiShim.copy(key: string, fallback: any): any
	local v = (Copy.panels :: any)[key]
	if v == nil then
		return fallback
	end
	return v
end

------------------------------------------------------------------------ fallback builders
local Ui: any = Base
local fb: { [string]: any } = {}

local function rgb(hex: number): Color3
	return Base.rgb(hex)
end

local function setGradient(parent: Instance, top: number, bottom: number, rotation: number?): UIGradient
	-- a UIGradient multiplies the fill colour, so a gradient fill is always white underneath
	if parent:IsA("GuiObject") then
		(parent :: any).BackgroundColor3 = Color3.new(1, 1, 1)
	end
	return Base.make("UIGradient", { Color = ColorSequence.new(rgb(top), rgb(bottom)), Rotation = rotation or 90 }, parent)
end

function fb.gradient(parent: Instance, top: number, bottom: number, rotation: number?): UIGradient
	return setGradient(parent, top, bottom, rotation)
end

function fb.gradientFor(parent: Instance, key: string): UIGradient
	local g = UiShim.grad(key)
	return setGradient(parent, g.top, g.bottom, 90)
end

function fb.gloss(face: GuiObject, radius: number): Frame
	local g = Base.frame({ Name = "Gloss", BackgroundColor3 = rgb(0xFFFFFF), Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 0.46, 0), ZIndex = face.ZIndex + 1, Active = false }, face)
	Base.corner(g, math.max(2, radius - 3))
	Base.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.72), NumberSequenceKeypoint.new(0.6, 0.9), NumberSequenceKeypoint.new(1, 1) }),
	}, g)
	return g
end

-- Holder (transparent, owns position) > Shadow + Face (gradient, ink stroke, gloss). Returns holder, face.
local ELEV = { [0] = 0, 3, 5, 8 }
local function buildSurface(props: { [string]: any }, parent: Instance?, class: string?): (Frame, any)
	local elev: number = props.elevation or 1
	local radius: number = props.radius or UiShim.radius("normal", 14)
	local z: number = props.ZIndex or 1
	local g = UiShim.grad(props.fill)
	local holder = Base.make("Frame", {
		Name = props.Name or "Surface", BackgroundTransparency = 1, Size = props.Size, Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero, ZIndex = z, LayoutOrder = props.LayoutOrder or 0,
	}, parent)
	if elev >= 1 then
		local sh = Base.frame({ Name = "Shadow", Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, ELEV[math.min(elev, 3)]), BackgroundColor3 = rgb(if elev >= 3 then UiShim.colour("shadow", 0x0F0D22) else g.shadow), ZIndex = z }, holder)
		Base.corner(sh, radius)
	end
	local cls = class or (if props.canvas then "CanvasGroup" else "Frame")
	local face: any = Base.make(cls, { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(g.bottom), BorderSizePixel = 0, ZIndex = z + 1 }, holder)
	if cls == "TextButton" then
		face.AutoButtonColor = false
		face.Text = ""
	end
	Base.corner(face, radius)
	if g.top ~= g.bottom then
		setGradient(face, g.top, g.bottom, 90)
	end
	local sw = if props.stroke ~= nil then props.stroke else Theme.stroke.normal
	if sw > 0 then
		Base.stroke(face, sw, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	if props.gloss ~= false and elev >= 1 then
		fb.gloss(face, radius)
	end
	return holder, face
end

function fb.surface(props: { [string]: any }, parent: Instance?): (Frame, GuiObject)
	return buildSurface(props, parent, nil)
end

local ICON_SHAPES = {}
local function bar(parent: Instance, size: number, w: number, h: number, rot: number, x: number, y: number, colour: number)
	local f = Base.frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot, BackgroundColor3 = rgb(colour) }, parent)
	Base.corner(f, math.floor(h / 2))
	Base.stroke(f, 2, C.ink)
	return f
end

-- Atlas glyphs are not uploaded yet: a few built from Frames (check, cross, arrow, lock), everything else a tinted dot.
function fb.icon(key: string, size: number, tint: number?, parent: Instance?): GuiObject
	local colour = tint or 0xFFFFFF
	local f = Base.make("Frame", { Name = "Icon_" .. key, BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) }, parent)
	local lk = string.lower(key)
	if lk == "check" then
		bar(f, size, size * 0.28, size * 0.14, 45, size * 0.34, size * 0.62, colour)
		bar(f, size, size * 0.62, size * 0.14, -50, size * 0.58, size * 0.5, colour)
	elseif lk == "close" or lk == "cross" then
		bar(f, size, size * 0.7, size * 0.16, 45, size / 2, size / 2, colour)
		bar(f, size, size * 0.7, size * 0.16, -45, size / 2, size / 2, colour)
	elseif lk == "arrowright" then
		bar(f, size, size * 0.7, size * 0.16, 0, size * 0.46, size / 2, colour)
		bar(f, size, size * 0.34, size * 0.16, 40, size * 0.74, size * 0.38, colour)
		bar(f, size, size * 0.34, size * 0.16, -40, size * 0.74, size * 0.62, colour)
	elseif lk == "lock" then
		local sh = Base.frame({ BackgroundTransparency = 1, Position = UDim2.fromScale(0.28, 0.06), Size = UDim2.fromScale(0.44, 0.5) }, f)
		Base.corner(sh, math.floor(size * 0.2))
		Base.stroke(sh, 2, colour).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local body = Base.frame({ BackgroundColor3 = rgb(colour), Position = UDim2.fromScale(0.16, 0.42), Size = UDim2.fromScale(0.68, 0.5) }, f)
		Base.corner(body, 3)
		Base.stroke(body, 2, C.ink)
	else
		local dot = Base.frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.78, 0.78), BackgroundColor3 = rgb(colour) }, f)
		Base.pill(dot)
		Base.stroke(dot, 2, C.ink)
	end
	return f
end

function fb.chip(props: { [string]: any }, parent: Instance?): (Frame, TextLabel)
	local h: number = props.height or 30
	local w: number = props.width or 90
	local holder, face = buildSurface({ Size = UDim2.fromOffset(w, h), fill = props.variant or "sunk", radius = 999, elevation = 1, stroke = Theme.stroke.thin }, parent, nil)
	local g = UiShim.grad(props.variant or "sunk")
	local dark = Theme.textOn(g.bottom) == C.ink
	local label = Base.text({ text = props.text or "", size = 14, colour = if dark then C.ink else C.white, outline = false, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0), ZIndex = 5 }, face)
	if props.icon then
		fb.icon(props.icon, h - 10, if dark then C.ink else C.white, face).Position = UDim2.fromOffset(6, 5)
		label.Size = UDim2.new(1, -(h + 4), 1, 0)
		label.Position = UDim2.fromOffset(h, 0)
	end
	return holder, label
end

function fb.progress(parent: Instance, props: { [string]: any })
	local h: number = props.height or 14
	local holder, track = buildSurface({ Size = UDim2.new(1, 0, 0, h), fill = "sunk", radius = 999, elevation = 0, stroke = Theme.stroke.normal, gloss = false }, parent, nil)
	local fillHolder = Base.make("Frame", { Name = "FillClip", BackgroundTransparency = 1, Size = UDim2.fromScale(math.clamp(props.ratio, 0, 1), 1), ZIndex = 3 }, track)
	local g = UiShim.grad(props.variant or "good")
	local fill = Base.frame({ Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(g.bottom) }, fillHolder)
	Base.pill(fill)
	setGradient(fill, g.top, g.bottom, 90)
	if props.segments and props.segments > 1 then
		for i = 1, props.segments - 1 do
			Base.frame({ Size = UDim2.new(0, 2, 1, 0), Position = UDim2.fromScale(i / props.segments, 0), BackgroundColor3 = rgb(C.ink), ZIndex = 5 }, track)
		end
	end
	return {
		frame = holder,
		set = function(ratio: number, animate: boolean?)
			local goal = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
			if animate then
				Motion.tween(fillHolder, 0.3, "decel", { Size = goal })
			else
				fillHolder.Size = goal
			end
		end,
		flashSegment = function(_: number) end,
	}
end

function fb.toggle(parent: Instance, props: { on: boolean, onChange: (boolean) -> () })
	local T = { w = 64, h = 34, knob = 28 }
	local on = props.on
	local track = Base.make("TextButton", { Name = "Toggle", Size = UDim2.fromOffset(T.w, T.h), Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = rgb(if on then UiShim.grad("good").bottom else UiShim.grad("sunk").bottom) }, parent)
	Base.pill(track)
	Base.stroke(track, Theme.stroke.thin, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local g = Base.make("UIGradient", { Rotation = 90 }, track)
	track.BackgroundColor3 = Color3.new(1, 1, 1)
	local knob = Base.frame({ Name = "Knob", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, if on then 33 else 3, 0.5, 0), Size = UDim2.fromOffset(T.knob, T.knob), BackgroundColor3 = rgb(0xFFFFFF), ZIndex = 2 }, track)
	Base.pill(knob)
	Base.stroke(knob, 2, C.ink)
	local function paint(v: boolean)
		local gr = UiShim.grad(if v then "good" else "sunk")
		g.Color = ColorSequence.new(rgb(gr.top), rgb(gr.bottom))
	end
	paint(on)
	local api: any = { frame = track }
	function api.set(v: boolean, animate: boolean?)
		on = v
		paint(v)
		local pos = UDim2.new(0, if v then 33 else 3, 0.5, 0)
		if animate then
			Motion.tween(knob, 0.16, "decel", { Position = pos })
		else
			knob.Position = pos
		end
	end
	track.Activated:Connect(function()
		api.set(not on, true)
		props.onChange(on)
	end)
	return api
end

function fb.tabs(parent: Instance, labels: { string }, onSelect: (number) -> ())
	local holder, track = buildSurface({ Name = "Tabs", Size = UDim2.new(1, 0, 1, 0), fill = "sunk", radius = 999, elevation = 0, stroke = Theme.stroke.thin, gloss = false }, parent, nil)
	local n = #labels
	local inner = Base.make("Frame", { Name = "Inner", BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = 2 }, track)
	local pill = Base.frame({ Name = "Active", Size = UDim2.new(1 / n, 0, 1, 0), BackgroundColor3 = rgb(0xFFFFFF), ZIndex = 2 }, inner)
	Base.pill(pill)
	local texts: { TextLabel } = {}
	local current = 1
	local function paint(i: number)
		for k, tl in texts do
			tl.TextColor3 = rgb(if k == i then C.ink else C.muted)
		end
	end
	local api: any = { frame = holder }
	function api.select(i: number, animate: boolean?)
		current = i
		paint(i)
		local pos = UDim2.new((i - 1) / n, 0, 0, 0)
		if animate then
			Motion.tween(pill, 0.2, "decel", { Position = pos })
		else
			pill.Position = pos
		end
	end
	for i, label in labels do
		local b = Base.make("TextButton", { Name = "Tab" .. i, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.new(1 / n, 0, 1, 0), Position = UDim2.new((i - 1) / n, 0, 0, 0), ZIndex = 4 }, inner)
		local tl = Base.text({ text = label, size = 16, colour = C.muted, outline = false, Size = UDim2.new(1, -6, 1, 0), Position = UDim2.fromOffset(3, 0), ZIndex = 5 }, b)
		tl.TextScaled = true
		Base.make("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11 }, tl)
		table.insert(texts, tl)
		b.Activated:Connect(function()
			if i ~= current then
				api.select(i, true)
				onSelect(i)
			end
		end)
	end
	api.select(1, false)
	return api
end

function fb.closeButton(parent: Instance, onClick: () -> ()): TextButton
	local holder, face = buildSurface({ Name = "Close", Size = UDim2.fromOffset(52, 52), fill = "bad", radius = 16, elevation = 2, stroke = Theme.stroke.thick }, parent, "TextButton")
	fb.icon("close", 30, 0xFFFFFF, face).Position = UDim2.fromOffset(11, 11)
	face.Activated:Connect(onClick)
	Motion.press(face, { face = face })
	return face
end

-- Button: holder > shadow + TextButton face. width/height/Position/AnchorPoint apply to the holder.
function fb.button(props: { [string]: any }, parent: Instance?): TextButton
	local minSize: number = props.minSize or 56
	local w = math.max(props.width or minSize, minSize)
	local h = math.max(props.height or minSize, minSize)
	local fill = props.variant or props.fill or "button"
	local _, face = buildSurface({
		Name = props.Name or "Button", Size = UDim2.fromOffset(w, h), Position = props.Position, AnchorPoint = props.AnchorPoint, ZIndex = props.ZIndex,
		fill = fill, radius = UiShim.radius("normal", 14), elevation = props.elevation or 2, stroke = Theme.stroke.thick, LayoutOrder = props.LayoutOrder,
	}, parent, "TextButton")
	local g = UiShim.grad(fill)
	local textColour = Theme.textOn(g.bottom)
	face.Font = Base.font
	face.Text = props.label or props.text or ""
	face.TextSize = props.size or 20
	face.TextColor3 = rgb(textColour)
	face.TextWrapped = true
	face.ZIndex = (props.ZIndex or 1) + 2
	if textColour ~= C.ink then
		local ts = Base.make("UIStroke", { Thickness = UiShim.strokeFor(props.size or 20), Color = rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, face)
		ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	end
	Base.make("UITextSizeConstraint", { MaxTextSize = props.size or 20, MinTextSize = math.min(10, props.size or 20) }, face)
	if props.icon then
		local ic = fb.icon(props.icon, props.iconSize or 24, textColour, face)
		ic.Position = UDim2.new(0, 12, 0.5, -(props.iconSize or 24) / 2)
		ic.ZIndex = face.ZIndex + 1
		Base.make("UIPadding", { PaddingLeft = UDim.new(0, (props.iconSize or 24) + 14) }, face)
	end
	Motion.press(face, { face = face })
	if props.onClick then
		face.Activated:Connect(props.onClick)
	end
	return face
end

------------------------------------------------------------------------ merge
-- Real UiKit additions are detected by Ui.surface; with them present nothing here overrides anything.
local landed = (Base :: any).surface ~= nil
UiShim.landed = landed

local merged: any = setmetatable({}, {
	__index = function(_, k: string): any
		local v = (Base :: any)[k]
		if v ~= nil and (landed or k ~= "button") then
			return v
		end
		return fb[k] or v
	end,
})
UiShim.Ui = merged
UiShim.Motion = Motion
UiShim._fallbacks = fb
UiShim._icons = ICON_SHAPES

return UiShim
