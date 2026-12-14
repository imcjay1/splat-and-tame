--!strict
-- The HUD boost chip (pass 9, docs/retention9.md R2, R4, R6): running boosts as one short line, "2x coins 18:20  +1".
-- Roblox runtime; what it says and where it sits are BoostModel (Lune-tested).
--
-- Tablets and PCs: a chip in its own HUD block beside the coin plate (or under the stage strip). Compact phones: a
-- 44 pt tile folded into the free cell of the "more" fan, so the standing phone HUD gains nothing. Hidden while no
-- boost runs. A tap opens Settings (the invite, group and codes rows explain each boost).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoostCopy = require(script.Parent.BoostCopy)
local BoostModel = require(script.Parent.BoostModel)
local ClientState = require(script.Parent.ClientState)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local BoostChip = {}

local ICON: { [string]: string } = { comeback = "shop_doublecoins", friends = "heart", group = "crown" }
local player = Players.LocalPlayer

type View = { holder: GuiObject, label: TextLabel, kind: string }
local wide: View? = nil
local tile: View? = nil
local wideParent: Instance? = nil
local tileParent: Instance? = nil
local wideRect: BoostModel.Rect? = nil
local wideAlignRight = false
local tileRect: BoostModel.Rect? = nil
local onTap: () -> () = function() end
local lastText = ""

local function inputs(): BoostModel.Inputs
	local s = ClientState.get()
	local boosts = if s then s.boosts else nil
	return {
		now = workspace:GetServerTimeNow(),
		comebackUntil = if type(boosts) == "table" then boosts.comebackUntil else 0,
		friends = player:GetAttribute(World.PlayerAttributes.FriendsHere) :: number?,
		groupMember = player:GetAttribute(World.PlayerAttributes.GroupMember) == true,
	}
end

local function hit(face: GuiObject)
	local b = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 12 }, face)
	b.Activated:Connect(function()
		onTap()
	end)
	Motion.press(b, { face = face })
end

-- (Re)builds the wide chip when the leading boost changes (its icon changes with it).
local function ensureWide(kind: string, w: number, h: number): View?
	if not wideParent then
		return nil
	end
	local v = wide
	if v and v.kind == kind then
		return v
	end
	if v then
		v.holder:Destroy()
	end
	local holder, label = Ui.chip({ Name = "BoostChip", text = "", icon = ICON[kind] or "star", iconSize = 20, width = w, height = h,
		variant = "good", stroke = Theme7.outline.thin, pad = 8 }, wideParent)
	hit(holder)
	wide = { holder = holder, label = label, kind = kind }
	return wide
end

local function ensureTile(kind: string, size: number): View?
	if not tileParent then
		return nil
	end
	local v = tile
	if v and v.kind == kind then
		return v
	end
	if v then
		v.holder:Destroy()
	end
	local holder, face = Ui.surface({ Name = "BoostTile", Size = UDim2.fromOffset(size, size), fill = "good", radius = Theme7.radius.button,
		elevation = 1, stroke = Theme7.outline.thin, ZIndex = 4 }, tileParent)
	local ic = Ui.icon(ICON[kind] or "star", math.floor(size * 0.5), nil, face)
	ic.AnchorPoint = Vector2.new(0.5, 0)
	ic.Position = UDim2.new(0.5, 0, 0, math.floor(size * 0.06))
	ic.ZIndex = 5
	local label = Ui.text({ Name = "Label", text = "", font = "heavy", size = math.max(10, math.floor(size * 0.26)), fit = true,
		Size = UDim2.new(1, -4, 0, math.floor(size * 0.34)), Position = UDim2.new(0, 2, 1, -math.floor(size * 0.38)), ZIndex = 5 }, face)
	hit(face)
	tile = { holder = holder, label = label, kind = kind }
	return tile
end

-- The tile's two-to-five character value: the timer, "+30%" or "+5%".
local function tileText(e: BoostModel.Entry, i: BoostModel.Inputs): string
	if e.endsAt then
		return BoostModel.clock(e.endsAt - i.now)
	end
	local n = string.match(e.text, "%+(%d+)%%")
	return if n then "+" .. n .. "%" else ""
end

function BoostChip.refresh()
	local i = inputs()
	local list = BoostModel.entries(i, Config.Boosts, BoostCopy.chip)
	local first = list[1]
	-- wide chip
	local r = wideRect
	if first and r then
		local text = BoostModel.text(list, r.w, BoostCopy.chip.more) :: string
		local w = math.min(r.w, BoostModel.want(text))
		local v = ensureWide(first.kind, w, r.h)
		if v then
			v.holder.Visible = true
			v.holder.Size = UDim2.fromOffset(w, r.h)
			v.holder.Position = UDim2.fromOffset(if wideAlignRight then r.w - w else 0, 0)
			if v.label.Text ~= text then
				v.label.Text = text
				-- a punch when a boost starts or changes, never on the timer's tick
				local kinds = {}
				for _, e in list do
					table.insert(kinds, e.kind)
				end
				local key = table.concat(kinds, ",")
				if key ~= lastText then
					if lastText ~= "" then
						Motion.punch(v.holder, 0.08)
					end
					lastText = key
				end
			end
		end
	elseif wide then
		wide.holder.Visible = false
	end
	-- fan tile
	local tr = tileRect
	if first and tr then
		local v = ensureTile(first.kind, tr.w)
		if v then
			v.holder.Visible = true
			v.holder.Position = UDim2.fromOffset(tr.x, tr.y)
			v.holder.Size = UDim2.fromOffset(tr.w, tr.h)
			v.label.Text = tileText(first, i)
		end
	elseif tile then
		tile.holder.Visible = false
	end
	if not first then
		lastText = ""
	end
end

-- parent: the chip's own HUD block (inner frame). tap: what a tap does (Hud opens Settings).
function BoostChip.build(parent: Instance, tap: () -> ())
	wideParent = parent
	onTap = tap
	ClientState.onChanged("boosts", BoostChip.refresh)
	player:GetAttributeChangedSignal(World.PlayerAttributes.FriendsHere):Connect(BoostChip.refresh)
	player:GetAttributeChangedSignal(World.PlayerAttributes.GroupMember):Connect(BoostChip.refresh)
	task.spawn(function()
		while true do
			task.wait(1)
			if (wide and wide.holder.Visible) or (tile and tile.holder.Visible) then
				BoostChip.refresh()
			end
		end
	end)
	BoostChip.refresh()
end

-- rect: the wide chip's block rect (design px; nil hides it). alignRight: hug the rect's right end.
-- fanParent/fanCell: the compact phone fan's inner frame and the free cell in it (nil hides the tile).
function BoostChip.applyLayout(rect: BoostModel.Rect?, alignRight: boolean, fanParent: Instance?, fanCell: BoostModel.Rect?)
	wideRect, wideAlignRight = rect, alignRight
	if fanParent ~= tileParent and tile then
		tile.holder:Destroy()
		tile = nil
	end
	tileParent, tileRect = fanParent, fanCell
	BoostChip.refresh()
end

-- The widest the chip ever asks for (Hud places a rect this wide; the chip hugs one end of it).
BoostChip.MAX_W = BoostModel.MAX_W

return BoostChip
