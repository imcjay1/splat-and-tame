--!strict
-- Finds what an onboarding step points at (Roblox runtime).
--   World keys (Config.Onboarding guide): "FirstCreature", "Creatures", "Bridge", "Stand:<UpgradeId>",
--   "Gate:<StageId>", "Pen". The orchestrator's hub parts win: any Part tagged OnboardingTarget with attribute
--   GuideKey = the key (and, for per-plot parts, PlotIndex = the plot). Without one, the existing world tags stand in
--   (Waypoint, StageGate, UpgradeStand, the plot's Pen part), so the flow works before the hub parts land.
--   HUD keys: "quests", "skills", "pets", "fire". A screen rect, read live each time (buttons move with layout).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World")) :: any
local UI = script.Parent.Parent:WaitForChild("UI")

local GuideMath = require(script.Parent.GuideMath)
local HubRoute = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("HubRoute"))

local Targets = {}

local player = Players.LocalPlayer

local function rootPos(): Vector3?
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function posOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function nearestOf(list: { Instance }): Instance?
	local from = rootPos()
	if #list <= 1 or not from then
		return list[1]
	end
	local best, bestD = nil, math.huge
	for _, inst in list do
		local p = posOf(inst)
		if p then
			local d = (p - from).Magnitude
			if d < bestD then
				best, bestD = inst, d
			end
		end
	end
	return best
end

local function myPlot(): number?
	local v = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	return if type(v) == "number" then v else nil
end

-- Tagged parts with an attribute value; per-plot ones (attribute PlotIndex) only for this player's plot.
local function tagged(tag: string, attr: string, value: any): { Instance }
	local plot = myPlot()
	local mine, any = {}, {}
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:GetAttribute(attr) == value and inst:IsDescendantOf(Workspace) then
			local p = inst:GetAttribute("PlotIndex")
			if p == nil then
				table.insert(any, inst)
			elseif p == plot then
				table.insert(mine, inst)
			end
		end
	end
	return if #mine > 0 then mine else any
end

local function liveCreatures(): { Model }
	local out: { Model } = {}
	local CA = World.CreatureAttributes
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		if inst:IsA("Model") and inst:IsDescendantOf(Workspace) then
			local reserved = inst:GetAttribute(CA.ReservedFor)
			if reserved == nil or reserved == 0 or reserved == player.UserId then
				table.insert(out, inst)
			end
		end
	end
	return out
end

-- The reserved first-tame creature, else the nearest creature anyone may tag.
local function firstCreature(): Instance?
	local CA = World.CreatureAttributes
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		if inst:IsA("Model") and inst:GetAttribute(CA.ReservedFor) == player.UserId and inst:IsDescendantOf(Workspace) then
			return inst
		end
	end
	return nearestOf(liveCreatures() :: any)
end

-- The nearest `max` creatures within `radius` studs, nearest first.
function Targets.creatures(max: number, radius: number?): { Instance }
	local from = rootPos()
	local list = liveCreatures()
	if not from then
		return {}
	end
	local cands: { GuideMath.V3 } = {}
	for i, m in list do
		local p = m:GetPivot().Position
		cands[i] = { x = p.X, y = p.Y, z = p.Z }
	end
	local out: { Instance } = {}
	for _, i in GuideMath.nearest({ x = from.X, y = from.Y, z = from.Z }, cands, max, radius or 160) do
		table.insert(out, list[i])
	end
	return out
end

local function standModel(upgradeId: string): Instance?
	local list = tagged(World.Tags.UpgradeStand, "UpgradeId", upgradeId)
	local plot = myPlot()
	if plot then
		local plots = Workspace:FindFirstChild(World.Folders.Plots)
		local mine = plots and plots:FindFirstChild("Plot" .. plot)
		if mine then
			for _, inst in list do
				if inst:IsDescendantOf(mine) then
					return inst
				end
			end
		end
	end
	if #list > 0 then
		return nearestOf(list)
	end
	local ok, Stands = pcall(require, UI:WaitForChild("Stands") :: ModuleScript)
	if ok and type(Stands) == "table" and type((Stands :: any).getModel) == "function" then
		return (Stands :: any).getModel(upgradeId)
	end
	return nil
end

function Targets.pen(): Instance?
	local hub = tagged(World.Tags.OnboardingTarget, "GuideKey", "Pen")
	if #hub > 0 then
		return nearestOf(hub)
	end
	local plot = myPlot()
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local mine = plot and plots and plots:FindFirstChild("Plot" .. plot)
	return mine and mine:FindFirstChild(World.PlotParts.Pen, true) or nil
end

function Targets.wayToCreatures(): Instance?
	return if HubRoute.playerOnHub() then HubRoute.portal("Meadow") else nil
end

function Targets.world(key: string): Instance?
	if key == "FirstCreature" then
		return firstCreature()
	elseif key == "Creatures" then
		-- none beside a player who went back home: they live on the islands, so the portal is the way to them
		return Targets.creatures(1)[1] or Targets.wayToCreatures()
	elseif key == "Pen" then
		return Targets.pen()
	end
	local hub = tagged(World.Tags.OnboardingTarget, "GuideKey", key)
	if #hub > 0 then
		return HubRoute.via(nearestOf(hub), string.match(key, "^Gate:(%a+)_"))
	end
	if key == "PodShop" then
		-- pass 10: the Pod Shop sign's anchor (UI/PodShopMarker), found over the hub's pod stands
		local ok, Marker = pcall(require, UI:WaitForChild("PodShopMarker") :: ModuleScript)
		return if ok and type(Marker) == "table" then (Marker :: any).target() else nil
	elseif key == "PaintNest" then
		local mine: { Instance } = {}
		for _, inst in CollectionService:GetTagged(World.Tags.PaintNest) do
			local plot = inst:GetAttribute("PlotIndex")
			if inst:IsDescendantOf(Workspace) and (plot == nil or plot == myPlot()) then
				table.insert(mine, inst)
			end
		end
		return nearestOf(mine)
	end
	if key == "Bridge" then
		return HubRoute.via(nearestOf(tagged(World.Tags.Waypoint, "StageId", "Meadow_01")))
	end
	local stand = string.match(key, "^Stand:(%w+)$")
	if stand then
		return standModel(stand)
	end
	local gate = string.match(key, "^Gate:([%w_]+)$")
	if gate then
		return HubRoute.via(nearestOf(tagged(World.Tags.StageGate, "StageId", gate)))
	end
	return nil
end

------------------------------------------------------------------------ HUD
-- side: where the pointer arrow must stand (nil: HudPointer picks the side toward mid-screen)
export type Rect = { x: number, y: number, w: number, h: number, side: string?, bare: boolean? } -- bare: arrow only, no frame

-- Names the HUD pieces go by today, for the PlayerGui search (HudSlots buttons are found first).
local guiNames = {
	quests = { "QuestChip", "QuestsButton", "Quests" },
	skills = { "SkillsButton", "Skills" },
	pets = { "PetsButton", "Pets" },
	fire = { "FireButton" },
	reticle = { "Crosshair" },
	more = { "More" }, -- the compact phone's "more" fan button (ui/nav10)
} :: { [string]: { string } }

local function shownGui(g: Instance): boolean
	if not g:IsA("GuiObject") then
		return false
	end
	local gui: Instance? = g
	while gui and gui:IsA("GuiObject") do
		if not (gui :: GuiObject).Visible then
			return false
		end
		gui = gui.Parent
	end
	if gui and gui:IsA("ScreenGui") and not gui.Enabled then
		return false
	end
	local sz = (g :: GuiObject).AbsoluteSize
	return sz.X > 4 and sz.Y > 4
end

local function rectOf(g: GuiObject): Rect
	local p, s = g.AbsolutePosition, g.AbsoluteSize
	return { x = p.X, y = p.Y, w = s.X, h = s.Y }
end

local cached: { [string]: GuiObject } = {}
local scannedAt: { [string]: number } = {}
local hudSlots: any = false
local function hudSlotButton(id: string): GuiObject?
	if hudSlots == false then
		local mod = UI:FindFirstChild("HudSlots")
		hudSlots = nil
		if mod and mod:IsA("ModuleScript") then
			local ok, res = pcall(require, mod)
			if ok and type(res) == "table" then
				hudSlots = res
			end
		end
	end
	local api = hudSlots
	if type(api) == "table" and type(api.get) == "function" then
		local ok, slot = pcall(api.get, id)
		if ok and type(slot) == "table" and typeof(slot.button) == "Instance" then
			return slot.button
		elseif ok and typeof(slot) == "Instance" then
			return slot :: any
		end
	end
	return nil
end

-- A HUD target's screen rect (AbsolutePosition space, the same as a ScreenGui with IgnoreGuiInset = false), or nil.
local function hudDirect(id: string): Rect?
	local b = hudSlotButton(id)
	if b and shownGui(b) then
		return rectOf(b)
	end
	local okHud, Hud = pcall(require, UI:WaitForChild("Hud") :: ModuleScript)
	if okHud and type(Hud) == "table" and type((Hud :: any).sideRects) == "function" then
		local okR, rects = pcall((Hud :: any).sideRects)
		if okR then
			for _, r in rects do
				if r.id == id then
					return { x = r.x, y = r.y, w = r.w, h = r.h }
				end
			end
		end
	end
	local hit = cached[id]
	if hit and hit.Parent and shownGui(hit) then
		return rectOf(hit)
	end
	-- a full PlayerGui search is not free: at most once every 2 s per id
	local now = os.clock()
	if now - (scannedAt[id] or -math.huge) < 2 then
		return nil
	end
	scannedAt[id] = now
	cached[id] = nil
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then
		return nil
	end
	local names: { [string]: number } = {}
	for i, name in guiNames[id] or {} do
		names[name] = i
	end
	local best: GuiObject? = nil
	local bestRank = math.huge
	for _, g in pg:GetDescendants() do
		local rank = if g:GetAttribute("HudSlot") == id then 0 else names[g.Name]
		if rank and rank < bestRank and shownGui(g) then
			best, bestRank = g :: GuiObject, rank
		end
	end
	if best then
		cached[id] = best
		return rectOf(best)
	end
	return nil
end

-- ui/nav10: on a compact phone the utility tiles (Map among them) live in the "more" fan, so a tile that is not on
-- screen is pointed at through the More button (the player opens the fan, then the tile itself is found).
function Targets.hud(id: string): Rect?
	local r = hudDirect(id)
	if r == nil and id ~= "more" and id ~= "fire" and id ~= "reticle" and id ~= "goal" then
		return hudDirect("more")
	end
	return r
end

-- A button inside the open panel tagged for onboarding (attribute OnboardingKey, e.g. "PetUpgrade", "EquipBest").
function Targets.inPanel(key: string): Rect?
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then
		return nil
	end
	for _, g in pg:GetDescendants() do
		if g:GetAttribute("OnboardingKey") == key and shownGui(g) then
			return rectOf(g :: GuiObject)
		end
	end
	return nil
end

return Targets
