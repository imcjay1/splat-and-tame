--!strict
-- Travel map: one tab per island, each a serpentine node map of its 20 stages (current, travel, walk-there, locked).
-- Tap a node you have reached to call TravelToStage; Home and Continue sit at the top. Sizes come from
-- StageModel.mapGrid (nodes never drop under the touch minimum on phones). Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local StageActions = require(script.Parent.Parent.StageActions)
local Blocks7 = require(script.Parent.Parent.Blocks7)
local Theme7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local T = Theme7
local P = Copy.ui7panels :: any
local INK, INK_SOFT = T.colours.ink, T.colours.inkSoft
local Model = Deps.StageModel
local idx = Deps.stages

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

-- Node fill and number colour (brand book 5: map tiles in the island's colours; grey is locked and nothing else).
local function nodeStyle(action: string, isNext: boolean, isl: Theme7.Island): (any, number)
	if action == "here" then
		return T.accent.gold.base, INK
	elseif action == "travel" then
		return isl.primary, if isl.label == "ink" then INK else T.colours.white
	elseif action == "walk" then
		return isl.top, INK
	elseif isNext then
		return T.colours.card, INK
	end
	return T.accent.grey.base, T.colours.white
end

return {
	title = Copy.stage.mapTitle,
	accent = "good",
	feature = "map",
	icon = "map",
	watch = { "stages", "stageVisited" },
	tabs = function(api: any): { any }
		local labels = {}
		for _, isl in islands(api) do
			table.insert(labels, { label = isl.displayName, icon = Blocks7.Icons7.key("island", isl.id, "island") }) -- QA ui7 m4: an icon per island
		end
		return labels
	end,
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local list = islands(api)
		local isl = list[api.tab or 1] or list[1]
		local islT = T.island[isl.id] or T.island.Meadow
		local currentId = currentStageId()
		local items: { GuiObject } = {}

		-- Home and Continue. Brand roles (QA ui7 round 2, N14): Continue is the screen's one primary (green), Home a
		-- secondary action (blue). Grey is for locked things and gold is for money, so neither was right here.
		local top = Kit.row(content, math.max(64, api.minTouch + 8), 1)
		local half = math.floor((api.contentW - 10) / 2)
		Kit.action(top, api, Copy.buttons.home, true, function()
			if StageActions.travel("Home") then
				api.close()
			end
		end, { variant = "blue", width = half, height = api.minTouch, icon = "island_hub", Position = UDim2.fromOffset(0, 0), size = Kit.type("heading") })
		Kit.action(top, api, Copy.buttons.continue, true, function()
			if StageActions.continue() then
				api.close()
			end
		end, { variant = "green", width = half, height = api.minTouch, icon = "arrow_right", Position = UDim2.fromOffset(half + 10, 0), size = Kit.type("heading"), shine = true })
		table.insert(items, top)

		-- island tile: the island's colours, its 3D island, name and "n / 20 stages", and a progress bar; a locked
		-- island is a grey lock tile naming its gate
		local open = Model.unlockedInIsland(state, idx, isl.id)
		local first = (idx.byIsland[isl.id] or {})[1]
		local locked = open == 0
		local headH = 84
		local headHolder, head = Blocks7.block(content, {
			top = if locked then T.accent.grey.top else islT.top, bottom = if locked then T.accent.grey.bottom else islT.primary,
			edgeColour = if locked then T.accent.grey.edge else islT.deep, radius = T.radius.card, outline = T.outline.normal, edge = T.edge.card,
			Size = UDim2.new(1, 0, 0, headH), LayoutOrder = 2, ZIndex = 3, Name = "IslandTile",
		})
		local onTile = if locked or islT.label ~= "ink" then T.colours.white else INK
		Blocks7.art(head, if locked then "lock" else Blocks7.Icons7.key("island", isl.id, "island"), headH - 12, { Position = UDim2.new(0, 8 + (headH - 12) / 2, 1, -6), ZIndex = 5 })
		Blocks7.text(head, { text = isl.displayName, token = "heading", form = api.form, colour = onTile, onColour = onTile ~= INK, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(0.55, -headH, 0, 30), Position = UDim2.fromOffset(headH + 4, 8), ZIndex = 5, fit = true })
		Blocks7.chip(head, { text = if locked and first then Copy.render(P.mapLockedGate, { stage = first.displayName }) else Copy.render(P.mapStages, { n = open }),
			ramp = "paper", icon = if locked then "lock" else nil, form = api.form, Position = UDim2.new(1, -12, 0, 8), AnchorPoint = Vector2.new(1, 0), ZIndex = 6 })
		if not locked then
			local track = Blocks7.well(head, { Size = UDim2.new(1, -(headH + 16), 0, 16), Position = UDim2.fromOffset(headH + 4, headH - 40), ZIndex = 5, Name = "SetBar", radius = 999 })
			local fill = Instance.new("Frame")
			fill.Name = "Fill"
			fill.BorderSizePixel = 0
			fill.BackgroundColor3 = Blocks7.rgb(islT.secondary)
			fill.Size = UDim2.fromScale(math.clamp(open / 20, 0.06, 1), 1)
			fill.ZIndex = 6
			local fc = Instance.new("UICorner")
			fc.CornerRadius = UDim.new(1, 0)
			fc.Parent = fill
			Blocks7.stroke(fill, T.outline.thin)
			fill.Parent = track
		end
		table.insert(items, headHolder)

		-- node grid
		local stages = idx.byIsland[isl.id] or {}
		local g = Model.mapGrid(api.contentW - 8, api.minTouch, #stages)
		local gridRow = Kit.row(content, g.height + 12, 3)
		local grid = Ui.make("Frame", { Name = "Nodes", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(g.width, g.height), Active = false }, gridRow)
		local nextStage = Model.nextLocked(state, idx)
		local caption: TextLabel? = nil
		local function describe(stage: any)
			if not caption then
				return
			end
			local action = Model.nodeAction(state, stage.id, currentId)
			local tail = if action == "here" then Copy.stage.mapHere elseif action == "travel" then Copy.stage.mapLegend.visited elseif action == "walk" then Copy.stage.mapLegend.open else Copy.stage.mapLegend.locked
			caption.Text = stage.displayName .. "  -  " .. tail
		end
		-- connectors first so the nodes draw over them
		for i = 2, #stages do
			local ax, ay = Model.nodePos(i - 1, g)
			local bx, by = Model.nodePos(i, g)
			local lit = Model.isUnlocked(state, stages[i].id)
			local thick = 8
			local cx1, cy1 = ax + g.node / 2, ay + g.node / 2
			local cx2, cy2 = bx + g.node / 2, by + g.node / 2
			local line = Ui.frame({
				Name = "Link", BackgroundColor3 = Ui.rgb(if lit then islT.primary else T.colours.paperEdge), ZIndex = 1,
				Position = UDim2.fromOffset(math.min(cx1, cx2) - (if cx1 == cx2 then thick / 2 else 0), math.min(cy1, cy2) - (if cy1 == cy2 then thick / 2 else 0)),
				Size = UDim2.fromOffset(if cx1 == cx2 then thick else math.abs(cx2 - cx1), if cy1 == cy2 then thick else math.abs(cy2 - cy1)),
			}, grid)
			line.Active = false
		end
		for i, stage in stages do
			local x, y = Model.nodePos(i, g)
			local action = Model.nodeAction(state, stage.id, currentId)
			local isNext = nextStage ~= nil and nextStage.id == stage.id
			local fill, textCol = nodeStyle(action, isNext, islT)
			local btn: any
			btn = Ui.button({
				Name = "Node" .. i, label = "", variant = fill, fill = fill, width = g.node, height = g.node, minSize = 40, radius = T.radius.button,
				elevation = 1, stroke = if action == "here" or isNext then T.outline.thick else T.outline.normal, ZIndex = 3,
				Position = UDim2.fromOffset(x, y), sound = false,
				onClick = function()
					describe(stage)
					if action == "travel" then
						if StageActions.travel(stage.id) then
							api.close()
						end
					elseif action == "here" then
						api.toasts.show("TravelHere")
						Motion.punch(btn.Parent, 0.1)
					elseif action == "walk" then
						api.toasts.show("TravelWalk")
					else
						api.audio.play("denied", 0.4)
						Motion.shake(btn.Parent)
						api.toasts.show("TravelStageLocked")
					end
				end,
			}, grid)
			if action == "locked" then
				local ic = Ui.icon("lock", math.floor(g.node * 0.4), textCol, btn)
				ic.AnchorPoint = Vector2.new(0.5, 0.5)
				ic.Position = UDim2.fromScale(0.5, 0.5)
				ic.ZIndex = 6
			else
				Ui.text({ Name = "Num", text = Model.nodeNumber(stage), font = "display", size = 24, colour = textCol, fit = true, minSize = 12, Size = UDim2.new(1, -8, 0, math.floor(g.node * 0.5)), Position = UDim2.new(0, 4, 0.5, -math.floor(g.node * 0.25)), ZIndex = 6 }, btn)
			end
			-- small markers: stage 20 crown, the next gate's cost
			if stage.index == 20 then
				local cr = Blocks7.icon("star", math.floor(g.node * 0.36), btn)
				cr.AnchorPoint = Vector2.new(1, 0)
				cr.Position = UDim2.new(1, -2, 0, 2)
				cr.ZIndex = 7
			end
			if action == "here" then
				Motion.breathe(btn.Parent, { glow = T.accent.gold.top, peak = 1.06 })
			end
			table.insert(items, btn.Parent)
		end

		-- caption under the grid: the stage you are on, or the one you last tapped
		local capRow = Kit.row(content, 30, 4)
		local here = if currentId then idx.byId[currentId] else nil
		caption = Blocks7.text(capRow, { text = if here then here.displayName .. "  -  " .. Copy.stage.mapHere else Copy.stage.mapHomeHint, token = "body", form = api.form, colour = INK_SOFT, fit = true })
		if nextStage and nextStage.island == isl.id then
			local nr = Kit.row(content, 28, 5)
			Blocks7.text(nr, { text = Copy.render(Copy.stage.nextGate, { cost = Format.coins(Model.coinCost(nextStage)) }) .. "  -  " .. nextStage.displayName, token = "body", form = api.form, colour = T.accent.gold.onLight, fit = true })
		end
		Kit.enter({ top, headHolder, gridRow }, api)
	end,
}
