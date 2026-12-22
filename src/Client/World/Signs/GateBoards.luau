--!strict
-- premium12: the board on every stage gate (docs/signs12.md): price on the front, a tick on the back, a real padlock
-- hung in front. What a gate says is decided by UI/GateSigns (the rules and the wordless early game live there, as
-- before); this module only shows it: set(stageId, view). Models are placed by tools/studio/world/SignsBuild (tag
-- Sign12, Kind "Gate", StageId). Two GUI objects a gate: the coin and the price.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PropSpec = require(Shared:WaitForChild("Boards"):WaitForChild("PropSpec"))
local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any
local ShowLoop = require(script.Parent.Parent.ShowLoop)
local Motion = require(script.Parent.SignMotion)
local Rig = require(script.Parent.Rig)

local GateBoards = {}

-- state: "short" (not enough coins), "locked" (something else is missing), "ready" (it can be opened now), "open"
-- coin: draw the coin before the text
export type View = { state: string, text: string, coin: boolean? }

local HERO = Font.new("rbxasset://fonts/families/LuckiestGuy.json", Enum.FontWeight.Regular)
-- on the pale panel, from the brand book (onLight tones: 5:1 and better on paper)
local COLOURS = { short = Color3.fromRGB(194, 31, 58), locked = Color3.fromRGB(27, 29, 66), ready = Color3.fromRGB(23, 112, 27) }
local PPS = 22 -- the price is about 60 px: larger text with many faces about makes Roblox drop letters
local FAR = 240

type Board = {
	model: Instance, stageId: string, rig: Rig.Rig, seed: number, view: View?, openedAt: number?, awake: boolean, refusedAt: number,
	face: Part?, coin: ImageLabel?, price: TextLabel?, gui: SurfaceGui?, pose: Rig.Pose,
}
local boards: { [string]: Board } = {} -- by StageId
local views: { [string]: View } = {} -- kept while a gate is streamed out

local function clock(): number
	return Workspace:GetServerTimeNow() % 86400
end

local function buildFace(b: Board)
	if b.face and b.face.Parent then
		return
	end
	local spec = PropSpec.gate.face
	local joint: CFrame? = nil
	for _, c in b.model:GetChildren() do
		local j = c:GetAttribute("Joint")
		if c:GetAttribute("Part") == "Board" and typeof(j) == "CFrame" then
			joint = j
		end
	end
	if not joint then
		return
	end
	local p = Instance.new("Part")
	p.Name = "GateFace"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(spec.size[1], spec.size[2], 0.05)
	-- the reader's frame looks at the reader along +Z; a SurfaceGui's front looks along -Z
	local rel = CFrame.new(spec.at[1], spec.at[2], spec.at[3]) * CFrame.Angles(0, math.pi, 0)
	p.CFrame = joint * rel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "GatePrice"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PPS
	gui.LightInfluence = 0
	gui.MaxDistance = FAR
	gui.Adornee = p
	local h = spec.size[2] * PPS
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = gui
	local coin = Instance.new("ImageLabel")
	coin.Name = "Coin"
	coin.BackgroundTransparency = 1
	coin.Image = Icons7.get("coin")
	coin.ScaleType = Enum.ScaleType.Fit
	coin.Size = UDim2.fromOffset(h * 0.62, h * 0.62)
	coin.LayoutOrder = 1
	coin.Parent = gui
	local price = Instance.new("TextLabel")
	price.Name = "Price"
	price.BackgroundTransparency = 1
	price.FontFace = HERO
	price.TextSize = math.floor(h * 0.58)
	price.AutomaticSize = Enum.AutomaticSize.X
	price.Size = UDim2.fromOffset(0, h)
	price.LayoutOrder = 2
	price.Parent = gui
	gui.Parent = p
	p.Parent = b.model
	b.face, b.gui, b.coin, b.price = p, gui, coin, price
	b.rig:attach("Board", p, rel)
end

-- The open board is smaller. Changed while it is edge-on, so nobody sees it happen.
local function shrink(b: Board, small: boolean)
	b.rig:resize("Board", if small then PropSpec.gate.openScale else 1)
end

local function put(b: Board, name: string, x: number, y: number, z: number, rx: number, ry: number, rz: number, show: number)
	local p = b.pose[name]
	if not p then
		p = { 0, 0, 0, 0, 0, 0, 1 }
		b.pose[name] = p
	end
	p[1], p[2], p[3], p[4], p[5], p[6], p[7] = x, y, z, rx, ry, rz, show
end

-- The pose at `t`. still: how it stands with no motion at all (asleep, or Reduce motion).
local function pose(b: Board, t: number, still: boolean)
	local view = b.view
	local state = if view then view.state else "short"
	if state == "open" then
		local a = if b.openedAt then t - b.openedAt else math.huge
		if still or a < 0 or a > Motion.OPEN then
			b.openedAt = nil
			shrink(b, true)
			put(b, "Board", 0, 0, 0, math.pi + (if still then 0 else Motion.calm(t, b.seed)), 0, 0, 1)
			put(b, "Lock", 0, 0, 0, 0, 0, 0, 0)
			put(b, "Shackle", 0, 0, 0, 0, 0, 0, 0)
		else
			local m = Motion.burst(a)
			shrink(b, m.flip > math.pi / 2)
			put(b, "Board", 0, 0, 0, m.flip, 0, 0, 1)
			local l, s = m.body, m.shackle
			put(b, "Lock", l[1], l[2], l[3], l[4], l[5], l[6], l[7])
			put(b, "Shackle", s[1], s[2], s[3], s[4], s[5], s[6], s[7])
		end
	else
		shrink(b, false)
		local x, y, z, rx, ry, rz, up = 0, 0, 0, 0, 0, 0, 0
		if not still then
			x, y, z, rx, ry, rz, up = Motion.lock(state, t, b.seed)
		end
		-- refused: the lock and the board shake their heads
		local no = if still then 0 else Motion.ring(t - b.refusedAt, 26, 5)
		x += 0.6 * no
		rz += 0.2 * no
		put(b, "Board", 0.35 * no, 0, 0, 0, 0, 0, 1)
		put(b, "Lock", x, y, z, rx, ry, rz, 1)
		put(b, "Shackle", x, y + up, z, rx, ry, rz, 1)
	end
end

local function write(b: Board)
	local view = b.view
	if not view then
		return
	end
	buildFace(b)
	local open = view.state == "open"
	if b.gui then
		b.gui.Enabled = not open
	end
	if b.price and not open then
		b.price.Text = view.text
		if b.coin then
			b.coin.Visible = view.coin ~= false
		end
		b.price.TextColor3 = COLOURS[view.state] or COLOURS.locked
	end
end

-- The picture of a padlock on the barrier (World/Gates) says what the real one now says.
local function quietBarrier(stageId: string)
	local folder = Workspace:FindFirstChild("WorldClientBarriers")
	local barrier = folder and folder:FindFirstChild("Barrier_" .. stageId)
	for _, g in if barrier then barrier:GetChildren() else {} do
		if g.Name == "LockSign" and g:IsA("SurfaceGui") then
			g.Enabled = false
		end
	end
end

-- GateSigns: what the gate says now. Returns true when a board stands on this gate, so the old floating card is not drawn.
function GateBoards.set(stageId: string, view: View): boolean
	local before = views[stageId]
	views[stageId] = view
	local b = boards[stageId]
	if not b then
		return false
	end
	quietBarrier(stageId)
	local changed = b.view == nil or b.view.state ~= view.state
	if changed or (b.view and b.view.text ~= view.text) then
		if view.state == "open" and before and before.state ~= "open" then
			b.openedAt = clock() -- it opened while we watched: play it
		elseif view.state ~= "open" then
			b.openedAt = nil -- a rebirth shut it again
		end
		b.view = view
		write(b)
		if changed and not b.awake then
			b.openedAt = nil
			b.rig:collect()
			pose(b, 0, true)
			b.rig:apply(b.pose, true)
		end
	end
	return true
end

-- GateSigns: the server said not yet.
function GateBoards.refuse(stageId: string)
	local b = boards[stageId]
	if b then
		b.refusedAt = clock()
	end
end

-- Signs: a gate's board streamed in. Returns what to call when it goes.
function GateBoards.add(model: Model): (() -> ())?
	local stageId = model:GetAttribute("StageId")
	if type(stageId) ~= "string" then
		return nil
	end
	local n = 0
	for i = 1, #stageId do
		n += string.byte(stageId, i)
	end
	local b: Board = { model = model, stageId = stageId, rig = Rig.new(model), seed = n % 17, view = nil, openedAt = nil, awake = false, refusedAt = -100,
		face = nil, coin = nil, price = nil, gui = nil, pose = {} }
	boards[stageId] = b
	local at = model:GetPivot() * Vector3.new(0, 20, 5)
	local function stand()
		b.rig:collect()
		pose(b, 0, true)
		b.rig:apply(b.pose, true)
	end
	-- pieces can land after the model, also while the board is awake: each joins as the gate's state says
	local late = model.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("MeshPart") then
			task.defer(function()
				if boards[stageId] ~= b then
					return
				end
				write(b)
				if b.awake then
					b.rig:collect()
				else
					stand()
				end
			end)
		end
	end)
	local remove = ShowLoop.add({
		at = function()
			return at
		end,
		radius = 120,
		cost = 1,
		wake = function()
			b.awake = true
			b.rig:collect()
		end,
		step = function(t: number, _dt: number)
			pose(b, t, false)
			b.rig:apply(b.pose)
		end,
		rest = function()
			b.awake = false
			b.openedAt = nil
			stand()
		end,
	})
	local known = views[stageId]
	if known then
		b.view = known
		write(b)
	end
	stand()
	return function()
		late:Disconnect()
		if boards[stageId] == b then
			boards[stageId] = nil
		end
		remove()
	end
end

function GateBoards.start()
	-- a barrier is made again when a gate shuts (rebirth) or streams back: its flat picture stays off there too
	task.spawn(function()
		local folder = Workspace:WaitForChild("WorldClientBarriers", 120)
		if folder then
			folder.ChildAdded:Connect(function(c)
				local id = string.match(c.Name, "^Barrier_(.+)$")
				if id and boards[id] then
					task.defer(quietBarrier, id)
				end
			end)
		end
	end)
end

return GateBoards
