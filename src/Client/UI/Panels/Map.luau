--!strict
-- Travel map (polish pass 8 #13, mock ui8_mock_map): one tab per island; each island is a path of its 20 stages on a
-- paper board, with a detail card on the right that never scrolls. The path is a snake of right-angled legs in the
-- island colour where reached and the quiet path colour ahead (the skill tree's language). Five node looks: reached,
-- you (gold, bigger, "YOU" plate), next gate (white, gate icon), locked (grey, corner padlock) and the summit
-- (crown). Tapping a node only fills the card; the card's one button travels. Home is a quiet header action and
-- island progress is a chip at the end of the tab row.
--
-- Geometry and looks are MapModel7 (Lune-tested). The travel calls are the same as before: StageActions.travel for a
-- stage or "Home", StageActions.continue for the furthest stage reached. Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local HatchCopy = require(script.Parent.Parent.HatchCopy)
local PodShopMarker = require(script.Parent.Parent.PodShopMarker)
local FindThings = require(script.Parent.Parent.FindThings)
local FindLogic = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("FindLogic"))
local MapModel7 = require(script.Parent.Parent.MapModel7)
local StageActions = require(script.Parent.Parent.StageActions)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local T = Theme7
local M = Copy.ui8map :: any
local INK, INK_SOFT, WHITE = T.colours.ink, T.colours.inkSoft, T.colours.white
local Model = Deps.StageModel
local idx = Deps.stages
local rgb = Blocks7.rgb

-- the node last picked on each island, kept between renders (a state change re-renders the panel)
local picked: { [string]: string } = {}
local scrollOrig: { [Instance]: { thickness: number, enabled: boolean } } = setmetatable({}, { __mode = "k" }) :: any

local function islands(api: any): { any }
	local out = {}
	for _, isl in api.config.Islands do
		if isl.id ~= "Home" then
			table.insert(out, isl)
		end
	end
	table.sort(out, function(a, b)
		return a.order < b.order
	end)
	return out
end

local function currentStageId(): string?
	local v = game:GetService("Players").LocalPlayer:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
	return if type(v) == "string" and idx.byId[v] then v else nil
end

local function clearNamed(parent: Instance?, name: string)
	local old = if parent then parent:FindFirstChild(name) else nil
	if old then
		old:Destroy()
	end
end

return {
	title = Copy.stage.mapTitle,
	accent = "good",
	feature = "map",
	icon = "map",
	rail = true, -- phones: the island tabs go down the left edge so the board keeps its height
	coinPlate = false, -- the header carries Home; on phones the coin plate would sit on top of it
	watch = { "stages", "stageVisited" },
	tabs = function(api: any): { any }
		local labels = {}
		local state = api.state()
		for _, isl in islands(api) do
			-- a locked island's tab carries the padlock (not colour alone); its card names what opens it
			local open = Model.unlockedInIsland(state, idx, isl.id) > 0
			table.insert(labels, { label = isl.displayName, icon = if open then Blocks7.Icons7.key("island", isl.id, "island") else "lock" })
		end
		return labels
	end,
	render = function(content: Instance, api: any, _args: any)
		local form: string = api.form or "desktop"
		local state = api.state()
		local list = islands(api)
		local isl = list[api.tab or 1] or list[1]
		local islT = T.island[isl.id] or T.island.Meadow
		local currentId = currentStageId()
		local stages: { any } = idx.byIsland[isl.id] or {}
		local count = #stages
		local open = Model.unlockedInIsland(state, idx, isl.id)
		local nextStage = Model.nextLocked(state, idx)
		local islandArt = Blocks7.Icons7.key("island", isl.id, "island")
		local onIsland = if islT.label == "ink" then INK else WHITE

		local W: number = api.contentW
		local H: number = math.max(180, api.contentH - 14) -- the host's list padding: this screen never scrolls
		local scr = MapModel7.screen(W, H, form)
		local board = MapModel7.board(scr.board.w, scr.board.h, count, form)

		local holder: Frame = Ui.make("Frame", { Name = "TravelMap", BackgroundTransparency = 1, Size = UDim2.fromOffset(W, H), LayoutOrder = 1 }, content)
		local scroller: ScrollingFrame? = if content:IsA("ScrollingFrame") then content else nil
		-- pass 11 QA2: a re-render's Destroying (deferred) ran after the new render and turned scrolling back on (and a
		-- later Map close then left the host scroller locked for other panels); keep the host's own values once
		if scroller and not scrollOrig[scroller] then
			scrollOrig[scroller] = { thickness = scroller.ScrollBarThickness, enabled = scroller.ScrollingEnabled }
		end
		if scroller then
			scroller.ScrollBarThickness = 0
			scroller.ScrollingEnabled = false
			scroller.CanvasPosition = Vector2.zero
		end

		---------------------------------------------------------------- header: Home, a quiet paper action
		local slot: Instance? = api.headerRight
		local homeHolder: Instance? = nil
		local podHolder: Instance? = nil
		local findHolders: { Instance } = {}
		if slot and slot.Parent then
			clearNamed(slot, "MapHome")
			local shellH: number = if type(api.shell) == "table" and type(api.shell.header) == "number" then api.shell.header else T.pick(T.component.panel.header.height, form)
			local hh = math.min(shellH - 12, T.pick(T.component.button.height.medium, form))
			local homeW = if form == "phone" then 104 else 124
			homeHolder = Blocks7.button(slot, {
				variant = "quiet", text = Copy.buttons.home, icon = "island_hub", form = form, token = "label", Name = "MapHome",
				Size = UDim2.fromOffset(homeW, hh), Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 5, audio = api.audio,
				onClick = function()
					if StageActions.travel("Home") then
						api.close()
					end
				end,
			})
			-- pass 10: the Pod Shop has a Map entry too: it closes the map and shows the gold arrow and path there. A phone
			-- header is narrow, so there it is the pod picture alone; the world sign and the arrow carry the name.
			local podW = if form == "phone" then 48 else 132
			clearNamed(slot, "MapPodShop")
			podHolder = Blocks7.button(slot, {
				variant = "quiet", text = if form == "phone" then "" else HatchCopy.pod.shopMarker, icon = "egg", form = form, token = "label", Name = "MapPodShop",
				Size = UDim2.fromOffset(podW, hh), Position = UDim2.new(1, -(homeW + 12), 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 5, audio = api.audio,
				onClick = function()
					api.close()
					PodShopMarker.point(20)
				end,
			})
			-- pass 11: "take me to the nearest altar / stand" (the gold arrow and path), once the pins feature is open. Picture
			-- only: the egg for altars, the upgrade arrow for stands. A toast says so when none is unlocked yet.
			if FindThings.enabled(state) then
				local x = homeW + podW + 24
				for i, f in { { name = "MapFindAltar", kind = "altar", icon = "egg" }, { name = "MapFindStand", kind = "stand", icon = "upgrade" } } do
					clearNamed(slot, f.name)
					-- pass 11 QA2: Blocks7.button returns (holder, button); two values made table.insert throw
					-- ("number expected"), so once the pins opened (stage 5) every island tab rendered blank
					local findHolder = Blocks7.button(slot, {
						variant = "quiet", text = "", icon = f.icon, form = form, token = "label", Name = f.name,
						Size = UDim2.fromOffset(48, hh), Position = UDim2.new(1, -x - (i - 1) * 60, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), ZIndex = 5, audio = api.audio,
						onClick = function()
							if FindThings.pointNearest(f.kind, 20) then
								api.close()
							else
								api.toasts.show("FindNone")
							end
						end,
					})
					table.insert(findHolders, findHolder)
				end
			end
		end
		-- island progress: a chip at the free end of the tab row (PC and tablet; the phone rail has no row)
		local tabsRight: Instance? = api.tabsRight
		local progressChip: Instance? = nil
		if tabsRight and tabsRight.Parent then
			clearNamed(tabsRight, "MapStages")
			progressChip = Blocks7.chip(tabsRight, { text = Copy.render(M.stages, { n = open, total = count }), ramp = "paper", icon = if open > 0 then "gate" else "lock", form = form, Name = "MapStages" })
		end

		---------------------------------------------------------------- the board
		local br = scr.board
		local well = Blocks7.well(holder, { Name = "Board", Size = UDim2.fromOffset(br.w, br.h), Position = UDim2.fromOffset(br.x, br.y), ZIndex = 2 })
		well.ClipsDescendants = true
		local dots = Blocks7.Icons7.get("tiles", "dot_grid")
		if dots ~= "" then
			Ui.make("ImageLabel", {
				Name = "Dots", BackgroundTransparency = 1, Image = dots, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(T.recipes.treeBoard.grid / 2, T.recipes.treeBoard.grid / 2),
				Size = UDim2.fromScale(1, 1), ZIndex = 2, Active = false,
			}, well)
		end
		local wash: Frame = Ui.make("Frame", { Name = "Wash", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = rgb(islT.primary), BackgroundTransparency = 1 - T.recipes.treeBoard.wash, ZIndex = 2, Active = false }, well)
		Ui.make("UICorner", { CornerRadius = UDim.new(0, T.component.well.radius) }, wash)
		if open > 0 then
			-- the island, faint, in the lower right of the board
			local size = math.floor(br.h * 0.5)
			local mark = Blocks7.icon(islandArt, size, well)
			mark.AnchorPoint, mark.Position, mark.ZIndex = Vector2.new(1, 1), UDim2.new(1, -8, 1, -4), 2
			if mark:IsA("ImageLabel") then
				mark.ImageTransparency = 0.82
			end
		end

		-- the path first, so the nodes sit on it: ink underneath on its own layer, then the leg in its colour
		local unbought = T.lerpHex(T.colours.paperEdge, T.accent.grey.base, 0.3)
		local cw, co = board.connector.width, board.connector.outline
		local function rect(leg: MapModel7.Leg, grow: number): (UDim2, UDim2)
			local x0, x1 = math.min(leg.x1, leg.x2) - cw / 2 - grow, math.max(leg.x1, leg.x2) + cw / 2 + grow
			local y0, y1 = math.min(leg.y1, leg.y2) - cw / 2 - grow, math.max(leg.y1, leg.y2) + cw / 2 + grow
			return UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
		end
		for _, leg in board.legs do
			local pos, size = rect(leg, co)
			Ui.make("Frame", { Name = "PathInk", BorderSizePixel = 0, BackgroundColor3 = rgb(INK), Position = pos, Size = size, ZIndex = 3, Active = false }, well)
		end
		for _, leg in board.legs do
			local lit = Model.isUnlocked(state, stages[leg.to].id)
			local pos, size = rect(leg, 0)
			local f: Frame = Ui.make("Frame", { Name = "Path", BorderSizePixel = 0, BackgroundColor3 = rgb(if lit then islT.primary else unbought), Position = pos, Size = size, ZIndex = 4, Active = false }, well)
			if lit then
				local across = leg.y1 == leg.y2
				Ui.make("Frame", {
					Name = "Shine", BorderSizePixel = 0, BackgroundColor3 = rgb(islT.top), Position = UDim2.fromOffset(1, 1),
					Size = if across then UDim2.new(1, -2, 0, 2) else UDim2.new(0, 2, 1, -2), ZIndex = 4, Active = false,
				}, f)
			end
		end

		---------------------------------------------------------------- the detail card (shell)
		local dr = scr.detail
		local cardEdge = T.component.card.edge
		local _, cardFace = Blocks7.block(holder, {
			ramp = "paper", top = T.colours.card, bottom = T.colours.card, edgeColour = T.colours.cardEdge, radius = T.component.card.radius,
			outline = T.component.card.outline, edge = cardEdge, bevel = false,
			Size = UDim2.fromOffset(dr.w, dr.h), Position = UDim2.fromOffset(dr.x, dr.y), ZIndex = 3, Name = "Detail",
		})
		local body: Frame = Ui.make("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, cardFace)
		local C = MapModel7.card(dr.h - cardEdge, form)
		local selected: string? = nil
		local ring: Frame? = nil
		local nodeAt: { [string]: MapModel7.Node } = {}
		local nodeSize: { [string]: number } = {}

		local function renderCard()
			Motion.cancelAll(body)
			body:ClearAllChildren()
			local stage = if selected then idx.byId[selected] else nil
			if not stage then
				return
			end
			local action = Model.nodeAction(state, stage.id, currentId)
			local isNext = nextStage ~= nil and nextStage.id == stage.id
			local look = MapModel7.look(action, isNext, stage.index, count)
			local w = dr.w - 2 * C.pad
			local reached = look.look == "reached" or look.look == "you"

			-- island art tile with the stage badge
			local tile = Blocks7.artTile(body, "green", {
				Size = UDim2.fromOffset(w, C.art), Position = UDim2.fromOffset(C.pad, C.pad), ZIndex = 4, radius = T.radius.button,
				top = if reached or isNext then islT.top else T.accent.grey.top, bottom = if reached or isNext then islT.primary else T.accent.grey.bottom,
			})
			Blocks7.stroke(tile, T.outline.normal)
			local art = Blocks7.art(tile, islandArt, math.floor(C.art * 0.92), { Position = UDim2.new(0.56, 0, 1, -2), ZIndex = 5 })
			if art:IsA("ImageLabel") and not (reached or isNext) then
				art.ImageColor3 = rgb(T.accent.grey.base)
				art.ImageTransparency = 0.25
			end
			local badge = math.min(C.art - 12, T.pick({ 32, 40, 44 }, form))
			local bh, bf = Blocks7.block(body, {
				ramp = if look.look == "locked" then "grey" else "gold", radius = T.radius.chip + 2, outline = T.outline.normal, edge = T.edge.chip,
				Size = UDim2.fromOffset(badge, badge), Position = UDim2.fromOffset(C.pad + 6, C.pad + 6), ZIndex = 6, Name = "StageBadge",
			})
			local _ = bh
			Blocks7.text(bf, { text = Model.nodeNumber(stage), token = "heading", form = form, colour = if look.look == "locked" then WHITE else INK, onColour = look.look == "locked", fit = true, Size = UDim2.new(1, -6, 1, -2), Position = UDim2.fromOffset(3, 0), ZIndex = 7 })

			Blocks7.text(body, { Name = "Name", text = stage.displayName, token = "heading", form = form, align = Enum.TextXAlignment.Left, fit = true, Size = UDim2.fromOffset(w, C.nameH), Position = UDim2.fromOffset(C.pad, C.ys.name), ZIndex = 5 })
			Blocks7.text(body, {
				-- pass 11 QA1: icon-led map, numbers not sentences ("3/20", not "Stage 3 of 20 on Puffmeadow")
				Name = "Where", text = tostring(stage.index) .. "/" .. tostring(count), token = "label", form = form, colour = INK_SOFT,
				align = Enum.TextXAlignment.Left, fit = true, Size = UDim2.fromOffset(w, C.subH), Position = UDim2.fromOffset(C.pad, C.ys.sub), ZIndex = 5,
			})

			-- state chips: the gate, then visited or the pod altar
			if C.chips then
				local row: Frame = Ui.make("Frame", { Name = "Chips", BackgroundTransparency = 1, Position = UDim2.fromOffset(C.pad, C.ys.chips), Size = UDim2.fromOffset(w, C.chipH), ZIndex = 5 }, body)
				Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
				if look.look == "you" then
					Blocks7.chip(row, { text = "", ramp = "gold", icon = "star", form = form, LayoutOrder = 1 })
				elseif reached then
					Blocks7.chip(row, { text = "", ramp = "green", icon = "check", form = form, LayoutOrder = 1 })
				elseif isNext then
					Blocks7.chip(row, { text = "", ramp = "paper", icon = "gate", form = form, LayoutOrder = 1 })
				else
					Blocks7.chip(row, { text = "", ramp = "grey", icon = "lock", form = form, LayoutOrder = 1 })
				end
				if stage.eggId and w >= 220 then
					Blocks7.chip(row, { text = "", ramp = "paper", icon = "egg", form = form, LayoutOrder = 2 })
				end
			end

			-- the next gate and how close the coins are to it (one bar, never the widest thing on the panel)
			-- pass 11 QA1: the gate row is an icon and the next stage's number (gate -> 4; all open: a tick)
			local gateIcon = Blocks7.icon(if nextStage == nil then "check" elseif look.look == "locked" then "lock" else "gate", C.gateH, body)
			gateIcon.Name = "GateIcon"
			gateIcon.Position = UDim2.fromOffset(C.pad, C.ys.gate)
			gateIcon.ZIndex = 5
			local gateText = if nextStage then Model.nodeNumber(nextStage) else ""
			Blocks7.text(body, { Name = "Gate", text = gateText, token = "label", form = form, align = Enum.TextXAlignment.Left, fit = true, Size = UDim2.fromOffset(w - C.gateH - 6, C.gateH), Position = UDim2.fromOffset(C.pad + C.gateH + 6, C.ys.gate), ZIndex = 5 })
			if nextStage then
				local cost = Model.coinCost(nextStage)
				local coins = api.coins()
				local ratio = Model.coinRatio(coins, cost)
				local track = Blocks7.well(body, { Name = "GateBar", Size = UDim2.fromOffset(w, C.barH), Position = UDim2.fromOffset(C.pad, C.ys.bar), ZIndex = 5, radius = 999 })
				track.ClipsDescendants = true
				if ratio > 0 then
					-- a fill is never thinner than the bar is tall
					local fill: Frame = Ui.make("Frame", { Name = "Fill", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(ratio, 0, 1, 0), ZIndex = 5, Active = false }, track)
					Ui.make("UISizeConstraint", { MinSize = Vector2.new(C.barH, 0) }, fill)
					Ui.make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
					Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(T.accent.gold.top), rgb(T.accent.gold.bottom)) }, fill)
				end
				Blocks7.text(track, {
					Name = "Amount", text = Format.coins(math.min(coins, cost)) .. " / " .. Format.coins(cost), size = math.max(T.READABLE_FLOOR_PX, C.barH - 6), token = "label", form = form,
					fit = true, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0), ZIndex = 6,
				})
			end

			-- the one action
			local kind = MapModel7.action(action, isNext)
			local btnSize, btnPos = UDim2.fromOffset(w, C.btnH), UDim2.fromOffset(C.pad, C.btnY)
			if kind == "here" then
				-- you are standing on it: no button at all
				local note = Blocks7.well(body, { Name = "Here", Size = UDim2.fromOffset(w, C.btnH - 8), Position = UDim2.fromOffset(C.pad, C.btnY + 4), ZIndex = 5, radius = T.radius.button })
				local star = Blocks7.icon("star", C.btnH - 20, note)
				star.AnchorPoint = Vector2.new(0.5, 0.5)
				star.Position = UDim2.fromScale(0.5, 0.5)
				star.ZIndex = 6
			elseif kind == "travel" then
				local bHolder = Blocks7.button(body, {
					variant = "primary", text = "", icon = "arrow_right", form = form, Size = btnSize, Position = btnPos, ZIndex = 6, audio = api.audio, Name = "Travel",
					onClick = function()
						if StageActions.travel(stage.id) then
							api.close()
						end
					end,
				})
				Motion.shine(bHolder, { period = 3.5 })
			elseif kind == "continue" then
				-- unlocked but never walked to, or the gate to open next: go to the furthest stage reached and walk on
				Blocks7.button(body, {
					variant = "primary", text = "", icon = "arrow_right", form = form, Size = btnSize, Position = btnPos, ZIndex = 6, audio = api.audio, Name = "Continue",
					onClick = function()
						if StageActions.continue() then
							api.close()
						elseif action == "walk" then
							api.toasts.show("TravelWalk")
						end
					end,
				})
			else
				Blocks7.button(body, {
					variant = "locked", text = "", icon = "lock", form = form, Size = btnSize, Position = btnPos, ZIndex = 6, audio = api.audio, Name = "Locked",
					onRefused = function()
						api.toasts.show("TravelStageLocked")
					end,
				})
			end
		end

		local function placeRing(animate: boolean)
			local p = if selected then nodeAt[selected] else nil
			if not p or not selected then
				if ring then
					ring.Visible = false
				end
				return
			end
			local r = ring
			if not r then
				r = Ui.make("Frame", { Name = "Selected", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = rgb(WHITE), BorderSizePixel = 0, ZIndex = 5, Active = false }, well)
				Ui.make("UICorner", { CornerRadius = UDim.new(0, T.radius.button + 4) }, r)
				Ui.make("UIStroke", { Thickness = T.outline.thick, Color = rgb(T.accent.blue.base) }, r)
				Ui.make("UIScale", { Name = "Scale", Scale = 1 }, r)
				ring = r
			end
			local f = r :: Frame
			local size = nodeSize[selected] or p.size
			f.Visible = true
			f.Position = UDim2.fromOffset(p.x, p.y)
			f.Size = UDim2.fromOffset(size + 8, size + 8)
			local sc = f:FindFirstChild("Scale") :: UIScale
			if animate and not Motion.isReduced() then
				sc.Scale = 1.3
				Motion.spring(sc, "Scale", 1, "bouncy")
			else
				sc.Scale = 1
			end
		end

		local function select(id: string, animate: boolean)
			selected = id
			picked[isl.id] = id
			placeRing(animate)
			renderCard()
		end

		---------------------------------------------------------------- nodes
		local popIn: { GuiObject } = {}
		local pinsOn = FindThings.enabled(state)
		local pins = FindLogic.pins(stages, function(id: string): boolean
			return Model.isUnlocked(state, id)
		end)
		for i, stage in stages do
			local p = board.nodes[i]
			local action = Model.nodeAction(state, stage.id, currentId)
			local isNext = nextStage ~= nil and nextStage.id == stage.id
			local look = MapModel7.look(action, isNext, stage.index, count)
			local size = if look.big then board.big else p.size
			nodeAt[stage.id], nodeSize[stage.id] = p, size
			local top, bottom, edgeColour, label = T.accent.grey.top, T.accent.grey.bottom, T.accent.grey.edge, WHITE
			if look.look == "you" then
				top, bottom, edgeColour, label = T.accent.gold.top, T.accent.gold.bottom, T.accent.gold.edge, INK
			elseif look.look == "reached" then
				top, bottom, edgeColour, label = islT.top, islT.primary, islT.deep, onIsland
			elseif look.look == "next" then
				top, bottom, edgeColour, label = T.colours.card, T.colours.paper, T.colours.cardEdge, INK
			end
			local edge = if size >= 52 then T.edge.card else T.edge.card - 1
			local h, face = Blocks7.block(well, {
				top = top, bottom = bottom, edgeColour = edgeColour, radius = math.min(T.radius.button, math.floor(size * 0.3)),
				outline = if look.big then T.outline.thick else T.outline.normal, edge = edge, className = "TextButton",
				Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.x, p.y), ZIndex = 6, Name = "Node" .. i,
			})
			local btn = face :: TextButton
			Blocks7.pressable(btn, face)
			local faceH = size - edge
			if look.summit then
				local crown = Blocks7.icon("crown", math.floor(faceH * 0.7), face)
				crown.AnchorPoint, crown.Position, crown.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 7
				if look.look == "locked" and crown:IsA("ImageLabel") then
					crown.ImageColor3 = rgb(T.accent.grey.base)
				end
			elseif look.look == "next" then
				local gate = Blocks7.icon("gate", math.floor(faceH * 0.72), face)
				gate.AnchorPoint, gate.Position, gate.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 7
			else
				local num = Blocks7.text(face, {
					Name = "Num", text = Model.nodeNumber(stage), token = "heading", form = form, colour = label, onColour = label == WHITE and look.look ~= "locked", fit = true,
					Size = UDim2.new(1, -6, 1, -4), Position = UDim2.fromOffset(3, 1), ZIndex = 7,
				})
				if look.look == "locked" then
					num.TextTransparency = 0.45
				end
			end
			-- corner badge: the pod altar's egg, else the padlock on a locked stage (never both)
			local corner = math.max(16, math.floor(size * 0.4))
			if stage.eggId then
				local egg = Blocks7.icon("egg", corner, h)
				egg.AnchorPoint, egg.Position, egg.ZIndex = Vector2.new(0.5, 0.5), UDim2.new(1, -2, 0, 2), 8
				if look.look == "locked" and egg:IsA("ImageLabel") then
					egg.ImageColor3 = rgb(T.accent.grey.base)
				end
			elseif look.padlock or (look.summit and look.look == "locked") then
				local lock = Blocks7.icon("lock", corner, h)
				lock.AnchorPoint, lock.Position, lock.ZIndex = Vector2.new(0.5, 0.5), UDim2.new(1, -2, 0, 2), 8
			end
			-- pass 11: a stand pin (bottom right) on every unlocked outpost; the altar pin is the egg badge above
			if pinsOn and look.look ~= "locked" and FindLogic.pinsFor(pins, stage.id).stand then
				local pin = Blocks7.icon("upgrade", corner, h)
				pin.AnchorPoint, pin.Position, pin.ZIndex = Vector2.new(0.5, 0.5), UDim2.new(1, -2, 1, -2), 8
			end
			if look.look == "you" then
				-- the "YOU" plate above the node: ink, white text, no stroke
				local plate: Frame = Ui.make("Frame", {
					Name = "You", BorderSizePixel = 0, BackgroundColor3 = rgb(T.colours.plate), AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 0, -3), Size = UDim2.fromOffset(math.max(38, math.floor(size * 0.8)), board.top + 2), ZIndex = 9, Active = false,
				}, h)
				Ui.make("UICorner", { CornerRadius = UDim.new(0, T.radius.chip) }, plate)
				Blocks7.text(plate, { text = M.you, token = "micro", form = form, colour = WHITE, ZIndex = 9 })
				Motion.breathe(h, { peak = 1.04, period = 1.6 })
			end
			btn.Activated:Connect(function()
				api.audio.play("uiClick", 0.5)
				select(stage.id, true)
			end)
			if #popIn < 8 then
				table.insert(popIn, h)
			end
		end

		---------------------------------------------------------------- first paint
		local start: string? = picked[isl.id]
		if not start or not nodeAt[start] then
			local here = if currentId then idx.byId[currentId] else nil
			local at = MapModel7.defaultPick(if here and here.island == isl.id then here.index else nil, open, count)
			start = if stages[at] then stages[at].id else nil
		end
		if start then
			select(start, false)
		end
		if api.firstRender then
			Motion.entrance(popIn, { step = Motion.dur.stagger or 0.04, from = 0.6 })
		end

		holder.Destroying:Once(function()
			local was = if scroller then scrollOrig[scroller] else nil
			local another = false
			if scroller then
				for _, c in scroller:GetChildren() do
					if c ~= holder and c.Name == "TravelMap" and c.Parent == scroller then
						another = true
					end
				end
			end
			if scroller and was and not another then
				scroller.ScrollBarThickness = was.thickness
				scroller.ScrollingEnabled = was.enabled
				scrollOrig[scroller] = nil
			end
			if podHolder then
				podHolder:Destroy()
			end
			for _, h in findHolders do
				h:Destroy()
			end
			if homeHolder then
				homeHolder:Destroy()
			end
			if progressChip then
				progressChip:Destroy()
			end
		end)
	end,
}
