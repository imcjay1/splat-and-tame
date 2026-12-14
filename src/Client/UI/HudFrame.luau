--!strict
-- Where the HUD's coordinate frame sits on screen, for the full-screen guis (reveal card, unlock ribbon, stage banner)
-- that must stay clear of the coin header and the toast rows. The HUD gui is inset below the core top bar; those guis
-- are not, so their safe-top has to be moved by the inset (Layout.celebrationTopOn). Roblox runtime.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Hud = require(script.Parent.Hud)
local Layout = require(script.Parent.Layout)

local HudFrame = {}

type Frame = { info: Layout.Info, hud: Layout.Hud, insetPx: number }

-- The HUD gui's own size and top offset. Falls back to the whole screen (no inset) before the HUD exists.
local function measure(screen: Vector2): Frame
	local touch = UserInputService.TouchEnabled
	local ui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hudGui = if ui then ui:FindFirstChild("SplatUI") else nil
	local rootFrame = if hudGui then hudGui:FindFirstChild("Root") else nil
	local size, inset = screen, 0
	if hudGui and hudGui:IsA("ScreenGui") and hudGui.AbsoluteSize.X >= 10 and hudGui.AbsoluteSize.Y >= 10 then
		size = hudGui.AbsoluteSize
		if rootFrame and rootFrame:IsA("GuiObject") then
			inset = math.max(0, rootFrame.AbsolutePosition.Y)
		end
	end
	local info = Layout.compute(size.X, size.Y, touch, nil)
	return { info = info, hud = Layout.hud(info, Hud.buttonCount(), Hud.layoutOpts()), insetPx = inset }
end

-- Toast rows the HUD allows right now (3, or 2 on phones).
function HudFrame.toastRows(screen: Vector2): number
	return measure(screen).hud.toastRows
end

-- Safe top, in design px of a full-screen gui drawn at `toScale`, below the coin header and the first `toastRows` rows.
function HudFrame.safeTop(screen: Vector2, toastRows: number?, toScale: number): number
	local f = measure(screen)
	return Layout.celebrationTopOn(f.hud, toastRows, f.info.scale, f.insetPx, toScale)
end

return HudFrame
