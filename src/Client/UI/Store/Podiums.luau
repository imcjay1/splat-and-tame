--!strict
-- The hub's store podiums: a shop animal standing on a turning stage. Any Model or Part tagged World.Tags.StorePodium
-- with attribute StoreItem (a Config.Products id, e.g. "Rollodillo") becomes one. A prompt opens the item's page; the
-- podium never sells by itself. Hidden, art and all, until this player's pen has been full once and the item can be
-- bought or is owned, so a new player's hub has no shop in it.
-- The turning stage is the machines agent's (Client/World/Machines/Machines.show); without it the animal stands on top
-- of the model's box and holds still.

local CollectionService = game:GetService("CollectionService")

local UI = script.Parent.Parent
local ClientState = require(UI.ClientState)
local Deps = require(UI.Deps)
local PromptUi = require(UI.PromptUi) :: any
local AnimalView = require(script.Parent.AnimalView)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreState = require(script.Parent.StoreState)

local Podiums = {}

local HEIGHT = { hero = 8, small = 5 } -- studs tall the animal is scaled to; attribute Hero = true on the big one

type Podium = { inst: Instance, home: Instance?, itemId: string, animal: Model?, prompt: ProximityPrompt?, on: boolean? }
local podiums: { [Instance]: Podium } = {}
local openShop: (any) -> () = function() end

local function machines(): any
	local world = UI.Parent and UI.Parent:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Machines")
	local mod = folder and folder:FindFirstChild("Machines")
	if mod ~= nil and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok and type(m) == "table" then
			return m
		end
	end
	return nil
end

local function bodyPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") and inst.PrimaryPart ~= nil then
		return inst.PrimaryPart
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function stand(p: Podium)
	if p.animal ~= nil then
		return
	end
	local id = StoreModel.animalOf(Deps.Config, p.itemId)
	local source = if id ~= nil then AnimalView.template(id) else nil
	if source == nil then
		return -- a pod podium, or no model yet: the podium alone
	end
	local model = source:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery = true, false, false, false
		elseif d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	local _, size = model:GetBoundingBox()
	local want = if p.inst:GetAttribute("Hero") == true then HEIGHT.hero else HEIGHT.small
	model:ScaleTo(model:GetScale() * want / math.max(0.1, size.Y))
	model.Name = "StoreAnimal"
	model.Parent = workspace
	p.animal = model
	local m = machines()
	if m ~= nil and type(m.show) == "function" and p.inst:IsA("Model") and pcall(m.show, p.inst, model) and m.mountOf(p.inst) ~= nil then
		return -- it stands on the turning stage and turns with it
	end
	local cf: CFrame, box: Vector3
	if p.inst:IsA("Model") then
		cf, box = p.inst:GetBoundingBox()
	else
		local part = p.inst :: BasePart
		cf, box = part.CFrame, part.Size
	end
	local at, tall = model:GetBoundingBox()
	local lift = cf.Position + Vector3.new(0, box.Y / 2 + tall.Y / 2, 0)
	model:PivotTo(CFrame.new(lift) * cf.Rotation * CFrame.new(-at.Position) * model:GetPivot())
end

local function clear(p: Podium)
	local animal = p.animal
	p.animal = nil
	if animal ~= nil then
		local m = machines()
		if m ~= nil and type(m.show) == "function" and p.inst:IsA("Model") then
			pcall(m.show, p.inst, nil)
		end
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
	pp.Triggered:Connect(function()
		openShop({ tab = 1, item = p.itemId, source = "podium" })
	end)
	pp.Parent = part
	pcall(PromptUi.style, pp, "StorePodium")
	p.prompt = pp
end

local function refresh(p: Podium)
	local st = StoreState.store()
	local state = StoreState.stateOf(p.itemId)
	local on = st ~= nil and st.penFull == true and state ~= "hidden"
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
			podiums[inst] = { inst = inst, home = inst.Parent, itemId = id }
			refresh(podiums[inst])
		end
	end
	CollectionService:GetInstanceAddedSignal(Deps.World.Tags.StorePodium):Connect(add)
	-- streamed out (not hidden by us: refresh sets `on` to false first): its animal goes too, and a fresh one is made
	-- when the podium comes back
	CollectionService:GetInstanceRemovedSignal(Deps.World.Tags.StorePodium):Connect(function(inst)
		local p = podiums[inst]
		if p ~= nil and p.on == true then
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
	-- a season can end while nothing in the save changes
	task.spawn(function()
		while true do
			task.wait(60)
			refreshAll()
		end
	end)
end

return Podiums
