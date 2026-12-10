--!strict
-- Handles on the shared screen layers in the SplatFx ScreenGui (created in UI.client): letterbox bars, vignette and
-- edge glow. Cinematics and the celebrations drive them every frame or tween them. Roblox runtime.
-- Every call is a no-op when the layer is missing (an older UI.client), so nothing here can break a tame.

local Players = game:GetService("Players")

local Motion = require(script.Parent.Motion)
local Ui = require(script.Parent.UiKit)

local FxScreen = {}

local BAR_H = 0.09 -- each bar is 9 percent of the screen height (spec 5)

local gui: ScreenGui? = nil

function FxScreen.gui(): ScreenGui?
	if gui and gui.Parent then
		return gui
	end
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = if pg then pg:FindFirstChild("SplatFx") else nil
	gui = if g and g:IsA("ScreenGui") then g else nil
	return gui
end

local function layer(name: string): Instance?
	local g = FxScreen.gui()
	return if g then g:FindFirstChild(name) else nil
end

-- k: 0 = off-screen, 1 = bars fully in.
function FxScreen.setLetterbox(k: number)
	local top, bottom = layer("LetterboxTop"), layer("LetterboxBottom")
	local c = math.clamp(k, 0, 1)
	if top and top:IsA("Frame") then
		top.Position = UDim2.fromScale(0, BAR_H * c)
	end
	if bottom and bottom:IsA("Frame") then
		bottom.Position = UDim2.fromScale(0, 1 - BAR_H * c)
	end
end

-- Height of one bar as a fraction of the screen, for callers that keep clear of it.
function FxScreen.barFraction(k: number): number
	return BAR_H * math.clamp(k, 0, 1)
end

-- Black vignette: amount 0 (none) .. 1 (strong).
function FxScreen.setVignette(amount: number)
	local v = layer("Vignette")
	if v and v:IsA("Frame") then
		Ui.tintVignette(v, 0x000000, 1 - math.clamp(amount, 0, 1))
	end
end

-- Coloured glow around the screen edge: amount 0 .. 1.
function FxScreen.setEdge(hex: number, amount: number)
	local v = layer("EdgeGlow")
	if v and v:IsA("Frame") then
		Ui.tintVignette(v, hex, 1 - math.clamp(amount, 0, 1))
	end
end

-- Eased fade of the edge glow to `amount` over `seconds` (the one-shot celebrations: unlock, flock, rebirth).
function FxScreen.fadeEdge(hex: number, amount: number, seconds: number)
	local v = layer("EdgeGlow")
	if not (v and v:IsA("Frame")) then
		return
	end
	local img = v:FindFirstChild("Image")
	local target = 1 - math.clamp(amount, 0, 1)
	if img and img:IsA("ImageLabel") then
		img.ImageColor3 = Ui.rgb(hex)
		Motion.tween(img, seconds, "standard", { ImageTransparency = target })
	else
		for _, c in v:GetChildren() do
			if c:IsA("Frame") then
				c.BackgroundColor3 = Ui.rgb(hex)
				Motion.tween(c, seconds, "standard", { BackgroundTransparency = target })
			end
		end
	end
end

function FxScreen.clear()
	FxScreen.setLetterbox(0)
	FxScreen.setVignette(0)
	FxScreen.setEdge(0xFFFFFF, 0)
end

return FxScreen
