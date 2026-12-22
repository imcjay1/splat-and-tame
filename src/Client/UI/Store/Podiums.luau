--!strict
-- The hub's store podiums: a shop animal standing on a turning stage. Any Model or Part tagged World.Tags.StorePodium
-- with attribute StoreItem (a Config.Products id, e.g. "Rollodillo") becomes one. A prompt opens the item's page; the
-- podium never sells by itself. Hidden, art and all, until this player's pen has been full once and the item can be
-- bought or is owned, so a new player's hub has no shop in it.
-- The turning stage is Client/World/Machines (Machines.mountOf); without it the animal stands on top of the model's box.
-- It idles, and does its Trick now and then while somebody is near (Performer, Fx/TrickLogic). The Masterpiece Pod is
-- the real pod (Client/World/Eggs/EggShow), on top of the stage and playing its own story. The podium's colliders are inside its Model (tools/studio/world/MachinesBuild), so a hidden one has no walls.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local UI = script.Parent.Parent
local ClientState = require(UI.ClientState)
local Deps = require(UI.Deps)
local FeatureGateClient = require(UI.FeatureGateClient)
local PromptUi = require(UI.PromptUi) :: any
local ShowLoop = require(UI.Parent:WaitForChild("World"):WaitForChild("ShowLoop"))
local TrickLogic = require(UI.Parent:WaitForChild("Fx"):WaitForChild("TrickLogic"))
local AnimalView = require(script.Parent.AnimalView)
local Performer = require(script.Parent.Performer)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreState = require(script.Parent.StoreState)

local Podiums = {}

-- attribute Hero = true on the big podium
local STAGE = { hero = 7, small = 4, least = 0.65 } -- half the stage's width in studs; the smallest an animal may stand
local RADIUS = { hero = 150, small = 90 }
local MEET_SECONDS = 5

type Podium = { inst: Instance, home: Instance?, itemId: string, animal: Model?, stop: (() -> ())?, pod: any, turn: number, prompt: ProximityPrompt?, on: boolean? }
local podiums: { [Instance]: Podium } = {}
local openShop: (any) -> () = function() end

local function worldModule(folderName: string, name: string): any
	local world = UI.Parent and UI.Parent:FindFirstChild("World")
	local folder = world and world:FindFirstChild(folderName)
	local mod = folder and folder:FindFirstChild(name)
	if mod ~= nil and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok and type(m) == "table" then
			return m
		end
	end
	return nil
end
local function machines(): any
	return worldModule("Machines", "Machines")
end

local function bodyPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	local still = inst:FindFirstChild("Collision") -- never one of the parts that turn
	if still ~= nil and still:IsA("BasePart") then
		return still
	end
	if inst:IsA("Model") and inst.PrimaryPart ~= nil then
		return inst.PrimaryPart
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

-- Where the podium's stage is, once Machines has met the podium (it hears of a returning one a moment after we do).
-- nil: no machine here. Yields for up to MEET_SECONDS.
local function stage(p: Podium): (any, CFrame?)
	local m = machines()
	if m == nil or type(m.mountOf) ~= "function" or p.inst:GetAttribute("Machine") == nil then
		return nil, nil
	end
	local deadline = os.clock() + MEET_SECONDS
	while true do
		local ok, at = pcall(m.mountOf, p.inst)
		if ok and at ~= nil then
			return m, at
		elseif not ok or os.clock() > deadline then
			return nil, nil
		end
		task.wait(0.1)
	end
end

-- Top centre of the podium when no machine runs it.
local function top(inst: Instance): CFrame
	local cf: CFrame, box: Vector3
	if inst:IsA("Model") then
		cf, box = inst:GetBoundingBox()
	else
		local part = inst :: BasePart
		cf, box = part.CFrame, part.Size
	end
	return cf * CFrame.new(0, box.Y / 2, 0)
end

-- The animal on its stage: its own Idle, and its Trick every 12 to 20 seconds while this player is near. Full size (the
-- templates are finished sizes, so nothing is ever scaled up); smaller only where the Trick would leave the stage.
local function perform(p: Podium, source: Model, m: any)
	local a = Performer.new(source, true)
	if a == nil then
		return
	end
	local hero = p.inst:GetAttribute("Hero") == true
	a.size = TrickLogic.fit(a.reach, if hero then STAGE.hero else STAGE.small, STAGE.least)
	local base = top(p.inst)
	local function where(): CFrame
		local at = if m ~= nil then m.mountOf(p.inst) else nil -- it turns with the stage
		base = at or base
		return base
	end
	a.model.Name = "StoreAnimal"
	a.still(where())
	a.model.Parent = workspace
	p.animal = a.model
	p.stop = ShowLoop.add({
		at = function(): Vector3?
			return if a.model.Parent ~= nil then base.Position else nil
		end,
		radius = if hero then RADIUS.hero else RADIUS.small, -- as its podium (World/Machines/MachineSpec): they wake together
		cost = 2,
		step = function(_t: number, dt: number)
			local who = Players.LocalPlayer.Character
			local at = where()
			local near = who ~= nil and (who:GetPivot().Position - at.Position).Magnitude <= TrickLogic.NEAR
			a.step(at, os.clock(), dt, near)
		end,
		rest = function()
			-- a moment later: the stage goes back to its own first pose in the same pass
			task.defer(function()
				if p.animal == a.model then
					a.still(where())
				end
			end)
		end,
	})
end

local function stand(p: Podium)
	p.turn += 1
	local turn = p.turn
	local isPod = p.itemId == "MasterpiecePod"
	local id = if isPod then nil else StoreModel.animalOf(Deps.Config, p.itemId)
	local source = if id ~= nil then AnimalView.template(id) else nil
	if not isPod and source == nil then
		return -- no model: the podium alone
	end
	task.spawn(function()
		local m, mount = stage(p)
		if p.turn ~= turn or p.inst.Parent == nil then
			return -- hidden, streamed out or restarted while we waited
		end
		if isPod then
			local show = worldModule("Eggs", "EggShow")
			if show ~= nil and type(show.place) == "function" then
				-- on the stage's top but facing the way the podium faces: the pod turns to whoever comes near by itself
				local facing = p.inst:GetAttribute("Base")
				local at = if mount ~= nil and typeof(facing) == "CFrame" then CFrame.new(mount.Position) * facing.Rotation else top(p.inst)
				local ok, pod = pcall(show.place, "MasterpiecePod", at, workspace)
				p.pod = if ok then pod else nil -- nil: no template in the place, the podium stays bare
			end
			return
		end
		perform(p, source :: Model, m)
	end)
end

local function clear(p: Podium)
	p.turn += 1
	if p.pod ~= nil then
		pcall(p.pod.remove)
		p.pod = nil
	end
	local animal, stop = p.animal, p.stop
	p.animal, p.stop = nil, nil
	if stop ~= nil then
		stop()
	end
	if animal ~= nil then
		animal:Destroy()
	end
end

local function prompt(p: Podium)
	local part = bodyPart(p.inst)
	if part == nil or p.prompt ~= nil then
		return
	end
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "StorePrompt"
	pp.ActionText = StoreCopy.fill(StoreCopy.ui.see, { item = StoreState.words(p.itemId).name })
	pp.ObjectText = StoreCopy.ui.podium
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp:SetAttribute("PromptIcon", "shop")
	pp.Triggered:Connect(function()
		openShop({ tab = 1, item = p.itemId, source = "podium" })
	end)
	pp.Parent = part
	PromptUi.style(pp, "StorePodium")
	p.prompt = pp
end

local function refresh(p: Podium)
	local st = StoreState.store()
	local state = StoreState.stateOf(p.itemId)
	-- a season that is over takes its podium away from everybody, owners too
	local on = st ~= nil and st.penFull == true and state ~= "hidden" and not StoreState.seasonOver(p.itemId)
		and FeatureGateClient.panelAllowed("shop") -- its prompt opens the shop
	if p.on == on then
		return
	end
	p.on = on
	if on then
		p.inst.Parent = p.home
		stand(p)
		prompt(p)
	else
		clear(p)
		p.inst.Parent = nil -- local only: the server and other players keep theirs
	end
end

local function refreshAll()
	for _, p in podiums do
		local ok, err = pcall(refresh, p)
		if not ok then
			warn("Store podium: " .. tostring(err))
		end
	end
end

-- open(args): opens the shop panel.
function Podiums.init(open: (any) -> ())
	openShop = open
	local function add(inst: Instance)
		local id = inst:GetAttribute("StoreItem")
		if podiums[inst] == nil and type(id) == "string" and Deps.Config.ProductById[id] ~= nil then
			podiums[inst] = { inst = inst, home = inst.Parent, itemId = id, turn = 0 }
			refresh(podiums[inst])
		end
	end
	CollectionService:GetInstanceAddedSignal(Deps.World.Tags.StorePodium):Connect(add)
	-- streamed out (not hidden by us: refresh sets `on` to false first): its animal goes too, and a fresh one is made
	-- when the podium comes back
	CollectionService:GetInstanceRemovedSignal(Deps.World.Tags.StorePodium):Connect(function(inst)
		local p = podiums[inst]
		if p ~= nil and p.on == true and inst.Parent == nil then -- (a parent again already: hidden and shown at once)
			podiums[inst] = nil
			clear(p)
			if p.prompt ~= nil then
				p.prompt:Destroy()
			end
		end
	end)
	for _, inst in CollectionService:GetTagged(Deps.World.Tags.StorePodium) do
		task.spawn(add, inst)
	end
	ClientState.onChanged("store", refreshAll)
	FeatureGateClient.onChanged(refreshAll)
	-- a season can end while nothing in the save changes
	task.spawn(function()
		while true do
			task.wait(60)
			refreshAll()
		end
	end)
end

return Podiums
