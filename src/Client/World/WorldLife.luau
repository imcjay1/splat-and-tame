--!strict
-- The small things that make the islands feel alive: trees and reeds sway, flags and wind socks swing, windmill sails
-- and cyclone rings turn, lollipops twist, lily pads and cloud wisps bob, crystals and lamps breathe, balloons drift
-- between the islands. Also the one per-frame loop of the world role: it steps the centrepieces too.
-- Client-only and cosmetic. Only the nearest pieces move, with a cap for each kind of device, and a piece goes back
-- to exactly where it stood when it leaves the list. Nothing here changes what a player can stand on: the kit's
-- meshes never collide (separate Collision parts do).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Logic = require(script.Parent.WorldLifeLogic)
local Centrepieces = require(script.Parent.Centrepieces)
local FxKit = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any
local Icons7 = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local WorldLife = {}

local KIT_TAG = "KitPiece"
type Item = { model: Model, kind: string, pos: Vector3, seed: number, pivot: CFrame, parts: { BasePart }, rel: { CFrame }, glow: { BasePart }, live: boolean, d: number }

local items: { [Model]: Item } = {}
local live: { Item } = {}

local function watch(inst: Instance)
	if not inst:IsA("Model") or items[inst] then
		return
	end
	local kind = Logic.kindOf(inst:GetAttribute("KitId"))
	if kind then
		local p = inst:GetPivot()
		items[inst] = {
			model = inst, kind = kind, pos = p.Position, seed = (p.X * 0.13 + p.Z * 0.29) % 6.283, pivot = p, parts = {}, rel = {}, glow = {}, live = false, d = 0,
		}
	end
end

local function wake(it: Item)
	it.live = true
	table.clear(it.parts)
	table.clear(it.rel)
	table.clear(it.glow)
	local inv = it.pivot:Inverse()
	for _, d in it.model:GetDescendants() do
		if d:IsA("BasePart") and d.Anchored and not d.CanCollide then
			if it.kind == "pulse" then
				if d.Material == Enum.Material.Neon and d.Transparency < 0.05 then
					table.insert(it.glow, d)
				end
			else
				table.insert(it.parts, d)
				table.insert(it.rel, inv * d.CFrame)
			end
		end
	end
end

local function rest(it: Item)
	it.live = false
	for i, p in it.parts do
		if p.Parent then
			p.CFrame = it.pivot * it.rel[i]
		end
	end
	for _, p in it.glow do
		p.Transparency = 0
	end
end

local near: { Item } = {}
local function choose(at: Vector3)
	local radius = FxKit.pick(Logic.RADIUS)
	local cap = FxKit.pick(Logic.CAP)
	if FxKit.reduced() then
		cap = 0
	end
	table.clear(near)
	for _, it in items do
		local d = (it.pos - at).Magnitude
		if d < radius then
			it.d = d
			table.insert(near, it)
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	local keep: { [Item]: boolean } = {}
	for i = 1, math.min(cap, #near) do
		keep[near[i]] = true
	end
	for i = #live, 1, -1 do
		if not keep[live[i]] then
			rest(live[i])
			table.remove(live, i)
		end
	end
	for it in keep do
		if not it.live then
			wake(it)
			table.insert(live, it)
		end
	end
end

local mParts: { BasePart }, mCfs: { CFrame } = {}, {}
local function animate(t: number)
	table.clear(mParts)
	table.clear(mCfs)
	for _, it in live do
		if it.kind == "pulse" then
			local a = 0.18 + 0.18 * math.sin(t * 1.7 + it.seed)
			for _, p in it.glow do
				p.Transparency = a
			end
		else
			local y, rx, ry, rz = Logic.pose(it.kind, t, it.seed)
			local cf = it.pivot * CFrame.new(0, y, 0) * CFrame.Angles(rx, ry, rz)
			for i, p in it.parts do
				table.insert(mParts, p)
				table.insert(mCfs, cf * it.rel[i])
			end
		end
	end
	if #mParts > 0 then
		Workspace:BulkMoveTo(mParts, mCfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- balloons that drift between the islands (Workspace.Skylife, built with the centrepieces)
local function drift(t: number)
	local sky = Workspace:FindFirstChild("Skylife")
	for _, b in if sky then sky:GetChildren() else {} do
		if b:IsA("BasePart") then
			local i = b:GetAttribute("Index") or 0
			local x, y, z, yaw = Logic.balloon(i, t)
			b.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
		end
	end
end

------------------------------------------------------------------------ the skyway gates: shut until the island is yours
local ClientState: any = nil
local gateLook: { [Instance]: boolean } = {}
local function gates()
	local roads = Workspace:FindFirstChild("Skyways")
	if not roads then
		return
	end
	if ClientState == nil then
		local ok, m = pcall(function()
			return require(script.Parent.Parent.UI.ClientState) :: any
		end)
		ClientState = if ok then m else false
	end
	local s = ClientState and ClientState.get()
	local stages = if s then s.stages else nil
	for _, road in roads:GetChildren() do
		local bar = road:FindFirstChild("Barrier", true)
		if bar and bar:IsA("BasePart") then
			local open = stages ~= nil and stages[bar:GetAttribute("StageId")] == true
			if gateLook[bar] ~= open then
				gateLook[bar] = open
				bar.CanCollide = not open
				bar.Transparency = if open then 1 else 0.35
				local gui = bar:FindFirstChild("Lock")
				if not gui then
					local g = Instance.new("BillboardGui")
					g.Name = "Lock"
					g.Size = UDim2.fromScale(7, 7)
					g.MaxDistance = 160
					g.LightInfluence = 0
					local il = Instance.new("ImageLabel")
					il.BackgroundTransparency = 1
					il.Size = UDim2.fromScale(1, 1)
					il.Image = Icons7.get("lock")
					il.Parent = g
					g.Parent = bar
					gui = g
				end
				(gui :: BillboardGui).Enabled = not open
			end
		end
	end
end

function WorldLife.start()
	for _, m in CollectionService:GetTagged(KIT_TAG) do
		watch(m)
	end
	CollectionService:GetInstanceAddedSignal(KIT_TAG):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(KIT_TAG):Connect(function(m)
		local it = items[m :: any]
		if it then
			items[m :: any] = nil
			local i = table.find(live, it)
			if i then
				table.remove(live, i)
			end
		end
	end)
	local warned = false
	local pickAt, propAt, slowAt = 0, 0, 0
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local ok, err = pcall(function()
			Centrepieces.step(now)
			local cam = Workspace.CurrentCamera
			if cam and now >= pickAt then
				pickAt = now + 0.5
				choose(cam.CFrame.Position)
			end
			if now >= propAt then
				propAt = now + (if FxKit.low() then 1 / 15 else 1 / 30)
				animate(now)
			end
			if now >= slowAt then
				slowAt = now + 1 / 15
				drift(Workspace:GetServerTimeNow() % 100000)
			end
		end)
		if not ok and not warned then
			warned = true
			warn("WorldLife: " .. tostring(err))
		end
	end)
	while true do
		local ok, err = pcall(gates)
		if not ok then
			warn("WorldLife gates: " .. tostring(err))
		end
		task.wait(1)
	end
end

return WorldLife
