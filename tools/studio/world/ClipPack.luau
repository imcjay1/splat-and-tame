--!strict
-- Orchestrator Studio tool (Edit mode only): keeps what every phone must download at join small. ReplicatedStorage is
-- never streamed, so anything in it is sent to every player before they can play.
--   loadstring(game.ServerStorage.WorldTools.ClipPack.Source)().run()
-- Run it after adding or rebuilding any animal in ReplicatedStorage.CreatureModels, and after updating the licensed
-- pack. Safe to run again: it only touches what is not packed yet.
--   1. every model's Clips folder becomes strings in ReplicatedStorage.CreatureClips, shared by identical animals; the
--      original keyframes move to ServerStorage.CreatureClipSource (kept: they are the masters);
--   2. leftovers of the animation importer (InitialPoses) go to the same place;
--   3. the licensed pack moves to ServerStorage, and only its animation code is copied to ReplicatedStorage.CreatureKit,
--      with our additions on the end (read packed clips, animate far or unseen animals less often, wait for late joints).
-- Nothing of the pack's own code is in this file: the additions replace whole functions by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ClipPack = {}

local MODELS, CLIPS, SOURCES, KIT, PACK = "CreatureModels", "CreatureClips", "CreatureClipSource", "CreatureKit", "CatchingAnimalsPack"

local function folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if not f then
		local n = Instance.new("Folder")
		n.Name = name
		n.Parent = parent
		f = n
	end
	return f :: Instance
end

local function codec(): any
	return (loadstring :: any)((ReplicatedStorage :: any).Shared.Clips.ClipCodec.Source)()
end

type Raw = { t: number, cf: CFrame, style: string, dir: string }

-- How far a dropped key may sit from the straight line between its neighbours: a 1/700th of the animal, 0.2 degrees.
ClipPack.TURN = math.rad(0.2)
ClipPack.MOVE = 1 / 700

local function close(a: CFrame, b: CFrame, move: number): boolean
	if (a.Position - b.Position).Magnitude > move then
		return false
	end
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.abs(angle) <= ClipPack.TURN
end

-- Baked clips have a key on every frame; most of them lie on the line between two others.
function ClipPack.thin(keys: { Raw }, move: number): { Raw }
	local n = #keys
	if n <= 1 then
		return keys
	end
	local still = true
	for i = 2, n do
		still = still and close(keys[1].cf, keys[i].cf, move)
	end
	if still then
		return { keys[1] }
	end
	local out: { Raw } = { keys[1] }
	local from = 1
	while from < n do
		local to = from + 1
		-- only straight-line keys may go: an eased key shapes the whole move to the next one
		while to < n and keys[from].style == "Linear" and keys[to].style == "Linear" do
			local a, c = keys[from], keys[to + 1]
			local fits = true
			for k = from + 1, to do
				local span = c.t - a.t
				local want = a.cf:Lerp(c.cf, if span > 0 then (keys[k].t - a.t) / span else 1)
				if not close(want, keys[k].cf, move) then
					fits = false
					break
				end
			end
			if not fits then
				break
			end
			to += 1
		end
		table.insert(out, keys[to])
		from = to
	end
	return out
end

local function indexOf(list: { string }, name: string): number
	return table.find(list, name) or 1
end

local function pack(C: any, ks: KeyframeSequence, height: number): (string, number, number, number)
	local tracks: { [string]: { Raw } } = {}
	local len = 0
	for _, frame in ks:GetChildren() do
		if frame:IsA("Keyframe") then
			len = math.max(len, frame.Time)
			for _, p in frame:GetDescendants() do
				if p:IsA("Pose") and p.Weight > 0 then
					tracks[p.Name] = tracks[p.Name] or {}
					table.insert(tracks[p.Name], { t = frame.Time, cf = p.CFrame, style = p.EasingStyle.Name, dir = p.EasingDirection.Name })
				end
			end
		end
	end
	local clip = { len = len, tracks = {} :: { [string]: any } }
	local before, after = 0, 0
	for bone, raw in tracks do
		table.sort(raw, function(a, b)
			return a.t < b.t
		end)
		before += #raw
		local keys = {}
		for _, k in ClipPack.thin(raw, math.max(height, 0.5) * ClipPack.MOVE) do
			local axis, angle = k.cf:ToAxisAngle()
			local s = math.sin(angle / 2)
			local p = k.cf.Position
			table.insert(keys, {
				t = k.t, x = p.X, y = p.Y, z = p.Z, qx = axis.X * s, qy = axis.Y * s, qz = axis.Z * s, qw = math.cos(angle / 2),
				style = indexOf(C.STYLES, k.style), dir = indexOf(C.DIRS, k.dir),
			})
		end
		after += #keys
		clip.tracks[bone] = keys
	end
	return C.encode(clip), len, before, after
end

function ClipPack.clips(): string
	local C = codec()
	local lib = folder(ReplicatedStorage, CLIPS)
	local kept = folder(ServerStorage, SOURCES)
	local byText: { [string]: string } = {}
	local function textOf(set: Instance): string
		local parts: { string } = {}
		for _, v in set:GetChildren() do
			if v:IsA("StringValue") then
				table.insert(parts, v.Name .. "=" .. tostring(v:GetAttribute("Loop")) .. v.Value)
			end
		end
		table.sort(parts)
		return table.concat(parts, "\n")
	end
	for _, set in lib:GetChildren() do
		byText[textOf(set)] = set.Name
	end
	local models, before, after, bytes = 0, 0, 0, 0
	for i, m in (ReplicatedStorage :: any)[MODELS]:GetChildren() do
		local store: Instance? = nil
		local function keep(x: Instance)
			local old = kept:FindFirstChild(m.Name)
			if store == nil then
				if old then
					old:Destroy() -- the animal was rebuilt: its new clips are the masters now
				end
				store = folder(kept, m.Name)
			end
			x.Parent = store
		end
		local clips = m:FindFirstChild("Clips")
		if clips then
			local h = m:GetAttribute("RestHeight")
			local set = Instance.new("Folder")
			set.Name = m.Name
			for _, ks in clips:GetChildren() do
				if ks:IsA("KeyframeSequence") then
					local text, len, b, a = pack(C, ks, if type(h) == "number" then h else 1.5)
					assert(#text < 199000, m.Name .. "." .. ks.Name .. " is too long for one StringValue")
					local v = Instance.new("StringValue")
					v.Name, v.Value = ks.Name, text
					v:SetAttribute("Length", len)
					v:SetAttribute("Loop", ks.Loop)
					v.Parent = set
					before += b
					after += a
				end
			end
			local text = textOf(set)
			local same = byText[text]
			if same then
				set:Destroy()
			else
				local stale = lib:FindFirstChild(m.Name)
				if stale then
					stale:Destroy()
				end
				set.Parent = lib
				byText[text] = m.Name
				bytes += #text
			end
			m:SetAttribute("ClipSet", same or m.Name)
			keep(clips)
			models += 1
		end
		for _, x in m:GetChildren() do
			if x:IsA("Folder") and x.Name == "InitialPoses" then
				keep(x)
			end
		end
		if i % 10 == 0 then
			task.wait()
		end
	end
	return string.format("clips: %d models packed, %d sets in all, keys %d to %d, %d KB of text", models, #lib:GetChildren(), before, after, bytes // 1024)
end

-- Goes on the end of the kit's ClipPlayer: the same functions, reading through Shared/Clips/ClipLib.
local CLIP_PLAYER = [==[

-- Splat and Tame additions (tools/studio/world/ClipPack.luau): packed clips, shared by every copy of an animal
local SplatLib = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Clips"):WaitForChild("ClipLib")) :: any
function ClipPlayer.parse(clip: any): any
	return SplatLib.parse(clip)
end
function ClipPlayer.find(model: Model, name: string): any
	return SplatLib.find(model, name)
end
function ClipPlayer.list(model: Model): { string }
	return SplatLib.names(model)
end
function ClipPlayer.length(model: Model, name: string): number
	return SplatLib.length(model, name)
end
function ClipPlayer.start(model: Model, name: string, looped: boolean?, speed: number?): any
	local clip = SplatLib.find(model, name)
	if clip == nil then
		return nil
	end
	local loops = if clip:IsA("KeyframeSequence") then clip.Loop else clip:GetAttribute("Loop") == true
	return {
		parsed = SplatLib.parse(clip), looped = if looped == nil then loops else looped, speed = speed or 1,
		elapsed = 0, weight = 0, finished = false, stopping = false, scale = model:GetScale(),
	}
end
]==]

-- Goes on the end of the kit's Animator: how often each animal moves. World/DeviceTuning sets the numbers per device.
local ANIMATOR = [==[

-- Splat and Tame additions (tools/studio/world/ClipPack.luau): far and unseen animals move less often
Animator.Detail = { near = 80, mid = 160, midStep = 1 / 20, farStep = 1 / 8, unseenStep = 1 / 4 }
local splatOwed: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
function Animator.stepAll(dt: number, from: Vector3, maxDistance: number)
	local D = Animator.Detail
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else Vector3.zAxis
	for model, r in rigs do
		local root = if model.Parent then model.PrimaryPart else nil
		if root then
			local to = root.Position - from
			local size = heightOf(model)
			local away = to.Magnitude - size
			if away <= maxDistance then
				local every = if away > D.mid then D.farStep elseif away > D.near then D.midStep else 0
				if to:Dot(look) < -(size + 8) then
					every = math.max(every, D.unseenStep)
				end
				local owed = (splatOwed[r] or r.seed * 0.1) + dt
				if owed >= every then
					Animator.step(r, math.min(owed, 0.3))
					owed = 0
				end
				splatOwed[r] = owed
			end
		end
	end
end

-- An animal can arrive before its joints do (worse the slower the connection). The kit looks once, so such an animal
-- stood frozen for good: look again for a while, until every joint that is there is one we move.
local splatAttach = Animator.attach
local splatLooking: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function splatJoints(model: Model): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Part1 then
			n += 1
		end
	end
	return n
end
function Animator.attach(model: Model): any
	local first = splatAttach(model)
	if not splatLooking[model] then
		splatLooking[model] = true
		task.spawn(function()
			for _, wait in { 0.25, 0.5, 1, 2, 4, 8 } do
				task.wait(wait)
				if not model:IsDescendantOf(workspace) then
					break
				end
				local r = rigs[model]
				local have = 0
				for _ in if r then r.motors else {} do
					have += 1
				end
				if splatJoints(model) > have then
					rigs[model] = nil
					local again = splatAttach(model)
					if again and model:GetAttribute("ClipLooped") == true then
						again.clipId = -1 -- a loop that was already asked for starts now
					end
				end
			end
			splatLooking[model] = nil
		end)
	end
	return first
end
]==]

local function extend(mod: Instance, more: string, last: string)
	local m = mod :: ModuleScript
	local source = m.Source
	local at: number? = nil
	local from = 1
	while true do
		local a = string.find(source, "\n" .. last, from, true)
		if not a then
			break
		end
		at, from = a, a + 1
	end
	assert(at, mod.Name .. ": the kit changed, no '" .. last .. "' at the end")
	m.Source = string.sub(source, 1, at) .. more .. string.sub(source, at)
end

function ClipPack.kit(): string
	local pack = ReplicatedStorage:FindFirstChild(PACK)
	if pack then
		local old = ServerStorage:FindFirstChild(PACK)
		if old then
			old:Destroy()
		end
		pack.Parent = ServerStorage
	end
	local source = ServerStorage:FindFirstChild(PACK)
	assert(source, "no licensed pack in this place")
	local kit = (source :: any).Kit:Clone()
	kit.Name = KIT
	local main = kit.VoxelAnimalKit
	extend(main.ClipPlayer, CLIP_PLAYER, "return ClipPlayer")
	extend(main.Animator, ANIMATOR, "return Animator")
	local have = ReplicatedStorage:FindFirstChild(KIT)
	if have then
		have:Destroy()
	end
	kit.Parent = ReplicatedStorage
	return "kit: light copy in ReplicatedStorage." .. KIT .. ", the pack is in ServerStorage"
end

function ClipPack.run(): string
	return ClipPack.clips() .. "\n" .. ClipPack.kit()
end

return ClipPack
