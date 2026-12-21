--!strict
-- The upgrade stand WORLD boards ("Paint Power / Level 12 / 1.2K coins"), drawn on each client (16 Dec).
-- Live servers showed "Level 1, 60 coins" for good while the owner bought dozens of levels: the server-painted copy
-- was the problem (see World.BoardService). The level now comes from replicated data on this client, one source of
-- truth with the panel and the toast: my own plot reads ClientState (Stands' shown level), another plot reads its
-- owner's Upg_<id> attribute, and a stage-outpost stand (on no plot) reads mine too (BoardText.standLevel). Event driven: a stand streaming in (tag added), my upgrades or
-- coins changing, any player's Upg_/PlotIndex attribute changing. Drawing is Shared/Boards/BoardPainter. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BoardText = require(Shared:WaitForChild("Logic"):WaitForChild("BoardText"))
local BoardPainter = require(Shared:WaitForChild("Boards"):WaitForChild("BoardPainter"))

local StandSigns = {}

local World = Deps.World
local Config = Deps.Config
local lp = Players.LocalPlayer
local signs: { [Model]: string } = {} -- stand -> key of what it shows
local localLevel: ((string) -> number)? = nil

local function ownerOf(index: number?): Player?
	return BoardText.ownerOfPlot(Players:GetPlayers(), index, World.PlayerAttributes.PlotIndex)
end

-- A plate the SERVER drew (old saved place, or a replicated copy landing late) must never sit under ours: the client
-- would paint onto it, then the server's removal takes our gui with it and the sign stays blank or at Level 1.
-- Ours carries ClientDrawn; anything else named StandSign is dropped locally.
local function dropServerPlates(m: Instance): boolean
	local dropped = false
	for _, d in m:GetDescendants() do
		if d.Name == "StandSign" and d:GetAttribute("ClientDrawn") ~= true then
			d:Destroy()
			dropped = true
		end
	end
	return dropped
end

local function paint(m: Model)
	local id = m:GetAttribute("UpgradeId")
	local u = if type(id) == "string" then Config.UpgradeById[id] else nil
	if not u or not m.Parent then
		return
	end
	local plot = BoardPainter.plotIndexOf(m)
	local mine = lp:GetAttribute(World.PlayerAttributes.PlotIndex)
	local owner = ownerOf(plot)
	local state = ClientState.get()
	local myLevel: any = if localLevel then localLevel(id :: string) elseif state and state.upgrades then state.upgrades[id] else nil
	local level = BoardText.standLevel(plot, if type(mine) == "number" then mine else nil, myLevel, owner ~= nil,
		if owner then owner:GetAttribute(World.PlayerAttributes.UpgradeLevelPrefix .. (id :: string)) else nil)
	local feature = BoardText.STAND_FEATURE[id :: string]
	-- a stage-outpost stand (no plot) is bought from by whoever stands at it: my own unlocks, like my own level
	local who: Player? = if plot == nil then lp else owner
	local attr = if who and feature then who:GetAttribute(World.UnlockAttributePrefix .. feature) else nil
	local nextCost = if level < u.maxLevel then Deps.costs.upgradeCost(u, level + 1) else nil
	dropServerPlates(m)
	-- coins only for stands I buy from (mine or an outpost's): the price goes green when I can pay it
	local coins: number? = if who == lp then ClientState.coinsNow() else nil
	local view = BoardText.standSign(u.displayName, level, u.maxLevel, nextCost, attr, BoardPainter.ctx, coins)
	local key = table.concat({ view.name, view.level, view.price or "-", tostring(view.lockLine), view.state, view.pipsOn }, "|")
	if key ~= signs[m] or not m:FindFirstChild("StandSign") then
		signs[m] = key
		local plate = BoardPainter.paintStand(m, id :: string, view)
		plate:SetAttribute("ClientDrawn", true)
	end
end

function StandSigns.repaint()
	for m in signs do
		local ok, err = pcall(paint, m)
		if not ok then
			warn("StandSigns: " .. tostring(err))
		end
	end
end

local function onStand(inst: Instance)
	if not inst:IsA("Model") or signs[inst] then
		return
	end
	signs[inst] = ""
	inst.Destroying:Once(function()
		signs[inst] = nil
	end)
	-- streamed in after the buy, or the UpgradeId lands late: draw now and when it does
	inst:GetAttributeChangedSignal("UpgradeId"):Connect(function()
		pcall(paint, inst)
	end)
	inst.DescendantAdded:Connect(function(d: Instance)
		if d.Name == "StandSign" then
			task.defer(function()
				if d.Parent and d:GetAttribute("ClientDrawn") ~= true then
					pcall(paint, inst)
				end
			end)
		end
	end)
	pcall(paint, inst)
end

local function watchPlayer(p: Player)
	p.AttributeChanged:Connect(function(name: string)
		if name == World.PlayerAttributes.PlotIndex or string.sub(name, 1, #World.PlayerAttributes.UpgradeLevelPrefix) == World.PlayerAttributes.UpgradeLevelPrefix
			or string.sub(name, 1, #World.UnlockAttributePrefix) == World.UnlockAttributePrefix then
			StandSigns.repaint()
		end
	end)
end

-- `levelFor`: the level my own stands show (Stands' prediction-aware level), so the board, panel and toast agree.
function StandSigns.init(levelFor: ((string) -> number)?)
	localLevel = levelFor
	local tag = World.Tags.UpgradeStand
	CollectionService:GetInstanceAddedSignal(tag):Connect(onStand)
	for _, m in CollectionService:GetTagged(tag) do
		onStand(m)
	end
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function()
		task.defer(StandSigns.repaint)
	end)
	ClientState.onChanged("upgrades", StandSigns.repaint)
	-- buy / save colour follows my coins; coins tick often, so at most one repaint a quarter second
	local pending = false
	ClientState.onChanged("coins", function()
		if pending then
			return
		end
		pending = true
		task.delay(0.25, function()
			pending = false
			StandSigns.repaint()
		end)
	end)
	task.spawn(function()
		ClientState.waitForReady()
		StandSigns.repaint()
	end)
end

return StandSigns
