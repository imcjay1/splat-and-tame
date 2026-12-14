--!strict
-- Skills: the stat tree (pass 7 "Paintbox"). The panel host gives the window and its violet header; everything
-- inside it (branch tabs or rail, the left-to-right board, the detail card, Reset and the points plate) is drawn
-- by Client/StatTree/TreeView, so the host has no tab row here and the screen never scrolls.
-- Registered in Panels/init.luau as `skills` (the HUD slot id and the name TreeController opens).
-- `watch` is empty on purpose: the view listens for changes itself and updates in place, so a purchase animates
-- instead of the host rebuilding the whole tree under it.

local StatTree = script.Parent.Parent.Parent:WaitForChild("StatTree")
local TreeCopy = require(StatTree:WaitForChild("TreeCopy"))
local TreeView = require(StatTree:WaitForChild("TreeView"))

return {
	title = TreeCopy.title,
	accent = "button", -- the old theme's violet; the pass 7 shell reads `feature`
	feature = "skills",
	icon = "star",
	icon7 = "skills",
	coinPlate = false, -- the header carries the skill point plate; on phones the coin plate stands down (QA N10)
	watch = {} :: { string },
	render = function(content: Instance, api: any, args: any)
		TreeView.mount(content, api, args)
	end,
}
