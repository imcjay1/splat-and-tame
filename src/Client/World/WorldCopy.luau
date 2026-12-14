--!strict
-- The few player-facing strings the World client scripts draw themselves (ProximityPrompt text).
-- Plain English, ASCII only. Interface may move these into UI/Copy.luau; until then they live here.

return {
	gateAction = "Open gate",
	gateObject = "{name}",
	chestAction = "Open chest",
	chestObject = "Paint Chest",
	-- pass 9 hub: H_WayPost signpost boards (hub.json role waypost:<upper>:<lower>)
	signs = {
		Bridge = "Puff Bridge",
		Plaza = "Plaza",
		Shop = "Pod Shop",
		Plots = "Home Plots",
		Portals = "Portals",
	},
	-- pass 9 hub: the sign over each pen ({name} = the owner's display name, {rate} = coins per second)
	penOwner = "{name}'s Pen",
	penYours = "Your Pen",
	penRate = "+{rate} / sec",
	penFree = "Free Plot",
	plotUpgraded = "Plot upgraded!",
	-- pass 9 hub: the Kaizen Games group board in the plaza ({luck} = Config.Boosts.group.luck as a whole percent)
	groupBoardTitle = "Join Kaizen Games",
	groupBoardBody = "+{luck}% luck for ever and a free Prism Pod",
	groupBoardMember = "Thanks for joining! +{luck}% luck",
	groupBoardNeutral = "Kaizen Games", -- the board while the group perk is off (Config.Boosts.group.groupId 0): no perk text
	groupBoardAction = "Join",
	groupBoardObject = "Kaizen Games",
}
