--!strict
-- Compact player list (pass 7): replaces Roblox's PlayerList, which covered the top-right HUD column. Opens and
-- closes on Tab (the key players already know); reads each player's leaderstats (Stage, Rebirths). On touch there is
-- no Tab key: players are still listed under People in the Roblox menu. Roblox runtime; rows are LeaderboardModel.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Copy = require(script.Parent.Copy)
local Model = require(script.Parent.LeaderboardModel)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui: any = require(script.Parent.UiKit)

local Leaderboard = {}

local root: Instance? = nil
local holder: GuiObject? = nil
local open = false
local rect = { x = 0, y = 0, w = Model.WIDTH, h = 100 }
local placeFor: ((number) -> { x: number, y: number, w: number, h: number })? = nil
local onPlaced: (({ x: number, y: number, w: number, h: number }?) -> ())? = nil

local function stat(p: Player, name: string): number
	local ls = p:FindFirstChild("leaderstats")
	local v = if ls then ls:FindFirstChild(name) else nil
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function entries(): { Model.Entry }
	local out: { Model.Entry } = {}
	for _, p in Players:GetPlayers() do
		table.insert(out, { userId = p.UserId, name = p.DisplayName, stage = stat(p, "Stage"), rebirths = stat(p, "Rebirths") })
	end
	return out
end

local function render()
	local parent = root
	if not parent then
		return
	end
	if holder then
		Motion.cancelAll(holder)
		holder:Destroy()
		holder = nil
	end
	if not open then
		if onPlaced then
			onPlaced(nil)
		end
		return
	end
	local rows = Model.rows(entries(), Players.LocalPlayer.UserId)
	if placeFor then
		rect = placeFor(#rows)
	end
	local h, face = Ui.surface({
		Name = "Leaderboard", Position = UDim2.fromOffset(rect.x, rect.y), Size = UDim2.fromOffset(rect.w, rect.h),
		radius = Theme.radius.normal, elevation = 1, fill = "surface", stroke = Theme.stroke.normal, canvas = true, ZIndex = 4,
	}, parent)
	holder = h
	h.Active = false
	local pad = Model.PAD
	local numW = 58
	local function cell(text: string, x: number, y: number, w: number, hgt: number, colour: number, align: Enum.TextXAlignment, token: string)
		local l = Ui.text({ text = text, type = token, colour = colour, align = align, Size = UDim2.fromOffset(w, hgt), Position = UDim2.fromOffset(x, y), fit = true, ZIndex = 5 }, face)
		l.Active = false
	end
	local nameW = rect.w - pad * 2 - numW * 2
	cell(Copy.leaderboard.players, pad, pad, nameW, Model.HEADER_H, Theme.colours.muted, Enum.TextXAlignment.Left, "micro")
	cell(Copy.leaderboard.stage, pad + nameW, pad, numW, Model.HEADER_H, Theme.colours.muted, Enum.TextXAlignment.Center, "micro")
	cell(Copy.leaderboard.rebirths, pad + nameW + numW, pad, numW, Model.HEADER_H, Theme.colours.muted, Enum.TextXAlignment.Center, "micro")
	for i, r in rows do
		local y = pad + Model.HEADER_H + (i - 1) * Model.ROW_H
		local colour = if r.me then Theme.colours.coin else Theme.colours.text
		cell(Model.shortName(r.name), pad, y, nameW, Model.ROW_H, colour, Enum.TextXAlignment.Left, "label")
		cell(tostring(r.stage), pad + nameW, y, numW, Model.ROW_H, colour, Enum.TextXAlignment.Center, "label")
		cell(tostring(r.rebirths), pad + nameW + numW, y, numW, Model.ROW_H, colour, Enum.TextXAlignment.Center, "label")
	end
	for _, d in h:GetDescendants() do
		if d:IsA("GuiObject") then
			d.Active = false -- it never takes a tap or blocks a shot
		end
	end
	if onPlaced then
		onPlaced(rect)
	end
end

function Leaderboard.isOpen(): boolean
	return open
end

function Leaderboard.toggle()
	open = not open
	render()
	local h = holder
	if open and h then
		Motion.slideIn(h:FindFirstChild("Face") :: GuiObject, "right", { distance = 20 })
	end
end

-- `place(rowCount)` returns the list's rect in design px (UI.client passes LeaderboardModel.place with the live
-- layout); called again on every resize. `placed(rect?)` tells the caller where it is while open (nil when closed).
function Leaderboard.applyLayout(place: (number) -> { x: number, y: number, w: number, h: number }, placed: (({ x: number, y: number, w: number, h: number }?) -> ())?)
	placeFor = place
	onPlaced = placed
	if open then
		render()
	end
end

function Leaderboard.init(parent: Instance)
	root = parent
	-- CoreGui may not be ready on the first frames: retry for a few seconds
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)
	ContextActionService:BindAction("SplatLeaderboard", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			Leaderboard.toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Tab)
	task.spawn(function()
		while true do
			task.wait(2)
			if open then
				render()
			end
		end
	end)
end

return Leaderboard
