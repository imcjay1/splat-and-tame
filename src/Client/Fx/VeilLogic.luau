--!strict
-- The sums behind Blendle's veil and coat (docs/pets12.md): how gone each piece of his skin is at a moment of a clip, and
-- which of his eight coats is nearest to a colour. Pure: no requires, no Roblox globals. Fx/Veil does the writing.

local VeilLogic = {}

export type Phase = { fadeOut: { number }?, fadeIn: { number }, stagger: number, newCoat: number? }
export type Row = { order: { string }, [string]: any } -- order: part names, back to front; a Phase per clip name

-- The names of the Coat_ attributes, in the order of Config.Economy.paintColours.
VeilLogic.COATS = { "Red", "Blue", "Green", "Gold", "Violet", "Aqua", "Pink", "Orange" }

function VeilLogic.ease(t: number, a: number, b: number): number
	local k = if b > a then math.clamp((t - a) / (b - a), 0, 1) else (if t >= b then 1 else 0)
	return k * k * (3 - 2 * k)
end

-- Transparency of piece i (1 = the first of `order`) at t seconds into `clip`. A clip with no phase leaves him whole.
-- He goes front to back and comes back back to front; a phase with no fadeOut starts with nothing there.
function VeilLogic.at(row: Row, clip: string?, t: number, i: number): number
	local phase: Phase? = if clip ~= nil and clip ~= "order" then row[clip] else nil
	if phase == nil then
		return 0
	end
	local step = phase.stagger
	local gone = 1
	local out = phase.fadeOut
	if out then
		local late = (#row.order - i) * step
		gone = VeilLogic.ease(t, out[1] + late, out[2] + late)
	end
	local soon = (i - 1) * step
	return gone * (1 - VeilLogic.ease(t, phase.fadeIn[1] + soon, phase.fadeIn[2] + soon))
end

-- Which of `colours` (0xRRGGBB) is nearest to `colour`; 1 when there are none to choose from.
function VeilLogic.nearest(colour: number, colours: { number }): number
	local function split(c: number): (number, number, number)
		return math.floor(c / 65536) % 256, math.floor(c / 256) % 256, c % 256
	end
	local r, g, b = split(colour)
	local best, bestD = 1, math.huge
	for i, c in colours do
		local r2, g2, b2 = split(c)
		local d = (r - r2) ^ 2 + (g - g2) ^ 2 + (b - b2) ^ 2
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

return VeilLogic
