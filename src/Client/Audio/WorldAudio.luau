--!strict
-- Pass 9 world sound: the ambient bed of the island you are on (the hub has its own), crossfaded when you cross to
-- another island, and the waterfalls: every streamed-in kit piece whose KitId names a waterfall is a candidate
-- emitter, and only the few nearest play (a looping 3D sound on the piece). Both sit in the Ambient group, so the
-- Settings ambience volume and the sound-effects switch cover them. Rules: SoundLogic; data: Config.Sounds.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundService = require(script.Parent.SoundService)
local SoundLogic = require(script.Parent.SoundLogic)

local WorldAudio = {}

local cfg: any = SoundService.config
local started = false

------------------------------------------------------------------------ beds
local bedKey: string? = nil
local bed: SoundService.Loop? = nil

local function setBed(islandId: string?)
	local key = SoundLogic.bedFor(cfg.beds, islandId)
	if key == bedKey then
		return
	end
	if bed then
		bed.stop(cfg.beds.fade)
	end
	bedKey = key
	bed = if key then SoundService.loop(key, cfg.beds.volume, cfg.beds.fade) else nil
end

------------------------------------------------------------------------ waterfalls
type Fall = { inst: Instance, speed: number, loop: SoundService.Loop? }
local falls: { Fall } = {}

local function anchorPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart
		end
		return inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function consider(inst: Instance, kitAttr: string)
	local speed = SoundLogic.waterfallSpeed(cfg.waterfall, inst:GetAttribute(kitAttr))
	if speed then
		table.insert(falls, { inst = inst, speed = speed, loop = nil })
	end
end

local function forget(inst: Instance)
	for i = #falls, 1, -1 do
		local f = falls[i]
		if f.inst == inst then
			if f.loop then
				f.loop.stop(0.5)
			end
			table.remove(falls, i)
		end
	end
end

local function refreshFalls()
	local listener = SoundService.listenerPosition()
	local w = cfg.waterfall
	local points: { { number } } = {}
	for i, f in falls do
		local p = if f.inst.Parent and f.inst:IsA("PVInstance") then (f.inst :: PVInstance):GetPivot().Position else nil
		points[i] = if p then { p.X, p.Y, p.Z } else { math.huge, math.huge, math.huge }
	end
	local keep: { [number]: boolean } = {}
	if listener then
		for _, i in SoundLogic.nearest(points, listener.X, listener.Y, listener.Z, w.maxEmitters, w.radius) do
			keep[i] = true
		end
	end
	for i, f in falls do
		if keep[i] and not (f.loop and f.loop.isPlaying()) then
			local part = anchorPart(f.inst)
			if part then
				f.loop = SoundService.loop(w.key, w.volume, 1.2, { parent = part, speed = f.speed, rollOffMin = w.rollOffMin, rollOffMax = w.rollOffMax })
			end
		elseif not keep[i] and f.loop then
			f.loop.stop(1.2)
			f.loop = nil
		end
	end
end

function WorldAudio.start()
	if started then
		return
	end
	started = true
	local shared = ReplicatedStorage:WaitForChild("Shared")
	local World = require(shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

	-- beds follow Ambient's island tracker (the same one the music uses), "Home" on the hub
	task.spawn(function()
		local ambient = script.Parent.Parent:WaitForChild("Ambient")
		local AmbientZone = require(ambient:WaitForChild("AmbientZone")) :: any
		setBed(AmbientZone.get().island)
		AmbientZone.onChanged(function(place: any)
			setBed(if type(place) == "table" then place.island else nil)
		end)
	end)

	local tag = World.Tags and World.Tags.KitPiece or "KitPiece"
	local kitAttr = World.KitAttributes and World.KitAttributes.KitId or "KitId"
	for _, inst in CollectionService:GetTagged(tag) do
		consider(inst, kitAttr)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
		task.defer(consider, inst, kitAttr)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(forget)
	task.spawn(function()
		while true do
			task.wait(cfg.waterfall.refresh)
			pcall(refreshFalls)
		end
	end)
end

return WorldAudio
