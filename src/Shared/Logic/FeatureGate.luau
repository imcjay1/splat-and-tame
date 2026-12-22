--!strict
-- Pass 11 FeatureGate (docs/ftue11.md): the single source of truth for what a player can SEE. Every feature lists its
-- unlock rule and its reveal (a big icon, a short demo and at most four words). Until a feature is unlocked, every
-- HUD button, rail entry, panel tab, world prompt and stand for it is ABSENT: not greyed out, not padlocked.
-- Pure: no requires, no Roblox globals, so the server, the client and Lune share it.
--
-- Shared contract (pass11_master.md):
--   FeatureGate.isUnlocked(data, featureId)   data = PlayerData or the client state (highestStage, level,
--                                              stats.tames, onboarding)
--   FeatureGate.list()                         every feature, in unlock order
--   FeatureGate.get(featureId), FeatureGate.reveal(featureId), FeatureGate.register(def)
--   FeatureGate.hud[slotId]                    the feature behind each HUD slot ("always" = never hidden)
--   FeatureGate.prompts[gateId], .panels[name] the same for world prompts and panels (promptVisible, panelAllowed)
--   FeatureGate.tutorialDone(data)             the wordless tutorial is over: reveal cards and the reward queue run
--   FeatureGate.earlyPhase(data)               the first-session phase (tutorial through stage 3): every on-screen
--                                              line is icons and numbers (UI/EarlyCopy, tests/qa11c_wordless)
--
-- Rules mirror Config.Unlocks where a feature exists there (tests/featuregate11.spec.luau pins them equal), so the
-- server's padlock attribute and this module always agree. `tutorial = true` also waits for the tutorial.
-- Other builders register their own features here: W4 "skilltree", W3 "luck_odds", W5 "map_pins".

export type Rule = { stage: number?, level: number?, tames: number?, tutorial: boolean? }
export type Reveal = {
	icon: string, -- an Icons7 key
	words: string, -- at most four words, no sentences
	demo: string, -- "tap" | "pulse" | "spin" | "fly" | "grow" | "coins" (RevealCard draws them)
}
export type Feature = { id: string, rule: Rule, reveal: Reveal, surfaces: { string }, aliasOf: string? }

local FeatureGate = {}

FeatureGate.MAX_WORDS = 4
FeatureGate.DEMOS = { tap = true, pulse = true, spin = true, fly = true, grow = true, coins = true } :: { [string]: boolean }

-- The tutorial is the first stretch of the onboarding flow: tame, cross, tame more, first upgrade, open the first gate.
-- It is over once the second stage is open (Config.Onboarding step OpenGate) or the player skipped the flow.
FeatureGate.TUTORIAL_END_STAGE = 2

-- first10 (22 Dec): opening the first gate used to bring five HUD buttons at once. They come at most two a gate now:
-- gate 1 Quests and Skills (the tutorial points at them), 2 Pets and Index, 3 Shop and Daily, 4 Map and Goals, 5 Medals.
-- tests/first10.spec.luau holds that.
local features: { Feature } = {
	-- the tutorial's own tools: the first stand appears with the first tame
	{ id = "StandFireRate", rule = { tames = 1 }, reveal = { icon = "stat_firerate", words = "Shoot faster", demo = "pulse" }, surfaces = { "stand" } },
	{ id = "Index", rule = { stage = 3 }, reveal = { icon = "index", words = "Collect them all", demo = "fly" }, surfaces = { "hud:index" } },
	{ id = "Shop", rule = { stage = 4 }, reveal = { icon = "shop", words = "Boosts and more", demo = "tap" }, surfaces = { "hud:shop" } },
	{ id = "Goals", rule = { stage = 5 }, reveal = { icon = "goals", words = "Goals win prizes", demo = "coins" }, surfaces = { "hud:goals" } },
	{ id = "StandPaint", rule = { stage = 2 }, reveal = { icon = "stat_paint", words = "Bigger splats", demo = "grow" }, surfaces = { "stand" } },
	{ id = "OfflineEarnings", rule = { stage = 2 }, reveal = { icon = "clock", words = "Earn while away", demo = "coins" }, surfaces = { "pen board chip" } },
	{ id = "Quests", rule = { stage = 2 }, reveal = { icon = "quests", words = "Quests give prizes", demo = "tap" }, surfaces = { "hud:quests" } },
	{ id = "StatTree", rule = { level = 3, tutorial = true }, reveal = { icon = "skills", words = "Pick new powers", demo = "grow" }, surfaces = { "hud:skills" } },
	{ id = "Achievements", rule = { stage = 6 }, reveal = { icon = "medal", words = "Earn medals", demo = "spin" }, surfaces = { "hud:achievements" } },
	{ id = "Pets", rule = { stage = 3 }, reveal = { icon = "pets", words = "Pets fight with you", demo = "fly" }, surfaces = { "hud:pets" } },
	{ id = "StandRange", rule = { stage = 3 }, reveal = { icon = "stat_range", words = "Reach further", demo = "grow" }, surfaces = { "stand" } },
	{ id = "PetUpgrade", rule = { stage = 4 }, reveal = { icon = "pet_level", words = "Level up pets", demo = "grow" }, surfaces = { "pets panel" } },
	{ id = "StandPen", rule = { stage = 4 }, reveal = { icon = "pen", words = "Bigger pen", demo = "grow" }, surfaces = { "stand" } },
	{ id = "DailyGift", rule = { stage = 4 }, reveal = { icon = "daily", words = "Free daily gift", demo = "coins" }, surfaces = { "hud:daily", "daily gift chest" } },
	{ id = "StandPetRange", rule = { stage = 5 }, reveal = { icon = "stat_range", words = "Pets reach further", demo = "grow" }, surfaces = { "stand" } },
	{ id = "StandPetPower", rule = { stage = 5 }, reveal = { icon = "stat_petpower", words = "Stronger pets", demo = "pulse" }, surfaces = { "stand" } },
	{ id = "EggShop", rule = { stage = 5 }, reveal = { icon = "egg", words = "Hatch eggs", demo = "spin" }, surfaces = { "hub egg stands", "stage altars" } },
	{ id = "TravelMap", rule = { stage = 5 }, reveal = { icon = "map", words = "Travel anywhere", demo = "fly" }, surfaces = { "hud:map" } },
	{ id = "RushQuests", rule = { stage = 6 }, reveal = { icon = "rush", words = "Rush quests", demo = "pulse" }, surfaces = { "quest panel Rush row" } },
	{ id = "Fusion", rule = { stage = 8 }, reveal = { icon = "fuse", words = "Fuse pets", demo = "spin" }, surfaces = { "pets panel Fuse tab", "Fusion Forge" } },
	{ id = "WeeklyQuests", rule = { stage = 10 }, reveal = { icon = "weekly", words = "Weekly quests", demo = "tap" }, surfaces = { "quest panel Weekly tab" } },
	{ id = "MakeShiny", rule = { stage = 12 }, reveal = { icon = "shiny", words = "Make it shiny", demo = "spin" }, surfaces = { "Fuse tab Make Shiny" } },
	{ id = "MakeGold", rule = { stage = 21 }, reveal = { icon = "golden", words = "Make it gold", demo = "spin" }, surfaces = { "Fuse tab Make Gold" } },
	{ id = "Rebirth", rule = { stage = 36 }, reveal = { icon = "rebirth", words = "Rebirth for more", demo = "spin" }, surfaces = { "hud:rebirth", "rebirth stand" } },
	-- pass 11 contract ids for the parallel builders (W3 luck odds panel, W4 one-page tree, W5 map pins)
	{ id = "luck_odds", rule = { stage = 4, tames = 6 }, reveal = { icon = "stat_luck", words = "Your lucky odds", demo = "spin" }, surfaces = { "luck odds panel" } },
	{ id = "skilltree", aliasOf = "StatTree", rule = { level = 3, tutorial = true }, reveal = { icon = "skills", words = "Pick new powers", demo = "grow" }, surfaces = { "skill tree screen" } },
	{ id = "map_pins", aliasOf = "TravelMap", rule = { stage = 5 }, reveal = { icon = "map", words = "Find eggs and stands", demo = "fly" }, surfaces = { "map panel pins" } },
	-- pass 11 island11: the island portal on the summit (stage 20): its buy card and its guidance beam
	{ id = "island_portal", rule = { stage = 20 }, reveal = { icon = "island", words = "Portal to new islands", demo = "fly" }, surfaces = { "summit island portal", "hub island arches" } },
}

local byId: { [string]: Feature } = {}
for _, f in features do
	byId[f.id] = f
end

-- Every HUD slot id and the feature that shows it. "always" = never hidden (Settings and the Players list are the
-- player's way out). A slot that is not listed here is hidden (tests pin that every slot is listed).
FeatureGate.hud = {
	quests = "Quests", pets = "Pets", skills = "StatTree", index = "Index", shop = "Shop", map = "TravelMap",
	daily = "DailyGift", goals = "Goals", rebirth = "Rebirth", achievements = "Achievements",
	settings = "always", players = "always",
} :: { [string]: string }

-- spawn11: every kind of world prompt and the feature that shows it ("always" = never hidden, "tutorial" = once the
-- wordless tutorial is over). PromptUi.style takes one of these ids; a prompt with no id, or an id not listed, never
-- shows (tests/spawn11.spec.luau reads every ProximityPrompt in src).
FeatureGate.prompts = {
	EggStand = "EggShop", EggAltar = "EggShop", DailyGiftChest = "DailyGift", RebirthStand = "Rebirth", IndexBoard = "Index",
	SkillShrine = "StatTree", FusionForge = "Fusion", LuckStand = "luck_odds",
	GroupBoard = "tutorial", PlayerCard = "tutorial", PaintNest = "tutorial",
	StageGate = "always", StageChest = "always",
	StorePodium = "Shop", -- robux12: the hub's store podiums (UI/Store/Podiums)
} :: { [string]: string }

-- spawn11: every panel and the feature behind it. Panels.open refuses a locked one whoever asks (a prompt, a toast,
-- the goal card), and until the tutorial is over only the "always" ones open: no tutorial step uses a panel.
FeatureGate.panels = {
	quests = "Quests", pets = "Pets", skills = "StatTree", index = "Index", shop = "Shop", map = "TravelMap",
	daily = "DailyGift", goals = "Goals", rebirth = "Rebirth", achievements = "Achievements",
	eggs = "EggShop", stageEgg = "EggShop", nest = "tutorial", profile = "tutorial", offline = "tutorial", unlock = "tutorial",
	settings = "always", more = "always",
} :: { [string]: string }

local function num(v: any, default: number): number
	return if type(v) == "number" and v == v then v else default
end

-- The tutorial is over: the second stage is open, the flow is finished or was skipped.
function FeatureGate.tutorialDone(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	if num(data.highestStage, 1) >= FeatureGate.TUTORIAL_END_STAGE then
		return true
	end
	local ob = data.onboarding
	return type(ob) == "table" and ob.done == true
end

-- Pass 11 QA3: the wordless first-session phase runs past the tutorial, until stage EARLY_END_STAGE opens (stage 3
-- is the last early one) or the player has rebirthed. Toasts, the goal card, the gate chip and the stage strip keep
-- to icons and numbers (at most two words) while it lasts.
FeatureGate.EARLY_END_STAGE = 4
function FeatureGate.earlyPhase(data: any): boolean
	if type(data) ~= "table" then
		return true
	end
	if num(data.rebirths, 0) > 0 then
		return false
	end
	return num(data.highestStage, 1) < FeatureGate.EARLY_END_STAGE
end

function FeatureGate.ruleHolds(rule: Rule, data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	local tames = if type(data.stats) == "table" then num(data.stats.tames, 0) else 0
	if rule.stage ~= nil and num(data.highestStage, 1) < rule.stage then
		return false
	end
	if rule.level ~= nil and num(data.level, 1) < rule.level then
		return false
	end
	if rule.tames ~= nil and tames < rule.tames then
		return false
	end
	if rule.tutorial == true and not FeatureGate.tutorialDone(data) then
		return false
	end
	return true
end

-- An unknown feature id is locked (a typo never shows something early). "always" is always open.
function FeatureGate.isUnlocked(data: any, featureId: string): boolean
	if featureId == "always" then
		return true
	elseif featureId == "tutorial" then
		return FeatureGate.tutorialDone(data)
	end
	local f = byId[featureId]
	if f == nil then
		return false
	end
	return FeatureGate.ruleHolds(f.rule, data)
end

-- Is the HUD slot `slotId` shown? Unlisted slots never show.
function FeatureGate.hudVisible(data: any, slotId: string): boolean
	local id = FeatureGate.hud[slotId]
	if id == nil then
		return false
	end
	return FeatureGate.isUnlocked(data, id)
end

-- May the world prompt of kind `gateId` show? No id, or one that is not listed: never.
function FeatureGate.promptVisible(data: any, gateId: string?): boolean
	local id = if gateId then FeatureGate.prompts[gateId] else nil
	return id ~= nil and FeatureGate.isUnlocked(data, id)
end

-- May panel `name` open? A panel that is not listed never opens.
function FeatureGate.panelAllowed(data: any, name: string): boolean
	local id = FeatureGate.panels[name]
	if id == nil then
		return false
	end
	return id == "always" or (FeatureGate.tutorialDone(data) and FeatureGate.isUnlocked(data, id))
end

function FeatureGate.get(featureId: string): Feature?
	return byId[featureId]
end

function FeatureGate.reveal(featureId: string): Reveal?
	local f = byId[featureId]
	return if f then f.reveal else nil
end

-- The id a feature's reveal is recorded under (an alias shares its target's reveal: one card, not two).
function FeatureGate.canonical(featureId: string): string
	local f = byId[featureId]
	return if f and f.aliasOf then f.aliasOf else featureId
end

-- Pass 11 QA2: the features to reveal when the open set moves from `before` to `now` (aliases ride on their base).
-- Every feature, the ones Config.Unlocks also announces from the server included (the Skills button appeared at
-- level 3 with no reveal card): the client is the one place sure to see each change; Announce makes it one card.
function FeatureGate.newlyOpen(before: { [string]: boolean }, now: { [string]: boolean }): { string }
	local out: { string } = {}
	for _, f in features do
		if now[f.id] and not before[f.id] and f.aliasOf == nil then
			table.insert(out, f.id)
		end
	end
	return out
end

function FeatureGate.list(): { Feature }
	return table.clone(features)
end

-- Words in a reveal line.
function FeatureGate.wordCount(s: string): number
	local n = 0
	for _ in string.gmatch(s, "%S+") do
		n += 1
	end
	return n
end

-- Another builder adds (or replaces) a feature. Refused when the reveal breaks the rules; returns ok and a reason.
function FeatureGate.register(def: Feature): (boolean, string?)
	if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
		return false, "id"
	end
	local r = def.reveal
	if type(r) ~= "table" or type(r.icon) ~= "string" or type(r.words) ~= "string" then
		return false, "reveal"
	end
	if FeatureGate.wordCount(r.words) > FeatureGate.MAX_WORDS then
		return false, "words"
	end
	if not FeatureGate.DEMOS[r.demo] then
		return false, "demo"
	end
	local old = byId[def.id]
	byId[def.id] = def
	if old then
		local at = table.find(features, old)
		if at then
			features[at] = def
		end
	else
		table.insert(features, def)
	end
	return true, nil
end

-- Features newly unlocked between two snapshots (the reveal queue's input), in list order, aliases left out.
function FeatureGate.newlyUnlocked(before: any, after: any): { string }
	local out = {}
	for _, f in features do
		if f.aliasOf == nil and not FeatureGate.isUnlocked(before, f.id) and FeatureGate.isUnlocked(after, f.id) then
			table.insert(out, f.id)
		end
	end
	return out
end

-- Features open in `data` whose reveal has not been seen (`seen` = PlayerData.unlockSeen or the session's set):
-- what a returning player is shown once the tutorial is over. Aliases left out.
function FeatureGate.pendingReveals(data: any, seen: { [string]: any }?): { string }
	local out = {}
	if not FeatureGate.tutorialDone(data) then
		return out
	end
	local s = seen or {}
	for _, f in features do
		if f.aliasOf == nil and FeatureGate.isUnlocked(data, f.id) and not s[f.id] then
			table.insert(out, f.id)
		end
	end
	return out
end

return FeatureGate
