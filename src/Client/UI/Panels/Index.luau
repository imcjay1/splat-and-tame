--!strict
local CreatureIcon = require(script.Parent.Parent.CreatureIcon)
local Format = require(script.Parent.Parent.Format)
local Copy = require(script.Parent.Parent.Copy)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Ui = require(script.Parent.Parent.UiKit)
local Kit = require(script.Parent.Kit)

local C = Theme.colours

return {
	title = Copy.panels.indexTitle,
	watch = { "index", "indexRewards" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local cfg = api.config
		local rarityById = cfg.RarityById
		local groups = PanelModels.index(state, cfg.Creatures, cfg.Islands, rarityById)
		local found, total = PanelModels.indexTotals(groups)
		local head = Kit.row(content, 30, 0)
		Kit.label(head, Copy.render(Copy.panels.indexProgress, { found = found, total = total }), 22, C.muted, Enum.TextXAlignment.Center)
		local each = api.config.Economy.indexSetBoost or 0
		local boost = PanelModels.indexBoost(groups, each)
		local boostRow = Kit.row(content, 24, 1)
		Kit.label(boostRow, Copy.render(Copy.panels.indexBoostTotal, { percent = Format.percent(boost) }), 18, C.good, Enum.TextXAlignment.Center)
		for gi, g in groups do
			local header = Kit.row(content, api.minTouch, gi * 10)
			local title = Ui.text({ text = g.name .. "  " .. g.found .. "/" .. g.total .. (if g.hasReward and each > 0 then "   " .. Copy.render(Copy.panels.indexBoostEach, { percent = Format.percent(each) }) else ""), size = 24, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.6, 0, 1, 0) }, header)
			title.TextColor3 = Ui.rgb(C.white)
			if g.hasReward then
				local state = PanelModels.claimState(g)
				local label = if state == "claimed" then Copy.panels.indexClaimed elseif state == "claimable" then Copy.panels.indexClaim else Copy.render(Copy.panels.indexFindAll, { n = g.setTotal or g.total })
				if state == "locked" then
					-- not a button: no fill, no stroke, muted text and a small lock drawn from shapes
					local tag = Ui.make("Frame", { Name = "LockedLabel", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(150, api.minTouch) }, header)
					local lockW, lockH = 16, 12
					local lock = Ui.make("Frame", { Name = "Lock", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Size = UDim2.fromOffset(lockW, lockH + 10) }, tag)
					local shackle = Ui.frame({ Name = "Shackle", BackgroundTransparency = 1, Size = UDim2.fromOffset(10, 12), Position = UDim2.fromOffset(3, 0) }, lock)
					Ui.corner(shackle, 5)
					Ui.stroke(shackle, 2, C.muted).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					local body = Ui.frame({ Name = "Body", BackgroundColor3 = Ui.rgb(C.muted), Size = UDim2.fromOffset(lockW, lockH), Position = UDim2.fromOffset(0, 10) }, lock)
					Ui.corner(body, 3)
					local t = Ui.text({ text = label, size = 16, colour = C.muted, outline = false, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -28, 1, 0), Position = UDim2.fromOffset(28, 0) }, tag)
					t.TextTransparency = 0.1
				end
				if state ~= "locked" then
				local b = Kit.action(header, api, label, state == "claimable", function()
					local res = api.net.invoke("ClaimIndexReward", g.id)
					if res.ok then
						api.toasts.show("IndexRewardClaimed")
					else
						api.toasts.showCode(res.code)
					end
				end, C.good)
				if state == "claimed" then
					b.BackgroundColor3 = Ui.rgb(0x2E7D4A)
				else
					-- small pulse to draw the eye to a claimable bonus
					Ui.tween(b, 0.7, { Size = UDim2.fromOffset(202, api.minTouch + 4) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
				end
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, 0, 0.5, 0)
				b.Size = UDim2.fromOffset(190, api.minTouch)
				b.TextSize = 16
				end
			end
			local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = gi * 10 + 1 }, content)
			Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(92, 92), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
			for i, e in g.entries do
				local cell = Ui.frame({ BackgroundColor3 = Ui.rgb(if e.found then e.colour else 0x2A2850), LayoutOrder = i }, grid)
				Ui.corner(cell, 12)
				Ui.stroke(cell, 3, C.ink)
				-- icon fills the tile (about 85% of its height); the name sits in a dark strip along the bottom
				Ui.creatureIcon(cell, cfg.Icons, e.id, e.found, { Size = UDim2.fromOffset(78, 78), Position = UDim2.new(0.5, 0, 0.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 1 })
				local strip = Ui.frame({ Name = "NameStrip", BackgroundColor3 = Ui.rgb(C.ink), BackgroundTransparency = 0.3, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 1, 0), AnchorPoint = Vector2.new(0, 1), ZIndex = 2 }, cell)
				Ui.corner(strip, 12)
				local nameText = CreatureIcon.tileName(e.found, e.name, Copy.panels.indexUnknown)
				local n = Ui.text({ text = nameText, size = 16, wrapped = false, Size = UDim2.new(1, -6, 1, 0), Position = UDim2.fromOffset(3, 0), outline = false, ZIndex = 3 }, strip)
				n.TextColor3 = Ui.rgb(C.white)
				n.TextScaled = true
				Ui.make("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 8 }, n)
				if e.found then
					local count = Ui.text({ text = Copy.render(Copy.panels.indexSeen, { count = e.count }), size = 15, Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 2), align = Enum.TextXAlignment.Right, ZIndex = 2 }, cell)
					count.TextColor3 = Ui.rgb(C.white)
				end
			end
		end
	end,
}
