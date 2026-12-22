--!strict
-- The pieces every store surface shares: the price button (one rule everywhere: the live price is on the button, and a
-- random item opens its odds first), the picture tile, and small labels.

local UI = script.Parent.Parent
local Blocks7 = require(UI.Blocks7)
local Theme7 = require(UI.Theme7)
local AnimalView = require(script.Parent.AnimalView)
local Prices = require(script.Parent.Prices)
local StoreCopy = require(script.Parent.StoreCopy)
local StoreModel = require(script.Parent.StoreModel)
local StoreState = require(script.Parent.StoreState)

local StoreParts = {}

local T = Theme7

export type Place = { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number? }

-- row: { id, state, variant? }. openPage: called instead of buying when the item is random and its odds are not on
-- screen (nil = they are). source: the door, for the log.
function StoreParts.control(parent: Instance, api: any, row: any, at: Place, source: string, openPage: (() -> ())?, target: (() -> { [string]: any }?)?): GuiObject
	local c = StoreModel.control(row, Prices.get(row.id), openPage ~= nil and StoreState.random(row.id), Prices.trouble(row.id))
	local z = at.ZIndex or 8
	if c.kind == "owned" or c.kind == "done" then
		return Blocks7.owned(parent, c.text, { Size = at.Size, Position = at.Position, AnchorPoint = at.AnchorPoint, ZIndex = z, form = api.form })
	elseif c.kind == "stopped" or c.kind == "loading" then
		return (Blocks7.button(parent, { variant = "locked", text = c.text, token = "label", form = api.form, Size = at.Size, Position = at.Position,
			AnchorPoint = at.AnchorPoint, ZIndex = z, audio = api.audio, onRefused = function()
				if c.kind == "stopped" then
					StoreState.refuse("Stopped")
				else
					Prices.load({ row.id }, true)
				end
			end }))
	end
	return (Blocks7.button(parent, { variant = "premium", text = c.text, robux = true, token = "hero", form = api.form, Size = at.Size, Position = at.Position,
		AnchorPoint = at.AnchorPoint, ZIndex = z, audio = api.audio, onClick = function()
			if c.kind == "page" and openPage ~= nil then
				openPage()
			else
				task.spawn(StoreState.buy, row.id, source, if target ~= nil then target() else nil)
			end
		end }))
end

-- The coloured tile with the item's animal (when its model exists) or picture. Returns the tile, reveal() and
-- trick(startedAt) (AnimalView).
function StoreParts.picture(parent: Instance, id: string, at: Place, artSize: number, live: boolean, shadow: boolean?): (GuiObject, () -> (), (number) -> boolean)
	local Deps = require(UI.Deps)
	local tile = Blocks7.artTile(parent, StoreModel.tile(id), { Size = at.Size, Position = at.Position, ZIndex = at.ZIndex })
	local hold = Instance.new("Frame")
	hold.Name = "Picture"
	hold.BackgroundTransparency = 1
	hold.Size = at.Size
	hold.Position = at.Position or UDim2.new()
	hold.ZIndex = (at.ZIndex or 3) + 2
	hold.Parent = parent
	local animal = if live then StoreModel.animalOf(Deps.Config, id) else nil
	local reveal, trick = AnimalView.fill(hold, animal, StoreModel.art(id, Blocks7.hasIcon), artSize, (at.ZIndex or 3) + 2, shadow)
	return tile, reveal, trick
end

-- "Until 31 Jan" on a seasonal item, "Trying it: this visit" on a running trial. A date is only ever a real one.
function StoreParts.badge(parent: Instance, api: any, row: any, position: UDim2, z: number)
	local Deps = require(UI.Deps)
	local season = Deps.Config.Store.seasonLabels[row.id]
	if row.state == "trial" then
		Blocks7.chip(parent, { text = StoreCopy.ui.trying, ramp = "teal", form = api.form, Position = position, ZIndex = z, Name = "Trial" })
	elseif season ~= nil and row.state == "buy" then
		Blocks7.chip(parent, { text = StoreCopy.fill(StoreCopy.ui.season, { date = season }), ramp = "blue", form = api.form, Position = position, ZIndex = z, Name = "Season" })
	end
end

function StoreParts.hit(parent: Instance, api: any, size: UDim2, z: number, fn: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = "Open"
	b.Text = ""
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Size = size
	b.ZIndex = z
	b.Parent = parent
	b.Activated:Connect(function()
		api.audio.play("uiClick", 0.5)
		fn()
	end)
	return b
end

StoreParts.INK_SOFT = T.colours.inkSoft

return StoreParts
