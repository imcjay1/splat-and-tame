--!strict
-- Pass 9: waterfalls breathe. Every kit waterfall (a KitPiece model whose KitId names a fall, Config.Fx.waterfalls)
-- gets mist rolling up from its foot and spray at its lip; frozen falls glint instead and toffee falls steam
-- sweetly. Only the nearest few within range carry emitters (caps per quality tier), each a standing ambient load in
-- the shared budget, so the falls are the first thing a busy moment squeezes. Client-only and cosmetic.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxAmbientModel = require(script.Parent.FxAmbientModel)

local W = FxKit.cfg.waterfalls
local KIT_TAG = "KitPiece" -- tools/voxel/studio/KitLoader tags every spawned kit model with this and its KitId

local FxWaterfalls = {}

type Fall = {
	model: Model,
	style: string,
	id: number,
	look: any,
	-- cached once the model is in (kit pieces are anchored and never move)
	foot: CFrame?,
	lip: CFrame?,
	face: Vector3?,
	width: number,
	-- live while near
	parts: { Part },
	streams: { any },
}

local falls: { [Model]: Fall } = {}
local active: { [Model]: boolean } = {}
local seq = 0

local function measure(f: Fall): boolean
	if f.foot then
		return true
	end
	local ok, cf, size = pcall(function()
		local c, s = f.model:GetBoundingBox()
		return c, s
	end)
	if not ok or typeof(cf) ~= "CFrame" or typeof(size) ~= "Vector3" then
		return false
	end
	-- the kit's front faces the anchor's -Z (KitLoader), which is the box's LookVector: the sheet falls down it
	local look, up = cf.LookVector, cf.UpVector
	local bottom = cf.Position - up * (size.Y * 0.5)
	local flat = Vector3.new(look.X, 0, look.Z)
	local orient = CFrame.lookAt(Vector3.zero, if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1))
	f.foot = orient + (bottom + look * (size.Z * 0.5 + 1.2) + Vector3.new(0, 1.2, 0))
	f.lip = orient + (cf.Position + up * (size.Y * 0.5 - 0.5) + look * (size.Z * 0.5))
	f.face = Vector3.new(size.X, size.Y, size.Z)
	f.width = size.X
	return true
end

local function stop(f: Fall)
	for _, s in f.streams do
		s.stop()
	end
	for _, p in f.parts do
		task.delay(1.5, function()
			p:Destroy()
		end)
	end
	f.streams = {}
	f.parts = {}
	active[f.model] = nil
end

local function rateFor(spec: any): number
	if spec.lowOff and FxKit.low() then
		return 0
	end
	local tier = FxKit.form()
	return spec.rate * (W.deviceScale[tier] or W.deviceScale.phone)
end

local function start(f: Fall)
	if not measure(f) then
		return
	end
	local foot, lip, face = f.foot :: CFrame, f.lip :: CFrame, f.face :: Vector3
	local mistPart = FxKit.quietPart("FxFallMist")
	mistPart.Size = Vector3.new(math.max(2, f.width * 0.9), 1.5, 3)
	mistPart.CFrame = foot
	mistPart.Parent = FxKit.folder()
	local sprayPart = FxKit.quietPart("FxFallSpray")
	if f.style == "ice" then
		-- frozen falls: glints all over the frozen face, not at the lip
		sprayPart.Size = Vector3.new(math.max(2, face.X * 0.9), math.max(2, face.Y * 0.85), 1)
		sprayPart.CFrame = lip - Vector3.new(0, face.Y * 0.45, 0)
	else
		sprayPart.Size = Vector3.new(math.max(2, f.width * 0.8), 0.5, 1)
		sprayPart.CFrame = lip
	end
	sprayPart.Parent = FxKit.folder()
	local mist = FxKit.stream(mistPart, f.look.mist, rateFor(f.look.mist), "fall:" .. f.id .. ":mist", "ambient")
	mist.emitter.Shape = Enum.ParticleEmitterShape.Box
	mist.emitter.EmissionDirection = Enum.NormalId.Top
	local spray = FxKit.stream(sprayPart, f.look.spray, rateFor(f.look.spray), "fall:" .. f.id .. ":spray", "ambient")
	spray.emitter.Shape = Enum.ParticleEmitterShape.Box
	spray.emitter.EmissionDirection = if f.style == "ice" then Enum.NormalId.Top else Enum.NormalId.Front
	f.parts = { mistPart, sprayPart }
	f.streams = { mist, spray }
	active[f.model] = true
end

local function track(inst: Instance)
	if not inst:IsA("Model") or falls[inst] then
		return
	end
	local style = FxAmbientModel.fallStyle(inst:GetAttribute("KitId") or inst.Name, W.styles)
	if not style then
		return
	end
	seq += 1
	falls[inst] = { model = inst, style = style, id = seq, look = W.looks[style], foot = nil, lip = nil, face = nil,
		width = 4, parts = {}, streams = {} }
end

local function untrack(inst: Instance)
	local f = falls[inst :: any]
	if f then
		stop(f)
		falls[inst :: any] = nil
	end
end

local function rerank()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local cp = cam.CFrame.Position
	local cands = {}
	for model, f in falls do
		if not model.Parent then
			untrack(model)
		elseif measure(f) then
			table.insert(cands, { key = model, d = ((f.foot :: CFrame).Position - cp).Magnitude })
		end
	end
	local keep: { [Model]: boolean } = {}
	for _, m in FxAmbientModel.nearest(cands, W.range, W.caps[FxKit.form()] or W.caps.phone) do
		keep[m] = true
	end
	for model in active do
		if not keep[model] then
			stop(falls[model])
		end
	end
	for model in keep do
		local f = falls[model]
		if not active[model] then
			start(f)
		else
			-- settings can change under a running fall (Low effects, quality)
			f.streams[1].setRate(rateFor(f.look.mist))
			f.streams[2].setRate(rateFor(f.look.spray))
		end
	end
end

-- Falls carrying emitters right now (for DevChecks).
function FxWaterfalls.count(): number
	local n = 0
	for _ in active do
		n += 1
	end
	return n
end

function FxWaterfalls.start()
	for _, inst in CollectionService:GetTagged(KIT_TAG) do
		track(inst)
	end
	CollectionService:GetInstanceAddedSignal(KIT_TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(KIT_TAG):Connect(untrack)
	task.spawn(function()
		while true do
			local ok, err = pcall(rerank)
			if not ok then
				warn("Fx waterfalls: " .. tostring(err))
			end
			task.wait(W.refresh)
		end
	end)
end

return FxWaterfalls
