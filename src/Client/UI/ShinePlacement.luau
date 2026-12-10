--!strict
-- Pure rule for where an overlay layer (shine, glow, rays) may live. A child of a UIListLayout, UIGridLayout,
-- UITableLayout or UIPageLayout parent is a layout row and takes space, so an overlay put there inflates the
-- container (QA 10 Dec issue 1: the tier card grew taller than the screen). No Roblox globals, Lune-testable.

local ShinePlacement = {}

local LAYOUT_CLASSES = {
	UIListLayout = true,
	UIGridLayout = true,
	UITableLayout = true,
	UIPageLayout = true,
}

function ShinePlacement.isLayoutClass(className: string): boolean
	return LAYOUT_CLASSES[className] == true
end

-- True when any of the child class names is a layout.
function ShinePlacement.hasLayout(childClassNames: { string }): boolean
	for _, c in childClassNames do
		if LAYOUT_CLASSES[c] then
			return true
		end
	end
	return false
end

export type Where = "inside" | "sibling" | "none"

-- "inside": parent the layer in the face. "sibling": parent it beside the face, in the face's own parent, because
-- the face lays out its children. "none": both the face and its parent are layout containers, there is no safe place.
function ShinePlacement.decide(faceHasLayout: boolean, parentHasLayout: boolean): Where
	if not faceHasLayout then
		return "inside"
	end
	if not parentHasLayout then
		return "sibling"
	end
	return "none"
end

return ShinePlacement
