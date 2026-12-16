--!strict
-- Player-facing words the blaster shows in the world. The text itself lives in the UI copy tables
-- (AGENTS.md: strings the player sees live in src/Client/UI); this only hands it to the blaster.

local Copy = require(script.Parent.Parent.UI.Copy)

return {
	dodged = Copy.combat.dodged,
	crit = Copy.combat.crit,
	newSpecies = Copy.combat.newSpecies,
	teamTame = Copy.combat.teamTame,
	comboStep = Copy.combat.comboStep,
	comboLabel = Copy.combat.comboLabel,
	comboCoins = Copy.combat.comboCoins,
	bossAlpha = Copy.combat.bossAlpha,
	bossPercent = Copy.combat.bossPercent,
	render = Copy.render,
}
