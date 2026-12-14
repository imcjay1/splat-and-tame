# Splat and Tame, pass 9: retention review (game design lead)

Branch `design/retention9`, docs only. Inputs: real configs on main `0cfcfaac` (Economy, Retention, Quests, Onboarding,
Progression, Unlocks, Upgrades, Eggs, Rarities), `docs/pass4_design.md` sim (section 9.1), `docs/world_spec.md` 3.5,
`src/Server/Creatures/CreatureService.luau`, `src/Server/Social`, QA reports and the ui7/ui8 captures, plus the
Dec 2026 Roblox trends research (ranking signals: first-play bounce under 60 s and 61 to 180 s, play days D1, D2 to 7,
D8 to 28, co-play days, playtime capped at 60 min a day; Today's Picks judges D1 and D7).

Effort: S = half a day for one builder, M = 1 to 2 days, L = 3 days or more. Impact is a 1 to 5 judgement of the lift to
the gate-1 numbers (5-min survival, D1, session length, D7). Rank = impact / effort (S = 1, M = 2, L = 3).

---

## 1. Diagnosis (10 lines)

1. The first 60 s open on a modal (`Onboarding.Welcome`, popup before the first shot) and the first 10 min hold 9 popup cards: bounce risk on the signal Roblox ranks hardest.
2. The core loop is strong and fast to minute 15 (gate 2.8 min of income), then gates cost 13 to 30 min of income by Meadow_10 to 20 and 60 to 120 min in Candy: a 30-min-a-day player opens one gate a session or fewer from day 3.
3. While waiting for a gate there is no targeted thing to do: tames past a full pen mostly auto-release, quests are generic, and nothing says "this stage still has 2 species you have not caught".
4. Nothing the player sets in motion is waiting for them tomorrow. Offline coins (40%, 2 h cap) are passive, so the "come back" pull is only the daily gift and the streak.
5. Almost every reward is coins sized as a share of the next gate, so quests, chests, milestones and first entries all feel the same size; things (pods, creatures, stamps, titles) feel bigger than numbers.
6. Rare rolls feel random: the Legendary pity exists on the server (`DataService.pityDue`) but the client never shows it, so a near-miss is invisible.
7. Social is negative where it should be positive: the last hitter takes the tame (`damageCreature` -> `tame(player, live)`), so in 8-player servers an Epic you painted for 15 s can be sniped, and the Golden Flock becomes a sniping race.
8. Aspiration is thin: pens sit side by side at the hub but you cannot inspect another player, see their best creature up close, or see their title or rarest catch.
9. There is no reason to play with friends beyond the one-off invite boost: no friends-in-server bonus, no group reward, no codes channel for the Friday updates and creator outreach.
10. The meta loop to D7 (island 2, pets, fusion, tree) is deep enough; the gap is short-term pull (this session, tomorrow), not long-term content.

---

## 2. Twelve new improvements (none duplicates the in-flight list)

Ranked by impact per effort. Owners follow AGENTS.md. Every item also needs: a first-time intro (one card or one coach
tip), an off-ramp, analytics events in `src/Shared/Contracts/Analytics.luau`, copy in the UI copy tables, and no emojis.

| Rank | Item | Impact | Effort | Score |
| --- | --- | --- | --- | --- |
| 1 | R1 Quiet first minute (onboarding de-modal) | 5 | S | 5.0 |
| 2 | R2 Friends Together bonus | 3.5 | S | 3.5 |
| 3 | R3 Legendary pity meter on screen | 3 | S | 3.0 |
| 4 | R4 Kaizen group perk and one favourite prompt | 3 | S | 3.0 |
| 5 | R5 Stage Stamps (per-stage species sets) | 4 | S+ (1.5) | 2.7 |
| 6 | R6 Welcome-back boost for lapsed players | 2.5 | S | 2.5 |
| 7 | R7 Team Tame (assist credit) | 4.5 | M | 2.25 |
| 8 | R8 Codes | 2 | S | 2.0 |
| 9 | R9 Paint Nest (timed pods) | 5 | L-ish (2.5) | 2.0 |
| 10 | R10 Player Card and plot showcase | 4 | M | 2.0 |
| 11 | R11 Visitor of the Week | 3.5 | M | 1.75 |
| 12 | R12 Opt-in Roblox notifications | 3 | M | 1.5 |

Builder note: R9 (Paint Nest) and R7 (Team Tame) are the two largest retention levers in absolute terms. If there is
capacity for two M/L items this pass, take those two after the S items.

---

### R1. Quiet first minute (onboarding de-modal)
- **Player sees:** spawn with the blaster in hand, the glowing first creature 15 studs ahead and one hint chip "Tap to paint it". No card until after the first tame. Across the first 10 minutes, 4 cards instead of 9; the rest become hint chips or in-world signs.
- **Design:** `Config/Onboarding.luau` only, plus copy.
  - `Welcome`: `popup = false`, `hint = true`, `done = "CreaturePainted"` (merge into FirstShot). The title card stays in the intro, not in onboarding.
  - Keep popups for `PenIntro` (first tame pays off: you own it), `FirstUpgrade`, `PetsIntro`, `SkillsIntro`.
  - `AwayEarnings`, `QuestsIntro`, `PetUpgradeIntro`, `GoalChip` -> `popup = false`, `hint = true` (the chip carries one line; the pen board sign already says "Earns for 2h while you are away").
  - Rule for all centre moments in minute 0 to 3: never two in a row within 20 s (Present already queues; add `minGapSeconds = 20` to the onboarding step popup path).
- **Files and owners:** `src/Shared/Config/Onboarding.luau` (economy and data), `Copy.onboarding` (interface), `tests/` onboarding step spec update.
- **Contract changes:** none (existing fields).
- **Retention impact:** first-play bounce (<60 s) and 61 to 180 s bounce are ranking signals; every modal in the first minute costs mobile players. Expect 5-min survival +3 to 6 points.
- **Acceptance:** fresh save, `passes none`: no modal card is on screen before the first tame, and a full first 10 minutes shows at most 4 cards (count `OnboardingStep` popup events).

### R2. Friends Together bonus
- **Player sees:** a chip under the buff row: "Playing with 2 friends: +20% coins, +10% luck". When a friend joins: toast "Sam joined. Friends bonus +10%". Settings "Invite friends" row says "Each friend here adds +10% coins".
- **Design:**
  - Data: none saved. `Config.Economy.friends = { coinsPerFriend = 0.10, luckPerFriend = 0.05, maxFriends = 3 }`.
  - Server: `src/Server/Social/FriendsLogic.luau` (pure: count to multipliers) + `FriendsService` checking `Player:IsFriendsWith` on join and leave for every pair (8-player servers: 28 checks, cached per session, retried once). Publishes a player attribute `FriendsHere` (number). Income and luck read it through the existing multiplier stack (`Logic/Income`, `Logic/Luck`; luck cap still applies).
  - Client: BuffChip shows it; ToastQueue toast on change.
- **Files and owners:** `src/Server/Social` (retention owner), `src/Shared/Logic/Income.luau` + `Luck.luau` + Config (economy), `BuffChip`/copy (interface), World contract attribute (orchestrator).
- **Contract changes:** player attribute `FriendsHere`; Config field `Economy.friends`; analytics `FriendsBonusActive { friends }`.
- **Retention impact:** co-play days are a ranking signal; friends-in-server bonuses are standard in pet sims and give the existing invite flow a lasting reason. Session length up when a friend is present.
- **Acceptance:** Lune: 0, 1, 3, 5 friends give x1.0, x1.1, x1.3, x1.3 coins; Studio two-account test shows the chip on both.

### R3. Legendary pity meter on screen
- **Player sees:** in the stage strip and the Index header, a small bar "Legendary in 143 tames" that fills with each tame; on a pity Legendary the reveal banner says "Guaranteed!". Hidden in early Puffmeadow where pity is off.
- **Design:**
  - Data: the counter already exists for `DataService.pityDue`; expose `pity = { count, threshold }` in `PlayerData.toClientState` (threshold from `RarityTables.pity` for the current island and band).
  - Client: `StageStrip` thin bar (no new HUD slot; phone HUD budget stays under 15%), Index header line.
- **Files and owners:** `src/Shared/Contracts/PlayerData.luau` toClientState (orchestrator), `src/Server/Data` (economy), `StageStrip.luau` + `Panels/Index` + copy (interface).
- **Contract changes:** client state path `pity.count`, `pity.threshold` (no save change).
- **Retention impact:** turns a random wait into visible progress, a proven "one more go" pull (one more tame and the bar is closer). Cheap.
- **Acceptance:** tame N times on Meadow_15; the bar moves by one each tame, and the Legendary that lands at the threshold shows "Guaranteed!".

### R4. Kaizen group perk and one favourite prompt
- **Player sees:** at the hub a "Join Kaizen Games" board: "Join the group for +5% luck for ever and a free Prism Pod". Once, after the first Epic-or-better tame or at level 5 (whichever is first), the Roblox favourite prompt: "Enjoying it? Favourite the game to find it again". Never shown again once answered.
- **Design:**
  - Data: `PlayerData.social = { groupPodClaimed: boolean, favouriteAsked: boolean }` (version bump and migrate test).
  - Server: `Player:IsInGroup(groupId)` on join and on a "Check again" tap (rate-limited); luck multiplier 1.05 via the luck stack; the pod is granted through the existing pod path. Config `Economy.group = { groupId, luck = 0.05, podId = "PrismPod" }`.
  - Client: the `AvatarEditorService:PromptSetFavorite` favourite prompt for the place (builder to verify the exact call for an experience in Studio), shown through Present after the reveal finishes, never during a cinematic.
- **Files and owners:** `src/Server/Social` (retention owner), Data + Config (economy), hub board model (structures modeller, `H_`), Present/copy (interface).
- **Contract changes:** remote `CheckGroup` (C2S, 1 per 10 s), save fields above, analytics `GroupJoined`, `FavouritePrompted { accepted }`.
- **Retention impact:** the group is the Friday-update channel (group shouts) and the favourite list is how kids find a game again; both lift D7 return.
- **Acceptance:** group member joins: luck shows x1.05 and one Prism Pod; the favourite prompt appears once per account and never during a reveal.
- **Cameron:** needs the group id (Kaizen Games group).

### R5. Stage Stamps (per-stage species sets)
- **Player sees:** each stage sign and the stage strip show that stage's species as silhouettes (caught ones in colour): "Clover Steps 3/5". Catch them all: a stamp lands on the stage in the travel map, a small chest pops (coins + XP), and every 5 stamps a skill point. Index gets a "Stamps 12/80" row.
- **Design:**
  - Data: derived. A stamp is "every species in `Stages[id].species` is in the Index". Save only claimed stamps: `PlayerData.stamps: { [stageId]: true }`.
  - Config: `Retention.stamps = { gateFraction = 0.05, xp = 60, pointEvery = 5 }`.
  - Server: on `CreatureTamed`, if the species completes any stage set, auto-claim (no claim button, fewer red dots) and Notify `StageStamp`.
  - Client: silhouettes on `GateSigns` and `StageStrip`; map pins; toast through ToastQueue, every 5th through Present.
- **Files and owners:** Config + Data + `Logic/IndexSets.luau` (economy), `GateSigns`, `StageStrip`, `MapModel7`, copy (interface), Notify key (orchestrator).
- **Contract changes:** save field `stamps` (version bump, migrate test), Notify `StageStamp`, analytics `StampEarned { stageId, total }`.
- **Retention impact:** fills the gate-wait wall (diagnosis 2, 3) with targeted, finite goals and a reason to travel back to old stages; collection completion is the strongest D3 to D7 driver in collectors.
- **Acceptance:** Lune: catching the last missing species of Meadow_04 grants exactly one stamp once; a fresh player sees "0/n" silhouettes on Meadow_01's sign.

### R6. Welcome-back boost for lapsed players
- **Player sees:** after 2 or more days away: "Welcome back! Your pen missed you: double coins for 20 minutes, and a free pod". No mention of a lost streak.
- **Design:** Config `Retention.comeback = { minDaysAway = 2, doubleMinutes = 20, pod = "CurrentIsland", cooldownDays = 7 }`. Server checks `lastOnlineAt` at load, grants a timed income buff through the existing buff path (same as invite double, never stacks past it) and a pod. Shown inside the existing welcome-back card (one card, not two).
- **Files and owners:** Config + Data (economy), `Panels/Offline.luau` row (retention owner / interface).
- **Contract changes:** save field `comebackAt` (cooldown), analytics `ComebackGranted { daysAway }`.
- **Retention impact:** reactivation in D2 to D7 (players who lapse once usually lapse for good without a warm landing).
- **Acceptance:** set `lastOnlineAt` 3 days back: the welcome-back card shows the boost row and the buff chip runs 20 minutes; a second lapse within 7 days grants nothing.

### R7. Team Tame (assist credit)
- **Player sees:** you and another player paint the same creature; whoever finishes it, both get it. Toast "Team tame with Sam!". In the Golden Flock, every helper gets the creature they helped paint.
- **Design:**
  - Rule (pure, `src/Server/Creatures/AssistLogic.luau`): when a creature is tamed, every other player whose share of `live.painters` is at least `assistShare` (0.25) and who is still in range gets an assist tame: same species, their own finish roll at their own luck, no Mythic or Secret upgrade roll (the finisher keeps that), no Alpha or reserved creatures. Cap `assistMaxPlayers = 3`.
  - Server: `tame(player, live)` calls `Engine.grantTame` for each assist with `source = "Assist"`; quests and milestones count assists (they are real tames); index first-catch pays.
  - Config: `Combat.assist = { share = 0.25, maxPlayers = 3, enabled = true }`.
  - Client: smaller collect (CollectRule small toast) with the partner name.
- **Files and owners:** `src/Server/Creatures` (creatures and combat), `Engine.grantTame` source enum (economy), copy and CollectRule (interface), Events coin/tame source (orchestrator).
- **Contract changes:** `TameResult.source = "Assist"`, `TameResult.partnerUserId`, Config `Combat.assist`, analytics `AssistTame { rarity }`.
- **Retention impact:** removes the single most rage-inducing social moment (being sniped after 15 to 35 s on an Epic or Legendary), makes the flock co-operative, and makes other players a benefit, which lifts co-play and session length. Economy: assists add tames only when players co-operate; the sim should add a 15% assist rate check.
- **Acceptance:** two-player Studio test: player A paints 60%, B finishes; both get the species and A's Index updates; an Alpha never gives an assist.

### R8. Codes
- **Player sees:** Settings row "Codes": type a code, get a reward card. Codes come from the group, the Friday update post and creators.
- **Design:** `src/Shared/Config/Codes.luau` (`{ code, reward, expiresAt?, minStage? }`, Schema-validated; rewards reuse existing kinds: Coins gateFraction, LuckBoost, Egg, PetXp). Server normalises case, rate-limits, saves `codesRedeemed` set. No Robux-bought items, ever.
- **Files and owners:** Config + Data (economy), `Panels/Settings` + copy (interface), remote (orchestrator).
- **Contract changes:** remote `RedeemCode` (C2S, 1 per 3 s), save field `codesRedeemed`, analytics `CodeRedeemed { code }`.
- **Retention impact:** a D7 and reactivation channel that costs nothing per Friday update and gives the creator outreach plan (24 Dec) something to post.
- **Acceptance:** Lune: valid code pays once, expired or reused code returns a keyed error; Settings row is 44 pt and passes the spacing walker.

### R9. Paint Nest (timed pods)
- **Player sees:** a nest on your plot next to the pen. Any pod you get from a gift, level-up, weekly chest or the egg shop can be opened now, or nested: Quick (10 min, x1.25 luck), Nap (1 h, x2 luck), Overnight (8 h, x3 luck and never below Rare). The nest shows a countdown and wobbles when ready. On join, a ready nest is the first thing the guide beam points at.
- **Design:**
  - Data: `PlayerData.nest = { slots = { { podId, startedAt, tierId }? } }`, 1 slot; slot 2 at Candy_01; slot 3 from a stat tree node. Never sold for Robux, and no paid skip at launch (Quick always exists, so nobody has to wait).
  - Config: `Retention.nest = { tiers = { Quick = { minutes = 10, luck = 1.25 }, Nap = { minutes = 60, luck = 2 }, Overnight = { minutes = 480, luck = 3, minRarity = "Rare" } }, slotStages = { 1, 21 } }`.
  - Server: `NestPod(slot, podId, tierId)` moves the pod from `pods` into the slot; `CollectNest(slot)` checks `os.time() >= startedAt + minutes * 60`, then runs the normal pod roll with the luck multiplier (luck cap applies) through `Engine.grantTame` with `source = "Nest"`.
  - Client: plot prop (structures modeller, `H_PaintNest`), countdown billboard, the in-flight egg hatch presentation reused for the open.
- **Files and owners:** Data + Config + Logic (economy), `src/Server/World` plot hook (world systems), `H_` prop (structures modeller), panel/billboard/copy (interface), hatch reuse (egg hatch builder).
- **Contract changes:** remotes `NestPod`, `CollectNest`; save field `nest` (version bump, migrate test); Notify `NestReady`; analytics `NestStarted { tier }`, `NestCollected { tier, rarity }`.
- **Retention impact:** the biggest D1 lever on this list: the player chooses a commitment before leaving ("my Overnight nest will be ready tomorrow"), the pattern behind Grow a Garden's crop timers. It also gives the R12 notification something worth saying.
- **Acceptance:** Lune: an Overnight pod collected at 479 min is refused, at 480 min it rolls at x3 luck and at least Rare; Studio: the nest timer survives a rejoin.

### R10. Player Card and plot showcase
- **Player sees:** each plot has a showcase plinth with the owner's chosen creature at 1.5x scale, its finish and a name plate. Tap any player (or their plinth) for a Player Card: level, highest stage, species found, rarest catch, top 3 pets, streak, title (from the in-flight achievements). One "Nice pen!" button per player per day adds a heart to a public counter on their plinth (cosmetic only, no reward, so it cannot be farmed).
- **Design:**
  - Data: `PlayerData.showcase = { creatureUid?, hearts = number }`; hearts written by the server only, one per giver per target per UTC day (session memory plus a DataStore key per giver-day).
  - Server: `SetShowcase(uid)`, `GiveHeart(targetUserId)`; card data built from the target's live state (no extra DataStore reads for players in server).
  - Client: plinth model and billboard (world systems / structures), `Panels/PlayerCard` (interface), tap target through Interact (44 pt on phone, gamepad select).
- **Files and owners:** Data (economy), `src/Server/Social` (retention owner), plinth `H_Showcase` (structures modeller), `src/Server/World` plot placement (world systems), panel and copy (interface).
- **Contract changes:** remotes `SetShowcase`, `GiveHeart`, `RequestPlayerCard`; save field `showcase`; analytics `PlayerCardOpened`, `HeartGiven`.
- **Retention impact:** aspiration (seeing others' rare creatures up close) is the main social pull in pet sims; the card gives titles and achievements (in flight) a place to be seen.
- **Acceptance:** two-account test: A sets a Legendary as showcase, B sees it on A's plinth and in A's card; B's second heart that day is refused.

### R11. Visitor of the Week
- **Player sees:** "This week's visitor: Frost-coat Puff Bun, on Meadow stages 6 to 10". It spawns at 1 in N there, has its own Index page "Visitors", and the board at the hub shows when it leaves and that it will come back later in the year. Never sold, never in eggs.
- **Design:**
  - Config `src/Shared/Config/Visitors.luau`: a list of `{ weekStart (ISO), speciesId, coat (a cosmetic finish id), stages = { from, to }, oneIn }`; schema-validated so the Friday update is a config edit. Coats reuse existing species models with a palette swap (art lead), so no new rigs.
  - Server: Spawning picks the visitor at its weight on its stages; TameResult carries `coat`; Index records `visitors[speciesId:coat]`.
- **Files and owners:** Config + Index data (economy), `src/Server/Creatures` spawning (creatures and combat), coats (art lead), Index page and hub board copy (interface).
- **Contract changes:** Config `Visitors`, `TameResult.coat`, save `visitors`, analytics `VisitorTamed`.
- **Retention impact:** a weekly reason to return (D7), a content cadence that costs a config edit, and clip-able "look what I caught this week" moments. Rotation and the "comes back later" line keep it free of hard FOMO.
- **Acceptance:** with a test week set, the visitor spawns only on its stages, appears in Visitors, and stops spawning after the week ends.

### R12. Opt-in Roblox notifications
- **Player sees (13+ only, Roblox's rule):** after the first Overnight nest or on streak day 2, one Roblox opt-in prompt. Afterwards at most one notification a day (Roblox's cap), from: "Your Paint Nest is ready", "This week's visitor has arrived". Never streak-loss or guilt copy.
- **Design:** `ExperienceNotificationService:CanPromptOptInAsync()` then `PromptOptIn()` (client, inside pcall). Sending: server-side via the Creator Store OpenCloud package `createUserNotification` with message strings made in the Creator Dashboard (`type = "MOMENT"`). Schedule from the server at the moment the nest is started (send time = ready time) only if a server is up then; otherwise skip (delivery is best effort).
- **Files and owners:** `src/Server/Social` (retention owner), client prompt (interface), API key and strings (Cameron, orchestrator).
- **Contract changes:** analytics `NotifyOptInPrompted { accepted }`, `NotificationSent { kind }`.
- **Retention impact:** moderate, because Roblox sends personalised notifications only to users 13 and over and only once a day per experience; still worth it for the older half of the audience. Needs 100 visits before the feature is available.
- **Acceptance:** a 13+ test account sees the prompt once in 30 days; the nest-ready message reaches the account when it is opted in.
- **Cameron:** create the notification strings and an Open Cloud key in the Creator Dashboard.

---

## 3. Critiques of in-flight work

1. **Economy pacing (a reward beat every 30 to 90 s).** Right for the first hour, aimed at the wrong wall after it. The churn risk is days 3 to 7, when a 30-min-a-day player spends a whole session earning one gate (13 to 30 min of income at Meadow_10 to 20, 60 to 120 min at Candy, sim 9.1). Ask the economy builder to add a second target to the sim: "a typical player opens at least one gate or stamp per 20-minute session through day 7", and to cap gate cost at about 15 min of income up to Candy_10. Beats should be things (pods, species, stamps), not more coin toasts.
2. **Playtime gifts, daily spin and the existing daily gift, streak, quests, rush, weekly and milestones.** That is 8 claim systems and up to 8 red dots. Merge playtime gifts and the spin into the one Gift HUD entry with one red dot, auto-claim where nothing is chosen, and stop playtime gifts at about 30 min (playtime past 60 min a day does not count for ranking, and long AFK ladders teach kids to idle). The spin must show its odds, be free only, and never sell extra spins (paid random rewards for kids is the wrong side of the line and of Roblox policy).
3. **Server events (Golden Flock and friends).** With last-hit credit, every server event is a sniping race the strongest player wins. Ship R7 (Team Tame) with it, or give each player their own reserved flock creatures. Show a HUD countdown to the next event ("Golden Flock in 2:10") so events become "stay 2 more minutes" hooks rather than surprises.
4. **Achievements, titles and hub leaderboards.** A highest-stage all-time board only ever shows veterans. Add a "this server" board and a weekly board that resets on Monday (same clock as weekly quests) so a new player can place. Titles only motivate if other players see them: over-head tag and the R10 Player Card.
5. **Egg hatch experience.** Build it so the same presentation serves an instant open and a nested open (R9), with the nested one one step bigger. Keep hatch length within the rarity budget (Common 1 to 1.5 s) or a ten-pod open becomes a chore; add "open all, show only Epic and better".
6. **Home island overhaul.** Make it the return ritual: everything claimable within about 20 studs of the plot spawn (welcome back, daily, nest, showcase), and the Continue button visible on join. A bigger, prettier hub that adds 30 s of walking each session costs more retention than it earns.
7. **Combat juice and combo streaks.** Do not make a broken combo feel like a loss: phone players at 70% accuracy will break it constantly. Reward the peak, do not punish the drop, and keep combo text out of the phone centre box.
8. **Gate approach pop-ups.** Each pop-up should name the one next action and its ETA ("Need 12.4K more: about 3 min of income, or catch 2 species here for a stamp"), and must not reappear on every approach: once per gate per session.

---

## 4. Not recommended now
- Trading, crates and paid luck on eggs: too risky for a kids audience before the numbers earn it.
- Pet expeditions (send pets away for hours): overlaps R9; revisit after the nest data is in.
- Paid nest skips or paid streak repair: dark patterns for this audience; do not ship.
