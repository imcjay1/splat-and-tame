--!strict
-- The shop animals on the Index's Rares tab: one card, a cell each, dark until owned. A tap opens the item's page. They
-- count toward nothing (the card says so), and there is no card while none of them can be seen in the shop.

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Deps = require(UI.Deps)
local Kit = require(UI.Panels.Kit)
local Silhouette = require(UI.Silhouette)
local Theme7 = require(UI.Theme7)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreParts = require(script.Parent.StoreParts)
local StoreState = require(script.Parent.StoreState)

local IndexRow = {}

local CELL_W, CELL_H, GAP, HEAD = 92, 104, 12, 34

function IndexRow.render(content: Instance, api: any, order: number): GuiObject?
	local st = StoreState.store()
	if st == nil or st.penFull ~= true then
		return nil
	end
	local list = StoreModel.exclusives(Deps.Config, StoreState.stateOf, st.animals)
	if #list == 0 then
		return nil
	end
	local inner = api.contentW - 28
	local cols = math.max(1, math.floor((inner + GAP) / (CELL_W + GAP)))
	local rows = math.ceil(#list / cols)
	local card = Kit.card(content, HEAD + rows * (CELL_H + GAP) + 8, nil, order)
	Blocks7.text(card, { text = StoreCopy.index.title .. ". " .. StoreCopy.index.note, token = "label", form = api.form, colour = Theme7.colours.inkSoft, align = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(inner, 24), Position = UDim2.fromOffset(14, 6), ZIndex = 5, fit = true })
	for i, e in list do
		local def = Deps.Config.CreatureById[e.id]
		local cell = Blocks7.well(card, { Size = UDim2.fromOffset(CELL_W, CELL_H), ZIndex = 5, Name = e.id,
			Position = UDim2.fromOffset(14 + ((i - 1) % cols) * (CELL_W + GAP), HEAD + math.floor((i - 1) / cols) * (CELL_H + GAP)) })
		Silhouette.draw(cell, nil, def, { Size = UDim2.new(1, -12, 1, -32), Position = UDim2.fromOffset(6, 4), ZIndex = 6, lit = e.found })
		Blocks7.text(cell, { text = def.displayName, token = "label", form = api.form, Size = UDim2.new(1, -8, 0, 22), Position = UDim2.new(0, 4, 1, -26), ZIndex = 7, fit = true })
		StoreParts.hit(cell, api, UDim2.fromScale(1, 1), 8, function()
			api.open("shop", { tab = 1, item = e.item, source = "index" })
		end)
	end
	return Kit.holder(card)
end

return IndexRow
