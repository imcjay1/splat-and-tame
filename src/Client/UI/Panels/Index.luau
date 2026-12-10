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
				local label = if g.claimed then Copy.panels.indexClaimed else Copy.panels.indexClaim
				local b = Kit.action(header, api, label, g.claimable, function()
					local res = api.net.invoke("ClaimIndexReward", g.id)
					if res.ok then
						api.toasts.show("IndexRewardClaimed")
					else
						api.toasts.showCode(res.code)
					end
				end, C.good)
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, 0, 0.5, 0)
				b.Size = UDim2.fromOffset(190, api.minTouch)
				b.TextSize = 16
			end
			local grid = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = gi * 10 + 1 }, content)
			Ui.make("UIGridLayout", { CellSize = UDim2.fromOffset(92, 92), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
			for i, e in g.entries do
				local cell = Ui.frame({ BackgroundColor3 = Ui.rgb(if e.found then e.colour else 0x2A2850), LayoutOrder = i }, grid)
				Ui.corner(cell, 12)
				Ui.stroke(cell, 3, C.ink)
				-- icon sits behind the name and count; unfound creatures show as a black silhouette
				local icon = Ui.creatureIcon(cell, cfg.Icons, e.id, e.found, { Size = UDim2.new(1, -20, 0.64, 0), Position = UDim2.new(0.5, 0, 0.3, 0), AnchorPoint = Vector2.new(0.5, 0), ZIndex = 1 })
				local nameText = CreatureIcon.tileName(e.found, e.name, Copy.panels.indexUnknown)
				local n = Ui.text({ text = nameText, size = 16, wrapped = true, Size = UDim2.new(1, -8, 0.55, 0), Position = UDim2.fromOffset(4, 4), colour = if e.found then Theme.textOn(e.colour) else C.muted, outline = e.found == false or icon ~= nil, ZIndex = 2 }, cell)
				if e.found or icon then
					n.TextColor3 = Ui.rgb(C.white) -- readable over the icon or its black silhouette
				end
				n.TextScaled = true
				Ui.make("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 9 }, n)
				if e.found then
					local count = Ui.text({ text = Copy.render(Copy.panels.indexSeen, { count = e.count }), size = 15, Size = UDim2.new(1, -8, 0.25, 0), Position = UDim2.new(0, 4, 0.7, 0), ZIndex = 2 }, cell)
					count.TextColor3 = Ui.rgb(C.white)
				end
			end
		end
	end,
}
