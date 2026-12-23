--!strict
-- Exact analytics names and fields. Orchestrator-owned; Monetisation and analytics implements
-- the logging in src/Server/Analytics using Roblox AnalyticsService. Pure module.
--
-- Mapping to AnalyticsService:
--   Funnel   -> LogOnboardingFunnelStepEvent(player, step, name)   (each step once per player, in order)
--   Economy  -> LogEconomyEvent(player, flowType, "Coins", amount, endingBalance, transactionType, itemSku)
--   Custom   -> LogCustomEvent(player, name, value, customFields)   (max 3 custom fields, Custom01..03)
--   Progression -> LogProgressionEvent for island reach and rebirth
-- Nothing personal is logged beyond what AnalyticsService adds itself.

local Analytics = {}

-- Onboarding funnel. Targets come from the plan's first-three-minutes script.
-- clientReported = the client sends it through the TutorialStep remote; else the server logs it.
Analytics.Funnel = {
	{ step = 1, name = "Joined", clientReported = false },
	{ step = 2, name = "DataLoaded", clientReported = false },
	{ step = 3, name = "FirstShot", clientReported = false },
	{ step = 4, name = "FirstHit", clientReported = false },
	{ step = 5, name = "FirstTame", clientReported = false, targetSeconds = 20 },
	{ step = 6, name = "FirstIncome", clientReported = false, targetSeconds = 60 },
	{ step = 7, name = "GoalCardSeen", clientReported = true },
	-- 22 Dec: the first upgrade now comes before the bridge, the third tame after it (the mark only ever goes up)
	{ step = 8, name = "FirstUpgrade", clientReported = false, targetSeconds = 120 },
	{ step = 9, name = "ThirdTame", clientReported = false },
	-- World spec 7.5: was SecondIslandUnlocked; now fires when Meadow_03 (Mushroom Hollow) opens.
	{ step = 10, name = "Stage3Unlocked", clientReported = false, targetSeconds = 180 },
	{ step = 11, name = "FiveMinutesPlayed", clientReported = false, targetSeconds = 300 },
	{ step = 12, name = "PenFull", clientReported = false },
	{ step = 13, name = "FirstFlockTame", clientReported = false },
	{ step = 14, name = "TenMinutesPlayed", clientReported = false },
	-- 12 Dec retention funnel. These can happen in any order, so they are NOT part of the persisted high-water
	-- mark (PlayerData.funnelStep): `once = "firsts"` means each is logged once per player ever, tracked in
	-- PlayerData.firsts. Steps 15 to 23.
	{ step = 15, name = "FirstPetEquip", clientReported = false, once = "firsts" },
	{ step = 16, name = "FirstChestFound", clientReported = false, once = "firsts" },
	{ step = 17, name = "FirstAlphaTamed", clientReported = false, once = "firsts" },
	{ step = 18, name = "FirstGliderFlight", clientReported = false, once = "firsts" },
	{ step = 19, name = "Island2Reached", clientReported = false, once = "firsts" },
	{ step = 20, name = "Island3Reached", clientReported = false, once = "firsts" },
	{ step = 21, name = "Island4Reached", clientReported = false, once = "firsts" },
	{ step = 22, name = "FirstRebirth", clientReported = false, once = "firsts" },
	{ step = 23, name = "FirstQuestClaimed", clientReported = false, once = "firsts" },
}

-- Economy events (flowType Source or Sink, transactionType = Events.CoinReason value).
Analytics.Economy = {
	currency = "Coins",
	-- Source reasons are logged at most once per 60 s per player per reason, summed,
	-- because PenIncome ticks every second.
	batchedSources = { PenIncome = true, Offline = false },
	batchSeconds = 60,
}

-- Custom events. fields = names of Custom01..03 in order. value = the numeric value field.
Analytics.Custom = {
	Tame = { value = "rarityRank", fields = { "creatureId", "rarity", "finish" }, clientReported = false,
		notes = "Every tame. rarityRank: Common 1 .. Secret 7." },
	CinematicShown = { value = "seconds", fields = { "rarity" }, clientReported = true },
	CinematicSkipped = { value = "secondsWatched", fields = { "rarity" }, clientReported = true },
	OfferShown = { value = "minutesPlayed", fields = { "offerId", "reason" }, clientReported = true },
	OfferClicked = { value = "minutesPlayed", fields = { "offerId" }, clientReported = true },
	PurchaseCompleted = { value = "robux", fields = { "productId", "kind", "source" }, clientReported = false,
		notes = "robux12: source = the door the purchase came through (StorePrompt.source), \"roblox\" when bought on Roblox's own shop or page. A free trial never logs one." },
	-- robux12 store (docs/robux12.md H)
	StoreItemSeen = { value = "position", fields = { "itemId", "source" }, clientReported = true,
		notes = "A card came on screen for the first time this visit to the store. position = its place on the shelf." },
	StoreItemOpened = { value = "minutesPlayed", fields = { "itemId", "source" }, clientReported = true,
		notes = "The item page or the odds page was opened." },
	StorePromptShown = { value = "dashboardPrice", fields = { "itemId", "source" }, clientReported = false,
		notes = "The Roblox prompt was asked for. The price is the dashboard price, not the player's own." },
	StorePromptClosed = { value = "dashboardPrice", fields = { "itemId", "outcome", "source" }, clientReported = false,
		notes = "outcome = bought | cancelled. For a pass, bought includes the start of a free trial (see PassTrial)." },
	StoreGrantFailed = { value = "one", fields = { "itemId", "reason" }, clientReported = false,
		notes = "Must stay at 0. reason = Invalid (no grant defined) or SaveLate (granted, but the save was not confirmed in time; Roblox asks again)." },
	OfferAnswered = { value = "minutesPlayed", fields = { "offerId", "reason", "answer" }, clientReported = true,
		notes = "answer = buy | no | left (the card left by itself)." },
	PassTrial = { value = "one", fields = { "passId", "event" }, clientReported = false, notes = "event = started | ended." },
	PodPull = { value = "pullNumber", fields = { "creatureId", "order" }, clientReported = false,
		notes = "One animal out of the premium pod. order = chance | fixed (a player who may not buy random items)." },
	GiftSent = { value = "one", fields = { "passId" }, clientReported = false },
	Rebirth = { value = "rebirths", fields = {}, clientReported = false },
	DailyGiftClaimed = { value = "streakDay", fields = {}, clientReported = false },
	OfflineClaimed = { value = "coins", fields = { "hoursAway" }, clientReported = false },
	EggBought = { value = "price", fields = { "eggId" }, clientReported = false },
	FlockJoined = { value = "tames", fields = {}, clientReported = false, notes = "Logged at FlockEnded if the player tamed at least one." },
	-- Pass 4 (13 Dec)
	OnboardingStep = { value = "step", fields = { "stepId" }, clientReported = false },
	FeatureUnlocked = { value = "playerLevel", fields = { "featureId" }, clientReported = false },
	NodeBought = { value = "rank", fields = { "nodeId" }, clientReported = false },
	PetFused = { value = "star", fields = { "creatureId", "action" }, clientReported = false },
	PetUpgraded = { value = "petLevel", fields = { "creatureId" }, clientReported = false },
	RushDone = { value = "coins", fields = {}, clientReported = false },
	LevelUp = { value = "level", fields = {}, clientReported = false },
	IndexOpened = { value = "entries", fields = {}, clientReported = true },
	ShopOpened = { value = "minutesPlayed", fields = { "source" }, clientReported = true },
	UiSizeChanged = { value = "factor", fields = { "size" }, clientReported = true,
		notes = "pass 9 devices: the Settings UI size option. factor = 90, 100 or 115 (percent); size = small, normal or large." },
	SessionEnd = { value = "minutes", fields = { "tames", "funnelStep", "bucket" }, clientReported = false,
		notes = "bucket = the session length bucket label (12 Dec), see SessionBucket." },
	SessionAlone = { value = "secondsAlone", fields = { "serverPlayers", "bucket" }, clientReported = false,
		notes = "Pass 10. Logged with SessionEnd (SessionEnd already uses all three custom fields, so the two new numbers ride on this twin event): value = seconds the player was the only one in the server this session, serverPlayers = players in the server at the end, bucket = the session length bucket label." },
	BusierOfferShown = { value = "players", fields = { "secondsAlone" }, clientReported = false,
		notes = "Pass 10. The busier-server offer card was sent. value = players in the target server." },
	BusierOfferJoin = { value = "players", fields = { "secondsAlone" }, clientReported = false,
		notes = "Pass 10. The player chose Join and the teleport started. value = players in the target server." },
	BusierOfferStay = { value = "stays", fields = { "secondsAlone" }, clientReported = false,
		notes = "Pass 10. The player chose Stay. value = Stay answers so far (2 turns the offer off for good)." },
	SessionBucket = { value = "bucketMinutes", fields = { "bucket" }, clientReported = false,
		notes = "12 Dec. Logged live when a session first passes each of Analytics.SessionBuckets (so a crash or a closed tab still counts), once per bucket per session. value = the bucket's lower bound in minutes, bucket = its label (e.g. 5m, 10m, 20m)." },
	QuestClaimed = { value = "coins", fields = { "kind", "tier", "totalClaimed" }, clientReported = false,
		notes = "12 Dec. Every quest claim. value = coins paid; kind = the quest kind (Tame, Chest, ...); totalClaimed = lifetime claims after this one." },
	QuestsCompletedDay = { value = "claimed", fields = { "cap" }, clientReported = false,
		notes = "12 Dec. Logged when a player claims their last quest of the UTC day (the daily cap is reached): value = claims that day." },
	PenFull = { value = "minutesPlayed", fields = { "capacity" }, clientReported = false },
	StageUnlocked = { value = "stageOrder", fields = { "stageId", "minutesPlayed" }, clientReported = false,
		notes = "Every stage unlock. minutesPlayed = stats.playSeconds / 60, rounded to 0.1, compared with Stage.reachMinutes to re-tune pacing." },
	-- Pass 9 audio
	VolumeChanged = { value = "level", fields = { "group" }, clientReported = true,
		notes = "Pass 9. A Settings volume step: value = the new level (0, 0.25 .. 1), group = Music | SFX | UI | Ambient. Shows which sounds players turn down." },
	-- pass 9 session retention (Retention)
	GiftClaimed = { value = "sessionMinutes", fields = { "giftId", "rewardKind" }, clientReported = false,
		notes = "A playtime gift paid itself when it came due (one per gift). value = minutes into the session." },
	-- pass 10 first session (ftue/first10, docs/first_session10.md)
	StarterNestPlaced = { value = "sessionMinutes", fields = { "which", "tierId" }, clientReported = false,
		notes = "Pass 10. A free starter pod was nested (which: Starter | Overnight). value = minutes into the session." },
	ArrivalShown = { value = "seconds", fields = { "mode" }, clientReported = true,
		notes = "Pass 10. The first-join arrival moment played. mode: Drop (camera drop and splash) | Splash (reduced motion). value = seconds from the join cover lifting." },
	-- pass 11 first ten minutes (ftue/nolook11, docs/ftue11.md)
	TutorialDone = { value = "seconds", fields = { "how" }, clientReported = true,
		notes = "Pass 11. The wordless tutorial ended (FeatureGate.tutorialDone: the second stage opened). value = seconds since the session began; how: gate." },
	JackpotShown = { value = "seconds", fields = { "finish" }, clientReported = true,
		notes = "Pass 11. The first-session jackpot reveal played (Config.FirstSession.jackpot). value = seconds since the session began." },
	TomorrowPreview = { value = "sessionMinutes", fields = { "kind" }, clientReported = true,
		notes = "Pass 10. The first-session tomorrow toast showed. kind: Gift | Nest. value = minutes into the session." },
	SpinUsed = { value = "spinsTotal", fields = { "kind", "segmentId" }, clientReported = false,
		notes = "One wheel spin. kind: Free | Extra. value = the player's lifetime spins." },
	ServerEventSeen = { value = "minutesLeft", fields = { "eventId", "source" }, clientReported = false,
		notes = "A player was in the server when an event started (source: Global | Mini), or joined during one." },
	SessionIntroShown = { value = "one", fields = { "feature" }, clientReported = true,
		notes = "The first-time intro of a pass 9 feature (Gifts | Spin | Events) was shown." },
	ComboReached = { value = "combo", fields = { "rarity", "source" }, clientReported = false,
		notes = "Pass 9. A tame combo first reaching one of Config.Combat.combo.analyticsSteps (3, 5, 10, 25, 50) within one combo; rarity and source of the tame that reached it." },
	-- pass 9 retention boosts (docs/retention9.md R2, R4, R6, R8)
	FriendsBonusActive = { value = "friends", fields = {}, clientReported = false,
		notes = "Pass 9. Logged when a player's friends-in-server count changes to a non-zero value (at most once a minute per player). value = friends counted (capped at Config.Boosts.friends.maxFriends)." },
	GroupJoined = { value = "podGranted", fields = { "source" }, clientReported = false,
		notes = "Pass 9. First time the server sees the player in the Kaizen Games group. value = 1 when the one-time pod was granted; source = join | check." },
	FavouritePrompted = { value = "accepted", fields = {}, clientReported = false,
		notes = "Pass 9. The one favourite prompt was shown (logged by the server from the BoostSeen remote, key Favourite). value = 1 when the player favourited." },
	ComebackGranted = { value = "daysAway", fields = {}, clientReported = false,
		notes = "Pass 9. The welcome-back boost was granted. value = whole days away." },
	CodeRedeemed = { value = "gateFraction", fields = { "code", "kind" }, clientReported = false,
		notes = "Pass 9. A code was redeemed. value = the Coins gateFraction (0 for other kinds); kind = Coins | LuckBoost | Egg." },
	-- Pass 9 (prompts): the gate approach card. Shown once per gate per session; Tapped when the not-ready action is
	-- pressed (a player trying to open a gate they cannot yet).
	GateCardShown = { value = "coinPercent", fields = { "stageId", "state" }, clientReported = true,
		notes = "Pass 9. The full gate approach card opened (once per gate per session). value = coins / gate coins in percent; state = ready | coins | blocked." },
	GateCardTapped = { value = "coinPercent", fields = { "stageId", "state" }, clientReported = true,
		notes = "Pass 9. The not-ready action on the gate card was pressed. Same fields as GateCardShown." },
	-- pass 9: Stage Stamps (docs/retention9.md R5) and the Legendary pity meter (R3)
	StampEarned = { value = "total", fields = { "stageId", "points" }, clientReported = false,
		notes = "Pass 9. A Stage Stamp claimed on a tame. value = stamps owned after it; points = skill points it gave (0 or 1)." },
	StampsBackfilled = { value = "count", fields = { "points", "total" }, clientReported = false,
		notes = "Pass 9. Logged once on a load that claimed stamps the save already qualified for (older saves). value = stamps claimed, points = skill points given, total = stamps owned after." },
	StampBookOpened = { value = "stamps", fields = { "source" }, clientReported = true,
		notes = "Pass 9. The stamp book opened from the Index. value = stamps owned; source = header (the Stamps button) or card (the stage stamp card)." },
	PetMultiSelect = { value = "pets", fields = { "action" }, clientReported = true,
		notes = "Pass 10. A Pets panel multi-select action was used. value = pets in the selection; action = Enter | Release | Fuse | Upgrade | Equip | Unequip | Lock | Unlock | FuseAll | LevelAll (one press does the whole pen, 23 Dec; value = pets that gained something)." },
	PityMeterSeen = { value = "left", fields = { "island" }, clientReported = true,
		notes = "Pass 9. Once per session, the first time the Legendary pity meter shows (Index header). value = tames left to the Legendary." },
	-- Pass 9 (long-term goals and social)
	AchievementDone = { value = "minutesPlayed", fields = { "achievementId", "tier" }, clientReported = false },
	AchievementClaimed = { value = "coins", fields = { "achievementId", "tier" }, clientReported = false },
	TitleEquipped = { value = "rebirths", fields = { "titleId" }, clientReported = false },
	ProfileViewed = { value = "minutesPlayed", fields = { "source" }, clientReported = true,
		notes = "source = prompt (walked up to a player), list (player list) or board (hub leaderboard)." },
	AchievementsOpened = { value = "ready", fields = { "source" }, clientReported = true },
	-- Pass 9 blasters (blasters9): the paint blaster tiers
	BlasterBought = { value = "price", fields = { "tierId", "highestStage" }, clientReported = false,
		notes = "Pass 9. A blaster tier bought with coins. value = coins paid; highestStage = the player's highest stage order." },
	BlasterEquipped = { value = "order", fields = { "tierId" }, clientReported = false,
		notes = "Pass 9. The player put a blaster tier in their hand. value = the tier's order (1..6)." },
	BlastersOpened = { value = "owned", fields = { "source" }, clientReported = true,
		notes = "Pass 9. The Blasters tab opened. value = tiers owned; source = hud, reveal (the new-tier moment) or shop (a tab switch)." },
	BlasterRevealShown = { value = "order", fields = { "tierId", "form" }, clientReported = true,
		notes = "Pass 9. The new-tier moment showed. form = card (the spinning reveal) or toast (first-session budget)." },
	GroupBoardUsed = { value = "wasMember", fields = {}, clientReported = true,
		notes = "Pass 9 hub. The plaza Kaizen Games board's prompt was used (it opens Roblox's group join prompt, then CheckGroup). value = 1 when already a member." },
	PlotDecorTier = { value = "tier", fields = { "source" }, clientReported = false,
		notes = "Pass 9 hub. An owner's plot decoration tier went up during the session (Config.PlotDecor). source = pen (Pen Space level) or rebirth." },
	GateStuck = { value = "coinsShortFraction", fields = { "stageId" }, clientReported = false,
		notes = "Logged when the GateStuck offer condition fires (Economy.offers.gateStuck), whether or not the offer is shown. value = 1 - coins / gate coins." },
	-- pass 9 Team Tame (R7), from the Events TeamTame bus event
	TeamTame = { value = "teamSize", fields = { "rarity", "source" }, clientReported = false,
		notes = "Logged for the finisher of a tame that also gave at least one assist. teamSize = finisher + helpers." },
	AssistTame = { value = "sharePercent", fields = { "rarity", "source" }, clientReported = false,
		notes = "Logged for each helper who got an assist tame. sharePercent = their share of the paint at the tame, 0..100." },
	AssistDenied = { value = "sharePercent", fields = { "reason", "rarity" }, clientReported = false,
		notes = "A player had at least Combat.assist.share of the paint but did not qualify. reason: Hits | Paint | Idle | Away | Cap. For tuning the anti-AFK rules." },
	-- Pass 9 egg hatch (client-reported through ClientEvent)
	HatchShown = { value = "seconds", fields = { "rarity", "mode", "count" }, clientReported = true,
		notes = "One per hatch presentation. rarity = the best result; mode = one, three, all, auto, nest, grid (altar Open 3 / Max); count = pods opened; seconds = time on screen." },
	HatchSkipped = { value = "secondsWatched", fields = { "rarity", "mode" }, clientReported = true,
		notes = "The player tapped through a hatch before it ended." },
	AutoOpenStopped = { value = "hatches", fields = { "reason" }, clientReported = true,
		notes = "Auto open ended. reason = Rare (Legendary or better), NewSpecies, Coins, Stock, PenFull, Player, Error; hatches = pods opened in the run." },
	AltarOpened = { value = "count", fields = { "eggId", "button" }, clientReported = true,
		notes = "16 Dec egg altar: one press. count = eggs opened (0 when Auto is switched on); button = one, three, max, auto." },
	PodOddsOpened = { value = "bestRank", fields = { "eggId" }, clientReported = true,
		notes = "The pod's drop table was opened from the shelf. bestRank = rank of the best rarity it can give." },
	PodHowOpened = { value = "opened", fields = { "eggId" }, clientReported = true,
		notes = "Pass 10: the (i) button on a pod card opened the How pods work card (Buy, Open or nest, Collect)." },
	PodGuide = { value = "step", fields = { "outcome" }, clientReported = true,
		notes = "Pass 10: the first-time pod walk. step 1 shop, 2 buy, 3 nest, 4 collect; outcome shown | step | done | skipped. Shown once (hatch.intros.podGuide)." },
	NestStarted = { value = "minutes", fields = { "tier", "eggId" }, clientReported = true,
		notes = "Pass 9 R9: a pod was nested. value = the tier's minutes." },
	NestCollected = { value = "rarityRank", fields = { "tier", "rarity" }, clientReported = true,
		notes = "Pass 9 R9: a nested pod was opened." },
	EquipBestUsed = { value = "changed", fields = { "source" }, clientReported = true,
		notes = "Equip best on the Pets team strip. changed = 1 when the team changed, else 0." },
}

-- Progression: island reached (index = island order), stage reached (index = Stage.order, logged on
-- every stage unlock) and rebirth count.
Analytics.Progression = {
	IslandReached = "IslandReached",
	StageReached = "StageReached",
	Rebirth = "Rebirth",
}

-- Session length buckets in minutes (12 Dec): the label of the highest bucket passed is "<n>m".
Analytics.SessionBuckets = { 1, 3, 5, 10, 20, 30, 45, 60, 90, 120 }

-- Parses a ClientEvent value string ("<number>|f1|f2|f3"). Returns value, fields; nil if malformed.
function Analytics.parseClientValue(name: string, raw: string?): (number?, { string }?)
	local spec = Analytics.Custom[name]
	if not spec or not spec.clientReported or type(raw) ~= "string" or #raw > 64 then
		return nil, nil
	end
	local parts = string.split(raw, "|")
	local value = tonumber(parts[1])
	if value == nil or value ~= value or math.abs(value) > 1e9 then
		return nil, nil
	end
	local fields = {}
	for i = 1, #spec.fields do
		local f = parts[i + 1]
		if f == nil or #f > 32 or not string.match(f, "^[%w%._%-]*$") then
			return nil, nil
		end
		fields[i] = f
	end
	return value, fields
end

Analytics.RarityRank = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }

return Analytics
