--!strict
-- The More sheet (pass 10, v157): on touch phones the More button opens this panel instead of the fan that kept
-- failing in Studio (tiles off the edge, taps lost). Every utility tile (MoreModel.grid) with its icon, label and red
-- dot; a tap closes the sheet and opens that tile's panel in one step (Panels swaps in place: never two panels).
local HudSlots = require(script.Parent.Parent.HudSlots)
local MoreModel = require(script.Parent.Parent.MoreModel)
local Copy = require(script.Parent.Parent.Copy)
local Kit7 = require(script.Parent.Parent.Kit7)
local Locks = require(script.Parent.Parent.Locks)
local Ui: any = require(script.Parent.Parent.UiKit)

local function tiles(): { any }
	local out = {}
	for _, sl in HudSlots.list() do
		-- onb2: the Menu is every screen in one place, not only the ones with no button of their own
		table.insert(out, sl)
	end
	return out
end

return {
	title = Copy.ui7Hud.moreTitle,
	accent = "button",
	feature = "more",
	icon = "plus",
	watch = {},
	tiles = tiles,
	render = function(content: Instance, api: any, _args: any)
		local list = tiles()
		local g = MoreModel.grid(api.contentW or 400, api.contentH or 220, #list, api.minTouch or 56, Kit7.space("sibling"), Kit7.bleed("tile").side)
		local holder = Ui.make("Frame", { Name = "MoreGrid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, MoreModel.TOP + g.rows * g.tile + (g.rows - 1) * (Kit7.space("sibling") + 2 * Kit7.bleed("tile").side) + 8), LayoutOrder = 1 }, content)
		local items: { GuiObject } = {}
		for i, sl in list do
			local info = HudSlots.info(sl.id)
			local r = g.rects[i]
			local face = Ui.button({
				Name = "More_" .. sl.id, label = info and info.label or sl.id, variant = info and info.variant or "button",
				icon = info and info.icon or "plus", layout = "stack", width = r.w, height = r.h, minSize = 44, iconSize = math.floor(r.h * 0.52),
				Position = UDim2.fromOffset(r.x, r.y), onClick = function()
					-- one step: the tile's own action opens its panel (it swaps this one out); anything else closes it
					HudSlots.activate(sl.id)
					task.defer(function()
						local okP, P = pcall(function(): any
							return require(script.Parent :: any)
						end)
						if okP and P and P.current() == "more" then
							P.close()
						end
					end)
				end,
			}, holder)
			if info and info.featureId then
				-- a locked tile looks locked and says why on a tap, as on the HUD
				Locks.bind(face, info.featureId, { name = info.label, compact = true, padlockPt = 24, variant = info.variant })
			end
			local n = HudSlots.badgeCount(sl.id)
			if n > 0 then
				Ui.badge(face, n)
			end
			table.insert(items, face.Parent)
		end
		if api.firstRender and #items > 0 then
			pcall(function()
				local Kit = require(script.Parent.Kit) :: any
				Kit.enter(items, api)
			end)
		end
	end,
}
