--!strict
-- Movement tuning (14 Dec, owner: "Allow players to sprint, and have a auto run for phone and tablet players, moving
-- around at the moment is very slow across the entire bridge during tutorial"). The server writes Humanoid.WalkSpeed
-- from these (src/Server/World/WalkSpeed); the client reads them for input, the camera kick and the touch buttons.
--
-- Walk speed = baseWalkSpeed x (1 + Speed pet buff, capped by Pets.caps.Speed) x (sprintMultiplier while sprinting),
-- then clamped to [minWalkSpeed, maxWalkSpeed]. No stamina: the game is for kids, sprint lasts as long as it is held.

export type Movement = {
	baseWalkSpeed: number,
	sprintMultiplier: number,
	bridgeMultiplier: number,
	minWalkSpeed: number,
	maxWalkSpeed: number,
	sprintFovKick: number,
	sprintFovSeconds: number,
	sprintDust: boolean,
	padLatchIdleSeconds: number,
	sendInterval: number,
	shiftLockKeys: string,
	autoRun: { wallSeconds: number, wallSpeedFraction: number, stickDeadzone: number },
	sanity: {
		intervalSeconds: number,
		slackFactor: number,
		slackStuds: number,
		skipVerticalStuds: number,
		skipJumpStuds: number,
		strikesToLog: number,
		logCooldownSeconds: number,
	},
	touchButton: { tilePt: number, minPt: number, jumpGapPt: number, breatheSeconds: number },
}

local Movement: Movement = {
	baseWalkSpeed = 20, -- studs/s (Roblox's default is 16): Plot1 spawn to Meadow_01 drops from 16.3 s to 13.1 s
	sprintMultiplier = 1.5, -- 30 studs/s sprinting with no pets: the same walk in 8.7 s
	bridgeMultiplier = 1.5, -- on the island bridges (ring12): 256 studs from the hub's edge in 8.5 s walking, 5.7 s sprinting
	minWalkSpeed = 8,
	maxWalkSpeed = 45, -- hard cap after every multiplier (20 x 1.4 max Speed pets x 1.5 sprint = 42)

	sprintFovKick = 6, -- degrees added to the camera while sprinting and moving
	sprintFovSeconds = 0.25, -- the kick eases in and out over about this long
	sprintDust = true, -- a light puff at the feet while sprinting on the ground (off with Low effects)

	padLatchIdleSeconds = 0.4, -- gamepad: an L3 click sprints until the stick has rested this long
	sendInterval = 0.25, -- client: at most one SetSprint every this many seconds (the remote allows 5/s)
	-- PC: LeftShift is sprint, so Roblox's shift lock moves to these keys (it was LeftShift,RightShift)
	shiftLockKeys = "LeftControl,RightShift",

	autoRun = {
		wallSeconds = 1.0, -- auto-run stops after the character has been blocked this long
		wallSpeedFraction = 0.25, -- "blocked": grounded and moving slower than this share of WalkSpeed
		stickDeadzone = 0.15, -- move-vector length that counts as the player steering
	},

	-- Server speed sanity check: logs only, never kicks or corrects (an over-limit sample is often lag or a push).
	sanity = {
		intervalSeconds = 1,
		slackFactor = 1.6, -- allowed horizontal distance per sample = sprint speed x this x dt + slackStuds
		slackStuds = 8,
		skipVerticalStuds = 6, -- a sample that rose or fell more than this (bounce pads, falls) is ignored
		skipJumpStuds = 80, -- and so is one that jumped further than this (teleports, travel)
		strikesToLog = 3, -- consecutive over-limit samples before one log line
		logCooldownSeconds = 30,
	},

	-- Touch sprint and auto-run tiles (design note docs/ui_polish8.md): square ink-plate HUD tiles stacked above the jump
	-- keep-out (Theme7.keepOut.touchJump, 180 x 180), never inside it. Gaps between tiles and to other HUD elements are
	-- Theme7.spacing's tileGap and hudGap; on PC there are no on-screen buttons.
	touchButton = {
		tilePt = 56, -- screen pt (Theme7.touch.comfortable)
		minPt = 48, -- shrinks in 4 pt steps to this (Theme7.touch.min) only where the HUD leaves too little room
		jumpGapPt = 12, -- the drawn tile's bottom to the jump keep-out
		breatheSeconds = 1, -- "on": the orange face breathes, 1 s each way (a 2 s cycle)
	},
}

return Movement
