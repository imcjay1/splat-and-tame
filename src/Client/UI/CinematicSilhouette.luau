--!strict
-- The dark shape before the burst: one Highlight on the stand-in, ink all over with a lit rim whose colour steps up the
-- tiers, then cracked open to white and away. Highlights can be off on very low graphics settings: the animal is then
-- simply seen a little early. Roblox runtime.

local Ui: any = require(script.Parent.UiKit)

local CinematicSilhouette = {}

export type Shape = { set: (dark: number, glint: number, rim: number) -> (), destroy: () -> () }

local INK = 0x15173A

function CinematicSilhouette.new(model: Model): Shape
	local h = Instance.new("Highlight")
	h.Name = "UnlockShape"
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.FillTransparency, h.OutlineTransparency = 1, 1
	h.Adornee = model
	h.Parent = model
	local shape = {} :: any
	-- dark 1 = all shape, 0 = none; glint 0..1 = the white flash; rim = colour of the edge
	function shape.set(dark: number, glint: number, rim: number)
		if dark <= 0.01 and glint <= 0.01 then
			h.Enabled = false
			return
		end
		h.Enabled = true
		if glint > dark * 0.5 then
			h.FillColor = Color3.new(1, 1, 1)
			h.FillTransparency = 1 - glint
			h.OutlineTransparency = 1 - glint
		else
			h.FillColor = Ui.rgb(INK)
			h.FillTransparency = 1 - dark * 0.94
			h.OutlineTransparency = 1 - dark
		end
		h.OutlineColor = Ui.rgb(rim)
	end
	function shape.destroy()
		h:Destroy()
	end
	return shape
end

return CinematicSilhouette
