--!strict
-- Pass 9 retention boosts (docs/retention9.md R2, R4, R6, R8). Pure data; Schema.validateBoosts checks it.
-- Amounts are first guesses sized against the existing boosts (invite double, Luck Boost, milestone shares).
-- TODO(econ): fold these into the economy budget helper (src/Shared/Logic/EconBudget, branch econ/pacing9) once it is
-- on main; until then the economy builder tunes them here.

local Boosts = {
	-- R2 Friends Together: per Roblox friend in the same server, capped. Coins add into the standing bonus bracket
	-- (x (1 + pets + tree + streak + sets + friends)); luck multiplies in, and the global luck cap still applies.
	friends = {
		coinsPerFriend = 0.10,
		luckPerFriend = 0.05,
		maxFriends = 3,
		retrySeconds = 5, -- one retry of a failed IsFriendsWith check
	},

	-- R4 Kaizen Games group perk. groupId 0 turns the whole perk off (no luck, no pod, no Settings row).
	-- TODO(Cameron): set groupId to the Kaizen Games Roblox group id before publishing.
	group = {
		groupId = 0,
		luck = 0.05, -- +5% luck for ever while a member
		pod = "PrismPod", -- one free pod, once per account (an egg id, or "CurrentIsland")
		checkCooldownSeconds = 10, -- the "Check again" button (also the CheckGroup remote's rate limit)
	},

	-- R4 the one favourite prompt: once per account, after the first gate opens (highestStage reaches afterStage),
	-- a few seconds after the gate moment has left the screen. No reward is tied to it (Roblox rules).
	favourite = {
		afterStage = 2,
		delaySeconds = 6,
	},

	-- R6 welcome-back boost: away at least minDaysAway (by lastOnlineAt) gets double coins (the invite x2, never
	-- stacked past it) for doubleMinutes and a free pod; at most once per cooldownDays.
	comeback = {
		minDaysAway = 2,
		doubleMinutes = 20,
		pod = "CurrentIsland",
		cooldownDays = 7,
	},

	-- R8 codes (the code table is Config/Codes): server-side attempt limits on top of the remote's own rate limit.
	codes = {
		maxLength = 20,
		maxFailures = 5, -- wrong codes in failWindowSeconds before the box locks
		failWindowSeconds = 600,
		lockSeconds = 600,
	},
}

return Boosts
