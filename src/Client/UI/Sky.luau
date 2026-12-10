--!strict
-- Sky takeover tint (Secret tames): a client-side ColorCorrectionEffect eased in and out. Roblox runtime.

local Lighting = game:GetService("Lighting")

local CinematicStyle = require(script.Parent.CinematicStyle)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Sky = {}

local effect: ColorCorrectionEffect? = nil
local token = 0

local function get(): ColorCorrectionEffect
	if effect and effect.Parent then
		return effect
	end
	local e = Instance.new("ColorCorrectionEffect")
	e.Name = "SplatSkyTakeover"
	e.Parent = Lighting
	effect = e
	return e
end

-- The brightest palette colour, lifted if it is very dark so the takeover never blacks out the screen.
local function accent(palette: { number }): number
	local best, bestLum = 0xFFFFFF, -1
	for _, c in palette do
		local r, g, b = Theme.toRgb(c)
		local lum = 0.299 * r + 0.587 * g + 0.114 * b
		if lum > bestLum then
			best, bestLum = c, lum
		end
	end
	if bestLum < 90 then
		best = Theme.lerpHex(best, 0xFFFFFF, 0.45)
	end
	return best
end

-- strength 0..1. Zero removes the effect.
function Sky.set(strength: number, palette: { number }, lowEffects: boolean?)
	local s = math.clamp(strength, 0, 1) * (if lowEffects then 0.5 else 1)
	if s <= 0.001 then
		if effect then
			effect:Destroy()
			effect = nil
		end
		return
	end
	local e = get()
	local st = CinematicStyle.skyTakeover
	e.TintColor = Ui.rgb(Theme.lerpHex(0xFFFFFF, accent(palette), s * st.tintStrength))
	e.Brightness = st.brightnessDip * s
	e.Saturation = st.saturationBoost * s
end

-- For another player's Secret: ease in, hold, ease out over `duration` seconds.
function Sky.pulse(palette: { number }, duration: number, lowEffects: boolean?)
	token += 1
	local mine = token
	task.spawn(function()
		local t0 = os.clock()
		local rise, fall = 1.2, 1.5
		while mine == token do
			local t = os.clock() - t0
			if t >= duration then
				break
			end
			local k = math.min(t / rise, (duration - t) / fall, 1)
			Sky.set(math.clamp(k, 0, 1), palette, lowEffects)
			task.wait()
		end
		if mine == token then
			Sky.set(0, palette)
		end
	end)
end

function Sky.clear()
	token += 1
	Sky.set(0, {})
end

return Sky
