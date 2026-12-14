--!strict
-- Pass 9 codes (docs/retention9.md R8). Server-side only in effect: the client never sees this table's rewards before
-- a redeem, and the server is the only one that pays. Schema.validateCodes checks it.
--
-- code       what players type. Upper-case letters and digits only (the box upper-cases and drops spaces).
-- reward     kind "Coins" (gateFraction = share of the player's next gate), "LuckBoost" (minutes), or "Egg" (pod =
--            an egg id or "CurrentIsland": a free pod now). Never anything sold for Robux.
-- expiresAt  optional, os.time() (UTC) after which the code stops working.
-- minStage   optional, the highest stage order the player must have reached.
-- Each player can redeem each code once (PlayerData.codesRedeemed).
--
-- TODO(Cameron): rename the two launch codes before they are posted (group shout, Friday update, creators).
-- TODO(econ): reward sizes from the economy budget helper once it is on main.

return {
	{ code = "SPLATLAUNCH", reward = { kind = "Coins", gateFraction = 0.25 }, expiresAt = 1801440000 }, -- 1 Feb 2027 00:00 UTC
	{ code = "TAMETIME", reward = { kind = "LuckBoost", minutes = 15 } },
}
