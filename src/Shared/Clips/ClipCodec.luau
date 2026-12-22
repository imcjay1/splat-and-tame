--!strict
-- Animal clips as one short string each (22 Dec, phone loading). A KeyframeSequence is thousands of instances, every
-- phone had to receive all of them at join, and every wild or pen animal carried its own copy. Pure: no requires, no
-- Roblox globals. The Studio tool tools/studio/world/ClipPack writes the strings; Shared/Clips/ClipLib reads them.
--
-- Format: "2|<position scale>|<seconds>|" then "<bone>:<keys>:<22 characters a key>;" per bone. Numbers are 18 bit, three
-- characters of a 64-letter alphabet: time (share of the length), x y z (share of the scale), quaternion x y z (w is
-- worked out, always positive), then one letter for the easing.

local ClipCodec = {}

-- time in seconds, position, quaternion, easing style 1..6 and direction 1..3
export type Key = { t: number, x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number, style: number, dir: number }
export type Clip = { len: number, tracks: { [string]: { Key } } }

ClipCodec.STYLES = { "Linear", "Constant", "Elastic", "Cubic", "Bounce", "CubicV2" }
ClipCodec.DIRS = { "In", "Out", "InOut" }
ClipCodec.VERSION = "2"

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local TOP = 262143
local KEY = 22
local letter: { string } = {}
local value: { [number]: number } = {}
for i = 1, 64 do
	letter[i - 1] = string.sub(ALPHABET, i, i)
	value[string.byte(ALPHABET, i)] = i - 1
end

local function put(out: { string }, share: number)
	local n = math.clamp(math.floor(share * TOP + 0.5), 0, TOP)
	table.insert(out, letter[n // 4096])
	table.insert(out, letter[n // 64 % 64])
	table.insert(out, letter[n % 64])
end

local function signed(out: { string }, v: number)
	put(out, v * 0.5 + 0.5)
end

function ClipCodec.encode(clip: Clip): string
	local scale = 1e-3
	local names: { string } = {}
	for name, keys in clip.tracks do
		table.insert(names, name)
		for _, k in keys do
			scale = math.max(scale, math.abs(k.x), math.abs(k.y), math.abs(k.z))
		end
	end
	table.sort(names)
	local out: { string } = { string.format("%s|%.5f|%.5f|", ClipCodec.VERSION, scale, clip.len) }
	for _, name in names do
		local keys = clip.tracks[name]
		table.insert(out, string.format("%s:%d:", name, #keys))
		for _, k in keys do
			put(out, if clip.len > 0 then k.t / clip.len else 0)
			signed(out, k.x / scale)
			signed(out, k.y / scale)
			signed(out, k.z / scale)
			local s = if k.qw < 0 then -1 else 1
			signed(out, k.qx * s)
			signed(out, k.qy * s)
			signed(out, k.qz * s)
			table.insert(out, letter[(k.style - 1) * 3 + k.dir - 1])
		end
		table.insert(out, ";")
	end
	return table.concat(out)
end

-- nil for text this version did not write.
function ClipCodec.decode(text: string): Clip?
	local scaleText, lenText, at = string.match(text, "^2|([%d%.]+)|([%d%.]+)|()")
	local scale, len = tonumber(scaleText), tonumber(lenText)
	if not scale or not len then
		return nil
	end
	local clip: Clip = { len = len, tracks = {} }
	local pos = (at :: any) :: number
	local function share(i: number): number
		local a, b, c = string.byte(text, i, i + 2)
		return ((value[a] or 0) * 4096 + (value[b] or 0) * 64 + (value[c] or 0)) / TOP
	end
	while pos <= #text do
		local name, count, from = string.match(text, "^([^:;]+):(%d+):()", pos)
		local n = tonumber(count)
		if not name or not n then
			return nil
		end
		local i = (from :: any) :: number
		if i + n * KEY > #text then
			return nil -- cut short
		end
		local keys: { Key } = table.create(n)
		for k = 1, n do
			local qx, qy, qz = share(i + 12) * 2 - 1, share(i + 15) * 2 - 1, share(i + 18) * 2 - 1
			local e = value[string.byte(text, i + 21)] or 0
			keys[k] = {
				t = share(i) * len,
				x = (share(i + 3) * 2 - 1) * scale, y = (share(i + 6) * 2 - 1) * scale, z = (share(i + 9) * 2 - 1) * scale,
				qx = qx, qy = qy, qz = qz, qw = math.sqrt(math.max(0, 1 - qx * qx - qy * qy - qz * qz)),
				style = e // 3 + 1, dir = e % 3 + 1,
			}
			i += KEY
		end
		clip.tracks[name] = keys
		pos = i + 1
	end
	return clip
end

return ClipCodec
