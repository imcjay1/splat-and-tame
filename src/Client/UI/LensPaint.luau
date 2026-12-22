--!strict
-- The burst of a big reveal reaching the player: blobs of the pet's own paint land on the edges of the screen, hang a
-- moment, then slide and fade, with one flick of speed lines. The middle, where the animal is, stays clear. Rarer =
-- more paint. Nothing under reduced motion or low effects. Runs itself and tidies up. Roblox runtime.

local Assets = require(script.Parent.Assets) :: any
local FxAssets = require(script.Parent.Parent:WaitForChild("Blaster"):WaitForChild("FxAssets")) :: any
local Motion = require(script.Parent.Motion)
local Ui: any = require(script.Parent.UiKit)

local LensPaint = {}
-- where each blob's middle goes, as shares of the screen; all of them off to the sides
local SPOTS = { { 0.03, 0.22 }, { 0.98, 0.34 }, { 0.06, 0.86 }, { 0.95, 0.9 }, { 0.2, -0.01 }, { 0.8, 1.02 }, { 0.99, 0.04 } }

function LensPaint.burst(root: GuiObject, vw: number, vh: number, rank: number, paints: { number })
	if Motion.isReduced() or Motion.isLowEffects() or rank < 5 then
		return
	end
	local layer = Ui.make("Frame", { Name = "LensPaint", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Active = false }, root)
	local base = math.min(vw, vh)
	if Assets.isReal(Assets.splat.id) then
		for i = 1, math.min(#SPOTS, 3 + (rank - 5) * 2) do
			local c = Assets.cell(Assets.splat, (i + rank) % Assets.splat.count + 1)
			local d = base * (0.24 + 0.05 * (i % 3))
			local spot = SPOTS[i]
			local b = Ui.make("ImageLabel", {
				Name = "Blob", BackgroundTransparency = 1, Active = false, AnchorPoint = Vector2.new(0.5, 0.5), Image = Assets.splat.id,
				ImageRectOffset = Vector2.new(c[1], c[2]), ImageRectSize = Vector2.new(c[3], c[4]), ImageColor3 = Ui.rgb(paints[(i - 1) % #paints + 1]),
				Size = UDim2.fromOffset(d, d), Position = UDim2.fromScale(spot[1], spot[2]), Rotation = i * 67, ImageTransparency = 0.05,
			}, layer)
			local s = Ui.make("UIScale", { Name = "Beat", Scale = 0 }, b)
			Motion.tween(s, 0.16, "back", { Scale = 1 }, 0.015 * i)
			Motion.tween(b, 0.9, "exit", { Position = UDim2.new(spot[1], 0, spot[2], base * (0.06 + 0.03 * (i % 3))), ImageTransparency = 1 }, 0.4 + 0.05 * i)
		end
	end
	if FxAssets.vfx_speed_lines then
		local d = math.max(vw, vh) * 1.25
		local lines = Ui.make("ImageLabel", {
			Name = "Lines", BackgroundTransparency = 1, Active = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromOffset(d * 0.8, d * 0.8), Image = FxAssets.vfx_speed_lines, ImageTransparency = 0.45,
		}, layer)
		Motion.tween(lines, 0.32, "exit", { Size = UDim2.fromOffset(d * 1.5, d * 1.5), ImageTransparency = 1 })
	end
	task.delay(2, function()
		Motion.cancelAll(layer)
		layer:Destroy()
	end)
end

return LensPaint
