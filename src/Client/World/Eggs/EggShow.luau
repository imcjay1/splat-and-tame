--!strict
-- The living pods (premium12): every egg altar on the islands and the four slots of the hub's pod shop. Each egg plays
-- its own story (EggLogic), turns to whoever comes near and knocks harder, and is keener still when they can pay for it.
-- Runs in the shared ShowLoop: it chooses what is awake by distance and device, and rests everything under Reduce motion.
--
-- Found by tag EggPod12 (put there by tools/studio/world/EggsBuild):
--   an altar's art      attribute PodId; its parent is the EggAltar model (StageId)
--   a hub slot's podium attribute Slot; the egg on it is a copy of the template of whatever that slot sells this player
-- Anything else can show a pod too (the Robux store's podium):
--   local pod = EggShow.place("MasterpiecePod", cframe, parent)   -- cframe: base centre, front -Z
--   pod.setKeen(true)   pod.remove()
-- With no templates or art in the place, nothing happens and nothing breaks.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spec = require(script.Parent.EggSpec) :: any
local Logic = require(script.Parent.EggLogic) :: any
local EggRig = require(script.Parent.EggRig)
local ShowLoop = require(script.Parent.Parent.ShowLoop)
local FxKit = require(script.Parent.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any

local EggShow = {}

EggShow.TAG = "EggPod12"
local RADIUS = 110 -- studs (ShowLoop scales it by device)
local SPARK = { tex = "vfx_paint_droplet", size = { 0.5, 0 }, life = { 0.35, 0.7 }, speed = { 5, 9 }, spread = 60, accel = { 0, -22, 0 }, light = 0.2 }
local STAR = { tex = "sparkle_4pt", size = { 0.7, 0 }, life = { 0.4, 0.8 }, speed = { 3, 6 }, spread = 180, light = 0.8 }

type Live = { bound: EggRig.Bound, base: CFrame, host: Instance?, near: number, keen: number, yaw: number, last: number, bright: number, pays: () -> boolean, remove: () -> () }

local player = Players.LocalPlayer

------------------------------------------------------------------------ who can pay (modules of the UI role, read only)
local ui: { state: any, find: any, stage: any, config: any, hatch: any }? = nil
local function uiModules(): any
	if ui then
		return ui
	end
	local folder = script.Parent.Parent.Parent:FindFirstChild("UI")
	if not folder then
		return nil
	end
	local ok, got = pcall(function()
		local Deps = (require :: any)(folder.Deps)
		return {
			state = (require :: any)(folder.ClientState), hatch = (require :: any)(folder.Hatch), stage = Deps, config = Deps.Config,
			find = (require :: any)(ReplicatedStorage.Shared.Logic.FindLogic),
		}
	end)
	if ok then
		ui = got
	end
	return ui
end

local function coins(m: any): number
	local ok, v = pcall(m.state.coinsNow)
	return if ok and type(v) == "number" then v else 0
end

local function altarPays(stageId: any): boolean
	local m = uiModules()
	local st = m and m.state.get()
	local stage = m and type(stageId) == "string" and m.stage.stages.byId[stageId]
	if not st or not stage or not m.stage.StageModel.isUnlocked(st, stageId) then
		return false
	end
	local C = m.config
	local price = m.find.altarPrice(stage, C.StageEggById, C.EggById, C.Eggs.StageShop.priceGateFraction)
	return price ~= nil and coins(m) >= price
end

local function slots(): { any }
	local m = uiModules()
	if not m or type(m.hatch.slots) ~= "function" then
		return {}
	end
	local ok, list = pcall(m.hatch.slots)
	return if ok and type(list) == "table" then list else {}
end

------------------------------------------------------------------------ one egg on show
local function hiddenHost(host: Instance?): boolean
	return host ~= nil and host:GetAttribute("FgHidden") == true
end

local function add(id: string, model: Instance, base: CFrame, host: Instance?, pays: () -> boolean): Live?
	local bound = EggRig.bind(id, model, base)
	if not bound then
		return nil
	end
	local live: Live = { bound = bound, base = base, host = host, near = 0, keen = 0, yaw = 0, last = -1, bright = -1, pays = pays, remove = function() end }
	local paysNow, askAt = false, 0
	local mood = { near = 0, keen = 0, yaw = 0 }
	local pod = bound.pod

	local function glow(v: number)
		if math.abs(v - live.bright) > 0.04 then
			live.bright = v
			EggRig.paint(bound, v)
		end
	end
	local function rest()
		live.near, live.keen, live.yaw, live.last = 0, 0, 0, -1
		Logic.still(id, pod, bound.rig)
		EggRig.apply(bound, base, function(part: BasePart, cf: CFrame)
			part.CFrame = cf
		end, 0)
		glow(0.4)
	end
	local function step(t: number, dt: number)
		if not EggRig.alive(bound) then
			return
		end
		local char = player.Character
		local rp = char and char:FindFirstChild("HumanoidRootPart")
		local goalNear, goalYaw, d = 0, 0, math.huge
		if rp and rp:IsA("BasePart") then
			local rel = base:PointToObjectSpace(rp.Position)
			d = Vector3.new(rel.X, 0, rel.Z).Magnitude
			goalNear = Logic.nearness(d)
			if goalNear > 0.05 and d > 1 then
				goalYaw = Logic.facing(rel.X, rel.Z)
			end
		end
		if goalNear > 0 and t > askAt or t < askAt - 5 then
			askAt = t + 0.5
			local ok, yes = pcall(pays)
			paysNow = ok and yes == true
		end
		live.near = Logic.ease(live.near, goalNear, dt, 4)
		live.keen = Logic.ease(live.keen, if paysNow and goalNear > 0 then 1 else 0, dt, 3)
		-- it hesitates, then turns: the turn only gets going once it has noticed
		live.yaw = Logic.easeAngle(live.yaw, goalYaw, dt, 1 + 4 * live.near)
		mood.near, mood.keen = live.near, live.keen
		Logic.pose(id, pod, bound.rig, t, mood)
		EggRig.apply(bound, base * CFrame.Angles(0, live.yaw, 0), ShowLoop.move, if d < 45 then 0.012 else 0.04)
		glow(0.35 + 0.3 * live.near + 0.35 * live.keen)
		if live.last >= 0 and live.near > 0.3 and Logic.crossed(pod, live.last, t) then
			local at = base.Position + Vector3.new(0, pod.beat.y, 0)
			local paint = EggRig.c3(pod.paint)
			FxKit.burst(at, SPARK, 7, { colour = paint, priority = "ambient", radius = pod.radius * 0.5 })
			if live.keen > 0.5 then
				FxKit.burst(at, STAR, 4, { colour = EggRig.c3(pod.glow), priority = "ambient", radius = pod.radius })
			end
		end
		live.last = t
	end

	rest()
	local count = #bound.bones
	local off = ShowLoop.add({
		at = function(): Vector3?
			-- nothing to do for an egg that has streamed out, or on a stand this player has not unlocked
			return if EggRig.alive(bound) and not hiddenHost(host) then base.Position else nil
		end,
		radius = RADIUS,
		cost = if count > 9 then 3 elseif count > 5 then 2 else 1,
		step = step,
		rest = rest,
	})
	live.remove = off
	return live
end

------------------------------------------------------------------------ altars
local function eggBase(model: Model): CFrame
	-- the art's pivot is the podium's base centre; the egg sits at the podium's seat
	return model:GetPivot() * CFrame.new(0, tonumber(model:GetAttribute("Seat")) or 0, 0)
end

local altars: { [Instance]: Live } = {}
local function addAltar(model: Model, id: string)
	local host = model.Parent
	local function stageId(): any
		local cur: Instance? = model
		while cur do
			local v = cur:GetAttribute("StageId")
			if v ~= nil then
				return v
			end
			cur = cur.Parent
		end
		return nil
	end
	local live = add(id, model, eggBase(model), host, function()
		return altarPays(stageId())
	end)
	if live then
		altars[model] = live
	end
end

------------------------------------------------------------------------ the hub's shelf
type Slot = { model: Model, n: number, egg: string?, live: Live?, art: Model? }
local shelf: { [Instance]: Slot } = {}
local DEFAULT = { "MeadowPod", "CandyPod", "CrystalPod", "PrismPod" }

local function setSlot(s: Slot, id: string)
	if s.egg == id then
		return
	end
	if s.live then
		s.live.remove()
		s.live = nil
	end
	if s.art then
		s.art:Destroy()
		s.art = nil
	end
	s.egg = id
	local art = EggRig.clone(id)
	if not art then
		return
	end
	local base = eggBase(s.model)
	art:PivotTo(base)
	art.Name = "SlotEgg"
	-- the podium's own parts are painted through the same bound egg
	art.Parent = s.model
	s.art = art
	s.live = add(id, s.model, base, s.model.Parent, function()
		local sl = slots()[s.n]
		local m = uiModules()
		return sl ~= nil and m ~= nil and (sl.stock or 0) > 0 and coins(m) >= (sl.price or math.huge)
	end)
end

local function refreshShelf()
	local list = slots()
	for _, s in shelf do
		local sl = list[s.n]
		local id = if sl and Spec.PODS[sl.eggId] then sl.eggId else DEFAULT[s.n] or "MeadowPod"
		setSlot(s, id)
	end
end

------------------------------------------------------------------------ finding them
local function hook(inst: Instance)
	if not inst:IsA("Model") or altars[inst] or shelf[inst] then
		return
	end
	local id = inst:GetAttribute("PodId")
	local n = inst:GetAttribute("Slot")
	if type(id) == "string" then
		addAltar(inst, id)
	elseif type(n) == "number" then
		local s: Slot = { model = inst, n = n, egg = nil, live = nil, art = nil }
		shelf[inst] = s
		setSlot(s, DEFAULT[n] or "MeadowPod") -- something to look at now; the slow look below puts the real pods in
	end
end
local function unhook(inst: Instance)
	local live = altars[inst]
	altars[inst] = nil
	if live then
		live.remove()
	end
	local s = shelf[inst]
	shelf[inst] = nil
	if s and s.live then
		s.live.remove()
	end
end

-- Shows a pod anywhere, from its template. nil when the template is not in the place.
function EggShow.place(id: string, base: CFrame, parent: Instance): { model: Model, remove: () -> (), setKeen: (boolean) -> () }?
	local art = EggRig.clone(id)
	if not art then
		return nil
	end
	art:PivotTo(base)
	art.Parent = parent
	local keen = false
	local live = add(id, art, base, nil, function()
		return keen
	end)
	return {
		model = art,
		setKeen = function(on: boolean)
			keen = on
		end,
		remove = function()
			if live then
				live.remove()
			end
			art:Destroy()
		end,
	}
end

function EggShow.start()
	for _, inst in CollectionService:GetTagged(EggShow.TAG) do
		task.spawn(hook, inst)
	end
	CollectionService:GetInstanceAddedSignal(EggShow.TAG):Connect(function(inst)
		task.defer(hook, inst) -- its parts and pivot are right once it is parented
	end)
	CollectionService:GetInstanceRemovedSignal(EggShow.TAG):Connect(unhook)
	-- what each hub slot sells changes with the restock and with progress: a slow look is plenty
	task.spawn(function()
		while true do
			task.wait(2)
			if next(shelf) ~= nil then
				pcall(refreshShelf)
			end
		end
	end)
end

return EggShow
