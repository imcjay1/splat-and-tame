--!strict
-- Travel map: one tab per island, each a serpentine node map of its 20 stages (current, travel, walk-there, locked).
-- Tap a node you have reached to call TravelToStage; Home and Continue sit at the top. Sizes come from
-- StageModel.mapGrid (nodes never drop under the touch minimum on phones). Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local StageActions = require(script.Parent.Parent.StageActions)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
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

local function nodeStyle(action: string, isNext: boolean, col: number): (any, number)
	if action == "here" then
		return "gold", C.inkText
	elseif action == "travel" then
		return col, C.white
	elseif action == "walk" then
		return Theme.lerpHex(col, C.sunk, 0.5), C.white
	elseif isNext then
		return "neutral", C.white
	end
	return "disabled", C.faint
end

return {
	title = Copy.stage.mapTitle,
	accent = "buttonAlt",
	icon = "island",
	watch = { "stages", "stageVisited" },
	tabs = function(api: any): { string }
		local labels = {}
		for _, isl in islands(api) do
			table.insert(labels, isl.displayName)
		end
		return labels
	end,
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local list = islands(api)
		local isl = list[api.tab or 1] or list[1]
		local col = isl.palette[1] or C.button
		local col2 = isl.palette[2] or col
		local currentId = currentStageId()
		local items: { GuiObject } = {}

		-- Home and Continue
		local top = Kit.row(content, math.max(64, api.minTouch + 8), 1)
		local half = math.floor((api.contentW - 10) / 2)
		Kit.action(top, api, Copy.buttons.home, true, function()
			if StageActions.travel("Home") then
				api.close()
			end
		end, { variant = "neutral", width = half, height = api.minTouch, icon = "island", Position = UDim2.fromOffset(0, 0), size = Kit.type("heading") })
		Kit.action(top, api, Copy.buttons.continue, true, function()
			if StageActions.continue() then
				api.close()
			end
		end, { variant = "gold", width = half, height = api.minTouch, icon = "arrow_right", Position = UDim2.fromOffset(half + 10, 0), size = Kit.type("heading"), shine = true })
		table.insert(items, top)

		-- island header: name, count, palette bar
		local open = Model.unlockedInIsland(state, idx, isl.id)
		local head = Kit.card(content, 76, nil, 2)
		Kit.fit(head, isl.displayName, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.new(0.6, 0, 0, 28), UDim2.fromOffset(14, 8))
		Kit.fit(head, Copy.render(Copy.stage.mapProgress, { n = open }), Kit.type("body"), C.muted, Enum.TextXAlignment.Right, UDim2.new(0.4, -24, 0, 22), UDim2.new(0.6, 10, 0, 11))
		local track = Ui.frame({ Name = "SetBar", Size = UDim2.new(1, -28, 0, 14), Position = UDim2.fromOffset(14, 48), BackgroundColor3 = Ui.rgb(C.sunk) }, head)
		Ui.pill(track)
		Ui.stroke(track, Theme.stroke.normal, C.ink).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		if open > 0 then
			local fill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(math.clamp(open / 20, 0.05, 1), 1), BackgroundColor3 = Color3.new(1, 1, 1) }, track)
			Ui.pill(fill)
			Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(col2), Ui.rgb(col)), Rotation = 90 }, fill)
		end
		table.insert(items, Kit.holder(head))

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
				Name = "Link", BackgroundColor3 = Ui.rgb(if lit then col else C.sunk), ZIndex = 1,
				Position = UDim2.fromOffset(math.min(cx1, cx2) - (if cx1 == cx2 then thick / 2 else 0), math.min(cy1, cy2) - (if cy1 == cy2 then thick / 2 else 0)),
				Size = UDim2.fromOffset(if cx1 == cx2 then thick else math.abs(cx2 - cx1), if cy1 == cy2 then thick else math.abs(cy2 - cy1)),
			}, grid)
			line.Active = false
		end
		for i, stage in stages do
			local x, y = Model.nodePos(i, g)
			local action = Model.nodeAction(state, stage.id, currentId)
			local isNext = nextStage ~= nil and nextStage.id == stage.id
			local fill, textCol = nodeStyle(action, isNext, col)
			local btn: any
			btn = Ui.button({
				Name = "Node" .. i, label = "", variant = fill, fill = fill, width = g.node, height = g.node, minSize = 40, radius = Theme.radius.normal,
				elevation = 1, stroke = if action == "here" or isNext then Theme.stroke.thick else Theme.stroke.normal, ZIndex = 3,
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
				local cr = Ui.icon("crown", math.floor(g.node * 0.3), Theme.grad.gold.top, btn)
				cr.AnchorPoint = Vector2.new(1, 0)
				cr.Position = UDim2.new(1, -2, 0, 2)
				cr.ZIndex = 7
			end
			if action == "here" then
				Motion.breathe(btn.Parent, { glow = C.gold, peak = 1.06 })
			end
			table.insert(items, btn.Parent)
		end

		-- caption under the grid: the stage you are on, or the one you last tapped
		local capRow = Kit.row(content, 30, 4)
		local here = if currentId then idx.byId[currentId] else nil
		caption = Kit.label(capRow, if here then here.displayName .. "  -  " .. Copy.stage.mapHere else Copy.stage.mapHomeHint, Kit.type("body"), C.muted, Enum.TextXAlignment.Center)
		if nextStage and nextStage.island == isl.id then
			local nr = Kit.row(content, 28, 5)
			Kit.label(nr, Copy.render(Copy.stage.nextGate, { cost = Format.coins(Model.coinCost(nextStage)) }) .. "  -  " .. nextStage.displayName, Kit.type("body"), Theme.grad.gold.top, Enum.TextXAlignment.Center)
		end
		Kit.enter({ top, Kit.holder(head), gridRow }, api)
	end,
}
