--!strict
-- Player-facing text for the pass 9 retention boosts (docs/retention9.md R2, R4, R6, R8): the HUD boost chip, the
-- Settings rows (codes, group), the welcome-back card's boost row, the friends tip and the favourite prompt.
-- The server's Notify toasts for these (FriendsBonusUp, GroupPerk, ComebackBoost) are in Copy.toasts.
-- Plain English, no emojis. {name} placeholders are filled with Copy.render.

return {
	-- HUD chip (one short line each; the chip shows the strongest and a "+N" for the rest)
	chip = {
		comeback = "2x coins {time}",
		friends = "{n} {n|friend|friends}: +{coins}% coins",
		friendsShort = "Friends +{coins}%",
		group = "Group +{luck}% luck",
		more = "+{n}",
	},
	-- the first time a friends bonus could matter (after the tutorial): one coach tip
	friendsTip = "Play with friends for bonus coins",

	-- welcome-back card row
	comebackRow = "2x coins for {minutes} minutes and a free pod",

	-- Settings: codes
	codesTitle = "Codes",
	codesBody = "Codes come from the Kaizen Games group and the Friday updates.",
	codesPlaceholder = "Type a code",
	codesRedeem = "Redeem",
	codesOk = {
		Coins = "Code redeemed: {coins} coins",
		LuckBoost = "Code redeemed: luck boost for {minutes} minutes",
		Egg = "Code redeemed: a free pod",
	},
	codesError = {
		Invalid = "That code does not work",
		Expired = "That code has expired",
		AlreadyRedeemed = "You already used that code",
		TooEarly = "That code opens later in the game",
		TooManyTries = "Too many tries. Wait {minutes} {minutes|minute|minutes}.",
		RateLimited = "One moment, then try again",
		NotReady = "Codes are not ready yet. Try again soon.",
		Empty = "Type a code first",
	},

	-- Settings: Kaizen Games group (hidden while Config.Boosts.group.groupId is 0)
	groupTitle = "Kaizen Games group",
	groupBody = "Join the group for +{luck}% luck for ever and a free Prism Pod.",
	groupMember = "Group member: +{luck}% luck",
	groupJoin = "Join",
	groupCheck = "Check again",
	groupNotYet = "Not in the group yet",

	-- Settings: the invite card's extra line
	inviteFriendsLine = "Each friend in your server adds +{coins}% coins.",
}
