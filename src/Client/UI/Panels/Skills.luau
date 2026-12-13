--!strict
-- Skills: the stat tree (pass 4). The panel host gives the window, the four branch tabs and the connected swap
-- between them; the screen itself lives with the rest of the feature in Client/StatTree (TreeView).
-- Registered in Panels/init.luau as `skills` (the HUD slot id and the name TreeController opens).
-- `watch` is empty on purpose: the view listens for changes itself and updates in place, so a purchase animates
-- instead of the host rebuilding the whole tree under it.

local StatTree = script.Parent.Parent.Parent:WaitForChild("StatTree")
local TreeCopy = require(StatTree:WaitForChild("TreeCopy"))
local TreeView = require(StatTree:WaitForChild("TreeView"))

return {
	title = TreeCopy.title,
	accent = "button",
	icon = "star",
	watch = {} :: { string },
	tabs = function(api: any): { string }
		local labels: { string } = {}
		for _, id in api.config.StatTree.branches do
			local b = TreeCopy.branches[id]
			table.insert(labels, if b then b.name else id)
		end
		return labels
	end,
	render = function(content: Instance, api: any, _args: any)
		TreeView.mount(content, api)
	end,
}
