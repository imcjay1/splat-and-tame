--!strict
-- A pet's picture for every Pets panel surface. Uses Config.Icons through Ui.creatureIcon; the 50 pass 4 species
-- have no icon image yet (QA pass 4, B11: a blank picker card), so when Icons has no usable id this draws a
-- stand-in instead of nothing: a disc in the rarity colour with the creature's initials, outlined in ink, at the
-- same size and place. It disappears by itself once the icon id is added to Config.Icons. Roblox runtime.

local Theme = require(script.Parent.Parent.Theme)
local Ui: any = require(script.Parent.Parent.UiKit)
local CreatureIcon = require(script.Parent.Parent.CreatureIcon)
local PetIconText = require(script.Parent.PetIconText)

local PetIcon = {}

local function rarityColour(rarity: string?): number
	local look = if rarity then (Theme.rarity :: any)[rarity] else nil
	if look then
		return if rarity == "Secret" then look.glow else look.base
	end
	return Theme.colours.muted
end

-- Same contract as Ui.creatureIcon (props: Size, Position, AnchorPoint, ZIndex), but never returns nil.
-- Returns the ImageLabel when there is a real icon (so callers can tint it), otherwise the stand-in Frame.
function PetIcon.draw(parent: Instance, api: any, creatureId: string, props: { [string]: any }): GuiObject
	local icons = api.config.Icons
	if CreatureIcon.iconFor(icons, creatureId, true) then
		return Ui.creatureIcon(parent, icons, creatureId, true, props) :: any
	end
	local def = api.config.CreatureById[creatureId]
	local rc = rarityColour(if def then def.rarity else nil)
	local f = Ui.make("Frame", {
		Name = "IconStandIn", BackgroundColor3 = Ui.rgb(Theme.darken(rc, 0.15)), BorderSizePixel = 0,
		Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint, ZIndex = props.ZIndex,
	}, parent)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, f)
	Ui.pill(f)
	Ui.stroke(f, Theme.stroke.thick, Theme.colours.ink or 0x1B1B2F)
	local label = Ui.text({
		Name = "Initials", text = PetIconText.initials(if def then def.displayName else creatureId), font = "display",
		colour = Theme.colours.white, Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5), scaled = true, ZIndex = (props.ZIndex or 1) + 1,
	}, f)
	label.TextScaled = true
	return f
end

return PetIcon
