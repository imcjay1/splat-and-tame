--!strict
-- The few player-facing strings the World client scripts draw themselves (ProximityPrompt text).
-- Plain English, ASCII only. Interface may move these into UI/Copy.luau; until then they live here.

return {
	gateAction = "Open gate",
	gateObject = "{name}",
	chestAction = "Open chest",
	chestObject = "Paint Chest",
	-- isle5: the name plate on each pet stage ({name} = the owner's display name, {rate} = coins per second)
	penOwner = "{name}'s Pets",
	penYours = "Your Pets",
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
