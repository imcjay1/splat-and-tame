--!strict
-- Where an animal's clips are read from. A packed model has the attribute ClipSet, naming a folder of strings in
-- ReplicatedStorage.CreatureClips that every copy shares (tools/studio/world/ClipPack, format in ClipCodec). A model that has not
-- been packed yet still works from its own "Clips" folder of KeyframeSequences. Each clip is read once and kept.
-- The animation kit itself is found here too: its code is licensed, so it is never in git and never required by path.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClipCodec = require(script.Parent.ClipCodec)

local ClipLib = {}

export type Key = { time: number, cf: CFrame, style: Enum.PoseEasingStyle, dir: Enum.PoseEasingDirection }
export type Parsed = { length: number, tracks: { [string]: { Key } } }

ClipLib.ATTRIBUTE = "ClipSet"
ClipLib.FOLDER = "CreatureClips"

local cache: { [Instance]: Parsed } = setmetatable({}, { __mode = "k" }) :: any

-- The folder that holds this model's clips, packed or not.
function ClipLib.source(model: Instance): Instance?
	local set = model:GetAttribute(ClipLib.ATTRIBUTE)
	if type(set) == "string" then
		local lib = ReplicatedStorage:FindFirstChild(ClipLib.FOLDER)
		local found = lib and lib:FindFirstChild(set)
		if found then
			return found
		end
	end
	return model:FindFirstChild("Clips")
end

function ClipLib.find(model: Instance, name: string): Instance?
	local folder = ClipLib.source(model)
	if not folder then
		return nil
	end
	local id = model:GetAttribute("AnimalId")
	return folder:FindFirstChild(name) or (if type(id) == "string" then folder:FindFirstChild(id .. "_" .. name) else nil)
end

local function readPacked(text: string): Parsed
	local out: Parsed = { length = 0, tracks = {} }
	local clip = ClipCodec.decode(text)
	if not clip then
		return out
	end
	out.length = clip.len
	for bone, keys in clip.tracks do
		local list: { Key } = table.create(#keys)
		for i, k in keys do
			list[i] = {
				time = k.t,
				cf = CFrame.new(k.x, k.y, k.z, k.qx, k.qy, k.qz, k.qw),
				style = (Enum.PoseEasingStyle :: any)[ClipCodec.STYLES[k.style] or "Linear"],
				dir = (Enum.PoseEasingDirection :: any)[ClipCodec.DIRS[k.dir] or "In"],
			}
		end
		out.tracks[bone] = list
	end
	return out
end

local function readSequence(ks: Instance): Parsed
	local out: Parsed = { length = 0, tracks = {} }
	for _, frame in ks:GetChildren() do
		if frame:IsA("Keyframe") then
			out.length = math.max(out.length, frame.Time)
			for _, p in frame:GetDescendants() do
				if p:IsA("Pose") and p.Weight > 0 then
					local list = out.tracks[p.Name]
					if not list then
						list = {}
						out.tracks[p.Name] = list
					end
					table.insert(list, { time = frame.Time, cf = p.CFrame, style = p.EasingStyle, dir = p.EasingDirection })
				end
			end
		end
	end
	for _, list in out.tracks do
		table.sort(list, function(a: Key, b: Key): boolean
			return a.time < b.time
		end)
	end
	return out
end

-- A clip instance (either kind) read into tracks, once.
function ClipLib.parse(clip: Instance): Parsed
	local have = cache[clip]
	if have then
		return have
	end
	local parsed: Parsed
	if clip:IsA("StringValue") then
		parsed = readPacked(clip.Value)
	else
		parsed = readSequence(clip)
	end
	cache[clip] = parsed
	return parsed
end

-- Seconds, or 0 when the model has no such clip. Does not read the whole clip when it is packed.
function ClipLib.length(model: Instance, name: string): number
	local clip = ClipLib.find(model, name)
	if not clip then
		return 0
	end
	local len = clip:GetAttribute("Length")
	return if type(len) == "number" then len else ClipLib.parse(clip).length
end

function ClipLib.names(model: Instance): { string }
	local out: { string } = {}
	local folder = ClipLib.source(model)
	for _, c in if folder then folder:GetChildren() else {} do
		table.insert(out, c.Name)
	end
	table.sort(out)
	return out
end

-- The kit's main module: the light copy ClipPack builds, or the one inside the full pack in a place without it.
function ClipLib.kitModule(): ModuleScript?
	local light = ReplicatedStorage:FindFirstChild("CreatureKit")
	local pack = ReplicatedStorage:FindFirstChild("CatchingAnimalsPack")
	local folder = light or (pack and pack:FindFirstChild("Kit"))
	local mod = folder and folder:FindFirstChild("VoxelAnimalKit")
	return if mod and mod:IsA("ModuleScript") then mod else nil
end

return ClipLib
