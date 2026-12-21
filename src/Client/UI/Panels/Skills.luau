--!strict
-- Skills: the stat tree. Pass 11 opens the one-page radial tree (takeover); pass 7 "Paintbox" board below. The panel host gives the window and its violet header; everything
-- inside it (branch tabs or rail, the left-to-right board, the detail card, Reset and the points plate) is drawn
-- by Client/StatTree/TreeView, so the host has no tab row here and the screen never scrolls.
-- Registered in Panels/init.luau as `skills` (the HUD slot id and the name TreeController opens).
-- `watch` is empty on purpose: the view listens for changes itself and updates in place, so a purchase animates
-- instead of the host rebuilding the whole tree under it.

local StatTree = script.Parent.Parent.Parent:WaitForChild("StatTree")
local TreeCopy = require(StatTree:WaitForChild("TreeCopy"))
local TreeView = require(StatTree:WaitForChild("TreeView"))
local RadialView = require(StatTree:WaitForChild("RadialView"))

return {
	title = TreeCopy.title,
	accent = "button", -- the old theme's violet; the pass 7 shell reads `feature`
	feature = "skills",
	icon = "star",
	icon7 = "skills",
	coinPlate = false, -- the header carries the skill point plate; on phones the coin plate stands down (QA N10)
	watch = {} :: { string },
	-- pass 11: Skills is one full-screen tree (Client/StatTree/RadialView), not a window. Panels.open hands over here;
	-- `render` stays only as the old tabbed board, should anything still mount the panel directly.
	takeover = function(args: any)
		RadialView.open(if type(args) == "table" and type(args.branch) == "string" then args.branch else nil)
	end,
	takeoverOpen = function(): boolean
		return RadialView.isOpen()
	end,
	render = function(content: Instance, api: any, args: any)
		TreeView.mount(content, api, args)
	end,
}
